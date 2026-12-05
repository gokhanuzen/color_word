import 'dart:typed_data';
import 'dart:ui';

import 'package:color_word/features/coloring/line_region_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Beyaz zeminli RGBA görsel üretir.
Uint8List _whiteImage(int w, int h) {
  final px = Uint8List(w * h * 4);
  for (int i = 0; i < w * h; i++) {
    px[i * 4] = 255;
    px[i * 4 + 1] = 255;
    px[i * 4 + 2] = 255;
    px[i * 4 + 3] = 255;
  }
  return px;
}

/// Siyah dikdörtgen çerçeve (çizgi) çizer.
void _drawFrame(Uint8List px, int w, int x0, int y0, int x1, int y1) {
  void set(int x, int y) {
    final i = (y * w + x) * 4;
    px[i] = 0;
    px[i + 1] = 0;
    px[i + 2] = 0;
    px[i + 3] = 255;
  }

  for (int x = x0; x <= x1; x++) {
    set(x, y0);
    set(x, y1);
  }
  for (int y = y0; y <= y1; y++) {
    set(x0, y);
    set(x1, y);
  }
}

void main() {
  group('LineRegions.fromRgba', () {
    test('çizgisiz görsel tek bölge oluşturur', () {
      final regions = LineRegions.fromRgba(_whiteImage(30, 30), 30, 30);
      expect(regions.regionCount, 1);
    });

    test('kapalı kare çerçeve içeriği ve dışarıyı iki ayrı bölgeye böler', () {
      final px = _whiteImage(40, 40);
      _drawFrame(px, 40, 10, 10, 30, 30);
      final regions = LineRegions.fromRgba(px, 40, 40);
      expect(regions.regionCount, 2);
    });

    test('iki ayrı kapalı şekil üç bölge oluşturur (iç + dış)', () {
      final px = _whiteImage(60, 60);
      _drawFrame(px, 60, 5, 5, 25, 25);
      _drawFrame(px, 60, 35, 35, 55, 55);
      final regions = LineRegions.fromRgba(px, 60, 60);
      expect(regions.regionCount, 3);
    });
  });

  group('LineRegions.pathAt', () {
    test('iç nokta kendi bölgesinin yolunu, dış nokta diğerini döndürür', () {
      final px = _whiteImage(40, 40);
      _drawFrame(px, 40, 10, 10, 30, 30);
      final regions = LineRegions.fromRgba(px, 40, 40);
      const box = Size(40, 40);

      final inside = regions.pathAt(const Offset(20, 20), box);
      final outside = regions.pathAt(const Offset(5, 5), box);

      expect(inside, isNotNull);
      expect(outside, isNotNull);
      // İç yol, iç noktayı kapsamalı ve dış noktayı KAPLAMAMALI.
      expect(inside!.contains(const Offset(20, 20)), isTrue);
      expect(inside.contains(const Offset(5, 5)), isFalse);
      // Dış yol tersini yapmalı.
      expect(outside!.contains(const Offset(5, 5)), isTrue);
      expect(outside.contains(const Offset(20, 20)), isFalse);
    });

    test('çizginin üzerinde başlayınca en yakın bölge bulunur', () {
      final px = _whiteImage(40, 40);
      _drawFrame(px, 40, 10, 10, 30, 30);
      final regions = LineRegions.fromRgba(px, 40, 40);

      // Kare çerçevesinin sol kenarı (10, 20) noktası çizginin üzerinde.
      final path = regions.pathAt(const Offset(10, 20), const Size(40, 40));
      expect(path, isNotNull);
      // Komşulardan bir bölge seçilmiş olmalı: ya iç ya dış.
      final picksInside = path!.contains(const Offset(20, 20));
      final picksOutside = path.contains(const Offset(5, 5));
      expect(picksInside ^ picksOutside, isTrue);
    });

    test('BoxFit.contain harflemesinde koordinat dönüşümü doğrudur', () {
      final px = _whiteImage(40, 40);
      _drawFrame(px, 40, 10, 10, 30, 30);
      final regions = LineRegions.fromRgba(px, 40, 40);

      // 40x40 görsel 80x40 kutuya sığar: ölçek 1, sol ofset 20.
      const box = Size(80, 40);
      final insideBox = regions.pathAt(const Offset(45, 20), box); // görsel (25,20)
      final outsideBox = regions.pathAt(const Offset(25, 20), box); // görsel (5,20)

      expect(insideBox, isNotNull);
      expect(outsideBox, isNotNull);
      expect(insideBox!.contains(const Offset(45, 20)), isTrue);
      expect(insideBox.contains(const Offset(25, 20)), isFalse);
      expect(outsideBox!.contains(const Offset(25, 20)), isTrue);
      expect(outsideBox.contains(const Offset(45, 20)), isFalse);
    });

    test('görsel sınırları dışında null döner', () {
      final px = _whiteImage(40, 40);
      final regions = LineRegions.fromRgba(px, 40, 40);
      expect(regions.pathAt(const Offset(-5, 20), const Size(40, 40)), isNull);
      expect(regions.pathAt(const Offset(20, 400), const Size(40, 40)), isNull);
    });

    test('boş kutu ölçüsü ile null döner', () {
      final px = _whiteImage(40, 40);
      final regions = LineRegions.fromRgba(px, 40, 40);
      expect(regions.pathAt(const Offset(20, 20), Size.zero), isNull);
    });
  });
}
