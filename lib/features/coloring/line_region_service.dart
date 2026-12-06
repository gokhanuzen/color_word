import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Boyama sayfasındaki çizgilerden "doldurulabilir bölgeleri" bulur.
///
/// Koyu pikseller *çizgi*, açık pikseller *serbest* kabul edilir:
/// 1) Çizgi pikseli aynı anda çizgi ve bölge sınırı olarak işaretlenir,
///    genişleme yapılmaz — böylece boya çizgi kenarına çok yakın gelebilir
///    ama dışına taşmaz.
/// 2) Çok küçük serbest bölgeler temizlenir — gürültüden oluşan
///    "minnacık dolgu lekeleri" oluşmaz.
/// 3) Serbest pikseller BFS ile bölgelere ayrılır, her bölge için bir
///    [Path] üretilir.
///
/// Boyama bir fırça izi yerine dokunulan *bölgenin tamamını* doldurur;
/// böylece renk çizgilerin dışına taşmaz.
///
/// Analiz resmin kendi piksel uzayında yapılır; çizim alanına dönüşüm
/// [pathsForSize] içinde BoxFit.contain kuralıyla uygulanır.
class LineRegions {
  final int width;
  final int height;
  final Int32List _labels;
  final List<Path> _paths;

  LineRegions._(this.width, this.height, this._labels, this._paths);

  /// Bulunan bölge sayısı.
  int get regionCount => _paths.length;

  /// Bu alandan küçük serbest bölgeler gürültü sayılıp çizgiye çevrilir.
  /// 1 pikselden küçük alanlar gürültü sayılır.
  static const int minRegionArea = 1;

  /// Ham RGBA piksellerinden bölge analizi (saf çekirdek, test edilebilir).
  ///
  /// [labels]: -1 = çizgi, >=0 = bölge indeksi.
  factory LineRegions.fromRgba(Uint8List rgba, int width, int height) {
    final total = width * height;
    final labels = Int32List(total)..fillRange(0, total, -1);

    // 1) Çizgi / serbest sınıflandırması.
    final isLine = Uint8List(total);
    for (int i = 0, p = 0; i < total; i++, p += 4) {
      final alpha = rgba[p + 3];
      final luminance = 0.299 * rgba[p] + 0.587 * rgba[p + 1] + 0.114 * rgba[p + 2];
      // Çizgi: koyu ve opak. Beyaz/beyazdan açık arka plan serbest kabul edilir.
      if (alpha > 100 && luminance < 200) isLine[i] = 1;
    }

    // 2) Çizgi maskesini GENİŞLETMEYECEĞİZ. Genişleme, çizgi ve dolgu arasında
    //    beyaz bir boşluk bantı oluşturur. Antialiasing çizgiler zaten koyu
    //    piksellerle temsil ediliyor, genişlemeye gerek yok.
    for (int i = 0; i < total; i++) {
      labels[i] = isLine[i] == 1 ? -1 : -2;
    }

    // 3) Serbest pikselleri bölgelere ayır (4-bağlantılı BFS) + alan topla.
    final stack = Int32List(total);
    int stackSize = 0;
    int regionCount = 0;
    final areas = <int>[];
    for (int start = 0; start < total; start++) {
      if (labels[start] != -2) continue;
      final region = regionCount++;
      labels[start] = region;
      stack[stackSize++] = start;
      int area = 0;
      while (stackSize > 0) {
        final idx = stack[--stackSize];
        area++;
        final x = idx % width;
        final y = idx ~/ width;
        if (x > 0 && labels[idx - 1] == -2) {
          labels[idx - 1] = region;
          stack[stackSize++] = idx - 1;
        }
        if (x < width - 1 && labels[idx + 1] == -2) {
          labels[idx + 1] = region;
          stack[stackSize++] = idx + 1;
        }
        if (y > 0 && labels[idx - width] == -2) {
          labels[idx - width] = region;
          stack[stackSize++] = idx - width;
        }
        if (y < height - 1 && labels[idx + width] == -2) {
          labels[idx + width] = region;
          stack[stackSize++] = idx + width;
        }
      }
      areas.add(area);
    }

    // 4) Çok küçük serbest bölgeleri çizgiye çevir, kalan bölgeleri yeniden numaralandır.
    //    Artık "arka plan" ayrımı yok — tüm serbest alanlar bölge sayılır.
    final remap = <int, int>{};
    int newCount = 0;
    for (int i = 0; i < total; i++) {
      final l = labels[i];
      if (l < 0) continue;
      if (areas[l] < minRegionArea) {
        labels[i] = -1;
      } else {
        labels[i] = remap.putIfAbsent(l, () => newCount++);
      }
    }

    // 5) Her bölge için sınırlayıcı yol üret.
    //    Her piksel satırı için dikdörtgen yollar oluşturularak bölge tamamı kapatılır.
    final paths = List<Path>.generate(newCount, (_) => Path());
    final runX0 = Int32List(newCount)..fillRange(0, newCount, -1);
    final runX1 = Int32List(newCount);
    final runY0 = Int32List(newCount)..fillRange(0, newCount, -1);
    final runLastY = Int32List(newCount);

    void closeRun(int label, int endY) {
      final h = endY - runY0[label] + 1;
      final w = runX1[label] - runX0[label];
      if (h > 0 && w > 0) {
        paths[label].addRect(Rect.fromLTWH(
          runX0[label].toDouble(),
          runY0[label].toDouble(),
          w.toDouble(),
          h.toDouble(),
        ));
      }
      runY0[label] = -1;
    }

    for (int y = 0; y < height; y++) {
      int x = 0;
      final rowBase = y * width;
      while (x < width) {
        final label = labels[rowBase + x];
        if (label < 0) {
          x++;
          continue;
        }
        final x0 = x;
        while (x < width && labels[rowBase + x] == label) {
          x++;
        }
        final continues =
            runY0[label] >= 0 && runX0[label] == x0 && runX1[label] == x && runLastY[label] == y - 1;
        if (continues) {
          runLastY[label] = y;
        } else {
          if (runY0[label] >= 0) closeRun(label, runLastY[label]);
          runX0[label] = x0;
          runX1[label] = x;
          runY0[label] = y;
          runLastY[label] = y;
        }
      }
      for (int L = 0; L < newCount; L++) {
        if (runY0[L] >= 0 && runLastY[L] < y) closeRun(L, runLastY[L]);
      }
    }
    for (int L = 0; L < newCount; L++) {
      if (runY0[L] >= 0) closeRun(L, runLastY[L]);
    }

    return LineRegions._(width, height, labels, paths);
  }

  // === Çizim uzayına dönüşüm (BoxFit.contain) ===

  /// (ölçek, sol ofset, üst ofset); geçersiz kutu ölçüsü ya da bölge
  /// yoksa null.
  (double, double, double)? _containTransform(Size boxSize) {
    if (_paths.isEmpty || boxSize.width <= 0 || boxSize.height <= 0) return null;
    final scale = min(boxSize.width / width, boxSize.height / height);
    final left = (boxSize.width - width * scale) / 2;
    final top = (boxSize.height - height * scale) / 2;
    return (scale, left, top);
  }

  /// [drawingPoint] noktasındaki bölge kimliği.
  ///
  /// Nokta çizginin üzerindeyse en yakın bölge aranır; resim sınırları
  /// dışında ya da hiç bölge bulunamazsa null döner.
  int? labelAt(Offset drawingPoint, Size boxSize) {
    final t = _containTransform(boxSize);
    if (t == null) return null;
    final (scale, left, top) = t;
    final px = (drawingPoint.dx - left) / scale;
    final py = (drawingPoint.dy - top) / scale;
    if (px < 0 || py < 0 || px >= width || py >= height) return null;
    // Round ile yakın piksele çevir, toInt ile kesme hatası önlenir.
    var label = _labels[py.round() * width + px.round()];
    if (label < 0) label = _nearestLabel(px.round(), py.round(), 12);
    return label < 0 ? null : label;
  }

  /// [drawingPoint] noktasındaki bölgenin, çizim uzayına dönüştürülmüş yolu.
  Path? pathAt(Offset drawingPoint, Size boxSize) {
    final label = labelAt(drawingPoint, boxSize);
    return label == null ? null : pathForLabel(label, boxSize);
  }

  /// Verilen bölgenin çizim uzayına dönüştürülmüş yolu.
  Path? pathForLabel(int label, Size boxSize) {
    if (label < 0 || label >= _paths.length) return null;
    return pathsForSize(boxSize)[label];
  }

  /// Tüm bölgelerin çizim uzayına dönüşmüş yolları (önbellekli).
  ///
  /// Boyut değişmediği sürece her çağrı aynı [Path] örneklerini döndürür;
  /// painter her karede yeniden dönüşüm yapmaz.
  Map<int, Path> pathsForSize(Size boxSize) {
    if (_cachedBox == boxSize && _cachedPaths != null) return _cachedPaths!;
    final t = _containTransform(boxSize);
    if (t == null) return const <int, Path>{};
    final (scale, left, top) = t;
    final matrix = Matrix4.identity()
      ..translate(left, top)
      ..scale(scale);
    final out = <int, Path>{};
    for (int i = 0; i < _paths.length; i++) {
      // Not: Bu Flutter sürümünde Path.transform sonucu döndürür (değiştirmez).
      out[i] = Path.from(_paths[i]).transform(matrix.storage);
    }
    _cachedBox = boxSize;
    _cachedPaths = out;
    return out;
  }

  Size? _cachedBox;
  Map<int, Path>? _cachedPaths;

  /// Çizginin üzerinde başlanırsa en yakın bölge etiketini bulur.
  /// Arama yarıçapı 12 piksel — parmak biraz saparsa da bölge bulunur.
  int _nearestLabel(int cx, int cy, int radius) {
    for (int r = 1; r <= radius; r++) {
      for (int dy = -r; dy <= r; dy++) {
        for (int dx = -r; dx <= r; dx++) {
          if (max(dx.abs(), dy.abs()) != r) continue;
          final x = cx + dx;
          final y = cy + dy;
          if (x < 0 || y < 0 || x >= width || y >= height) continue;
          final label = _labels[y * width + x];
          if (label >= 0) return label;
        }
      }
    }
    return -1;
  }

  // === Dosya yükleme (önbellekli) ===

  static final Map<String, Future<LineRegions?>> _cache = {};

  /// Resim için bölge analizini başlatır (sonuç önbellekte saklanır).
  /// SVG dosyaları ve okunamayan dosyalar için null döner.
  static Future<LineRegions?> forImage(String path, {int maxDim = 480}) {
    return _cache.putIfAbsent(path, () => _analyze(path, maxDim: maxDim));
  }

  /// Önbelleği temizle (testler için).
  static void clearCache() => _cache.clear();

  static Future<LineRegions?> _analyze(String path, {int maxDim = 480}) async {
    try {
      if (path.toLowerCase().endsWith('.svg')) return null;

      Uint8List bytes;
      if (path.startsWith('assets/')) {
        final data = await rootBundle.load(path);
        bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } else {
        bytes = await File(path).readAsBytes();
      }

      // Aspect ratio korunarak yeniden boyutlandır: sadece uzun kenarı
      // maxDim'e sabitle, diğer boyut otomatik hesaplanır.
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: maxDim);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (byteData == null) return null;

      final regions = LineRegions.fromRgba(
        byteData.buffer.asUint8List(byteData.offsetInBytes, byteData.lengthInBytes),
        image.width,
        image.height,
      );
      image.dispose();
      codec.dispose();
      return regions;
    } catch (_) {
      // Bozuk resim vs. boyama sayfası çalışmaya devam eder.
      return null;
    }
  }
}
