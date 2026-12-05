import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Çocuklar için kutlama dialogu.
///
/// Rozet kazanıldığında görünür: arkada düşen konfeti, ortada
/// zıplayarak beliren rozet kartı. Yeni paket eklenmeden,
/// mevcut `flutter_animate` bağımlılığı ile hazırlanmıştır.
class CelebrationDialog {
  CelebrationDialog._();

  static Future<void> show({
    required BuildContext context,
    required String icon,
    required String title,
    String message = 'Tebrikler! Yeni bir rozet kazandın!',
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (context) => _CelebrationView(
        icon: icon,
        title: title,
        message: message,
      ),
    );
  }
}

class _CelebrationView extends StatelessWidget {
  final String icon;
  final String title;
  final String message;

  const _CelebrationView({
    required this.icon,
    required this.title,
    required this.message,
  });

  static const List<Color> _confettiColors = [
    Color(0xFFFF6B9D), // pembe
    Color(0xFFFFD166), // sarı
    Color(0xFF06D6A0), // yeşil
    Color(0xFF4CC9F0), // mavi
    Color(0xFFB388FF), // mor
    Color(0xFFFF9F1C), // turuncu
  ];

  @override
  Widget build(BuildContext context) {
    final rng = Random();

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Stack(
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          children: [
            // --- Konfeti ---
            Positioned(
              top: -40,
              left: -30,
              right: -30,
              height: 380,
              child: IgnorePointer(
                child: Stack(
                  children: List.generate(34, (i) {
                    final color =
                        _confettiColors[i % _confettiColors.length];
                    final size = 7.0 + rng.nextDouble() * 7.0;
                    final left = rng.nextDouble() * 300;
                    final delay = (i * 45) % 700;
                    final fallEnd = 240.0 + rng.nextDouble() * 140.0;
                    return Positioned(
                      left: left,
                      top: 0,
                      child: Container(
                        width: size,
                        height: size * (rng.nextBool() ? 1.6 : 0.7),
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      )
                          .animate(
                            delay: Duration(milliseconds: delay),
                            onPlay: (c) => c.repeat(),
                          )
                          .moveY(
                            begin: -30,
                            end: fallEnd,
                            duration: 1800.ms,
                            curve: Curves.easeIn,
                          )
                          .rotate(
                            begin: 0,
                            end: 2 + rng.nextDouble() * 3,
                            duration: 1800.ms,
                            curve: Curves.linear,
                          ),
                    );
                  }),
                ),
              ),
            ),

            // --- Rozet kartı ---
            Padding(
              padding: const EdgeInsets.only(top: 48),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'YENİ ROZET! 🎉',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.5,
                        color: Color(0xFFFF6B9D),
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Rozet ikonu - zıplayarak belirir
                    Container(
                      width: 96,
                      height: 96,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3E0),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFFFD166),
                          width: 3,
                        ),
                      ),
                      child: Text(
                        icon,
                        style: const TextStyle(fontSize: 48),
                      ),
                    )
                        .animate()
                        .scale(
                          begin: const Offset(0.2, 0.2),
                          end: const Offset(1, 1),
                          duration: 700.ms,
                          curve: Curves.elasticOut,
                        )
                        .then()
                        .shake(hz: 3),
                    const SizedBox(height: 16),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF2D2D2D),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: Color(0xFF6B6B6B),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF06D6A0),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        child: const Text(
                          'Harika! 👍',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              )
                  .animate()
                  .fadeIn(duration: 250.ms)
                  .slideY(begin: 0.25, end: 0, duration: 450.ms, curve: Curves.easeOutBack),
            ),
          ],
        ),
      ),
    );
  }
}
