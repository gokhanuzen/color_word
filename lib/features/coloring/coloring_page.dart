import 'dart:async';
import 'dart:math';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../core/utils/haptic_helper.dart';
import '../../data/services/score_service.dart';
import 'package:path_provider/path_provider.dart';
import '../../data/services/achievement_service.dart';
import '../../data/services/ad_service.dart';
import '../../core/widgets/celebration_dialog.dart';
import 'line_region_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DrawStroke {
  final Color color;
  final double size;
  final List<Offset> points;
  final bool isEraser;
  final bool isFill;
  final String toolType;
  final String subTool;
  final double opacity;

  /// "Çizgi içi boyama" modunda boyanan bölgenin kimliği.
  /// Painter, kimliği LineRegions yol haritasıyla eşleştirip çizer.
  final int? regionId;

  /// Dokunulan bölgeyi olduğu gibi dolduran leke (fırça izi değil).
  final bool isRegionFill;

  /// Dokunulan bölgedeki boyayı silen (alttaki resmi gösteren) leke.
  final bool isRegionErase;

  DrawStroke({
    required this.color,
    required this.size,
    required this.points,
    this.isEraser = false,
    this.isFill = false,
    this.toolType = 'kalem',
    this.subTool = 'HB',
    this.opacity = 1.0,
    this.regionId,
    this.isRegionFill = false,
    this.isRegionErase = false,
  });
}

class StickerItem {
  String emoji;
  double x, y;
  StickerItem({required this.emoji, required this.x, required this.y});
}

class TextItem {
  String text;
  double x, y;
  Color color;
  double fontSize;
  TextItem({
    required this.text,
    required this.x,
    required this.y,
    this.color = Colors.black,
    this.fontSize = 24,
  });
}

class ColoringPage extends StatefulWidget {
  final String categoryName;
  final String categoryIcon;
  final Color categoryColor;
  final int initialImageIndex;
  final List<String> imagePaths;
  final bool isBlankCanvas;
  final bool isCustomImage;
  final String? savedDrawingPath;

  const ColoringPage({
    super.key,
    required this.categoryName,
    required this.categoryIcon,
    required this.categoryColor,
    required this.initialImageIndex,
    required this.imagePaths,
    this.isBlankCanvas = false,
    this.isCustomImage = false,
    this.savedDrawingPath,
  });

  @override
  State<ColoringPage> createState() => _ColoringPageState();
}

class _ColoringPageState extends State<ColoringPage>
    with SingleTickerProviderStateMixin {
  final GlobalKey _drawingKey = GlobalKey();

  late int _currentPage;
  List<DrawStroke> _strokes = [];
  List<DrawStroke> _redoStack = [];
  Color _selectedColor = Colors.black;
  double _brushSize = 4.0;
  bool _isErasing = false;
  String _selectedTool = 'kalem';
  String _selectedSubTool = 'HB';
  bool _showSubTools = false;
  bool _isTextMode = false;
  bool _isDrawing = false;
  DrawStroke? _currentStroke;

  bool _stickerMode = false;
  String _selectedSticker = '⭐';
  final List<StickerItem> _placedStickers = [];
  final List<TextItem> _placedTexts = [];

  bool _hasUnsavedChanges = false;
  bool _showSparkle = false;
  double _opacity = 1.0;
  late AnimationController _sparkleController;

  Timer? _autoSaveTimer;

  // Zoom ve Pan - focal point merkezli
  double _scale = 1.0;
  Offset _offset = Offset.zero;
  double _gestureStartScale = 1.0;
  Offset _gestureStartOffset = Offset.zero;
  Offset _gestureStartFocalPoint = Offset.zero;
  double _gestureBaseScale = 1.0;
  int _lastPointerCount = 0;
  DateTime? _lastZoomEndTime;
  Size _canvasSize = Size.zero;

  // === ÇİZGİ İÇİ BOYAMA (boyama çizgilerin dışına taşmasın) ===
  bool _stayInLines = true;
  LineRegions? _lineRegions;
  String? _regionsForPath;
  bool _regionsReady = false;
  final Set<int> _filledRegionIds = {};
  int? _activeRegionId;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialImageIndex;
    _sparkleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          setState(() => _showSparkle = false);
        }
      });
    // Kayıtlı çizimi yükle
    if (widget.savedDrawingPath != null) {
      _loadSavedDrawing(widget.savedDrawingPath!);
    }
    _startAutoSave();

    // "Çizgi içi boyama" tercihini yükle (varsayılan: açık)
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) {
        setState(() => _stayInLines = prefs.getBool('stay_in_lines') ?? true);
      }
    });
  }

  /// Görüntülenen sayfanın resim yolu.
  String get _currentImagePath => widget.imagePaths.isEmpty
      ? ''
      : widget.imagePaths[_currentPage.clamp(0, widget.imagePaths.length - 1)];

  /// Sayfa değiştiğinde bölge analizini başlatır.
  ///
  /// Analiz her koşulda çalışır (mod kapalı olsa bile): boyanmış
  /// bölgeler mod kapalıyken de görünür kalmalı. Boş defter ve özel
  /// (fotoğraf) sayfalarında analiz yapılmaz.
  void _updateLineRegions() {
    final path = _currentImagePath;
    if (path == _regionsForPath) return;
    _regionsForPath = path;
    _lineRegions = null;
    _regionsReady = false;
    if (path.isEmpty || widget.isBlankCanvas || widget.isCustomImage) return;
    LineRegions.forImage(path).then((regions) {
      if (mounted && _regionsForPath == path) {
        setState(() {
          _lineRegions = regions;
          _regionsReady = true;
        });
      }
    });
  }

  /// Çizgi-içi mod bu sayfada geçerli mi? (Boş defter ve özel resimler
  /// her zaman serbest boyar.)
  bool get _regionModeActive => _stayInLines && !widget.isBlankCanvas && !widget.isCustomImage;

  /// Bölgenin dolgu opaklığı (araç alt seçeneğine göre, fırça izindeki
  /// opacity hesabıyla aynı).
  double _regionOpacity() {
    double o = _opacity;
    if (_selectedTool == 'kalem') {
      switch (_selectedSubTool) {
        case 'HB':
          o = (_opacity * 0.7).clamp(0.1, 1.0);
          break;
        case '2B':
          o = (_opacity * 0.8).clamp(0.1, 1.0);
          break;
        case '4B':
          o = (_opacity * 0.9).clamp(0.1, 1.0);
          break;
        case '6B':
          o = (_opacity * 0.95).clamp(0.1, 1.0);
          break;
      }
    } else if (_selectedTool == 'fırça' && _selectedSubTool == 'Sulu Boya') {
      o = (_opacity * 0.4).clamp(0.1, 1.0);
    }
    return o;
  }

  void _loadSavedDrawing(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return;
      final data = await file.readAsString();
      if (data.isEmpty) return;

      final lines = data.split('\n');
      final loadedStrokes = <DrawStroke>[];

      for (final line in lines) {
        if (line.trim().isEmpty) continue;
        try {
          final parts = line.split(',');
          if (parts.length < 3) continue;
          final colorValue = int.parse(parts[0]);
          final size = double.parse(parts[1]);

          // Yeni biçimde son parça metadır (tool|sub|opacity|regionId|...).
          final hasMeta = parts.length >= 4 && parts.last.contains('|');
          final pointsStr = hasMeta
              ? parts.sublist(2, parts.length - 1).join(',')
              : parts.sublist(2).join(',');
          final points = pointsStr.split(';').map((p) {
            final coords = p.split(',');
            return Offset(double.parse(coords[0]), double.parse(coords[1]));
          }).toList();

          String toolType = 'kalem';
          String subTool = 'HB';
          double opacity = 1.0;
          int? regionId;
          bool isEraser = false;
          bool isFill = false;
          bool isRegionFill = false;
          bool isRegionErase = false;
          if (hasMeta) {
            final meta = parts.last.split('|');
            if (meta.length >= 8) {
              toolType = meta[0];
              subTool = meta[1];
              opacity = double.tryParse(meta[2]) ?? 1.0;
              final rid = int.tryParse(meta[3]) ?? -1;
              if (rid >= 0) regionId = rid;
              isEraser = meta[4] == '1';
              isFill = meta[5] == '1';
              isRegionFill = meta[6] == '1';
              isRegionErase = meta[7] == '1';
            }
          }

          // Bölge lekeleri tek noktalı olabilir (tek dokunuş).
          if (points.length >= 2 || isRegionFill || isRegionErase) {
            loadedStrokes.add(DrawStroke(
              color: Color(colorValue),
              size: size,
              points: points,
              toolType: toolType,
              subTool: subTool,
              opacity: opacity,
              regionId: regionId,
              isEraser: isEraser,
              isFill: isFill,
              isRegionFill: isRegionFill,
              isRegionErase: isRegionErase,
            ));
          }
        } catch (e) {
          // Bu satırı atla
        }
      }

      if (loadedStrokes.isNotEmpty && mounted) {
        setState(() {
          _strokes = loadedStrokes;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('📥 ${loadedStrokes.length} çizgi yüklendi'),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 1),
            ),
          );
        }
      }
    } catch (e) {
      // Yükleme hatası
    }
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _sparkleController.dispose();
    super.dispose();
  }

  /// Ekran veya yerel koordinatı çizim koordinatına çevir
  Offset _screenToDrawing(Offset point, {bool isLocal = false}) {
    Offset localPoint = point;
    if (!isLocal) {
      final RenderBox? renderBox =
          _drawingKey.currentContext?.findRenderObject() as RenderBox?;
      if (renderBox != null) {
        localPoint = renderBox.globalToLocal(point);
      }
    }
    // Transform: translate(offset) scale(scale) with Alignment.topLeft
    // localPoint = offset + drawingPos * scale
    // drawingPos = (localPoint - offset) / scale
    return Offset(
      (localPoint.dx - _offset.dx) / _scale,
      (localPoint.dy - _offset.dy) / _scale,
    );
  }

  // === ÇİZİM - İYİLEŞTİRİLMİŞ ===

  void _startDrawing(Offset drawingPoint) {
    if (_stickerMode) {
      setState(() {
        _placedStickers.add(StickerItem(
          emoji: _selectedSticker,
          x: drawingPoint.dx,
          y: drawingPoint.dy,
        ));
        _hasUnsavedChanges = true;
        _stickerMode = false;
        _showSubTools = false;
      });
      ScoreService.instance.addDailySticker();
      HapticHelper.lightImpact();
      return;
    }

    if (_isTextMode) {
      _showTextInputDialog(drawingPoint);
      return;
    }

    // === ÇİZGİ İÇİ MOD: parmakla çizerek boyama, çizgi sınırları içinde kalmalı ===
    // Tek tıkla doldurma yok, kullanıcı çizgi çizerek boyar.
    // Her çizim çizgi sınırlarıyla kırpılır (çizgi dışına taşmaz).
    if (_regionModeActive) {
      // Analiz henüz hazır değilse dokunuş şimdilik yoksayılır.
      if (!_regionsReady) return;

      // Desteklenmeyen resim (analiz başarısız): serbest boyamaya düş.
      final regions = _lineRegions;
      if (regions != null) {
        final label = regions.labelAt(drawingPoint, _canvasSize);
        // Çizgi üzerinde ya da resim sınırları dışında: boyama yapılmaz.
        if (label == null) return;

        setState(() {
          _isDrawing = true;
          _redoStack.clear();
          _activeRegionId = label;
          _filledRegionIds.clear();

          double strokeWidth = _brushSize;
          double strokeOpacity = _opacity;
          Color strokeColor = _selectedColor;

          if (_selectedTool == 'kalem') {
            switch (_selectedSubTool) {
              case 'HB':
                strokeWidth = _brushSize * 0.8;
                strokeOpacity = (_opacity * 0.7).clamp(0.1, 1.0);
                break;
              case '2B':
                strokeWidth = _brushSize * 1.0;
                strokeOpacity = (_opacity * 0.8).clamp(0.1, 1.0);
                break;
              case '4B':
                strokeWidth = _brushSize * 1.3;
                strokeOpacity = (_opacity * 0.9).clamp(0.1, 1.0);
                break;
              case '6B':
                strokeWidth = _brushSize * 1.6;
                strokeOpacity = (_opacity * 0.95).clamp(0.1, 1.0);
                break;
              case '8B':
                strokeWidth = _brushSize * 2.0;
                strokeOpacity = _opacity;
                break;
            }
          } else if (_selectedTool == 'fırça') {
            switch (_selectedSubTool) {
              case 'Normal':
                strokeWidth = _brushSize * 1.5;
                break;
              case 'Sulu Boya':
                strokeWidth = _brushSize * 2.0;
                strokeOpacity = (_opacity * 0.4).clamp(0.1, 1.0);
                break;
              case 'Pastel':
                strokeWidth = _brushSize * 2.5;
                break;
              case 'Yağlı Boya':
                strokeWidth = _brushSize * 3.0;
                break;
              case 'Kuru Boya':
                strokeWidth = _brushSize * 1.8;
                break;
            }
          }

          _currentStroke = DrawStroke(
            color: _isErasing ? _selectedColor : strokeColor.withOpacity(strokeOpacity),
            size: strokeWidth,
            points: [drawingPoint],
            toolType: _selectedTool,
            subTool: _selectedSubTool,
            opacity: strokeOpacity,
            regionId: label,
            isEraser: _isErasing,
          );
        });
        HapticHelper.selectionClick();
        return;
      }
    }

    setState(() {
      _isDrawing = true;
      _redoStack.clear();

      if (_isErasing) {
        _eraseAtPoint(drawingPoint);
      } else {
        double strokeWidth = _brushSize;
        double strokeOpacity = _opacity;
        Color strokeColor = _selectedColor;

        // Araç tipine göre farklı özellikler
        if (_selectedTool == 'kalem') {
          switch (_selectedSubTool) {
            case 'HB':
              strokeWidth = _brushSize * 0.8;
              strokeOpacity = (_opacity * 0.7).clamp(0.1, 1.0);
              break;
            case '2B':
              strokeWidth = _brushSize * 1.0;
              strokeOpacity = (_opacity * 0.8).clamp(0.1, 1.0);
              break;
            case '4B':
              strokeWidth = _brushSize * 1.3;
              strokeOpacity = (_opacity * 0.9).clamp(0.1, 1.0);
              break;
            case '6B':
              strokeWidth = _brushSize * 1.6;
              strokeOpacity = (_opacity * 0.95).clamp(0.1, 1.0);
              break;
            case '8B':
              strokeWidth = _brushSize * 2.0;
              strokeOpacity = _opacity;
              break;
          }
        } else if (_selectedTool == 'fırça') {
          switch (_selectedSubTool) {
            case 'Normal':
              strokeWidth = _brushSize * 1.5;
              break;
            case 'Sulu Boya':
              strokeWidth = _brushSize * 2.0;
              strokeOpacity = (_opacity * 0.4).clamp(0.1, 1.0);
              break;
            case 'Pastel':
              strokeWidth = _brushSize * 2.5;
              break;
            case 'Yağlı Boya':
              strokeWidth = _brushSize * 3.0;
              break;
            case 'Kuru Boya':
              strokeWidth = _brushSize * 1.8;
              break;
          }
        }

        _currentStroke = DrawStroke(
          color: strokeColor.withOpacity(strokeOpacity),
          size: strokeWidth,
          points: [drawingPoint],
          toolType: _selectedTool,
          subTool: _selectedSubTool,
          opacity: strokeOpacity,
        );

        // Boyama hissi için dokunsal geri bildirim
        HapticHelper.selectionClick();
      }
    });
  }

  void _continueDrawing(Offset drawingPoint) {
    if (!_isDrawing) return;

    // Çizgi-içi mod: parmak çizgi sınırlarının dışına çıkmamalı.
    // Nokta aktif bölge içinde veya sınırın yakınında olmalı.
    if (_activeRegionId != null &&
        _lineRegions != null &&
        _canvasSize != null) {
      final label = _lineRegions!.labelAt(drawingPoint, _canvasSize!);
      // Çizgi sınırı dışına çıktıysa çizimi durdur (nokta ekleme).
      if (label == null || label != _activeRegionId) {
        return;
      }
    }

    setState(() {
      _hasUnsavedChanges = true;
      if (_isErasing) {
        _eraseAtPoint(drawingPoint);
      } else if (_currentStroke != null) {
        _currentStroke!.points.add(drawingPoint);
      }
    });
  }

  void _endDrawing() {
    setState(() {
      if (_currentStroke != null) {
        final stroke = _currentStroke!;
        // Çizgi içi modda tek noktalı dokunuşları da kaydet (ör. tek parmakla dokunma).
        if (!_isErasing || stroke.points.length > 1 || stroke.regionId != null) {
          _strokes.add(stroke);
        }
      }
      _currentStroke = null;
      _isDrawing = false;
      _activeRegionId = null;
      _filledRegionIds.clear();
    });
  }

  // === MİLİMİETRİK SİLGI - OPTİMİZE EDİLMİŞ ===

  void _eraseAtPoint(Offset eraserCenter) {
    final eraserRadius = _brushSize * 0.8;
    final eraserRadiusSq = eraserRadius * eraserRadius;
    final newStrokes = <DrawStroke>[];
    bool changed = false;

    for (int si = 0; si < _strokes.length; si++) {
      final stroke = _strokes[si];

      // Bölge lekeleri: dokunulan bölgeyle aynı bölgeyse sil, değilse koru.
      if (stroke.isRegionFill || stroke.isRegionErase) {
        if (_lineRegions != null && stroke.regionId != null) {
          final label = _lineRegions!.labelAt(eraserCenter, _canvasSize);
          if (label == stroke.regionId) {
            changed = true;
            continue; // Bu bölge lekesini sil (listeye ekleme)
          }
        }
        newStrokes.add(stroke);
        continue;
      }

      if (stroke.isEraser || stroke.isFill) {
        newStrokes.add(stroke);
        continue;
      }

      // Hızlı ön eleme: stroke'un sınırlayıcı kutusu silgi yarıçapının
      // çok dışındaysa hiç nokta kontrolü yapma.
      if (stroke.points.isNotEmpty) {
        double minX = stroke.points.first.dx, maxX = minX;
        double minY = stroke.points.first.dy, maxY = minY;
        for (final p in stroke.points) {
          if (p.dx < minX) minX = p.dx;
          if (p.dx > maxX) maxX = p.dx;
          if (p.dy < minY) minY = p.dy;
          if (p.dy > maxY) maxY = p.dy;
        }
        // Silgi merkezi, stroke'un genişletilmiş sınırlarının dışındaysa atla
        if (eraserCenter.dx < minX - eraserRadius ||
            eraserCenter.dx > maxX + eraserRadius ||
            eraserCenter.dy < minY - eraserRadius ||
            eraserCenter.dy > maxY + eraserRadius) {
          newStrokes.add(stroke);
          continue;
        }
      }

      final segments = <DrawStroke>[];
      List<Offset> currentSegment = [];
      bool strokeChanged = false;

      for (final point in stroke.points) {
        final dx = point.dx - eraserCenter.dx;
        final dy = point.dy - eraserCenter.dy;
        final distSq = dx * dx + dy * dy;
        if (distSq > eraserRadiusSq) {
          currentSegment.add(point);
        } else {
          strokeChanged = true;
          if (currentSegment.length >= 2) {
            segments.add(DrawStroke(
              color: stroke.color,
              size: stroke.size,
              points: List.from(currentSegment),
              isEraser: stroke.isEraser,
              isFill: stroke.isFill,
              toolType: stroke.toolType,
              subTool: stroke.subTool,
              opacity: stroke.opacity,
              regionId: stroke.regionId,
              isRegionFill: stroke.isRegionFill,
              isRegionErase: stroke.isRegionErase,
            ));
          }
          currentSegment = [];
        }
      }

      if (currentSegment.length >= 2) {
        segments.add(DrawStroke(
          color: stroke.color,
          size: stroke.size,
          points: List.from(currentSegment),
          isEraser: stroke.isEraser,
          isFill: stroke.isFill,
          toolType: stroke.toolType,
          subTool: stroke.subTool,
          opacity: stroke.opacity,
          regionId: stroke.regionId,
          isRegionFill: stroke.isRegionFill,
          isRegionErase: stroke.isRegionErase,
        ));
      }
      if (strokeChanged) changed = true;
      newStrokes.addAll(segments);
    }

    if (!changed) return;
    setState(() => _strokes = newStrokes);
  }

  void _undo() {
    if (_placedStickers.isNotEmpty) {
      setState(() => _placedStickers.removeLast());
      HapticHelper.lightImpact();
      return;
    }
    if (_placedTexts.isNotEmpty) {
      setState(() => _placedTexts.removeLast());
      HapticHelper.lightImpact();
      return;
    }
    if (_strokes.isNotEmpty) {
      setState(() => _redoStack.add(_strokes.removeLast()));
      HapticHelper.lightImpact();
    }
  }

  void _redo() {
    if (_redoStack.isNotEmpty) {
      setState(() => _strokes.add(_redoStack.removeLast()));
      HapticHelper.lightImpact();
    }
  }

  void _changePage(int delta) {
    final newIndex = _currentPage + delta;
    if (newIndex >= 0 && newIndex < widget.imagePaths.length) {
      _completeDrawing();
      // Sayfa değişiminde reklam göster
      AdService.instance.showInterstitialAd(
        onAdClosed: () {
          setState(() {
            _currentPage = newIndex;
            _strokes.clear();
            _redoStack.clear();
            _placedStickers.clear();
            _placedTexts.clear();
            _scale = 1.0;
            _offset = Offset.zero;
          });
          HapticHelper.mediumImpact();
        },
      );
    }
  }

  Future<void> _completeDrawing() async {
    if (_strokes.isEmpty && _placedStickers.isEmpty) return;
    final result = await AchievementService.instance.completeDrawing();
    await ScoreService.instance.addDailyColoring();
    setState(() => _showSparkle = true);
    _sparkleController.forward(from: 0);
    HapticHelper.heavyImpact();
    if (!mounted) return;

    // Yeni rozet kazanıldıysa konfetiyle kutla
    final newBadges = (result['badges'] as List?)?.cast<String>() ?? [];
    if (newBadges.isNotEmpty && mounted) {
      final badge = AchievementService.badges[newBadges.first];
      HapticHelper.heavyImpact();
      await CelebrationDialog.show(
        context: context,
        icon: badge?['icon'] as String? ?? '🏅',
        title: badge?['name'] as String? ?? 'Yeni Rozet',
      );
    }

    if (mounted) {
      final scoreData = ScoreService.instance.getScoreData();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('⭐ +1 Yıldız! Toplam: ${scoreData['totalStars']}  |  🏆 ${ScoreService.instance.getRank()}'),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _showTextInputDialog(Offset position) {
    final textController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Metin Ekle'),
        content: TextField(
          controller: textController,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Yazınızı girin...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              setState(() => _isTextMode = false);
            },
            child: const Text('İptal'),
          ),
          TextButton(
            onPressed: () {
              if (textController.text.isNotEmpty) {
                setState(() {
                  _placedTexts.add(TextItem(
                    text: textController.text,
                    x: position.dx,
                    y: position.dy,
                    color: _selectedColor,
                    fontSize: 24,
                  ));
                  _isTextMode = false;
                  _selectedTool = 'kalem';
                  _showSubTools = false;
                });
                HapticHelper.lightImpact();
              }
              Navigator.pop(context);
            },
            child: const Text('Ekle'),
          ),
        ],
      ),
    );
  }

  /// Çizimi tek satırlık metne çevir.
  /// Biçim: renk,boyut,noktalar[,meta]
  /// meta: tool|subTool|opacity|regionId|isEraser|isFill|isRegionFill|isRegionErase
  /// Eski dosyalar (metasız) yükleyici tarafından desteklenir.
  String _strokeToLine(DrawStroke s) {
    final meta = [
      s.toolType,
      s.subTool,
      s.opacity.toString(),
      (s.regionId ?? -1).toString(),
      s.isEraser ? '1' : '0',
      s.isFill ? '1' : '0',
      s.isRegionFill ? '1' : '0',
      s.isRegionErase ? '1' : '0',
    ].join('|');
    final points = s.points.map((p) => '${p.dx},${p.dy}').join(';');
    return '${s.color.value},${s.size},$points,$meta';
  }

  void _saveDrawing() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final savedDir = Directory('${directory.path}/saved_drawings');
      if (!await savedDir.exists()) await savedDir.create(recursive: true);
      final fileName = 'drawing_${DateTime.now().millisecondsSinceEpoch}.txt';
      final file = File('${savedDir.path}/$fileName');
      final data = _strokes.map(_strokeToLine).join('\n');
      await file.writeAsString(data);
      await AchievementService.instance.saveDrawing(file.path);
      setState(() => _showSparkle = true);
      _sparkleController.forward(from: 0);
      HapticHelper.heavyImpact();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('💾 Kaydedildi!'), backgroundColor: Colors.green, duration: Duration(seconds: 2)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Hata: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _startAutoSave() {
    _autoSaveTimer = Timer.periodic(const Duration(minutes: 2), (timer) {
      if (_hasUnsavedChanges && _strokes.isNotEmpty) {
        _saveDrawingSilently();
        _hasUnsavedChanges = false;
      }
    });
  }

  void _saveDrawingSilently() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final savedDir = Directory('${directory.path}/saved_drawings');
      if (!await savedDir.exists()) await savedDir.create(recursive: true);
      final fileName = 'drawing_${DateTime.now().millisecondsSinceEpoch}.txt';
      final file = File('${savedDir.path}/$fileName');
      final data = _strokes.map(_strokeToLine).join('\n');
      await file.writeAsString(data);
      await AchievementService.instance.saveDrawing(file.path);
    } catch (e) {}
  }

  // === ZOOM + PAN + ÇİZİM ===
  // 1 parmak = Çizim
  // 2 parmak = Pürüzsüz Zoom + Pan (localFocalPoint merkezli & sınır korumalı)

  void _onScaleStart(ScaleStartDetails details) {
    _gestureStartScale = _scale;
    _gestureStartOffset = _offset;
    _gestureStartFocalPoint = details.localFocalPoint;
    _gestureBaseScale = 1.0;
    _lastPointerCount = details.pointerCount;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    final pointerCount = details.pointerCount;

    if (pointerCount == 2) {
      // İKİ PARMAK: ZOOM + PAN
      // Yanlışlıkla başlayan tek parmaklık çizimi temizle (leke/çizik oluşmasın)
      if (_isDrawing) {
        _currentStroke = null;
        _isDrawing = false;
      }

      // Parmak sayısı 1'den 2'ye yeni geçtiyse başlangıç referansını sıfırla
      if (_lastPointerCount != 2) {
        _gestureStartScale = _scale;
        _gestureStartOffset = _offset;
        _gestureStartFocalPoint = details.localFocalPoint;
        _gestureBaseScale = details.scale;
        _lastPointerCount = 2;
        return;
      }

      final scaleRatio = _gestureBaseScale > 0 ? (details.scale / _gestureBaseScale) : 1.0;
      final newScale = (_gestureStartScale * scaleRatio).clamp(1.0, 5.0);

      // Odak noktasına göre yeni ofseti hesapla (yerel koordinatlarla)
      final focalDrawing = Offset(
        (_gestureStartFocalPoint.dx - _gestureStartOffset.dx) / _gestureStartScale,
        (_gestureStartFocalPoint.dy - _gestureStartOffset.dy) / _gestureStartScale,
      );

      double targetOffsetX = details.localFocalPoint.dx - focalDrawing.dx * newScale;
      double targetOffsetY = details.localFocalPoint.dy - focalDrawing.dy * newScale;

      // Tuvalin ekran dışına kaçmasını engelle (Clamping)
      if (_canvasSize.width > 0 && _canvasSize.height > 0) {
        final minX = _canvasSize.width * (1.0 - newScale);
        final minY = _canvasSize.height * (1.0 - newScale);
        targetOffsetX = targetOffsetX.clamp(minX, 0.0);
        targetOffsetY = targetOffsetY.clamp(minY, 0.0);
      }

      setState(() {
        _scale = newScale;
        _offset = Offset(targetOffsetX, targetOffsetY);
      });
    } else if (pointerCount == 1) {
      // Az önce zoom yapıldıysa ve parmaklardan biri kalktıysa hemen çizim başlatma (leke engeli)
      if (_lastPointerCount == 2) {
        _lastZoomEndTime = DateTime.now();
        _lastPointerCount = 1;
        return;
      }

      if (_lastZoomEndTime != null &&
          DateTime.now().difference(_lastZoomEndTime!).inMilliseconds < 250) {
        return;
      }

      _lastPointerCount = 1;

      // BİR PARMAK: HER ZAMAN ÇİZ
      final drawingPoint = _screenToDrawing(details.localFocalPoint, isLocal: true);
      if (!_isDrawing) {
        _startDrawing(drawingPoint);
      } else {
        _continueDrawing(drawingPoint);
      }
    }
  }

  void _onScaleEnd(ScaleEndDetails details) {
    if (_lastPointerCount == 2) {
      _lastZoomEndTime = DateTime.now();
    }
    _lastPointerCount = 0;
    if (_isDrawing) _endDrawing();
  }

  void _resetZoom() {
    setState(() {
      _scale = 1.0;
      _offset = Offset.zero;
    });
  }



  // === ANA SAYFA ===

  @override
  Widget build(BuildContext context) {
    // Sayfa resmi değiştiyse bölge analizini (çizgi içi boyama) başlat.
    _updateLineRegions();
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            Expanded(child: _buildDrawingArea()),
            _buildBottomPanel(),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey[300]!, width: 1)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, size: 20),
            onPressed: () => Navigator.pop(context),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${widget.categoryIcon} ${widget.categoryName}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                Text('Sayfa ${_currentPage + 1}/${widget.imagePaths.length}', style: TextStyle(fontSize: 10, color: Colors.grey[600])),
              ],
            ),
          ),
          _buildSmallButton(icon: Icons.undo, onTap: (_strokes.isNotEmpty || _placedStickers.isNotEmpty || _placedTexts.isNotEmpty) ? _undo : null),
          _buildSmallButton(icon: Icons.redo, onTap: _redoStack.isNotEmpty ? _redo : null),
          _buildSmallButton(icon: Icons.save, onTap: _strokes.isNotEmpty ? _saveDrawing : null),
          if (_scale > 1.0)
            _buildSmallButton(icon: Icons.zoom_out_map, onTap: _resetZoom),
          _buildSmallButton(
            icon: Icons.delete_outline,
            onTap: (_strokes.isNotEmpty || _placedStickers.isNotEmpty || _placedTexts.isNotEmpty)
                ? () {
                    HapticHelper.heavyImpact();
                    setState(() {
                      _strokes.clear();
                      _redoStack.clear();
                      _placedStickers.clear();
                      _placedTexts.clear();
                    });
                  }
                : null,
          ),
          if (!widget.isBlankCanvas && widget.imagePaths.length > 1) ...[
            _buildSmallButton(icon: Icons.chevron_left, onTap: _currentPage > 0 ? () => _changePage(-1) : null),
            _buildSmallButton(icon: Icons.chevron_right, onTap: _currentPage < widget.imagePaths.length - 1 ? () => _changePage(1) : null),
          ],
        ],
      ),
    );
  }

  Widget _buildSmallButton({required IconData icon, VoidCallback? onTap, bool isActive = false}) {
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30, height: 30,
        margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(
          color: isActive ? Colors.blue : (enabled ? Colors.white : Colors.grey[100]),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: isActive ? Colors.blue : (enabled ? Colors.grey[400]! : Colors.grey[200]!), width: 1),
        ),
        child: Icon(icon, size: 16, color: isActive ? Colors.white : (enabled ? Colors.black : Colors.grey[400])),
      ),
    );
  }

  // === ÇİZİM ALANI - ŞEFFAF ARKA PLAN DÜZELTMESİ ===

  Widget _buildDrawingArea() {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Container(
        key: _drawingKey,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[300]!, width: 1),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              _canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: _onScaleStart,
                onScaleUpdate: _onScaleUpdate,
                onScaleEnd: _onScaleEnd,
                child: Stack(
                  children: [
                    // Beyaz arka plan
                    Positioned.fill(child: ColoredBox(color: Colors.white)),

                    // Zoom + Pan ile ölçeklendirme
                    Transform(
                      alignment: Alignment.topLeft,
                      transform: Matrix4.identity()
                        ..translate(_offset.dx, _offset.dy)
                        ..scale(_scale, _scale),
                      child: SizedBox(
                        width: constraints.maxWidth,
                        height: constraints.maxHeight,
                        child: Stack(
                          children: [
                            // Arka plan resmi
                            if (!widget.isBlankCanvas)
                              Positioned.fill(child: IgnorePointer(child: _buildImageWithFallback())),
                            if (widget.isBlankCanvas)
                              const Positioned.fill(child: ColoredBox(color: Colors.white)),

                            // Çizim katmanı - bölge bilgisi ile çizgi içi boyama desteği
                            Positioned.fill(
                              child: CustomPaint(
                                painter: StrokePainter(
                                  strokes: _strokes,
                                  currentStroke: _currentStroke,
                                  lineRegions: _lineRegions,
                                  canvasSize: _canvasSize,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                // Sticker'lar (Transform dışında)
                ..._placedStickers.asMap().entries.map((entry) {
                  final index = entry.key;
                  final sticker = entry.value;
                  return Positioned(
                    left: sticker.x * _scale + _offset.dx - 24,
                    top: sticker.y * _scale + _offset.dy - 24,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        GestureDetector(
                          onPanUpdate: (details) {
                            setState(() {
                              sticker.x += details.delta.dx / _scale;
                              sticker.y += details.delta.dy / _scale;
                            });
                          },
                          child: Text(sticker.emoji, style: const TextStyle(fontSize: 40)),
                        ),
                        Positioned(
                          right: -8, top: -8,
                          child: GestureDetector(
                            onTap: () {
                              HapticHelper.lightImpact();
                              setState(() => _placedStickers.removeAt(index));
                            },
                            child: Container(
                              width: 20, height: 20,
                              decoration: BoxDecoration(
                                color: Colors.red,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                              child: const Icon(Icons.close, size: 12, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),

                // Metinler
                ..._placedTexts.asMap().entries.map((entry) {
                  final index = entry.key;
                  final text = entry.value;
                  return Positioned(
                    left: text.x * _scale + _offset.dx,
                    top: text.y * _scale + _offset.dy,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        GestureDetector(
                          onPanUpdate: (details) {
                            setState(() {
                              text.x += details.delta.dx / _scale;
                              text.y += details.delta.dy / _scale;
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.8),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              text.text,
                              style: TextStyle(fontSize: text.fontSize, color: text.color, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        Positioned(
                          right: -8, top: -8,
                          child: GestureDetector(
                            onTap: () {
                              HapticHelper.lightImpact();
                              setState(() => _placedTexts.removeAt(index));
                            },
                            child: Container(
                              width: 20, height: 20,
                              decoration: BoxDecoration(
                                color: Colors.red,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                              child: const Icon(Icons.close, size: 12, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),

                // Parıltı efekti
                if (_showSparkle) ..._buildSparkles(),

                // Zoom bilgisi
                if (_scale > 1.0)
                  Positioned(
                    left: 8, bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.6),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${(_scale * 100).toInt()}% • Kaydır',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),              ],
            ),
          );
        },
        ),
      ),
    ),
  );
  }


  Widget _buildImageWithFallback() {
    if (widget.imagePaths.isEmpty) {
      return const ColoredBox(color: Colors.white);
    }
    final path = widget.imagePaths[_currentPage.clamp(0, widget.imagePaths.length - 1)];

    if (path.toLowerCase().endsWith('.svg')) {
      if (path.startsWith('assets/')) {
        return SvgPicture.asset(
          path,
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          placeholderBuilder: (context) => const Center(child: CircularProgressIndicator()),
        );
      }
      return SvgPicture.file(
        File(path),
        fit: BoxFit.contain,
        width: double.infinity,
        height: double.infinity,
      );
    }

    return Image.asset(
      path,
      fit: BoxFit.contain,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (context, error, stackTrace) {
        return const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.image_not_supported, size: 48, color: Colors.grey),
              SizedBox(height: 8),
              Text('Resim yüklenemedi', style: TextStyle(color: Colors.grey)),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildSparkles() {
    final random = Random();
    return List.generate(15, (index) {
      return Positioned(
        left: random.nextDouble() * 400,
        top: random.nextDouble() * 600,
        child: AnimatedBuilder(
          animation: _sparkleController,
          builder: (context, child) {
            return Opacity(
              opacity: (_sparkleController.value * 2 - index * 0.1).clamp(0.0, 1.0),
              child: Text(['✨', '⭐', '🌟', '💫'][index % 4], style: TextStyle(fontSize: 20 + random.nextDouble() * 20)),
            );
          },
        ),
      );
    });
  }

  // === ALT PANEL ===

  Widget _buildBottomPanel() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey[300]!, width: 1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSizeSlider(),
          _buildColorPalette(),
          _buildToolsRow(),
          if (_showSubTools) _buildSubToolsMenu(),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _buildSizeSlider() {
    final maxSize = _isErasing ? 20.0 : (_selectedTool == 'fırça' ? 16.0 : 10.0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        children: [
          Icon(Icons.circle, size: 6, color: _isErasing ? Colors.red : Colors.black),
          Expanded(
            flex: 3,
            child: SliderTheme(
              data: SliderThemeData(
                activeTrackColor: _isErasing ? Colors.red : Colors.black,
                inactiveTrackColor: Colors.grey[300],
                thumbColor: _isErasing ? Colors.red : Colors.black,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                trackHeight: 3,
              ),
              child: Slider(value: _brushSize, min: 1.0, max: maxSize, onChanged: (v) => setState(() => _brushSize = v)),
            ),
          ),
          Icon(Icons.circle, size: 14, color: _isErasing ? Colors.red : Colors.black),
          const SizedBox(width: 4),
          Container(
            width: 24, height: 24,
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: Colors.grey[300]!),
            ),
            child: Center(
              child: Container(
                width: (_brushSize * 1.5).clamp(2.0, 18.0),
                height: (_brushSize * 1.5).clamp(2.0, 18.0),
                decoration: BoxDecoration(
                  color: (_isErasing ? Colors.red : _selectedColor).withOpacity(_opacity),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.opacity, size: 14, color: Colors.grey[600]),
          Expanded(
            flex: 2,
            child: SliderTheme(
              data: SliderThemeData(activeTrackColor: Colors.blue, inactiveTrackColor: Colors.grey[300], thumbColor: Colors.blue, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5), trackHeight: 3),
              child: Slider(value: _opacity, min: 0.1, max: 1.0, onChanged: (v) => setState(() => _opacity = v)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColorPalette() {
    final colors = [
      Colors.black, Colors.white,
      const Color(0xFF333333), const Color(0xFF666666), const Color(0xFF999999), const Color(0xFFCCCCCC),
      const Color(0xFFCC0000), const Color(0xFFFF0000), const Color(0xFFFF3333), const Color(0xFFFF6666),
      const Color(0xFFCC5500), const Color(0xFFFF6600), const Color(0xFFFF9933), const Color(0xFFFFCC66),
      const Color(0xFFCCAA00), const Color(0xFFFFDD00), const Color(0xFFFFEE33), const Color(0xFFFFFF66),
      const Color(0xFF006600), const Color(0xFF009900), const Color(0xFF00CC00), const Color(0xFF33FF33),
      const Color(0xFF0000CC), const Color(0xFF0066FF), const Color(0xFF0099FF), const Color(0xFF33CCFF),
      const Color(0xFF660099), const Color(0xFF9900CC), const Color(0xFFCC33FF), const Color(0xFFDD66FF),
      const Color(0xFFCC0066), const Color(0xFFFF0066), const Color(0xFFFF3399), const Color(0xFFFF66B2),
      const Color(0xFF331900), const Color(0xFF663300), const Color(0xFF996633), const Color(0xFFCC9966),
      const Color(0xFF006666), const Color(0xFF009999), const Color(0xFF00CCCC), const Color(0xFF66FFFF),
    ];
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: colors.length,
        itemBuilder: (context, index) {
          final color = colors[index];
          final isSelected = _selectedColor == color && !_isErasing;
          return GestureDetector(
            onTap: () {
              HapticHelper.selectionClick();
              setState(() {
                _selectedColor = color;
                _isErasing = false;
                _isTextMode = false;
                _stickerMode = false;
                _selectedTool = 'kalem';
                _showSubTools = false;
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 28, height: 28,
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: isSelected ? Colors.black : Colors.grey[300]!, width: isSelected ? 3 : 1),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildToolsRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildToolButton(icon: Icons.edit, label: 'Kalem', isActive: _selectedTool == 'kalem' && !_isErasing && !_isTextMode && !_stickerMode, onTap: () {
            HapticHelper.lightImpact();
            setState(() {
              _selectedTool = 'kalem';
              _selectedSubTool = 'HB';
              _isErasing = false;
              _isTextMode = false;
              _stickerMode = false;
              _showSubTools = !_showSubTools || _selectedTool != 'kalem';
            });
          }),
          _buildToolButton(icon: Icons.brush, label: 'Fırça', isActive: _selectedTool == 'fırça' && !_isErasing, onTap: () {
            HapticHelper.lightImpact();
            setState(() {
              _selectedTool = 'fırça';
              _selectedSubTool = 'Normal';
              _isErasing = false;
              _isTextMode = false;
              _stickerMode = false;
              _showSubTools = !_showSubTools || _selectedTool != 'fırça';
            });
          }),
          _buildToolButton(icon: Icons.auto_fix_high, label: 'Silgi', isActive: _isErasing, onTap: () {
            HapticHelper.lightImpact();
            setState(() { _isErasing = !_isErasing; _isTextMode = false; _stickerMode = false; _showSubTools = false; });
          }),
          _buildToolButton(icon: Icons.text_fields, label: 'Metin', isActive: _isTextMode, onTap: () {
            HapticHelper.lightImpact();
            setState(() { _isTextMode = !_isTextMode; _isErasing = false; _stickerMode = false; _showSubTools = false; });
          }),
          _buildToolButton(icon: Icons.emoji_emotions, label: 'Sticker', isActive: _stickerMode, onTap: () {
            HapticHelper.lightImpact();
            setState(() { _stickerMode = !_stickerMode; _isErasing = false; _isTextMode = false; _showSubTools = _stickerMode; });
          }),
          _buildToolButton(
            icon: _stayInLines ? Icons.crop : Icons.crop_free,
            label: 'Çizgi İçi',
            isActive: _stayInLines,
            onTap: () {
              HapticHelper.lightImpact();
              setState(() {
                _stayInLines = !_stayInLines;
                if (!_stayInLines) {
                  _lineRegions = null;
                  _regionsForPath = null;
                }
              });
              SharedPreferences.getInstance()
                  .then((p) => p.setBool('stay_in_lines', _stayInLines));
              if (_stayInLines) _updateLineRegions();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildToolButton({required IconData icon, required String label, required bool isActive, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? Colors.black : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.black, width: 2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: isActive ? Colors.white : Colors.black),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: isActive ? Colors.white : Colors.black)),
          ],
        ),
      ),
    );
  }

  Widget _buildSubToolsMenu() {
    if (_stickerMode) {
      final stickers = ['⭐', '❤️', '🌈', '🦄', '🎈', '🎵', '🌸', '🦋', '🎨', '🍭', '🌺', '✨', '🎉', '🐱', '🐶', '🐰'];
      return Container(
        height: 60,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          itemCount: stickers.length,
          itemBuilder: (context, index) {
            final sticker = stickers[index];
            final isSelected = _selectedSticker == sticker;
            return GestureDetector(
              onTap: () {
                HapticHelper.lightImpact();
                setState(() { _selectedSticker = sticker; _showSubTools = false; });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: 48, height: 48,
                decoration: BoxDecoration(
                  color: isSelected ? Colors.orange[50] : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isSelected ? Colors.orange : Colors.grey[300]!, width: isSelected ? 2 : 1),
                ),
                child: Center(child: Text(sticker, style: const TextStyle(fontSize: 28))),
              ),
            );
          },
        ),
      );
    }

    final subTools = _selectedTool == 'kalem' ? ['HB', '2B', '4B', '6B', '8B'] : ['Normal', 'Sulu Boya', 'Pastel', 'Yağlı Boya', 'Kuru Boya'];
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: subTools.length,
        itemBuilder: (context, index) {
          final tool = subTools[index];
          final isSelected = _selectedSubTool == tool;
          return GestureDetector(
            onTap: () {
              HapticHelper.lightImpact();
              setState(() {
                _selectedSubTool = tool;
                _showSubTools = false;
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected ? Colors.black : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.black, width: isSelected ? 2 : 1),
              ),
              child: Center(child: Text(tool, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: isSelected ? Colors.white : Colors.black))),
            ),
          );
        },
      ),
    );
  }
}

// === PREMIUM ÇİZİCİ MOTORU ===
// Catmull-Rom spline eğriler, hız bazlı genişlik, gerçekçi doku

class StrokePainter extends CustomPainter {
  final List<DrawStroke> strokes;
  final DrawStroke? currentStroke;
  final LineRegions? lineRegions;
  final Size? canvasSize;

  StrokePainter({
    required this.strokes,
    this.currentStroke,
    this.lineRegions,
    this.canvasSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      _drawPremiumStroke(canvas, stroke);
    }
    if (currentStroke != null && currentStroke!.points.length >= 2) {
      _drawPremiumStroke(canvas, currentStroke!);
    }
  }

  @override
  bool shouldRepaint(covariant StrokePainter oldDelegate) {
    return oldDelegate.strokes != strokes ||
        oldDelegate.currentStroke != currentStroke ||
        oldDelegate.lineRegions != lineRegions ||
        oldDelegate.canvasSize != canvasSize;
  }

  /// Ana çizim fonksiyonu - her araç tipini ayrı ayrı işler
  /// Çizgi içi modda çizgiler bölge sınırlarıyla kırpılır (dışına taşmaz).
  void _drawPremiumStroke(Canvas canvas, DrawStroke stroke) {
    // Çizgi içi mod: normal çizgiyi bölge sınırlarıyla kırp.
    if (stroke.regionId != null &&
        lineRegions != null &&
        canvasSize != null &&
        !stroke.isRegionFill &&
        !stroke.isRegionErase) {
      final path = lineRegions!.pathForLabel(stroke.regionId!, canvasSize!);
      if (path != null) {
        canvas.save();
        canvas.clipPath(path);
        _paintStrokeBody(canvas, stroke);
        canvas.restore();
        return;
      }
    }

    _paintStrokeBody(canvas, stroke);
  }

  void _paintStrokeBody(Canvas canvas, DrawStroke stroke) {
    if (stroke.isFill) {
      if (stroke.points.isNotEmpty) {
        final paint = Paint()
          ..color = stroke.color.withOpacity(0.6)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(stroke.points.first, stroke.size * 5, paint);
      }
      return;
    }

    final pts = stroke.points;
    if (pts.length < 2) {
      if (pts.length == 1) {
        // Tek nokta - nokta çiz
        final dotPaint = Paint()
          ..color = stroke.color.withOpacity(stroke.opacity)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(pts.first, stroke.size / 2, dotPaint);
      }
      return;
    }

    // Hız bilgilerini hesapla (basınç simulasyonu)
    final speeds = _calculateSpeeds(pts);

    switch (stroke.toolType) {
      case 'kalem':
        _drawPencil(canvas, stroke, speeds);
        break;
      case 'fırça':
        _drawBrush(canvas, stroke, speeds);
        break;
      default:
        _drawSmoothLine(canvas, stroke, speeds);
    }
  }

  /// Her nokta arasındaki hızı hesapla (0.0 = yavaş, 1.0 = hızlı)
  List<double> _calculateSpeeds(List<Offset> pts) {
    if (pts.length < 2) return [0.0];
    final speeds = <double>[];
    double maxDist = 0;
    for (int i = 1; i < pts.length; i++) {
      final d = (pts[i] - pts[i - 1]).distance;
      if (d > maxDist) maxDist = d;
    }
    if (maxDist == 0) return List.filled(pts.length, 0.0);
    for (int i = 0; i < pts.length; i++) {
      if (i == 0) {
        speeds.add(((pts[1] - pts[0]).distance / maxDist).clamp(0.0, 1.0));
      } else {
        speeds.add(((pts[i] - pts[i - 1]).distance / maxDist).clamp(0.0, 1.0));
      }
    }
    return speeds;
  }

  /// Catmull-Rom spline ile yumuşak eğri oluştur
  Path _buildSmoothPath(List<Offset> pts) {
    if (pts.length < 2) return Path()..moveTo(pts.first.dx, pts.first.dy);
    if (pts.length == 2) {
      return Path()
        ..moveTo(pts[0].dx, pts[0].dy)
        ..lineTo(pts[1].dx, pts[1].dy);
    }

    final path = Path()..moveTo(pts[0].dx, pts[0].dy);

    for (int i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i > 0 ? i - 1 : i];
      final p1 = pts[i];
      final p2 = pts[i + 1];
      final p3 = pts[i + 1 < pts.length - 1 ? i + 2 : i + 1];

      // Catmull-Rom kontrol noktaları
      final cp1 = Offset(
        p1.dx + (p2.dx - p0.dx) / 6,
        p1.dy + (p2.dy - p0.dy) / 6,
      );
      final cp2 = Offset(
        p2.dx - (p3.dx - p1.dx) / 6,
        p2.dy - (p3.dy - p1.dy) / 6,
      );

      path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p2.dx, p2.dy);
    }

    return path;
  }

  void _drawPencil(Canvas canvas, DrawStroke stroke, List<double> speeds) {
    final pts = stroke.points;
    final rng = Random(stroke.hashCode);

    // Kalem tipine göre parametreler
    double widthMultiplier;
    double grainDensity;
    int grainSkip;

    switch (stroke.subTool) {
      case 'HB':
        widthMultiplier = 0.7;
        grainDensity = 0.05;
        grainSkip = 6;
        break;
      case '2B':
        widthMultiplier = 1.0;
        grainDensity = 0.15;
        grainSkip = 4;
        break;
      case '4B':
        widthMultiplier = 1.3;
        grainDensity = 0.25;
        grainSkip = 3;
        break;
      case '6B':
        widthMultiplier = 1.6;
        grainDensity = 0.35;
        grainSkip = 2;
        break;
      case '8B':
        widthMultiplier = 2.0;
        grainDensity = 0.5;
        grainSkip = 2;
        break;
      default:
        widthMultiplier = 1.0;
        grainDensity = 0.15;
        grainSkip = 4;
    }

    // Ana çizgi - yumuşak eğri ile
    final path = _buildSmoothPath(pts);
    final mainPaint = Paint()
      ..color = stroke.color.withOpacity(stroke.opacity)
      ..strokeWidth = stroke.size * widthMultiplier
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    canvas.drawPath(path, mainPaint);

    // Kurşun kalem taneleri (texture)
    if (grainDensity > 0.1) {
      for (int i = 0; i < pts.length; i += grainSkip) {
        if (i >= speeds.length) break;
        final spread = stroke.size * widthMultiplier * 0.3;
        final offset = Offset(
          pts[i].dx + (rng.nextDouble() - 0.5) * spread,
          pts[i].dy + (rng.nextDouble() - 0.5) * spread,
        );
        final grainPaint = Paint()
          ..color = stroke.color.withOpacity(stroke.opacity * grainDensity * (1.0 - speeds[i] * 0.3))
          ..style = PaintingStyle.fill;
        canvas.drawCircle(offset, stroke.size * 0.08 + rng.nextDouble() * stroke.size * 0.08, grainPaint);
      }
    }
  }

  /// Fırça çizimi - farklı fırça efektleri
  void _drawBrush(Canvas canvas, DrawStroke stroke, List<double> speeds) {
    final pts = stroke.points;
    final rng = Random(stroke.hashCode);
    final path = _buildSmoothPath(pts);

    switch (stroke.subTool) {
      case 'Normal':
        final paint = Paint()
          ..color = stroke.color.withOpacity(stroke.opacity)
          ..strokeWidth = stroke.size * 1.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke
          ..isAntiAlias = true;
        canvas.drawPath(path, paint);
        // Yumuşak kenar
        final edgePaint = Paint()
          ..color = stroke.color.withOpacity(stroke.opacity * 0.3)
          ..strokeWidth = stroke.size * 1.5
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.0);
        canvas.drawPath(path, edgePaint);
        break;

      case 'Sulu Boya':
        // Ana su efekti - bulanık ve şeffaf
        final waterPaint = Paint()
          ..color = stroke.color.withOpacity(stroke.opacity * 0.35)
          ..strokeWidth = stroke.size * 1.8
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0)
          ..isAntiAlias = true;
        canvas.drawPath(path, waterPaint);
        // Daha koyu iç çizgi
        final corePaint = Paint()
          ..color = stroke.color.withOpacity(stroke.opacity * 0.5)
          ..strokeWidth = stroke.size * 0.8
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;
        canvas.drawPath(path, corePaint);
        // Su sıçramaları
        for (int i = 0; i < pts.length; i += 5) {
          final splashOffset = Offset(
            pts[i].dx + (rng.nextDouble() - 0.5) * stroke.size * 3,
            pts[i].dy + (rng.nextDouble() - 0.5) * stroke.size * 3,
          );
          final splashPaint = Paint()
            ..color = stroke.color.withOpacity(0.08 + rng.nextDouble() * 0.08)
            ..style = PaintingStyle.fill;
          canvas.drawCircle(splashOffset, stroke.size * (0.3 + rng.nextDouble() * 0.7), splashPaint);
        }
        break;

      case 'Pastel':
        // Pastel - grenli, yumuşak doku
        final mainPaint = Paint()
          ..color = stroke.color.withOpacity(stroke.opacity * 0.75)
          ..strokeWidth = stroke.size * 1.6
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke
          ..isAntiAlias = true;
        canvas.drawPath(path, mainPaint);
        // Grenli doku
        for (int i = 0; i < pts.length; i += 2) {
          final grainOffset = Offset(
            pts[i].dx + (rng.nextDouble() - 0.5) * stroke.size * 1.2,
            pts[i].dy + (rng.nextDouble() - 0.5) * stroke.size * 1.2,
          );
          final grainPaint = Paint()
            ..color = stroke.color.withOpacity(0.2 + rng.nextDouble() * 0.2)
            ..style = PaintingStyle.fill;
          canvas.drawCircle(grainOffset, stroke.size * 0.06 + rng.nextDouble() * stroke.size * 0.1, grainPaint);
        }
        break;

      case 'Yağlı Boya':
        // Yağlı boya - kalın, opak,缸 dokulu
        final thickPaint = Paint()
          ..color = stroke.color.withOpacity(stroke.opacity * 0.9)
          ..strokeWidth = stroke.size * 2.2
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke
          ..isAntiAlias = true;
        canvas.drawPath(path, thickPaint);
        //缸 doku efekti
        for (int i = 0; i < pts.length; i += 3) {
          final texOffset = Offset(
            pts[i].dx + (rng.nextDouble() - 0.5) * stroke.size * 0.6,
            pts[i].dy + (rng.nextDouble() - 0.5) * stroke.size * 0.6,
          );
          final texPaint = Paint()
            ..color = stroke.color.withOpacity(0.5 + rng.nextDouble() * 0.3)
            ..style = PaintingStyle.fill;
          canvas.drawCircle(texOffset, stroke.size * 0.2 + rng.nextDouble() * stroke.size * 0.15, texPaint);
        }
        break;

      case 'Kuru Boya':
        // Kuru fırça - kesik, dokulu çizgiler
        for (int i = 0; i < pts.length - 1; i++) {
          if (rng.nextDouble() > 0.3) { // %30 boşluk bırak
            final segPath = Path()
              ..moveTo(pts[i].dx, pts[i].dy)
              ..lineTo(pts[i + 1].dx, pts[i + 1].dy);
            final segPaint = Paint()
              ..color = stroke.color.withOpacity(stroke.opacity * (0.4 + rng.nextDouble() * 0.5))
              ..strokeWidth = stroke.size * (0.7 + rng.nextDouble() * 0.6)
              ..strokeCap = StrokeCap.round
              ..style = PaintingStyle.stroke;
            canvas.drawPath(segPath, segPaint);
          }
        }
        break;

      default:
        final paint = Paint()
          ..color = stroke.color.withOpacity(stroke.opacity)
          ..strokeWidth = stroke.size * 1.2
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke
          ..isAntiAlias = true;
        canvas.drawPath(path, paint);
    }
  }

  /// Yumuşak çizgi (varsayılan)
  void _drawSmoothLine(Canvas canvas, DrawStroke stroke, List<double> speeds) {
    final path = _buildSmoothPath(stroke.points);
    final paint = Paint()
      ..color = stroke.color.withOpacity(stroke.opacity)
      ..strokeWidth = stroke.size
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    canvas.drawPath(path, paint);
  }

}
