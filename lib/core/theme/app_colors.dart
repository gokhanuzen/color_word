import 'package:flutter/material.dart';

/// ColorWord uygulaması için Soft Playful renk paleti
class AppColors {
  AppColors._();

  // Ana Renkler
  static const Color background = Color(0xFFFDFBF7); // Krem/kağıt dokusu
  static const Color border = Color(0xFFE0E0E0); // Yumuşak Gri Kenarlık
  static const Color textPrimary = Color(0xFF2D2D2D); // Yumuşatılmış Koyu Gri
  static const Color textSecondary = Color(0xFF757575); // Gri

  // Material 3 Expressive için marka tohumu.
  static const Color brandSeed = Color(0xFF667EEA);

  // Buton Renkleri (Pastel Tonlar)
  static const Color buttonPrimary = Color(0xFFFFD93D); // Canlı Sarı
  static const Color buttonSecondary = Color(0xFF81C784); // Pastel Yeşil
  static const Color buttonAccent = Color(0xFF64B5F6); // Pastel Mavi
  static const Color buttonDanger = Color(0xFF132F4C); // Koyu Lacivert (Vurgu)

  // Boyama Paleti (Modern, Canlı, Çocuk Dostu)
  static const Color paletteRed = Color(0xFFFF5252);      // Canlı Kırmızı
  static const Color paletteOrange = Color(0xFFFFB300);   // Canlı Turuncu
  static const Color paletteYellow = Color(0xFFFFEE58);   // Canlı Sarı
  static const Color paletteGreen = Color(0xFF4CAF50);    // Canlı Yeşil
  static const Color paletteBlue = Color(0xFF2196F3);     // Canlı Mavi
  static const Color palettePurple = Color(0xFF9C27B0);   // Canlı Mor
  static const Color palettePink = Color(0xFFFF4081);     // Canlı Pembe
  static const Color paletteBrown = Color(0xFF795548);    // Kahverengi

  // Ek Canlı Renkler
  static const Color paletteTeal = Color(0xFF00BCD4);     // Gök Mavisi
  static const Color paletteLime = Color(0xFFCDDC39);     // Limon Yeşili
  static const Color paletteCyan = Color(0xFF00E5FF);     // Camgöbeği
  static const Color paletteDeepPurple = Color(0xFF673AB7); // Koyu Mor
  static const Color paletteIndigo = Color(0xFF3F51B5);   // Mavi Mor
  static const Color paletteLightBlue = Color(0xFF03A9F4); // Açık Mavi

  // Temel Renkler (Siyah, Beyaz, Gri)
  static const Color paletteWhite = Color(0xFFFFFFFF);    // Beyaz
  static const Color paletteBlack = Color(0xFF000000);    // Siyah
  static const Color paletteGrey = Color(0xFF9E9E9E);     // Gri

  // Kategori Renkleri
  static const Color categorySpace = Color(0xFF455A64);
  static const Color categoryAnimals = Color(0xFF43A047);
  static const Color categoryFood = Color(0xFFE64A19);
  static const Color categoryNature = Color(0xFF00897B);
  static const Color categoryVehicles = Color(0xFF1E88E5);

  // Gölge Rengi
  static const Color shadow = Color(0xFF000000);

  /// Tüm boyama renklerini liste olarak döndürür
  static List<Color> get paintingPalette => [
        paletteRed,
        paletteOrange,
        paletteYellow,
        paletteGreen,
        paletteBlue,
        palettePurple,
        palettePink,
        paletteBrown,
        paletteTeal,
        paletteLime,
        paletteCyan,
        paletteDeepPurple,
        paletteIndigo,
        paletteLightBlue,
        paletteWhite,
        paletteBlack,
        paletteGrey,
      ];
}