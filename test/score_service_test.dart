import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:color_word/data/services/score_service.dart';

/// Düzeltilen kritik hataların regresyon testleri:
/// 1. Rozet kazanımı ('requirement' yazım hatası int >= null çökmesi
///    nedeniyle rozetleri hiç kazanılamıyordu)
/// 2. Günlük görev bayraklarının gün başında sıfırlanması
/// 3. daily_colorings rozet tipinin switch'e eklenmesi
/// 4. toplam boyama sayacının artması
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ScoreService svc() => ScoreService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await svc().init();
  });

  group('Rozet sistemi (requirement yazım hatası)', () {
    test('10 yıldız toplayınca 10_stars rozeti kazanılır', () async {
      await svc().addStars(10);
      expect(svc().earnedBadges, contains('10_stars'));
    });

    test('eşik aşılmadan rozet kazanılmaz', () async {
      await svc().addStars(9);
      expect(svc().earnedBadges, isNot(contains('10_stars')));
    });

    test('1. boyamada first_coloring rozeti kazanılır', () async {
      await svc().addDailyColoring();
      expect(svc().earnedBadges, contains('first_coloring'));
    });

    test('aynı rozet iki kez kazanılmaz', () async {
      await svc().addStars(10);
      await svc().addStars(10);
      final times =
          svc().earnedBadges.where((b) => b == '10_stars').length;
      expect(times, 1);
    });
  });

  group('daily_colorings rozet tipi', () {
    test('günde 3 boyama ile daily_3 rozeti kazanılır', () async {
      await svc().addDailyColoring();
      await svc().addDailyColoring();
      expect(svc().earnedBadges, isNot(contains('daily_3')));
      await svc().addDailyColoring();
      expect(svc().earnedBadges, contains('daily_3'));
    });

    test('günde 5 boyama ile daily_5 rozeti kazanılır', () async {
      for (var i = 0; i < 5; i++) {
        await svc().addDailyColoring();
      }
      expect(svc().earnedBadges, contains('daily_5'));
    });
  });

  group('Günlük görev bayrakları', () {
    test('3 boyama sonrası görev tamamlandı sayılır', () async {
      await svc().addDailyColoring();
      await svc().addDailyColoring();
      await svc().addDailyColoring();
      final tasks = svc().getDailyTasks();
      final first =
          (tasks['tasks'] as List).first as Map<String, dynamic>;
      expect(first['done'], isTrue);
      // Ödül verildi: 5 yıldız
      expect(svc().totalStars, 5);
    });

    test('aynı gün görev iki kez ödüllendirilmez', () async {
      for (var i = 0; i < 6; i++) {
        await svc().addDailyColoring();
      }
      // 3 boyama → +5, 5 boyama → +10 (toplam 15)
      expect(svc().totalStars, 15);
    });

    test('yeni günde görev bayrakları sıfırlanır', () async {
      final prefs = SharedPreferences.getInstance();

      // Dün: görevler tamamlanmış olsun
      await (await prefs).setBool('task_3_colorings_done', true);
      await (await prefs).setBool('task_5_colorings_done', true);
      await (await prefs).setBool('task_1_sticker_done', true);
      await (await prefs).setBool('task_1_text_done', true);
      await (await prefs).setInt('daily_colorings', 5);
      await (await prefs).setString('last_daily_reset', '2000-01-01');

      // Yeni init → günlük sıfırlama tetiklenmeli
      await svc().init();

      expect((await prefs).getBool('task_3_colorings_done'), isFalse);
      expect((await prefs).getBool('task_5_colorings_done'), isFalse);
      expect((await prefs).getBool('task_1_sticker_done'), isFalse);
      expect((await prefs).getBool('task_1_text_done'), isFalse);
      expect((await prefs).getInt('daily_colorings'), 0);
    });

    test('sıfırlama sonrası görev yeniden tamamlanıp ödül verir',
        () async {
      final prefs = SharedPreferences.getInstance();

      await (await prefs).setBool('task_3_colorings_done', true);
      await (await prefs).setInt('daily_colorings', 5);
      await (await prefs).setString('last_daily_reset', '2000-01-01');
      final starsBefore = svc().totalStars;

      await svc().init(); // gün başı sıfırlama

      await svc().addDailyColoring();
      await svc().addDailyColoring();
      await svc().addDailyColoring();

      expect(svc().totalStars, starsBefore + 5);
    });

    test('sticker görevi gün başında sıfırlanır ve iki kez ödüllendirilmez',
        () async {
      await svc().addDailySticker();
      expect(svc().totalStars, 2);
      await svc().addDailySticker(); // aynı gün → tekrar ödül yok
      expect(svc().totalStars, 2);
    });
  });

  group('Sayaçlar', () {
    test('toplam boyama sayacı artar', () async {
      await svc().addDailyColoring();
      await svc().addDailyColoring();
      expect(svc().getScoreData()['totalColorings'], 2);
      expect(svc().getScoreData()['dailyColorings'], 2);
    });

    test('toplam kayıt sayacı getScoreData içinde görünür', () async {
      final data = svc().getScoreData();
      expect(data.containsKey('totalSavedDrawings'), isTrue);
      expect(data['totalSavedDrawings'], 0);
    });
  });

  group('Seviye sistemi', () {
    test('yıldız arttıkça seviye yükselir', () async {
      expect(svc().getRank(), contains('Başlangıç'));
      await svc().addStars(10);
      expect(svc().getRank(), contains('Çırak'));
      await svc().addStars(40); // 50
      expect(svc().getRank(), contains('Gümüş'));
    });

    test('sonraki seviyeye kalan yıldız doğru hesaplanır', () async {
      expect(svc().getStarsToNextRank(), 10);
      await svc().addStars(4);
      expect(svc().getStarsToNextRank(), 6);
    });
  });
}
