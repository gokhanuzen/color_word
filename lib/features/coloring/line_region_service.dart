import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Boyama sayfasındaki çizgilerden "doldurulabilir bölgeleri" bulur.
///
/// Koyu pikseller *çizgi*, açık pikseller *serbest* kabul edilir. Serbest
/// pikseller BFS ile birleştirilip bölge etiketleri oluşturulur ve her
/// bölge için bir [Path] üretilir. Fırça çizimi bu yolla kırpılarak
/// boyanın çizgilerin dışına taşması engellenir.
///
/// Analiz resmin kendi piksel uzayında yapılır; çizim alanına
/// dönüşüm [pathAt] içinde BoxFit.contain kuralıyla uygulanır.
class LineRegions {
  final int width;
  final int height;
  final Int32List _labels;
  final List<Path> _paths;

  LineRegions._(this.width, this.height, this._labels, this._paths);

  /// Bulunan bölge sayısı.
  int get regionCount => _paths.length;

  /// Ham RGBA piksellerinden bölge analizi (saf çekirdek, test edilebilir).
  ///
  /// [labels]: -1 = çizgi, >=0 = bölge indeksi.
  factory LineRegions.fromRgba(Uint8List rgba, int width, int height) {
    final total = width * height;
    final labels = Int32List(total)..fillRange(0, total, -1);

    // 1) Çizgi / serbest sınıflandırması.
    //    Şeffaf ya da açık pikseller serbest (-2), gerisi çizgi (-1).
    for (int i = 0, p = 0; i < total; i++, p += 4) {
      final alpha = rgba[p + 3];
      final luminance = 0.299 * rgba[p] + 0.587 * rgba[p + 1] + 0.114 * rgba[p + 2];
      final isLine = alpha > 90 && luminance < 190;
      if (!isLine) labels[i] = -2;
    }

    // 2) Serbest pikselleri bölgelere ayır (4-bağlantılı BFS).
    final stack = Int32List(total);
    int stackSize = 0;
    int regionCount = 0;
    for (int start = 0; start < total; start++) {
      if (labels[start] != -2) continue;
      final region = regionCount++;
      labels[start] = region;
      stack[stackSize++] = start;
      while (stackSize > 0) {
        final idx = stack[--stackSize];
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
    }

    // 3) Her bölge için sınırlayıcı yol üret.
    //    Satırlardaki yatay koşuları dikey olarak birleştirerek
    //    dikdörtgen sayısı minimumda tutulur.
    final paths = List<Path>.generate(regionCount, (_) => Path());
    final runX0 = Int32List(regionCount)..fillRange(0, regionCount, -1);
    final runX1 = Int32List(regionCount);
    final runY0 = Int32List(regionCount)..fillRange(0, regionCount, -1);
    final runLastY = Int32List(regionCount);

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
      // Bu satırda görünmeyen bekleyen koşuları kapat.
      for (int L = 0; L < regionCount; L++) {
        if (runY0[L] >= 0 && runLastY[L] < y) closeRun(L, runLastY[L]);
      }
    }
    for (int L = 0; L < regionCount; L++) {
      if (runY0[L] >= 0) closeRun(L, runLastY[L]);
    }

    return LineRegions._(width, height, labels, paths);
  }

  /// [drawingPoint] noktasındaki bölgenin, çizim uzayına dönüştürülmüş yolunu
  /// döndürür. Nokta çizginin üzerindeyse en yakın bölgeyi arar; bulunamazsa
  /// null (kırpma yapılmaz).
  Path? pathAt(Offset drawingPoint, Size boxSize) {
    if (_paths.isEmpty || boxSize.width <= 0 || boxSize.height <= 0) return null;

    // Image.asset(fit: BoxFit.contain) ile aynı hesap.
    final scale = min(boxSize.width / width, boxSize.height / height);
    final left = (boxSize.width - width * scale) / 2;
    final top = (boxSize.height - height * scale) / 2;

    final px = (drawingPoint.dx - left) / scale;
    final py = (drawingPoint.dy - top) / scale;
    if (px < 0 || py < 0 || px >= width || py >= height) return null;

    var label = _labels[py.toInt() * width + px.toInt()];
    if (label < 0) label = _nearestLabel(px.toInt(), py.toInt(), 5);
    if (label < 0) return null;

    final matrix = Matrix4.identity()
      ..translate(left, top)
      ..scale(scale);
    // Not: Bu Flutter sürümünde Path.transform sonucu döndürür (değiştirmez).
    return Path.from(_paths[label]).transform(matrix.storage);
  }

  /// Çizginin üzerinde başlanırsa en yakın bölge etiketini bulur.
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
    return _cache.putIfAbsent(path, () => _analyze(path, maxDim));
  }

  /// Önbelleği temizle (testler için).
  static void clearCache() => _cache.clear();

  static Future<LineRegions?> _analyze(String path, int maxDim) async {
    try {
      if (path.toLowerCase().endsWith('.svg')) return null;

      Uint8List bytes;
      if (path.startsWith('assets/')) {
        final data = await rootBundle.load(path);
        bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } else {
        bytes = await File(path).readAsBytes();
      }

      final codec = await ui.instantiateImageCodec(bytes, targetWidth: maxDim, targetHeight: maxDim);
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
