import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:color_word/data/services/score_service.dart';
import 'package:color_word/main.dart';

void main() {
  setUpAll(() async {
    // Test ortamında SharedPreferences'ı sahte verilerle başlat
    SharedPreferences.setMockInitialValues({});
    await ScoreService.instance.init();
  });

  testWidgets('ColorWord app smoke test', (WidgetTester tester) async {
    // Telefon boyutu (test varsayılanı 800x600 masaüstü — sayfa taşıyordu)
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ColorWordApp());

    // Splash ekranı animasyonlu; birkaç frame ilerlet.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 1));

    // Uygulama çökmedi: ana widget render edildi.
    expect(find.byType(ColorWordApp), findsOneWidget);

    // Splash tamamlanınca başlık görünür olmalı.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('ColorWord'), findsOneWidget);
  });
}
