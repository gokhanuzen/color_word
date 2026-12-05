import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';
import '../../core/theme/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/widgets/SoftPlayfulButton.dart';
import '../../core/widgets/SoftPlayfulCard.dart';
import '../../core/widgets/parental_gate.dart';
import '../../data/services/custom_image_service.dart';
import 'premium_page.dart';

/// Ayarlar sayfası
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  List<Map<String, String>> _customImages = [];
  String _selectedCategory = 'space';
  bool _isUploading = false;

  @override
  void initState() {
    super.initState();
    _loadCustomImages();
  }

  Future<void> _loadCustomImages() async {
    final images = CustomImageService.instance.getAllCustomImages();
    setState(() {
      _customImages = images;
    });
  }

  Future<void> _pickImages() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: true,
      );

      if (result != null && result.files.isNotEmpty) {
        setState(() => _isUploading = true);

        for (final file in result.files) {
          if (file.path != null) {
            await CustomImageService.instance.addColoringImage(
              sourcePath: file.path!,
              category: _selectedCategory,
              name: file.name.split('.').first,
            );
          }
        }

        await _loadCustomImages();
        setState(() => _isUploading = false);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${result.files.length} resim yüklendi!'),
              backgroundColor: AppColors.buttonSecondary,
            ),
          );
        }
      }
    } catch (e) {
      setState(() => _isUploading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Hata: $e'),
            backgroundColor: AppColors.buttonDanger,
          ),
        );
      }
    }
  }

  Future<void> _deleteImage(String id) async {
    await CustomImageService.instance.deleteImage(id);
    await _loadCustomImages();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('⚙️ Ayarlar'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppConstants.paddingMedium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Boşluk (ses ve dokunma hissi ayarları kaldırıldı)
            const SizedBox(height: 0),

            // Resim Yükleme Bölümü
            SoftPlayfulCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '🖼️ Resim Yükleme',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Kendi boyama resimlerinizi ekleyin',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Kategori seçimi
                  const Text(
                    'Kategori Seçin:',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _CategoryChip(
                        label: '🚀 Uzay',
                        isSelected: _selectedCategory == 'space',
                        onTap: () =>
                            setState(() => _selectedCategory = 'space'),
                      ),
                      _CategoryChip(
                        label: '🐻 Hayvanlar',
                        isSelected: _selectedCategory == 'animals',
                        onTap: () =>
                            setState(() => _selectedCategory = 'animals'),
                      ),
                      _CategoryChip(
                        label: '🍎 Yiyecekler',
                        isSelected: _selectedCategory == 'food',
                        onTap: () =>
                            setState(() => _selectedCategory = 'food'),
                      ),
                      _CategoryChip(
                        label: '🌳 Doğa',
                        isSelected: _selectedCategory == 'nature',
                        onTap: () =>
                            setState(() => _selectedCategory = 'nature'),
                      ),
                      _CategoryChip(
                        label: '🚗 Taşıtlar',
                        isSelected: _selectedCategory == 'vehicles',
                        onTap: () =>
                            setState(() => _selectedCategory = 'vehicles'),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Yükle butonu
                  SoftPlayfulButton(
                    label: _isUploading ? '⏳ Yükleniyor...' : '📁 Resim Seç',
                    backgroundColor: AppColors.buttonAccent,
                    width: double.infinity,
                    height: 56,
                    isLoading: _isUploading,
                    onPressed: _isUploading ? null : _pickImages,
                  ),

                  const SizedBox(height: 16),

                  // Yüklenen resimler
                  if (_customImages.isNotEmpty) ...[
                    const Text(
                      'Yüklenen Resimler:',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 120,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: _customImages.length,
                        itemBuilder: (context, index) {
                          final image = _customImages[index];
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Stack(
                              children: [
                                Container(
                                  width: 100,
                                  height: 100,
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: AppColors.border,
                                      width: 2,
                                    ),
                                  ),
                                  child: Image.file(
                                    File(image['sourcePath'] ?? ''),
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) {
                                      return const Center(
                                        child: Icon(
                                          Icons.image,
                                          size: 40,
                                          color: AppColors.textSecondary,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: GestureDetector(
                                    onTap: () => _deleteImage(image['id']!),
                                    child: Container(
                                      width: 24,
                                      height: 24,
                                      decoration: BoxDecoration(
                                        color: AppColors.buttonDanger,
                                        border: Border.all(
                                          color: AppColors.border,
                                          width: 1,
                                        ),
                                      ),
                                      child: const Center(
                                        child: Icon(
                                          Icons.close,
                                          size: 16,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ] else
                    Container(
                      height: 100,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: AppColors.border.withOpacity(0.3),
                          width: 2,
                          style: BorderStyle.solid,
                        ),
                      ),
                      child: const Center(
                        child: Text(
                          'Henüz resim yüklenmedi',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ).animate().fadeIn(delay: 200.ms, duration: 400.ms),

            const SizedBox(height: 16),

            // Premium
            SoftPlayfulButton(
              label: '⭐ Premium - Reklamları Kaldır (2.99\$)',
              backgroundColor: Colors.orange,
              width: double.infinity,
              height: 60,
              onPressed: () async {
                final confirmed = await ParentalGate.show(context);
                if (confirmed && context.mounted) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const PremiumPage(),
                    ),
                  );
                }
              },
            ).animate().fadeIn(delay: 300.ms, duration: 400.ms),

            const SizedBox(height: 16),

            // Hakkında
            SoftPlayfulCard(
              child: Column(
                children: [
                  const Text(
                    '🎨 ColorWord v1.0.0',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Renklerle kelime öğrenme uygulaması',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ).animate().fadeIn(delay: 400.ms, duration: 400.ms),
          ],
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.buttonPrimary
              : AppColors.background,
          border: Border.all(
            color: AppColors.border,
            width: 2,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
