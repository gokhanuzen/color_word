import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../core/theme/app_colors.dart';
import '../coloring/coloring_page.dart';
import '../../data/services/ad_service.dart';
import '../../core/utils/responsive_helper.dart';
import '../../l10n/app_localizations.dart';

/// Kategori ID'lerini klasör isimlerine eşle (güncel)
const Map<String, String> _categoryFolderMap = {
  'ciftlik': 'ciftlik',
  'deniz_alti': 'deniz_alti',
  'dinozor': 'dinozor',
  'doga_gokyuzu': 'doga_gokyuzu',
  'emoji': 'emoji',
  'erkek_karakter': 'erkek_karakter',
  'harfler': 'harfler',
  'insaat': 'insaat',
  'kahraman': 'kahraman',
  'kiz_karakter': 'kiz_karakter',
  'meslekler': 'meslekler',
  'meyveler': 'meyveler',
  'oyuncak': 'oyuncak',
  'robot': 'robot',
  'sayilar': 'sayilar',
  'sevimli_dostlar': 'sevimli_dostlar',
  'tamamlayici': 'tamamlayici',
  'tasitlar': 'tasitlar',
  'uzay': 'uzay',
  'vahsi_dostlar': 'vahsi_dostlar',
  'mandalalar': 'mandalalar',
  'cicekler': 'cicekler',
  'prensesler': 'prensesler',
  'masal_kahramanlari': 'masal_kahramanlari',
  'spor': 'spor',
  'muzik_aletleri': 'muzik_aletleri',
  'manzaralar': 'manzaralar',
  'bahceler': 'bahceler',
};

/// Her kategorideki resim sayıları (güncel - tümü PNG)
const Map<String, int> _categoryImageCounts = {
  'bahceler': 30,
  'cicekler': 30,
  'ciftlik': 83,
  'deniz_alti': 92,
  'dinozor': 100,
  'doga_gokyuzu': 42,
  'emoji': 90,
  'erkek_karakter': 50,
  'harfler': 26,
  'insaat': 80,
  'kahraman': 37,
  'kiz_karakter': 60,
  'mandalalar': 49,
  'manzaralar': 55,
  'masal_kahramanlari': 49,
  'meslekler': 47,
  'meyveler': 50,
  'muzik_aletleri': 50,
  'oyuncak': 52,
  'prensesler': 100,
  'robot': 75,
  'sayilar': 22,
  'sevimli_dostlar': 40,
  'spor': 40,
  'tamamlayici': 35,
  'tasitlar': 55,
  'uzay': 35,
  'vahsi_dostlar': 49,
};

/// Kategori resim galerisi sayfası
class CategoryGalleryPage extends StatefulWidget {
  final String categoryId;
  final String categoryName; // fallback for localization
  final String categoryIcon;
  final Color categoryColor;

  const CategoryGalleryPage({
    super.key,
    required this.categoryId,
    required this.categoryName,
    required this.categoryIcon,
    required this.categoryColor,
  });

  @override
  State<CategoryGalleryPage> createState() => _CategoryGalleryPageState();
}

class _CategoryGalleryPageState extends State<CategoryGalleryPage> {
  late List<String> _imagePaths;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadImages();
  }

  void _loadImages() {
    final folderName = _categoryFolderMap[widget.categoryId] ?? 'ciftlik';
    final imageCount = _categoryImageCounts[folderName] ?? 11;

    _imagePaths = [];

    for (int i = 1; i <= imageCount; i++) {
      // PNG formatını ekle (optimize edilmiş)
      String pngPath = 'assets/images/$folderName/${folderName}_$i.png';
      _imagePaths.add(pngPath);
    }

    setState(() => _isLoading = false);
  }

  void _openColoringPage(int index) {
    // Boyama sayfasına geçişte reklam göster
    AdService.instance.showInterstitialAd(
      onAdClosed: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ColoringPage(
              categoryName: widget.categoryName,
              categoryIcon: widget.categoryIcon,
              categoryColor: widget.categoryColor,
              initialImageIndex: index,
              imagePaths: _imagePaths,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: widget.categoryColor.withOpacity(0.3),
        title: Builder(
          builder: (context) {
            final l10n = AppLocalizations.of(context);
            final displayName =
                l10n?.getCategoryName(widget.categoryName) ?? widget.categoryName;
            return Text(
              '${widget.categoryIcon} $displayName',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            );
          },
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.buttonSecondary,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border, width: 1.5),
                ),
                child: Text(
                  '${_imagePaths.length} resim',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
              ),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(12),
              child: GridView.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: ResponsiveHelper.getGridColumns(context),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.8,
                ),
                itemCount: _imagePaths.length,
                itemBuilder: (context, index) => _buildImageCard(index),
              ),
            ),
    );
  }

  Widget _buildImageCard(int index) {
    return GestureDetector(
      onTap: () => _openColoringPage(index),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: AppColors.textPrimary.withValues(alpha: 0.10),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${index + 1}',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: widget.categoryColor),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: _buildImageWithIndex(index),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: widget.categoryColor.withOpacity(0.2),
                border: Border(top: BorderSide(color: AppColors.border, width: 1)),
              ),
              child: const Text(
                'Boyamaya Başla 🎨',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      )
          .animate()
          .fadeIn(delay: Duration(milliseconds: 30 * index), duration: 300.ms)
          .scale(begin: const Offset(0.95, 0.95)),
    );
  }

  /// PNG formatında resim göster
  Widget _buildImageWithIndex(int index) {
    final folderName = _categoryFolderMap[widget.categoryId] ?? 'ciftlik';
    final imageIndex = index + 1;

    String pngPath = 'assets/images/$folderName/${folderName}_$imageIndex.png';

    return Image.asset(
      pngPath,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        return Center(
          child: Icon(Icons.image, size: 32, color: widget.categoryColor.withOpacity(0.5)),
        );
      },
    );
  }
}
