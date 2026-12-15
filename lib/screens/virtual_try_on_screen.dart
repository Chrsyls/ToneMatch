import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'community_screen.dart';

typedef JsonMap = Map<String, dynamic>;
typedef StringMap = Map<String, String>;

class VirtualTryOnScreen extends StatefulWidget {
  final String undertone;
  final bool isFreeExperiment;
  final String? initialCategory;
  final String? initialColorHex;
  final String? initialProductName;
  final Map<String, String>? initialPresetLayers;
  final Map<String, int>? initialPresetPatterns;
  final List<dynamic>? initialPresetItems;
  final double? initialOpacity;

  const VirtualTryOnScreen({
    super.key,
    required this.undertone,
    this.isFreeExperiment = false,
    this.initialCategory,
    this.initialColorHex,
    this.initialProductName,
    this.initialPresetLayers,
    this.initialPresetPatterns,
    this.initialPresetItems,
    this.initialOpacity,
  });

  @override
  State<VirtualTryOnScreen> createState() => _VirtualTryOnScreenState();
}

class _VirtualTryOnScreenState extends State<VirtualTryOnScreen>
    with WidgetsBindingObserver {
  WebViewController? _controller;
  bool _isEngineLoading = true;
  bool _isPermissionGranted = false;
  bool _isComparingBefore = false;
  bool _isMirrorLocked = true;
  bool _showFlashEffect = false;

  final ImagePicker _imagePicker = ImagePicker();
  bool _isUploadedImageMode = false;
  bool _isValidatingUpload = false;

  final GlobalKey _reportCardKey = GlobalKey();
  final GlobalKey _webViewViewportKey = GlobalKey();
  final String _sdkBaseUrl = 'https://makeup.tonematch.web.id/filter_baru/';
  final String baseUrl = 'http://10.4.89.111:8000';

  String _currentUid = 'usr_dummy_01';
  String _currentUserName = 'User ToneMatch';
  List<JsonMap> _backendProducts = [];
  JsonMap? _matchedProduct;

  late String _selectedCategory;
  String? _selectedColor;

  final Map<String, String?> _activeMakeupStates = {
    'lipstick': null,
    'blush': null,
    'foundation': null,
    'eyeshadow': null,
    'eyeliner': null,
  };

  final Map<String, int> _activeMakeupPatterns = {
    'lipstick': 0,
    'blush': 0,
    'foundation': 0,
    'eyeshadow': 0,
    'eyeliner': 0,
  };

  final Map<String, List<JsonMap>> _sdkPatternsByCategory = {
    'lipstick': [
      {'index': 0, 'label': 'Pattern 1', 'image': null},
      {'index': 1, 'label': 'Pattern 2', 'image': null},
      {'index': 2, 'label': 'Pattern 3', 'image': null},
      {'index': 3, 'label': 'Pattern 4', 'image': null},
    ],
    'blush': [
      {'index': 0, 'label': 'Pattern 1', 'image': null},
      {'index': 1, 'label': 'Pattern 2', 'image': null},
      {'index': 2, 'label': 'Pattern 3', 'image': null},
    ],
    'foundation': [
      {'index': 0, 'label': 'Pattern 1', 'image': null},
      {'index': 1, 'label': 'Pattern 2', 'image': null},
    ],
    'eyeshadow': [
      {'index': 0, 'label': 'Pattern 1', 'image': null},
      {'index': 1, 'label': 'Pattern 2', 'image': null},
      {'index': 2, 'label': 'Pattern 3', 'image': null},
    ],
    'eyeliner': [
      {'index': 0, 'label': 'Pattern 1', 'image': null},
      {'index': 1, 'label': 'Pattern 2', 'image': null},
      {'index': 2, 'label': 'Pattern 3', 'image': null},
    ],
  };

  static const double _defaultMakeupOpacity = 0.80;
  double _makeupOpacity = _defaultMakeupOpacity;

  int _activeControlTab = 0;
  bool _isPanelExpanded = true;

  String _experimentMode = 'preset';
  double _customRed = 216;
  double _customGreen = 67;
  double _customBlue = 104;
  List<JsonMap> _communityPresets = [];

  final List<StringMap> _categories = [
    {'id': 'lipstick', 'label': 'Lipstick'},
    {'id': 'blush', 'label': 'Blush'},
    {'id': 'foundation', 'label': 'Foundation'},
    {'id': 'eyeshadow', 'label': 'Eyeshadow'},
    {'id': 'eyeliner', 'label': 'Eyeliner'},
  ];

  bool get _isFreeExperiment =>
      widget.isFreeExperiment || widget.undertone.toLowerCase() == 'all';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final initCat = (widget.initialCategory ?? 'lipstick').toLowerCase();
    _selectedCategory =
        _activeMakeupStates.containsKey(initCat) ? initCat : 'lipstick';

    if (widget.initialOpacity != null) {
      _makeupOpacity = widget.initialOpacity!.clamp(0.1, 1.0);
    }

    if (widget.initialPresetItems != null &&
        widget.initialPresetItems!.isNotEmpty) {
      String? firstValidCat;
      for (final rawItem in widget.initialPresetItems!) {
        if (rawItem is Map) {
          final cat =
              (rawItem['category'] ?? '').toString().trim().toLowerCase();
          final hex = (rawItem['color'] ?? rawItem['color_hex'] ?? '')
              .toString()
              .trim();
          final pat =
              int.tryParse((rawItem['pattern_index'] ?? 0).toString()) ?? 0;

          if (_activeMakeupStates.containsKey(cat) && hex.isNotEmpty) {
            _activeMakeupStates[cat] = hex;
            _activeMakeupPatterns[cat] = pat;
            firstValidCat ??= cat;
          }
        }
      }
      if (firstValidCat != null && widget.initialCategory == null) {
        _selectedCategory = firstValidCat;
      }
      _selectedColor = _activeMakeupStates[_selectedCategory];
    } else if (widget.initialPresetLayers != null &&
        widget.initialPresetLayers!.isNotEmpty) {
      widget.initialPresetLayers!.forEach((cat, hex) {
        final normalizedCat = cat.toLowerCase();
        if (_activeMakeupStates.containsKey(normalizedCat)) {
          _activeMakeupStates[normalizedCat] = hex;
          if (widget.initialPresetPatterns != null &&
              widget.initialPresetPatterns!.containsKey(cat)) {
            _activeMakeupPatterns[normalizedCat] =
                widget.initialPresetPatterns![cat] ?? 0;
          }
        }
      });
      _selectedColor = _activeMakeupStates[_selectedCategory];
    } else if (widget.initialColorHex != null &&
        widget.initialColorHex!.isNotEmpty) {
      _selectedColor = widget.initialColorHex;
      _activeMakeupStates[_selectedCategory] = widget.initialColorHex;
    }

    _loadUserAndProducts();
    _initCameraPermissionAndWebView();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_controller == null) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _controller!.runJavaScript(
          "if(window.onAppBackgrounded) window.onAppBackgrounded();");
    } else if (state == AppLifecycleState.resumed) {
      _recalibrateSdkViewportAndMakeup();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.runJavaScript(
        "if(window.cleanupToneMatchEngine) window.cleanupToneMatchEngine();");
    super.dispose();
  }

  Future<void> _recalibrateSdkViewportAndMakeup() async {
    if (!mounted || _controller == null) return;
    try {
      await _controller!.runJavaScript('''
        (async function() {
          if (window.onAppResumed) {
            await window.onAppResumed();
          }
          window.dispatchEvent(new Event('resize'));
          if (window.applyCameraOrientation) {
            window.applyCameraOrientation();
          }
          if (window.disableFaceReshape) {
            window.disableFaceReshape();
          }
        })();
      ''');

      await Future.delayed(const Duration(milliseconds: 300));
      if (!mounted || _controller == null) return;

      if (_activeMakeupStates.values.any((e) => e != null)) {
        _syncLayersToSdk();
      }
    } catch (e) {
      debugPrint('Recalibrate SDK error: $e');
    }
  }

  List<JsonMap> get _makeupTemplates {
    final tone = _isFreeExperiment
        ? _experimentMode
        : widget.undertone.toLowerCase();

    final List<JsonMap> builtIn;
    if (tone == 'warm') {
      builtIn = [
        {
          'name': 'Sunlit Peach',
          'layers': {
            'lipstick': '#E05A47',
            'blush': '#F48B72',
            'foundation': '#E5B88B',
            'eyeshadow': '#E28B6B',
            'eyeliner': '#4A3525',
          }
        },
        {
          'name': 'Terracotta Glam',
          'layers': {
            'lipstick': '#B83B2A',
            'blush': '#D96B43',
            'foundation': '#D6A473',
            'eyeshadow': '#AD5D3B',
            'eyeliner': '#1A1A1A',
          }
        },
        {
          'name': 'Golden Natural',
          'layers': {
            'lipstick': '#F27961',
            'blush': '#EA6A57',
            'foundation': '#F3D6B6',
            'eyeshadow': '#E5C39C',
            'eyeliner': '#6E473B',
          }
        },
      ];
    } else if (tone == 'cool') {
      builtIn = [
        {
          'name': 'Rose Petal',
          'layers': {
            'lipstick': '#D94E78',
            'blush': '#F285A2',
            'foundation': '#ECC4B2',
            'eyeshadow': '#E8B4C8',
            'eyeliner': '#262626',
          }
        },
        {
          'name': 'Berry Velvet',
          'layers': {
            'lipstick': '#8E2457',
            'blush': '#C85A7C',
            'foundation': '#E5B8A8',
            'eyeshadow': '#8E44AD',
            'eyeliner': '#1A1A1A',
          }
        },
        {
          'name': 'Icy Chic',
          'layers': {
            'lipstick': '#E35D82',
            'blush': '#F08CAE',
            'foundation': '#F7DFD4',
            'eyeshadow': '#D48BA8',
            'eyeliner': '#1B2845',
          }
        },
      ];
    } else {
      builtIn = [
        {
          'name': 'Soft Mauve',
          'layers': {
            'lipstick': '#A84A5C',
            'blush': '#C05C67',
            'foundation': '#E2B89A',
            'eyeshadow': '#A66F65',
            'eyeliner': '#262626',
          }
        },
        {
          'name': 'Everyday Nude',
          'layers': {
            'lipstick': '#B56B60',
            'blush': '#D97E82',
            'foundation': '#F4D9C6',
            'eyeshadow': '#D8B4A0',
            'eyeliner': '#5C3A21',
          }
        },
        {
          'name': 'Evening Glam',
          'layers': {
            'lipstick': '#73242B',
            'blush': '#964B54',
            'foundation': '#CCA07C',
            'eyeshadow': '#8D4E3F',
            'eyeliner': '#1A1A1A',
          }
        },
      ];
    }

    return [...builtIn, ..._communityPresets];
  }

  List<JsonMap> _getPatternsForCategory(String category) {
    return _sdkPatternsByCategory[category] ??
        [
          {'index': 0, 'label': 'Pattern 1', 'image': null},
          {'index': 1, 'label': 'Pattern 2', 'image': null},
        ];
  }

  String _getPatternLabelFor(String category, int patternIdx) {
    final list = _getPatternsForCategory(category);
    for (final item in list) {
      if ((item['index'] as int?) == patternIdx) {
        return item['label'].toString();
      }
    }
    return 'Pattern ${patternIdx + 1}';
  }

  Future<void> _loadUserAndProducts() async {
    final prefs = await SharedPreferences.getInstance();
    _currentUid = prefs.getString('user_uid') ?? 'usr_dummy_01';
    _currentUserName = prefs.getString('user_name') ??
        prefs.getString('name') ??
        'User ToneMatch';
    await Future.wait([
      _fetchProductsFromBackend(),
      _loadCommunityPresetsForMode(),
    ]);
  }

  Future<void> _fetchProductsFromBackend() async {
    try {
      String queryTone = widget.undertone.toLowerCase();
      if (_isFreeExperiment) {
        queryTone = (_experimentMode == 'warm' ||
                _experimentMode == 'cool' ||
                _experimentMode == 'neutral')
            ? _experimentMode
            : 'all';
      }

      final uri = Uri.parse(
          '$baseUrl/api/v1/products?undertone=$queryTone&user_uid=$_currentUid');
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = json.decode(res.body);
        if (decoded['success'] == true && decoded['data'] is List) {
          if (mounted) {
            setState(() {
              _backendProducts = (decoded['data'] as List)
                  .map((e) => JsonMap.from(e as Map))
                  .toList();
            });
            _updateMatchedProduct();
          }
        }
      }
    } catch (e) {
      debugPrint('Error fetch products in Try-On: $e');
      if (mounted) _updateMatchedProduct();
    }
  }

  Future<void> _loadCommunityPresetsForMode() async {
    try {
      String toneParam = widget.undertone.toLowerCase();
      if (_isFreeExperiment) {
        toneParam = (_experimentMode == 'warm' ||
                _experimentMode == 'cool' ||
                _experimentMode == 'neutral')
            ? _experimentMode
            : 'all';
      }

      final res = await http
          .get(Uri.parse(
              '$baseUrl/api/v1/community/posts?post_type=preset&undertone=$toneParam&user_uid=$_currentUid'))
          .timeout(const Duration(seconds: 6));

      if (res.statusCode == 200) {
        final decoded = json.decode(res.body);
        if (decoded['success'] == true && decoded['data'] is List) {
          final List<JsonMap> parsed = [];
          for (final raw in decoded['data']) {
            final item = JsonMap.from(raw as Map);
            final itemsList = item['items'] is List ? item['items'] : [];
            final Map<String, String> layers = {};
            final Map<String, int> patterns = {};
            for (final layerRaw in itemsList) {
              if (layerRaw is Map) {
                final cat = (layerRaw['category'] ?? '').toString();
                final col = (layerRaw['color'] ?? '').toString();
                if (cat.isNotEmpty && col.isNotEmpty) {
                  layers[cat] = col;
                  patterns[cat] =
                      int.tryParse((layerRaw['pattern_index'] ?? 0).toString()) ??
                          0;
                }
              }
            }
            if (layers.isNotEmpty) {
              parsed.add({
                'name': '★ ${item['title'] ?? 'Community Look'}',
                'layers': layers,
                'patterns': patterns,
                'opacity': item['opacity'] ?? 0.80,
                'is_community': true,
              });
            }
          }
          if (mounted) {
            setState(() => _communityPresets = parsed);
          }
        }
      }
    } catch (e) {
      debugPrint('Error load community presets: $e');
    }
  }

  JsonMap _getFallbackProductForCategory(String cat, String shadeName) {
    final c = cat.toLowerCase();
    if (c == 'lipstick') {
      return {
        'product_id': 'fb_lip_01',
        'brand': 'Emina',
        'product_name': 'Emina Creamatte Lip Cream ($shadeName)',
        'category': 'lipstick',
        'price': 47500,
        'undertone': widget.undertone,
        'image_url': '',
        'is_saved': false,
      };
    } else if (c == 'blush') {
      return {
        'product_id': 'fb_blush_01',
        'brand': 'Maybelline',
        'product_name': 'Maybelline Fit Me Blush ($shadeName)',
        'category': 'blush',
        'price': 159495,
        'undertone': widget.undertone,
        'image_url': '',
        'is_saved': false,
      };
    } else if (c == 'foundation') {
      return {
        'product_id': 'fb_found_01',
        'brand': 'Instaperfect',
        'product_name': 'Instaperfect Mineralight Matte Cushion ($shadeName)',
        'category': 'foundation',
        'price': 175000,
        'undertone': widget.undertone,
        'image_url': '',
        'is_saved': false,
      };
    } else if (c == 'eyeshadow') {
      return {
        'product_id': 'fb_eye_01',
        'brand': 'Instaperfect',
        'product_name': 'Instaperfect Hypergetic Eyeshadow ($shadeName)',
        'category': 'eyeshadow',
        'price': 92000,
        'undertone': widget.undertone,
        'image_url': '',
        'is_saved': false,
      };
    } else {
      return {
        'product_id': 'fb_liner_01',
        'brand': 'Instaperfect',
        'product_name': 'Instaperfect Hypergetic Eyeliner ($shadeName)',
        'category': 'eyeliner',
        'price': 92000,
        'undertone': widget.undertone,
        'image_url': '',
        'is_saved': false,
      };
    }
  }

  JsonMap _findProductMatchFor(String cat, String hexColor) {
    final shadeName = _getCurrentShadeName(cat, hexColor);
    final catProducts = _backendProducts
        .where((p) =>
            (p['category'] ?? '').toString().toLowerCase() ==
            cat.toLowerCase())
        .toList();

    if (catProducts.isEmpty) {
      return _getFallbackProductForCategory(cat, shadeName);
    }

    for (final p in catProducts) {
      final pHex = (p['color_hex'] ?? p['hex'] ?? '').toString().toLowerCase();
      if (pHex.isNotEmpty && pHex == hexColor.toLowerCase()) {
        return p;
      }
    }

    final int hashIndex =
        hexColor.codeUnits.fold(0, (a, b) => a + b) % catProducts.length;
    return catProducts[hashIndex];
  }

  void _updateMatchedProduct() {
    final activeHex =
        _activeMakeupStates[_selectedCategory] ?? _selectedColor;
    if (activeHex == null) {
      setState(() => _matchedProduct = null);
      return;
    }
    setState(() {
      _matchedProduct = _findProductMatchFor(_selectedCategory, activeHex);
    });
  }

  String _getCurrentShadeName(String cat, String? hex) {
    if (hex == null) return 'Natural';
    final palettes = _getPalettesForCategory(cat);
    for (final p in palettes) {
      if (p['hex']?.toLowerCase() == hex.toLowerCase()) {
        return p['name'] ?? 'Custom Shade';
      }
    }
    return hex.toUpperCase();
  }

  String _formatRupiah(dynamic val) {
    final num number = val is num ? val : (num.tryParse(val.toString()) ?? 0);
    final str = number.toInt().toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
  }

  Future<void> _launchMarketplace(
      String platform, String productName, String brand) async {
    final q = Uri.encodeComponent('$brand $productName');
    final uri = platform == 'shopee'
        ? Uri.parse('https://shopee.co.id/search?keyword=$q')
        : Uri.parse('https://www.tokopedia.com/search?st=product&q=$q');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Future<void> _toggleSaveProduct(String productId, bool currentSaved) async {
    try {
      await http.post(
        Uri.parse('$baseUrl/api/v1/products/$productId/save'),
        headers: {
          'Content-Type': 'application/json',
          'X-User-Uid': _currentUid,
        },
        body: jsonEncode({'user_uid': _currentUid}),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(currentSaved
                ? 'Dihapus dari daftar produk favorit'
                : 'Produk disimpan ke favorit!'),
            backgroundColor: const Color(0xFF4A2333),
          ),
        );
      }
      _fetchProductsFromBackend();
    } catch (_) {}
  }

  Future<void> _pickAndValidateUploadImage() async {
    try {
      final XFile? picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1600,
        imageQuality: 90,
      );
      if (picked == null) return;

      setState(() => _isValidatingUpload = true);
      final bytes = await picked.readAsBytes();
      final b64 = base64Encode(bytes);
      final mime =
          picked.path.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
      final dataUrl = 'data:$mime;base64,$b64';

      _controller?.runJavaScript(
          "if(window.validateAndApplyUploadedImage) window.validateAndApplyUploadedImage(${jsonEncode(dataUrl)});");
    } catch (e) {
      if (mounted) {
        setState(() => _isValidatingUpload = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Gagal membuka galeri: $e'),
              backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  void _switchBackToLiveCamera() {
    setState(() {
      _isUploadedImageMode = false;
      _isMirrorLocked = true;
    });
    _controller?.runJavaScript(
        "if(window.restoreLiveCameraMode) window.restoreLiveCameraMode();");
  }

  void _showUploadRuleViolationDialog(
      {required String title, required String reason}) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(title,
            style: const TextStyle(
                fontWeight: FontWeight.bold, color: Color(0xFF4A2333))),
        content: Text(reason),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE91E63)),
            onPressed: () => Navigator.pop(ctx),
            child:
                const Text('Mengerti', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showTryOnGuideSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            24, 20, 24, MediaQuery.of(ctx).padding.bottom + 24),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Panduan Virtual Try-On ✨',
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF4A2333)),
            ),
            SizedBox(height: 12),
            Text(
              '1. Arahkan wajah menghadap lurus ke kamera dengan pencahayaan merata.\n'
              '2. Pilih tab Warna untuk mengganti shade, Gaya untuk memilih pattern & intensitas, atau Look untuk memakai preset lengkap.\n'
              '3. Tekan tombol Kamera pink di tengah bawah untuk membuat Report Card lengkap dengan estimasi harga produk & bagikan ke Community.',
              style: TextStyle(
                  fontSize: 13, color: Color(0xFF7A5C61), height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _navigateToCommunityAndRecalibrate() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CommunityScreen()),
    );
    await _loadCommunityPresetsForMode();
    await _recalibrateSdkViewportAndMakeup();
  }

  Future<void> _showPublishToCommunityDialog({
    required String postType,
    Uint8List? capturedImageBytes,
  }) async {
    final List<JsonMap> usedItems = [];
    _activeMakeupStates.forEach((cat, color) {
      if (color != null) {
        final prod = _findProductMatchFor(cat, color);
        final patIdx = _activeMakeupPatterns[cat] ?? 0;
        usedItems.add({
          'category': cat,
          'color': color,
          'shade_name': _getCurrentShadeName(cat, color),
          'pattern_index': patIdx,
          'pattern_label': _getPatternLabelFor(cat, patIdx),
          'product': prod,
        });
      }
    });

    if (usedItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Terapkan minimal 1 layer makeup sebelum membagikan.')),
      );
      return;
    }

    final titleCtrl = TextEditingController(
      text: postType == 'report_card' ? 'My Glam Report' : 'Custom Look Preset',
    );
    final descCtrl = TextEditingController(
      text: postType == 'report_card'
          ? 'Hasil Virtual Try-On Report Card lengkap dengan rekomendasi produk.'
          : 'Kombinasi shade & pattern favoritku di ToneMatch.',
    );
    bool isSubmitting = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            postType == 'report_card'
                ? 'Bagikan Report Card ke Community'
                : 'Bagikan Preset Look ke Community',
            style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: Color(0xFF4A2333)),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (postType == 'report_card' &&
                    capturedImageBytes != null &&
                    capturedImageBytes.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      height: 150,
                      width: double.infinity,
                      color: const Color(0xFF1A1417),
                      child: Image.memory(
                        capturedImageBytes,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: 'Judul Postingan',
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Deskripsi Singkat',
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
              child: const Text('Batal', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE91E63),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: isSubmitting
                  ? null
                  : () async {
                      setDialogState(() => isSubmitting = true);
                      final String effectiveTone = _isFreeExperiment
                          ? 'ALL / FREE EXPERIMENT'
                          : widget.undertone.toUpperCase();

                      final String? imgBase64 = (postType == 'report_card' &&
                              capturedImageBytes != null &&
                              capturedImageBytes.isNotEmpty)
                          ? 'data:image/jpeg;base64,${base64Encode(capturedImageBytes)}'
                          : null;

                      try {
                        final res = await http
                            .post(
                              Uri.parse('$baseUrl/api/v1/community/posts'),
                              headers: {
                                'Content-Type': 'application/json',
                                'X-User-Uid': _currentUid,
                              },
                              body: jsonEncode({
                                'user_uid': _currentUid,
                                'author_name': _currentUserName,
                                'post_type': postType,
                                'undertone': effectiveTone,
                                'title': titleCtrl.text.trim().isEmpty
                                    ? 'Custom Look'
                                    : titleCtrl.text.trim(),
                                'description': descCtrl.text.trim(),
                                'items': usedItems,
                                'opacity': _makeupOpacity,
                                'image_base64': imgBase64,
                                'likes_count': 0,
                                'is_liked': false,
                                'liked_by': [],
                              }),
                            )
                            .timeout(const Duration(seconds: 12));

                        if (res.statusCode == 200 || res.statusCode == 201) {
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'Berhasil dipublikasikan ke Makeup Community!'),
                                backgroundColor: Colors.green,
                              ),
                            );
                            await _navigateToCommunityAndRecalibrate();
                          }
                        } else {
                          throw Exception(
                              'Server error (${res.statusCode})');
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setDialogState(() => isSubmitting = false);
                        }
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Gagal mempublikasikan: $e'),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                        }
                      }
                    },
              icon: isSubmitting
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.send_rounded, size: 16),
              label: Text(isSubmitting ? 'Mengirim...' : 'Posting'),
            ),
          ],
        ),
      ),
    );
  }

  void _captureTryOnAndShowReportCard() {
    setState(() => _showFlashEffect = true);
    Future.delayed(const Duration(milliseconds: 140), () {
      if (mounted) setState(() => _showFlashEffect = false);
    });

    if (_controller != null) {
      _controller!.runJavaScript(
          "if(window.captureTryOnSnapshot) window.captureTryOnSnapshot();");
    } else {
      _openReportCardModal(null);
    }
  }

  void _openReportCardModal(Uint8List? capturedImageBytes) {
    final List<JsonMap> usedItems = [];
    double totalEstimatedPrice = 0;

    _activeMakeupStates.forEach((cat, color) {
      if (color != null) {
        final prod = _findProductMatchFor(cat, color);
        final patIdx = _activeMakeupPatterns[cat] ?? 0;
        final price = num.tryParse((prod['price'] ?? 0).toString()) ?? 0;
        totalEstimatedPrice += price.toDouble();
        usedItems.add({
          'category': cat,
          'color': color,
          'shade_name': _getCurrentShadeName(cat, color),
          'pattern_index': patIdx,
          'pattern_label': _getPatternLabelFor(cat, patIdx),
          'product': prod,
        });
      }
    });

    final String displayTone = _isFreeExperiment
        ? 'ALL / FREE EXPERIMENT'
        : '${widget.undertone.toUpperCase()} TONE';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        bool isDownloadingPdf = false;
        bool isSharing = false;
        String? modalBannerMessage;
        bool isBannerError = false;
        String? savedPdfPath;

        return StatefulBuilder(
          builder: (ctx, setModalState) {
            void showInsideModalBanner(String msg,
                {bool isError = false, String? filePath}) {
              setModalState(() {
                modalBannerMessage = msg;
                isBannerError = isError;
                savedPdfPath = filePath;
              });
              Future.delayed(const Duration(seconds: 4), () {
                if (modalContext.mounted) {
                  setModalState(() => modalBannerMessage = null);
                }
              });
            }

            return Container(
              height: MediaQuery.of(context).size.height * 0.88,
              decoration: const BoxDecoration(
                color: Color(0xFFFFF5F8),
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Stack(
                children: [
                  Column(
                    children: [
                      const SizedBox(height: 12),
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 10, 12, 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Try-On Report Card',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF4A2333),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded,
                                  color: Color(0xFF4A2333)),
                              onPressed: () => Navigator.pop(modalContext),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                          child: RepaintBoundary(
                            key: _reportCardKey,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(
                                    color: const Color(0xFFF8BBD0), width: 1.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFE91E63)
                                        .withOpacity(0.08),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 10),
                                    color: const Color(0xFF6D213C),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.auto_awesome,
                                            color: Colors.amberAccent,
                                            size: 16),
                                        const SizedBox(width: 8),
                                        const Expanded(
                                          child: Text(
                                            'TONEMATCH LOOK REPORT',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: 0.6,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${usedItems.length} Layer • ${(_makeupOpacity * 100).toInt()}%',
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (capturedImageBytes != null &&
                                      capturedImageBytes.isNotEmpty)
                                    Container(
                                      width: double.infinity,
                                      color: const Color(0xFF1A1417),
                                      child: AspectRatio(
                                        aspectRatio: 3 / 3.6,
                                        child: Image.memory(
                                          capturedImageBytes,
                                          fit: BoxFit.cover,
                                          alignment: Alignment.center,
                                        ),
                                      ),
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text(
                                              'MAKEUP BREAKDOWN',
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.8,
                                                color: Color(0xFF7A5C61),
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 3),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFCE4EC),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                displayTone,
                                                style: const TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w900,
                                                  color: Color(0xFFE91E63),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        if (usedItems.isEmpty)
                                          const Padding(
                                            padding: EdgeInsets.symmetric(
                                                vertical: 16),
                                            child: Center(
                                              child: Text(
                                                'Natural Bare Face (Belum ada layer makeup aktif)',
                                                style: TextStyle(
                                                    color: Colors.grey,
                                                    fontSize: 12),
                                              ),
                                            ),
                                          )
                                        else
                                          ...usedItems.map((item) {
                                            final prod =
                                                item['product'] as JsonMap;
                                            final Color swatchColor = Color(
                                                int.parse(item['color']
                                                    .toString()
                                                    .replaceFirst(
                                                        '#', '0xFF')));

                                            return Container(
                                              margin: const EdgeInsets.only(
                                                  bottom: 8),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 8),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFFF8FA),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                    color: const Color(
                                                        0xFFFCE4EC)),
                                              ),
                                              child: Row(
                                                children: [
                                                  Container(
                                                    width: 28,
                                                    height: 28,
                                                    decoration: BoxDecoration(
                                                      color: swatchColor,
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                          color: Colors.black12,
                                                          width: 1.5),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Row(
                                                          children: [
                                                            Text(
                                                              item['category']
                                                                  .toString()
                                                                  .toUpperCase(),
                                                              style:
                                                                  const TextStyle(
                                                                fontSize: 9.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                                color: Color(
                                                                    0xFFE91E63),
                                                              ),
                                                            ),
                                                            Expanded(
                                                              child: Text(
                                                                ' • ${item['shade_name']} (${item['pattern_label']})',
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style:
                                                                    const TextStyle(
                                                                  fontSize: 9.5,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                  color: Color(
                                                                      0xFF7A5C61),
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        const SizedBox(
                                                            height: 2),
                                                        Text(
                                                          '${prod['brand']} — ${prod['product_name']}',
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 11.5,
                                                            fontWeight:
                                                                FontWeight.bold,
                                                            color: Color(
                                                                0xFF4A2333),
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    _formatRupiah(
                                                        prod['price']),
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: Color(0xFF4A2333),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          }),
                                        if (usedItems.isNotEmpty) ...[
                                          const Divider(
                                              height: 20,
                                              color: Color(0xFFF8BBD0)),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              const Text(
                                                'Estimasi Total Produk',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFF7A5C61),
                                                ),
                                              ),
                                              Text(
                                                _formatRupiah(
                                                    totalEstimatedPrice),
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w900,
                                                  color: Color(0xFFE91E63),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.fromLTRB(
                          18,
                          10,
                          18,
                          MediaQuery.of(modalContext).padding.bottom + 14,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 10,
                              offset: const Offset(0, -3),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (usedItems.isNotEmpty) ...[
                              Row(
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFF4A2333),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 11),
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(14)),
                                      ),
                                      onPressed: () {
                                        Navigator.pop(modalContext);
                                        _showPublishToCommunityDialog(
                                          postType: 'report_card',
                                          capturedImageBytes:
                                              capturedImageBytes,
                                        );
                                      },
                                      icon: const Icon(
                                          Icons.receipt_long_rounded,
                                          size: 17,
                                          color: Colors.amberAccent),
                                      label: const Text(
                                        'Share Report Card',
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 11.5),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    flex: 2,
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor:
                                            const Color(0xFFE91E63),
                                        side: const BorderSide(
                                            color: Color(0xFFE91E63),
                                            width: 1.3),
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 11),
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(14)),
                                      ),
                                      onPressed: () {
                                        Navigator.pop(modalContext);
                                        _showPublishToCommunityDialog(
                                          postType: 'preset',
                                          capturedImageBytes:
                                              capturedImageBytes,
                                        );
                                      },
                                      icon: const Icon(Icons.palette_outlined,
                                          size: 16),
                                      label: const Text(
                                        'Preset Saja',
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 11.5),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                            ],
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFF4A2333),
                                      side: const BorderSide(
                                          color: Color(0xFF4A2333), width: 1.4),
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 11),
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14)),
                                    ),
                                    onPressed: isDownloadingPdf
                                        ? null
                                        : () async {
                                            setModalState(
                                                () => isDownloadingPdf = true);
                                            final String? resultPath =
                                                await _downloadReportCardAsPdf();
                                            if (modalContext.mounted) {
                                              setModalState(() =>
                                                  isDownloadingPdf = false);
                                              if (resultPath != null) {
                                                final fileName =
                                                    resultPath.split('/').last;
                                                showInsideModalBanner(
                                                  'PDF berhasil disimpan: $fileName',
                                                  filePath: resultPath,
                                                );
                                              } else {
                                                showInsideModalBanner(
                                                  'Gagal menyimpan file PDF Report Card',
                                                  isError: true,
                                                );
                                              }
                                            }
                                          },
                                    icon: isDownloadingPdf
                                        ? const SizedBox(
                                            width: 15,
                                            height: 15,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Color(0xFF4A2333)),
                                          )
                                        : const Icon(
                                            Icons.picture_as_pdf_rounded,
                                            size: 17),
                                    label: Text(
                                      isDownloadingPdf
                                          ? 'Menyimpan...'
                                          : 'Download PDF',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFE91E63),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 11),
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14)),
                                    ),
                                    onPressed: isSharing
                                        ? null
                                        : () async {
                                            setModalState(
                                                () => isSharing = true);
                                            await _shareReportCardImage(
                                              displayTone,
                                              usedItems,
                                              totalEstimatedPrice,
                                              onStatusBanner: (msg) =>
                                                  showInsideModalBanner(msg),
                                            );
                                            if (modalContext.mounted) {
                                              setModalState(
                                                  () => isSharing = false);
                                            }
                                          },
                                    icon: isSharing
                                        ? const SizedBox(
                                            width: 15,
                                            height: 15,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white),
                                          )
                                        : const Icon(Icons.share_rounded,
                                            size: 17),
                                    label: Text(
                                      isSharing
                                          ? 'Menyiapkan...'
                                          : 'Share Eksternal',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    top: modalBannerMessage != null ? 58 : -90,
                    left: 16,
                    right: 16,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 200),
                      opacity: modalBannerMessage != null ? 1.0 : 0.0,
                      child: Material(
                        elevation: 8,
                        borderRadius: BorderRadius.circular(14),
                        color: isBannerError
                            ? Colors.red.shade800
                            : const Color(0xFF4A2333),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 11),
                          child: Row(
                            children: [
                              Icon(
                                isBannerError
                                    ? Icons.error_outline_rounded
                                    : Icons.check_circle_rounded,
                                color: isBannerError
                                    ? Colors.white
                                    : Colors.greenAccent,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  modalBannerMessage ?? '',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (savedPdfPath != null)
                                TextButton(
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () async {
                                    try {
                                      await launchUrl(
                                        Uri.file(savedPdfPath!),
                                        mode: LaunchMode.externalApplication,
                                      );
                                    } catch (_) {}
                                  },
                                  child: const Text(
                                    'Buka',
                                    style: TextStyle(
                                      color: Colors.amberAccent,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              const SizedBox(width: 4),
                              GestureDetector(
                                onTap: () => setModalState(
                                    () => modalBannerMessage = null),
                                child: const Icon(Icons.close_rounded,
                                    color: Colors.white70, size: 17),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      _recalibrateSdkViewportAndMakeup();
    });
  }

  Future<String?> _downloadReportCardAsPdf() async {
    try {
      final boundary = _reportCardKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return null;

      final ui.Image image = await boundary.toImage(pixelRatio: 2.5);
      final int imgWidth = image.width;
      final int imgHeight = image.height;

      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(recorder);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, imgWidth.toDouble(), imgHeight.toDouble()),
        Paint()..color = Colors.white,
      );
      canvas.drawImage(image, Offset.zero, Paint());
      final ui.Image flattenedImage =
          await recorder.endRecording().toImage(imgWidth, imgHeight);

      final ByteData? rgbaData =
          await flattenedImage.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (rgbaData == null) return null;

      final Uint8List rgbaBytes = rgbaData.buffer.asUint8List();
      final Uint8List rgbBytes = Uint8List(imgWidth * imgHeight * 3);
      int srcIdx = 0;
      int dstIdx = 0;
      while (srcIdx < rgbaBytes.length) {
        rgbBytes[dstIdx++] = rgbaBytes[srcIdx];
        rgbBytes[dstIdx++] = rgbaBytes[srcIdx + 1];
        rgbBytes[dstIdx++] = rgbaBytes[srcIdx + 2];
        srcIdx += 4;
      }

      final List<int> compressedRgb = zlib.encode(rgbBytes);
      final Uint8List pdfBytes = _buildSinglePagePdfFromRgb(
        rgbCompressedBytes: Uint8List.fromList(compressedRgb),
        pixelWidth: imgWidth,
        pixelHeight: imgHeight,
      );

      final String timestamp =
          DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final String fileName = 'ToneMatch_ReportCard_$timestamp.pdf';

      File? savedFile;
      if (Platform.isAndroid) {
        final Directory downloadDir = Directory('/storage/emulated/0/Download');
        if (await downloadDir.exists()) {
          try {
            final candidate = File('${downloadDir.path}/$fileName');
            await candidate.writeAsBytes(pdfBytes, flush: true);
            savedFile = candidate;
          } catch (_) {}
        }
      }

      savedFile ??= await File('${Directory.systemTemp.path}/$fileName')
          .writeAsBytes(pdfBytes, flush: true);
      return savedFile.path;
    } catch (e) {
      debugPrint('Gagal membuat PDF Report Card: $e');
      return null;
    }
  }

  Uint8List _buildSinglePagePdfFromRgb({
    required Uint8List rgbCompressedBytes,
    required int pixelWidth,
    required int pixelHeight,
  }) {
    const double pageWidth = 420.0;
    final double pageHeight = (pixelHeight / pixelWidth) * pageWidth;

    final List<int> buffer = <int>[];
    final List<int> offsets = <int>[0];

    void writeStr(String s) {
      buffer.addAll(latin1.encode(s));
    }

    writeStr('%PDF-1.4\n');

    offsets.add(buffer.length);
    writeStr('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');

    offsets.add(buffer.length);
    writeStr('2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n');

    offsets.add(buffer.length);
    writeStr(
      '3 0 obj\n<< /Type /Page /Parent 2 0 R '
      '/MediaBox [0 0 ${pageWidth.toStringAsFixed(2)} ${pageHeight.toStringAsFixed(2)}] '
      '/Resources << /XObject << /Im1 4 0 R >> >> '
      '/Contents 5 0 R >>\nendobj\n',
    );

    offsets.add(buffer.length);
    writeStr(
      '4 0 obj\n<< /Type /XObject /Subtype /Image '
      '/Width $pixelWidth /Height $pixelHeight '
      '/ColorSpace /DeviceRGB /BitsPerComponent 8 '
      '/Filter /FlateDecode /Length ${rgbCompressedBytes.length} >>\nstream\n',
    );
    buffer.addAll(rgbCompressedBytes);
    writeStr('\nendstream\nendobj\n');

    final String contentCmd =
        'q ${pageWidth.toStringAsFixed(2)} 0 0 ${pageHeight.toStringAsFixed(2)} 0 0 cm /Im1 Do Q\n';
    final Uint8List contentBytes =
        Uint8List.fromList(latin1.encode(contentCmd));
    offsets.add(buffer.length);
    writeStr('5 0 obj\n<< /Length ${contentBytes.length} >>\nstream\n');
    buffer.addAll(contentBytes);
    writeStr('endstream\nendobj\n');

    final int xrefStart = buffer.length;
    writeStr('xref\n0 ${offsets.length}\n');
    writeStr('0000000000 65535 f \n');
    for (int i = 1; i < offsets.length; i++) {
      writeStr('${offsets[i].toString().padLeft(10, '0')} 00000 n \n');
    }

    writeStr(
      'trailer\n<< /Size ${offsets.length} /Root 1 0 R >>\n'
      'startxref\n$xrefStart\n%%EOF\n',
    );

    return Uint8List.fromList(buffer);
  }

  String _buildShareSummaryText(
      String displayTone, List<JsonMap> usedItems, double totalEstimatedPrice) {
    final buffer = StringBuffer();
    buffer.writeln('✨ ToneMatch Virtual Try-On Report Card ✨');
    buffer.writeln('Skin Tone: $displayTone');
    if (usedItems.isEmpty) {
      buffer.writeln('Look: Natural Bare Face');
    } else {
      buffer.writeln('\nMakeup Breakdown:');
      for (var item in usedItems) {
        final prod = item['product'] as JsonMap;
        buffer.writeln(
          '• ${item['category'].toString().toUpperCase()}: ${item['shade_name']} (${item['pattern_label']}) — ${prod['brand']} ${prod['product_name']} (${_formatRupiah(prod['price'])})',
        );
      }
      buffer.writeln(
          '\nEstimasi Total: ${_formatRupiah(totalEstimatedPrice)}');
    }
    buffer.write('\nDicoba langsung via ToneMatch AR Virtual Try-On 💄');
    return buffer.toString();
  }

  Future<void> _shareReportCardImage(
    String displayTone,
    List<JsonMap> usedItems,
    double totalEstimatedPrice, {
    void Function(String msg)? onStatusBanner,
  }) async {
    final String summaryText =
        _buildShareSummaryText(displayTone, usedItems, totalEstimatedPrice);
    try {
      final boundary = _reportCardKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary != null) {
        final ui.Image image = await boundary.toImage(pixelRatio: 2.5);
        final ByteData? byteData =
            await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final Uint8List pngBytes = byteData.buffer.asUint8List();
          final String fileName =
              'tonematch_report_${DateTime.now().millisecondsSinceEpoch}.png';
          final File tempFile = File('${Directory.systemTemp.path}/$fileName');
          await tempFile.writeAsBytes(pngBytes);

          const MethodChannel shareChannel = MethodChannel('tonematch/share');
          try {
            await shareChannel.invokeMethod('shareFile', {
              'path': tempFile.path,
              'text': summaryText,
              'mimeType': 'image/png',
            });
            return;
          } catch (_) {
            await _fallbackShareWithSavedFile(tempFile.path, summaryText,
                onStatusBanner: onStatusBanner);
            return;
          }
        }
      }
    } catch (e) {
      debugPrint('Gagal merender Report Card PNG: $e');
    }

    await _fallbackShareWithSavedFile(null, summaryText,
        onStatusBanner: onStatusBanner);
  }

  Future<void> _fallbackShareWithSavedFile(
    String? savedPath,
    String summaryText, {
    void Function(String msg)? onStatusBanner,
  }) async {
    await Clipboard.setData(ClipboardData(text: summaryText));
    if (onStatusBanner != null) {
      onStatusBanner(
        savedPath != null
            ? 'Report Card siap & ringkasan disalin! Membuka opsi bagikan...'
            : 'Ringkasan Report Card disalin! Membuka opsi bagikan...',
      );
    }

    final waUri =
        Uri.parse('https://wa.me/?text=${Uri.encodeComponent(summaryText)}');
    try {
      await launchUrl(waUri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  void _showAllActiveProducts() {
    final List<JsonMap> activeItems = [];

    _activeMakeupStates.forEach((cat, color) {
      if (color != null) {
        JsonMap prod = _findProductMatchFor(cat, color);
        activeItems.add({
          'category': cat,
          'color': color,
          'shade_name': _getCurrentShadeName(cat, color),
          'product': prod,
        });
      }
    });

    if (activeItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada layer makeup yang diterapkan.')),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Container(
              padding: EdgeInsets.only(
                top: 20,
                left: 20,
                right: 20,
                bottom: MediaQuery.of(modalContext).padding.bottom + 20,
              ),
              height: MediaQuery.of(context).size.height * 0.65,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Makeup yang Digunakan',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF4A2333)),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Navigator.pop(modalContext);
                          _captureTryOnAndShowReportCard();
                        },
                        icon: const Icon(Icons.receipt_long_rounded,
                            size: 16, color: Color(0xFFE91E63)),
                        label: const Text(
                          'Report Card',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFE91E63)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: activeItems.length,
                      itemBuilder: (context, idx) {
                        final item = activeItems[idx];
                        final prod = item['product'];
                        final String catKey = item['category'].toString();
                        final String catName = catKey.toUpperCase();
                        final Color shadeColor = Color(
                            int.parse(item['color'].replaceFirst('#', '0xFF')));

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF5F8),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFF8BBD0)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: shadeColor,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.black12),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$catName • ${item['shade_name']}',
                                      style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFFE91E63)),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      prod['product_name'].toString(),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12.5,
                                          color: Color(0xFF4A2333)),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      '${prod['brand']} • ${_formatRupiah(prod['price'])}',
                                      style: const TextStyle(
                                          fontSize: 11, color: Colors.black54),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close_rounded,
                                    color: Colors.redAccent, size: 20),
                                onPressed: () {
                                  setModalState(
                                      () => activeItems.removeAt(idx));
                                  _clearSpecificCategory(catKey);
                                  if (activeItems.isEmpty) {
                                    Navigator.pop(modalContext);
                                  }
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.shopping_bag_outlined,
                                    color: Color(0xFFE91E63), size: 20),
                                onPressed: () => _launchMarketplace(
                                    'shopee',
                                    prod['product_name'].toString(),
                                    prod['brand'].toString()),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showMatchedProductDetail() {
    final JsonMap prod = _matchedProduct ??
        _getFallbackProductForCategory(_selectedCategory,
            _getCurrentShadeName(_selectedCategory, _selectedColor));
    final imageUrl = prod['image_url'];
    final String shadeName =
        _getCurrentShadeName(_selectedCategory, _selectedColor);
    final String productName =
        (prod['product_name'] ?? 'Makeup Item').toString();
    final String brand = (prod['brand'] ?? 'Brand Kosmetik').toString();
    final String price = _formatRupiah(prod['price'] ?? 0);
    final String undertone = (prod['undertone'] ??
            (_isFreeExperiment
                ? _experimentMode.toUpperCase()
                : widget.undertone))
        .toString()
        .toUpperCase();
    final bool isSaved = prod['is_saved'] == true;
    final String activeHex =
        _activeMakeupStates[_selectedCategory] ?? _selectedColor ?? '#E05A47';
    final Color shadeColorObj =
        Color(int.parse(activeHex.replaceFirst('#', '0xFF')));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalContext) {
        return Padding(
          padding: EdgeInsets.only(
            top: 20,
            left: 24,
            right: 24,
            bottom: MediaQuery.of(modalContext).viewInsets.bottom +
                MediaQuery.of(modalContext).padding.bottom +
                24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: imageUrl != null && imageUrl.toString().isNotEmpty
                          ? Image.network(
                              imageUrl.toString(),
                              width: 72,
                              height: 72,
                              fit: BoxFit.cover,
                              errorBuilder: (c, e, s) => Container(
                                width: 72,
                                height: 72,
                                color: Colors.pink.shade50,
                                child: const Icon(Icons.brush,
                                    size: 32, color: Color(0xFFE91E63)),
                              ),
                            )
                          : Container(
                              width: 72,
                              height: 72,
                              color: Colors.pink.shade50,
                              child: const Icon(Icons.brush,
                                  size: 32, color: Color(0xFFE91E63)),
                            ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            brand,
                            style: const TextStyle(
                              color: Color(0xFFE91E63),
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            productName,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF4A2333),
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            price,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF4A2333),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF0F5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                                color: shadeColorObj, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Shade: $shadeName',
                            style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF4A2333)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFCE4EC),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        undertone,
                        style: const TextStyle(
                            color: Color(0xFFE91E63),
                            fontWeight: FontWeight.bold,
                            fontSize: 11),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFEE4D2D),
                          side: const BorderSide(color: Color(0xFFEE4D2D)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () =>
                            _launchMarketplace('shopee', productName, brand),
                        icon: const Icon(Icons.shopping_bag_outlined, size: 17),
                        label: const Text('Shopee',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF03AC0E),
                          side: const BorderSide(color: Color(0xFF03AC0E)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () =>
                            _launchMarketplace('tokopedia', productName, brand),
                        icon: const Icon(Icons.storefront_outlined, size: 17),
                        label: const Text('Tokopedia',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE91E63),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 46),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    Navigator.pop(modalContext);
                    _toggleSaveProduct(
                        (prod['product_id'] ?? 'fallback_id').toString(),
                        isSaved);
                  },
                  icon: Icon(isSaved ? Icons.favorite : Icons.favorite_border,
                      size: 18),
                  label: Text(
                    isSaved ? 'Hapus dari Favorit' : 'Simpan ke Favorit',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _rgbToHex(int r, int g, int b) {
    return '#${r.toRadixString(16).padLeft(2, '0')}${g.toRadixString(16).padLeft(2, '0')}${b.toRadixString(16).padLeft(2, '0')}'
        .toUpperCase();
  }

  List<StringMap> _getPalettesForCategory(String category) {
    if (_isFreeExperiment && _experimentMode == 'custom') {
      final customHex = _rgbToHex(
          _customRed.toInt(), _customGreen.toInt(), _customBlue.toInt());
      return [
        {'name': 'Custom Mix', 'hex': customHex},
      ];
    }

    String effectiveTone = widget.undertone.toLowerCase();
    if (_isFreeExperiment) {
      if (_experimentMode == 'warm') effectiveTone = 'warm';
      if (_experimentMode == 'cool') effectiveTone = 'cool';
      if (_experimentMode == 'neutral') effectiveTone = 'neutral';
      if (_experimentMode == 'preset') effectiveTone = 'all_preset';
    }

    if (category == 'foundation') {
      if (effectiveTone == 'warm') {
        return [
          {'name': 'Warm Alabaster', 'hex': '#FBF0D9'},
          {'name': 'Warm Porcelain', 'hex': '#F7E1C6'},
          {'name': 'Warm Ivory', 'hex': '#F3D6B6'},
          {'name': 'Golden Beige', 'hex': '#E5B88B'},
          {'name': 'Honey Ochre', 'hex': '#D6A473'},
          {'name': 'Warm Tan', 'hex': '#B87D4B'},
        ];
      } else if (effectiveTone == 'cool') {
        return [
          {'name': 'Pearl Ivory', 'hex': '#FDF0EC'},
          {'name': 'Cool Alabaster', 'hex': '#FCE8E1'},
          {'name': 'Porcelain Rose', 'hex': '#F7DFD4'},
          {'name': 'Cool Vanilla', 'hex': '#ECC4B2'},
          {'name': 'Shell Beige', 'hex': '#E5B8A8'},
          {'name': 'Rose Cocoa', 'hex': '#A36B56'},
        ];
      } else {
        return [
          {'name': 'Cloud Ivory', 'hex': '#FCF0E6'},
          {'name': 'Pure Linen', 'hex': '#FAE3D4'},
          {'name': 'Natural Ivory', 'hex': '#F4D9C6'},
          {'name': 'Neutral Beige', 'hex': '#E2B89A'},
          {'name': 'Medium Sand', 'hex': '#CCA07C'},
          {'name': 'Rich Pecan', 'hex': '#996845'},
        ];
      }
    }

    if (category == 'eyeliner') {
      return [
        {'name': 'Jet Black', 'hex': '#1A1A1A'},
        {'name': 'Carbon Matte', 'hex': '#262626'},
        {'name': 'Espresso', 'hex': '#4A3525'},
        {'name': 'Cocoa Brown', 'hex': '#5C3A21'},
        {'name': 'Warm Taupe', 'hex': '#6E473B'},
        {'name': 'Burgundy', 'hex': '#5A1A32'},
        {'name': 'Midnight Navy', 'hex': '#1B2845'},
      ];
    }

    if (category == 'eyeshadow') {
      if (effectiveTone == 'warm') {
        return [
          {'name': 'Champagne Gold', 'hex': '#E5C39C'},
          {'name': 'Peach Shimmer', 'hex': '#E28B6B'},
          {'name': 'Copper Penny', 'hex': '#AD5D3B'},
          {'name': 'Cinnamon Spice', 'hex': '#B55239'},
          {'name': 'Dark Espresso', 'hex': '#542A1C'},
        ];
      } else if (effectiveTone == 'cool') {
        return [
          {'name': 'Icy Pink', 'hex': '#E8B4C8'},
          {'name': 'Rose Quartz', 'hex': '#D48BA8'},
          {'name': 'Amethyst', 'hex': '#8E44AD'},
          {'name': 'Ocean Twilight', 'hex': '#3E4E6C'},
          {'name': 'Midnight Berry', 'hex': '#3D1430'},
        ];
      } else {
        return [
          {'name': 'Soft Cashmere', 'hex': '#D8B4A0'},
          {'name': 'Taupe Silk', 'hex': '#A66F65'},
          {'name': 'Rosewood', 'hex': '#A84A5C'},
          {'name': 'Choco Latte', 'hex': '#8D4E3F'},
          {'name': 'Dark Truffle', 'hex': '#47302B'},
        ];
      }
    }

    if (category == 'blush') {
      if (effectiveTone == 'warm') {
        return [
          {'name': 'Apricot Nectar', 'hex': '#F48B72'},
          {'name': 'Peach Coral', 'hex': '#E05A47'},
          {'name': 'Coral Reef', 'hex': '#EA6A57'},
          {'name': 'Sunlit Terracotta', 'hex': '#D96B43'},
          {'name': 'Spiced Chai', 'hex': '#A84A38'},
        ];
      } else if (effectiveTone == 'cool') {
        return [
          {'name': 'Baby Doll Pink', 'hex': '#F285A2'},
          {'name': 'Icy Petals', 'hex': '#F08CAE'},
          {'name': 'Mauve Pink', 'hex': '#C85A7C'},
          {'name': 'Fuchsia Flush', 'hex': '#D81B60'},
          {'name': 'Plum Sorbet', 'hex': '#A83B5E'},
        ];
      } else {
        return [
          {'name': 'Cashmere Pink', 'hex': '#E89296'},
          {'name': 'Blushing Nude', 'hex': '#D97E82'},
          {'name': 'Dusty Rose', 'hex': '#C05C67'},
          {'name': 'Classic Nude', 'hex': '#B56B60'},
          {'name': 'Desert Rose', 'hex': '#964B54'},
        ];
      }
    }

    if (effectiveTone == 'warm') {
      return [
        {'name': 'Peachy Nude', 'hex': '#F27961'},
        {'name': 'Peach Coral', 'hex': '#E05A47'},
        {'name': 'Papaya Punch', 'hex': '#E8523A'},
        {'name': 'Caramel Latte', 'hex': '#B86A50'},
        {'name': 'Terracotta', 'hex': '#B83B2A'},
        {'name': 'Chili Pepper', 'hex': '#8C1D18'},
      ];
    } else if (effectiveTone == 'cool') {
      return [
        {'name': 'Cherry Blossom', 'hex': '#E35D82'},
        {'name': 'Rosy Pink', 'hex': '#D94E78'},
        {'name': 'Mauve Pink', 'hex': '#C85A7C'},
        {'name': 'Berry Rose', 'hex': '#B4002E'},
        {'name': 'Plum Velvet', 'hex': '#8E2457'},
        {'name': 'Vampy Maroon', 'hex': '#590822'},
      ];
    } else {
      return [
        {'name': 'Blush Petal', 'hex': '#C86D73'},
        {'name': 'Dusty Rose', 'hex': '#C05C67'},
        {'name': 'Classic Nude', 'hex': '#B56B60'},
        {'name': 'Soft Mauve', 'hex': '#A84A5C'},
        {'name': 'Rosewood', 'hex': '#8F2D38'},
        {'name': 'Brick Velvet', 'hex': '#73242B'},
      ];
    }
  }

  Future<void> _initCameraPermissionAndWebView() async {
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (mounted) {
        setState(() {
          _isPermissionGranted = false;
          _isEngineLoading = false;
        });
      }
      return;
    }

    setState(() => _isPermissionGranted = true);

    const PlatformWebViewControllerCreationParams params =
        PlatformWebViewControllerCreationParams();
    final WebViewController controller =
        WebViewController.fromPlatformCreationParams(params);

    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel(
        'ToneMatchChannel',
        onMessageReceived: (JavaScriptMessage message) {
          final msg = message.message;
          if (msg == 'READY') {
            if (mounted) {
              setState(() => _isEngineLoading = false);
            }
            if (_activeMakeupStates.values.any((e) => e != null)) {
              _syncLayersToSdk();
            } else {
              _controller?.runJavaScript(
                  "if(window.clearToneMatchMakeup) window.clearToneMatchMakeup();");
            }
          } else if (msg == 'UPLOAD_OK') {
            if (mounted) {
              setState(() {
                _isValidatingUpload = false;
                _isUploadedImageMode = true;
                _isMirrorLocked = false;
              });
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  backgroundColor: Color(0xFF4A2333),
                  content: Text(
                      'Wajah tervalidasi! Silakan aplikasikan makeup pada foto Anda ✨'),
                ),
              );
            }
            Future.delayed(const Duration(milliseconds: 250), () {
              if (mounted) _syncLayersToSdk();
            });
          } else if (msg.startsWith('UPLOAD_FAIL:')) {
            final reason = msg.substring('UPLOAD_FAIL:'.length);
            if (mounted) {
              setState(() => _isValidatingUpload = false);
              _showUploadRuleViolationDialog(
                title: 'Foto Tidak Memenuhi Aturan',
                reason: reason,
              );
            }
          } else if (msg.startsWith('SNAPSHOT:')) {
            try {
              final dataUrl = msg.substring('SNAPSHOT:'.length);
              final commaIdx = dataUrl.indexOf(',');
              if (commaIdx != -1) {
                final b64 = dataUrl.substring(commaIdx + 1);
                final bytes = base64Decode(b64);
                if (bytes.length > 1000) {
                  _openReportCardModal(bytes);
                  return;
                }
              }
            } catch (e) {
              debugPrint('Gagal decode snapshot image: $e');
            }
            _openReportCardModal(null);
          } else if (msg.startsWith('PATTERNS:')) {
            try {
              final rawJson = msg.substring('PATTERNS:'.length);
              final decoded = json.decode(rawJson) as JsonMap;
              if (mounted) {
                setState(() {
                  decoded.forEach((catKey, listVal) {
                    if (listVal is List) {
                      final normalizedCat =
                          catKey == 'eyeline' ? 'eyeliner' : catKey;
                      if (_sdkPatternsByCategory.containsKey(normalizedCat)) {
                        _sdkPatternsByCategory[normalizedCat] =
                            listVal.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final item = entry.value;
                          if (item is Map) {
                            final rawImg = (item['image'] ??
                                    item['src'] ??
                                    item['url'] ??
                                    item['path'] ??
                                    '')
                                .toString();
                            String? fullImgUrl;
                            if (rawImg.isNotEmpty) {
                              fullImgUrl = rawImg.startsWith('http')
                                  ? rawImg
                                  : '$_sdkBaseUrl${rawImg.replaceFirst(RegExp(r'^/+'), '')}';
                            }
                            return <String, dynamic>{
                              'index': idx,
                              'id': item['id'] ?? idx,
                              'label': (item['name'] ??
                                      item['label'] ??
                                      'Pattern ${idx + 1}')
                                  .toString(),
                              'image': fullImgUrl,
                            };
                          } else {
                            final strVal = item.toString();
                            String? fullImgUrl;
                            if (strVal.contains('.png') ||
                                strVal.contains('.jpg') ||
                                strVal.contains('.webp')) {
                              fullImgUrl = strVal.startsWith('http')
                                  ? strVal
                                  : '${_sdkBaseUrl}assets/patterns/$catKey/$strVal';
                            }
                            return <String, dynamic>{
                              'index': idx,
                              'id': idx,
                              'label': 'Pattern ${idx + 1}',
                              'image': fullImgUrl,
                            };
                          }
                        }).toList();
                      }
                    }
                  });
                });
              }
            } catch (e) {
              debugPrint('Gagal parsing patterns.json dari SDK: $e');
            }
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (String url) async {
            await _injectWebGLPreserveBufferHook();
          },
          onPageFinished: (String url) async {
            await _injectWebGLPreserveBufferHook();
            await _injectCleanMirrorAndBridge();
          },
        ),
      );

    if (controller.platform is AndroidWebViewController) {
      final AndroidWebViewController androidController =
          controller.platform as AndroidWebViewController;
      await androidController.setMediaPlaybackRequiresUserGesture(false);
      await androidController.setOnPlatformPermissionRequest(
        (PlatformWebViewPermissionRequest request) {
          request.grant();
        },
      );
    }

    _controller = controller;
    _controller!.loadRequest(Uri.parse(_sdkBaseUrl));
  }

  Future<void> _injectWebGLPreserveBufferHook() async {
    if (_controller == null) return;
    const String hookJs = '''
      (function() {
        if (window.__webglHookInstalled) return;
        window.__webglHookInstalled = true;
        var origGetContext = HTMLCanvasElement.prototype.getContext;
        HTMLCanvasElement.prototype.getContext = function(type, attrs) {
          if (type === 'webgl' || type === 'webgl2' || type === 'experimental-webgl') {
            attrs = Object.assign({}, attrs || {}, { preserveDrawingBuffer: true });
          }
          return origGetContext.call(this, type, attrs);
        };
      })();
    ''';
    try {
      await _controller!.runJavaScript(hookJs);
    } catch (_) {}
  }

  Future<void> _injectCleanMirrorAndBridge() async {
    if (_controller == null) return;

    const String jsScript = '''
      (function() {
        window.__isCameraMirrored = true;
        window.__isUploadedMode = false;

        var style = document.createElement('style');
        style.id = 'tonematch-mirror-style';
        style.innerHTML = `
          header, footer { display: none !important; }
          body, html {
            background: #000 !important;
            overflow: hidden !important;
            margin: 0 !important;
            padding: 0 !important;
            width: 100vw !important;
            height: 100vh !important;
          }
          body > div > div > div:last-child {
            position: fixed !important;
            left: -9999px !important;
            opacity: 0 !important;
            pointer-events: none !important;
          }
          section {
            position: fixed !important;
            top: 0 !important;
            left: 0 !important;
            width: 100vw !important;
            height: 100vh !important;
            margin: 0 !important;
            padding: 0 !important;
            border: none !important;
            z-index: 1 !important;
            transform: none !important;
          }
          video, canvas {
            position: fixed !important;
            top: 0 !important;
            left: 0 !important;
            width: 100vw !important;
            height: 100vh !important;
            object-fit: cover !important;
            margin: 0 !important;
            padding: 0 !important;
            border: none !important;
            border-radius: 0 !important;
            z-index: 1 !important;
            transform: scaleX(-1) !important;
            -webkit-transform: scaleX(-1) !important;
          }
        `;
        document.head.appendChild(style);

        fetch('assets/patterns/patterns.json')
          .then(function(res) { return res.json(); })
          .then(function(data) {
            if (window.ToneMatchChannel) {
              window.ToneMatchChannel.postMessage('PATTERNS:' + JSON.stringify(data));
            }
          })
          .catch(function(err) {});

        function drawImageCoverAligned(ctx, img, targetW, targetH) {
          var srcW = img.videoWidth || img.width || targetW;
          var srcH = img.videoHeight || img.height || targetH;
          if (!srcW || !srcH) return;

          var imgRatio = srcW / srcH;
          var targetRatio = targetW / targetH;
          var sx = 0, sy = 0, sWidth = srcW, sHeight = srcH;

          if (imgRatio > targetRatio) {
            sWidth = srcH * targetRatio;
            sx = (srcW - sWidth) / 2;
          } else if (imgRatio < targetRatio) {
            sHeight = srcW / targetRatio;
            sy = (srcH - sHeight) / 2;
          }
          ctx.drawImage(img, sx, sy, sWidth, sHeight, 0, 0, targetW, targetH);
        }

        window.validateAndApplyUploadedImage = function(dataUrl) {
          var img = new Image();
          img.crossOrigin = 'anonymous';
          img.onload = async function() {
            try {
              var videos = document.querySelectorAll('video');
              var targetW = 720;
              var targetH = 1280;
              if (videos.length > 0 && videos[0].videoWidth > 0 && videos[0].videoHeight > 0) {
                targetW = videos[0].videoWidth;
                targetH = videos[0].videoHeight;
              } else {
                var aspect = window.innerHeight / Math.max(1, window.innerWidth);
                targetW = 720;
                targetH = Math.round(720 * aspect);
              }

              var loopCanvas = document.getElementById('tonematch-uploaded-source-canvas');
              if (!loopCanvas) {
                loopCanvas = document.createElement('canvas');
                loopCanvas.id = 'tonematch-uploaded-source-canvas';
                loopCanvas.style.display = 'none';
                document.body.appendChild(loopCanvas);
              }
              loopCanvas.width = targetW;
              loopCanvas.height = targetH;
              var lctx = loopCanvas.getContext('2d');
              lctx.clearRect(0, 0, targetW, targetH);
              drawImageCoverAligned(lctx, img, targetW, targetH);

              window.__uploadedImageObj = img;
              window.__uploadedTargetW = targetW;
              window.__uploadedTargetH = targetH;
              window.__isUploadedMode = true;
              window.__isCameraMirrored = false;

              if (window.__uploadLoopTimer) clearInterval(window.__uploadLoopTimer);
              window.__uploadLoopTimer = setInterval(function() {
                if (window.__isUploadedMode && window.__uploadedImageObj) {
                  lctx.clearRect(0, 0, targetW, targetH);
                  drawImageCoverAligned(lctx, window.__uploadedImageObj, targetW, targetH);
                }
              }, 80);

              if (videos.length > 0 && loopCanvas.captureStream) {
                var stream = loopCanvas.captureStream(24);
                for (var v = 0; v < videos.length; v++) {
                  if (!videos[v].__origSrcObject && videos[v].srcObject) {
                    videos[v].__origSrcObject = videos[v].srcObject;
                  }
                  videos[v].srcObject = stream;
                  videos[v].play().catch(function(){});
                }
              }

              window.applyCameraOrientation();
              if (window.ToneMatchChannel) {
                window.ToneMatchChannel.postMessage('UPLOAD_OK');
              }
            } catch (err) {
              if (window.ToneMatchChannel) {
                window.ToneMatchChannel.postMessage('UPLOAD_FAIL:Gagal memproses deteksi wajah pada foto ini.');
              }
            }
          };
          img.onerror = function() {
            if (window.ToneMatchChannel) {
              window.ToneMatchChannel.postMessage('UPLOAD_FAIL:Format gambar tidak didukung atau file rusak.');
            }
          };
          img.src = dataUrl;
        };

        window.restoreLiveCameraMode = async function() {
          window.__isUploadedMode = false;
          window.__isCameraMirrored = true;
          if (window.__uploadLoopTimer) {
            clearInterval(window.__uploadLoopTimer);
            window.__uploadLoopTimer = null;
          }

          var videos = document.querySelectorAll('video');
          for (var v = 0; v < videos.length; v++) {
            var vid = videos[v];
            var restored = false;

            if (vid.__origSrcObject) {
              var tracks = vid.__origSrcObject.getTracks ? vid.__origSrcObject.getTracks() : [];
              var hasLiveTrack = tracks.some(function(t) { return t.readyState === 'live'; });
              if (hasLiveTrack) {
                vid.srcObject = vid.__origSrcObject;
                try { await vid.play(); } catch (e) {}
                restored = true;
              }
            }

            if (!restored && navigator.mediaDevices && navigator.mediaDevices.getUserMedia) {
              try {
                var freshStream = await navigator.mediaDevices.getUserMedia({
                  video: { facingMode: 'user' },
                  audio: false
                });
                vid.__origSrcObject = freshStream;
                vid.srcObject = freshStream;
                await vid.play();
              } catch (camErr) {}
            }
          }
          window.applyCameraOrientation();
        };

        window.onAppBackgrounded = function() {
          if (window.__uploadLoopTimer) {
            clearInterval(window.__uploadLoopTimer);
            window.__uploadLoopTimer = null;
          }
        };

        window.onAppResumed = async function() {
          if (window.__isUploadedMode && window.__uploadedImageObj) {
            var loopCanvas = document.getElementById('tonematch-uploaded-source-canvas');
            if (loopCanvas) {
              var lctx = loopCanvas.getContext('2d');
              var tw = window.__uploadedTargetW || loopCanvas.width;
              var th = window.__uploadedTargetH || loopCanvas.height;
              if (window.__uploadLoopTimer) clearInterval(window.__uploadLoopTimer);
              window.__uploadLoopTimer = setInterval(function() {
                if (window.__isUploadedMode && window.__uploadedImageObj) {
                  lctx.clearRect(0, 0, tw, th);
                  drawImageCoverAligned(lctx, window.__uploadedImageObj, tw, th);
                }
              }, 80);
            }
          } else {
            await window.restoreLiveCameraMode();
          }
          window.applyCameraOrientation();
        };

        window.cleanupToneMatchEngine = function() {
          if (window.__uploadLoopTimer) {
            clearInterval(window.__uploadLoopTimer);
            window.__uploadLoopTimer = null;
          }
        };

        window.captureTryOnSnapshot = function() {
          requestAnimationFrame(function() {
            setTimeout(function() {
              try {
                var videos = Array.prototype.slice.call(document.querySelectorAll('video'));
                var canvases = Array.prototype.slice.call(document.querySelectorAll('canvas'));

                var activeVideo = null;
                for (var i = 0; i < videos.length; i++) {
                  if (videos[i].readyState >= 2 && videos[i].videoWidth > 0) {
                    activeVideo = videos[i];
                    break;
                  }
                }

                var validCanvases = canvases.filter(function(c) {
                  if (c.id === 'tonematch-uploaded-source-canvas') return false;
                  var rect = c.getBoundingClientRect();
                  var style = window.getComputedStyle(c);
                  return c.width > 0 && c.height > 0 && style.display !== 'none' && style.visibility !== 'hidden' && rect.width > 0;
                });

                validCanvases.sort(function(a, b) {
                  var za = parseInt(window.getComputedStyle(a).zIndex || '0', 10) || 0;
                  var zb = parseInt(window.getComputedStyle(b).zIndex || '0', 10) || 0;
                  return za - zb;
                });

                var outW = 720;
                var outH = 864;

                var outCanvas = document.createElement('canvas');
                outCanvas.width = outW;
                outCanvas.height = outH;
                var ctx = outCanvas.getContext('2d');
                ctx.fillStyle = '#141013';
                ctx.fillRect(0, 0, outW, outH);

                ctx.save();
                if (window.__isCameraMirrored && !window.__isUploadedMode) {
                  ctx.translate(outW, 0);
                  ctx.scale(-1, 1);
                }

                if (window.__isUploadedMode && window.__uploadedImageObj) {
                  drawImageCoverAligned(ctx, window.__uploadedImageObj, outW, outH);
                } else if (activeVideo) {
                  drawImageCoverAligned(ctx, activeVideo, outW, outH);
                }

                for (var j = 0; j < validCanvases.length; j++) {
                  try {
                    drawImageCoverAligned(ctx, validCanvases[j], outW, outH);
                  } catch (e) {}
                }

                ctx.restore();

                var dataUrl = outCanvas.toDataURL('image/jpeg', 0.90);
                if (window.ToneMatchChannel) {
                  window.ToneMatchChannel.postMessage('SNAPSHOT:' + dataUrl);
                }
              } catch (err) {
                if (window.ToneMatchChannel) {
                  window.ToneMatchChannel.postMessage('SNAPSHOT:');
                }
              }
            }, 60);
          });
        };

        window.disableFaceReshape = function() {
          try {
            if (window.mk) {
              if (typeof window.mk.resetShape === 'function') window.mk.resetShape();
              if (typeof window.mk.resetReshape === 'function') window.mk.resetReshape();
              if (typeof window.mk.clearShape === 'function') window.mk.clearShape();
              if (typeof window.mk.setShape === 'function') window.mk.setShape({});
            }
          } catch (e) {}
        };

        window.applyCameraOrientation = function() {
          var shouldMirror = window.__isCameraMirrored && !window.__isUploadedMode;
          var scaleVal = shouldMirror ? 'scaleX(-1)' : 'scaleX(1)';
          var mediaEls = document.querySelectorAll('video, canvas');
          for (var i = 0; i < mediaEls.length; i++) {
            if (mediaEls[i].id === 'tonematch-uploaded-source-canvas') continue;
            mediaEls[i].style.setProperty('position', 'fixed', 'important');
            mediaEls[i].style.setProperty('top', '0', 'important');
            mediaEls[i].style.setProperty('left', '0', 'important');
            mediaEls[i].style.setProperty('width', '100vw', 'important');
            mediaEls[i].style.setProperty('height', '100vh', 'important');
            mediaEls[i].style.setProperty('transform', scaleVal, 'important');
            mediaEls[i].style.setProperty('-webkit-transform', scaleVal, 'important');
            mediaEls[i].style.setProperty('object-fit', 'cover', 'important');
          }
        };

        window.setCameraMirror = function(mirrored) {
          window.__isCameraMirrored = mirrored;
          window.applyCameraOrientation();
        };

        var observer = new MutationObserver(function() {
          window.applyCameraOrientation();
        });
        observer.observe(document.body, { childList: true, subtree: true });

        function selectSdkTab(category) {
          var target = category.trim().toLowerCase();
          var altTarget = target === 'eyeliner' ? 'eyeline' : target;
          var buttons = document.querySelectorAll('[role="tablist"] button, [role="tab"], button');
          for (var i = 0; i < buttons.length; i++) {
            var txt = (buttons[i].textContent || '').trim().toLowerCase();
            if (txt === target || txt === altTarget || (target === 'lipstick' && txt === 'lips') || txt.indexOf(target) !== -1 || txt.indexOf(altTarget) !== -1) {
              buttons[i].click();
              return true;
            }
          }
          return false;
        }

        function clickSdkPatternByIndex(patternIndex) {
          var idx = parseInt(patternIndex || 0, 10);
          var panelContainer = document.querySelector('body > div > div > div:last-child');
          if (!panelContainer) return;

          var patternImgs = panelContainer.querySelectorAll('img');
          if (patternImgs.length > idx && patternImgs[idx]) {
            var clickable = patternImgs[idx].closest('button, [role="button"], div') || patternImgs[idx];
            clickable.click();
            return;
          }

          var btns = panelContainer.querySelectorAll('button');
          var patternBtns = [];
          for (var i = 0; i < btns.length; i++) {
            var t = (btns[i].textContent || '').trim().toLowerCase();
            if (!t.includes('clear') && !t.includes('reset') && !t.includes('lip') && !t.includes('blush') && !t.includes('eye') && !t.includes('found') && !t.includes('mascara') && !t.includes('shape') && !t.includes('morph')) {
              patternBtns.push(btns[i]);
            }
          }
          if (patternBtns.length > idx && patternBtns[idx]) {
            patternBtns[idx].click();
          }
        }

        function triggerDomClearActions() {
          var btns = document.querySelectorAll('button, [role="button"]');
          for (var i = 0; i < btns.length; i++) {
            var t = (btns[i].textContent || '').trim().toLowerCase();
            if (t.includes('clear') || t.includes('reset') || t.includes('none') || t.includes('off') || t.includes('remove')) {
              btns[i].click();
            }
          }
        }

        window.setBeforeMode = function(isBefore, activeList) {
          try {
            var videos = document.querySelectorAll('video');
            var canvases = document.querySelectorAll('canvas');
            window.applyCameraOrientation();

            if (isBefore && videos.length > 0 && canvases.length > 0) {
              for (var v = 0; v < videos.length; v++) {
                videos[v].style.setProperty('display', 'block', 'important');
                videos[v].style.setProperty('opacity', '1', 'important');
                videos[v].style.setProperty('visibility', 'visible', 'important');
                videos[v].style.setProperty('z-index', '2', 'important');
              }
              for (var c = 0; c < canvases.length; c++) {
                if (canvases[c].id === 'tonematch-uploaded-source-canvas') continue;
                canvases[c].style.setProperty('opacity', '0', 'important');
              }
            } else if (!isBefore && canvases.length > 0) {
              for (var c2 = 0; c2 < canvases.length; c2++) {
                if (canvases[c2].id === 'tonematch-uploaded-source-canvas') continue;
                canvases[c2].style.setProperty('opacity', '1', 'important');
                canvases[c2].style.setProperty('z-index', '3', 'important');
              }
            }
          } catch (e) {}
        };

        window.syncAndApplyLayers = function(activeList, opacityVal) {
          try {
            window.applyCameraOrientation();
            window.disableFaceReshape();
            if (window.mk && typeof window.mk.clearAll === 'function') {
              window.mk.clearAll();
            }
            triggerDomClearActions();

            setTimeout(function() {
              activeList.forEach(function(item, index) {
                setTimeout(function() {
                  selectSdkTab(item.category);
                  var patIdx = item.patternIndex !== undefined ? item.patternIndex : 0;

                  setTimeout(function() {
                    clickSdkPatternByIndex(patIdx);

                    if (window.mk && typeof window.mk.apply === 'function') {
                      window.mk.apply(item.category, {
                        color: item.color,
                        pattern: patIdx,
                        opacity: opacityVal !== undefined ? opacityVal : 0.80
                      });
                    }
                    var colorInput = document.querySelector('input[type="color"]');
                    if (colorInput) {
                      colorInput.value = item.color;
                      colorInput.dispatchEvent(new Event('input', { bubbles: true }));
                      colorInput.dispatchEvent(new Event('change', { bubbles: true }));
                    }
                    var rangeInputs = document.querySelectorAll('input[type="range"]');
                    for (var r = 0; r < rangeInputs.length; r++) {
                      var maxVal = parseFloat(rangeInputs[r].max || '1');
                      var minVal = parseFloat(rangeInputs[r].min || '0');
                      if (minVal >= 0) {
                        rangeInputs[r].value = maxVal > 1 ? Math.round((opacityVal || 0.80) * maxVal) : (opacityVal || 0.80);
                        rangeInputs[r].dispatchEvent(new Event('input', { bubbles: true }));
                        rangeInputs[r].dispatchEvent(new Event('change', { bubbles: true }));
                      }
                    }
                    window.applyCameraOrientation();
                  }, 80);
                }, index * 200);
              });
            }, 140);
          } catch(e) {}
        };

        window.clearToneMatchMakeup = function() {
          try {
            window.disableFaceReshape();
            if (window.mk && typeof window.mk.clearAll === 'function') {
              window.mk.clearAll();
            }
            triggerDomClearActions();

            var cats = ['lipstick', 'blush', 'foundation', 'eyeshadow', 'eyeliner'];
            cats.forEach(function(c, i) {
              setTimeout(function() {
                selectSdkTab(c);
                setTimeout(triggerDomClearActions, 40);
              }, i * 70);
            });
          } catch (e) {}
        };

        setTimeout(function() {
          window.applyCameraOrientation();
          window.disableFaceReshape();
          if (window.ToneMatchChannel) {
            window.ToneMatchChannel.postMessage('READY');
          }
        }, 1000);
      })();
    ''';

    await _controller!.runJavaScript(jsScript);
    if (mounted) {
      setState(() => _isEngineLoading = false);
    }
  }

  void _toggleCameraMirror() {
    if (_controller == null) return;
    setState(() {
      _isMirrorLocked = !_isMirrorLocked;
    });
    _controller!.runJavaScript(
        "if(window.setCameraMirror) window.setCameraMirror($_isMirrorLocked);");
  }

  void _setBeforeComparison(bool showBefore) {
    if (_controller == null) return;
    if (_isComparingBefore == showBefore) return;

    setState(() {
      _isComparingBefore = showBefore;
    });

    final List<JsonMap> activeLayers = [];
    _activeMakeupStates.forEach((cat, color) {
      if (color != null) {
        activeLayers.add({
          'category': cat,
          'color': color,
          'patternIndex': _activeMakeupPatterns[cat] ?? 0,
        });
      }
    });
    final String jsonPayload = jsonEncode(activeLayers);

    _controller!.runJavaScript(
      "if(window.setBeforeMode) window.setBeforeMode($showBefore, $jsonPayload);",
    );
  }

  void _syncLayersToSdk() {
    if (_controller == null) return;
    if (_isComparingBefore) {
      _setBeforeComparison(false);
    }

    final List<JsonMap> activeLayers = [];
    _activeMakeupStates.forEach((cat, color) {
      if (color != null) {
        activeLayers.add({
          'category': cat,
          'color': color,
          'patternIndex': _activeMakeupPatterns[cat] ?? 0,
        });
      }
    });

    final String jsonPayload = jsonEncode(activeLayers);
    _controller!.runJavaScript(
        "if(window.syncAndApplyLayers) window.syncAndApplyLayers($jsonPayload, $_makeupOpacity);");
  }

  void _toggleColorPushPull(String hexColor) {
    final String? currentActive = _activeMakeupStates[_selectedCategory];
    if (currentActive != null &&
        currentActive.toLowerCase() == hexColor.toLowerCase()) {
      _clearSpecificCategory(_selectedCategory);
      return;
    }

    setState(() {
      _selectedColor = hexColor;
      _activeMakeupStates[_selectedCategory] = hexColor;
    });
    _updateMatchedProduct();
    _syncLayersToSdk();
  }

  void _togglePatternPushPull(int patternIdx) {
    final bool isMakeupOn = _activeMakeupStates[_selectedCategory] != null;
    final int currentPattern = _activeMakeupPatterns[_selectedCategory] ?? 0;

    if (isMakeupOn && currentPattern == patternIdx) {
      _clearSpecificCategory(_selectedCategory);
      return;
    }

    setState(() {
      _activeMakeupPatterns[_selectedCategory] = patternIdx;
      if (_activeMakeupStates[_selectedCategory] == null) {
        final palettes = _getPalettesForCategory(_selectedCategory);
        if (palettes.isNotEmpty) {
          final defaultHex = palettes.first['hex'].toString();
          _selectedColor = defaultHex;
          _activeMakeupStates[_selectedCategory] = defaultHex;
        }
      }
    });
    _updateMatchedProduct();
    _syncLayersToSdk();
  }

  void _applyTemplate(JsonMap templateItem) {
    final JsonMap templateLayers = JsonMap.from(templateItem['layers'] as Map);
    final JsonMap? templatePatterns = templateItem['patterns'] is Map
        ? JsonMap.from(templateItem['patterns'] as Map)
        : null;
    final double? templateOpacity = templateItem['opacity'] != null
        ? double.tryParse(templateItem['opacity'].toString())
        : null;

    setState(() {
      _activeMakeupStates.updateAll((key, value) => null);
      templateLayers.forEach((cat, hex) {
        if (_activeMakeupStates.containsKey(cat)) {
          _activeMakeupStates[cat] = hex.toString();
          if (templatePatterns != null && templatePatterns.containsKey(cat)) {
            _activeMakeupPatterns[cat] =
                int.tryParse(templatePatterns[cat].toString()) ?? 0;
          }
        }
      });
      if (templateOpacity != null) {
        _makeupOpacity = templateOpacity.clamp(0.1, 1.0);
      }
      if (_activeMakeupStates.containsKey(_selectedCategory)) {
        _selectedColor = _activeMakeupStates[_selectedCategory];
      }
    });
    _updateMatchedProduct();
    _syncLayersToSdk();
  }

  void _clearSpecificCategory(String targetCat) {
    if (_controller == null) return;
    setState(() {
      _activeMakeupStates[targetCat] = null;
      if (_selectedCategory == targetCat) {
        _selectedColor = null;
      }
    });
    _updateMatchedProduct();
    _syncLayersToSdk();
  }

  void _clearAllMakeup() {
    if (_controller == null) return;
    if (_isComparingBefore) {
      _setBeforeComparison(false);
    }
    setState(() {
      _activeMakeupStates.updateAll((key, value) => null);
      _selectedColor = null;
    });
    _controller!.runJavaScript(
        "if(window.clearToneMatchMakeup) window.clearToneMatchMakeup();");
  }

  @override
  Widget build(BuildContext context) {
    final List<StringMap> palettes = _getPalettesForCategory(_selectedCategory);
    final List<JsonMap> sdkPatterns =
        _getPatternsForCategory(_selectedCategory);
    final bool isCurrentCategoryActive =
        _activeMakeupStates[_selectedCategory] != null;
    final int activeLayersCount =
        _activeMakeupStates.values.where((e) => e != null).length;
    final bool hasAnyActiveMakeup = activeLayersCount > 0;
    final String? activeColorForCurrentCat =
        _activeMakeupStates[_selectedCategory];
    final int activePatternIdx = _activeMakeupPatterns[_selectedCategory] ?? 0;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          if (_isPermissionGranted && _controller != null)
            Positioned.fill(
              child: RepaintBoundary(
                key: _webViewViewportKey,
                child: WebViewWidget(controller: _controller!),
              ),
            )
          else if (!_isEngineLoading && !_isPermissionGranted)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.videocam_off_outlined,
                        size: 54, color: Colors.white54),
                    const SizedBox(height: 12),
                    const Text(
                      'Izin Kamera Diperlukan',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE91E63)),
                      onPressed: () => openAppSettings(),
                      child: const Text('Buka Pengaturan',
                          style: TextStyle(color: Colors.white)),
                    ),
                  ],
                ),
              ),
            ),

          if (_showFlashEffect)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(color: Colors.white.withOpacity(0.85)),
              ),
            ),

          if (_isValidatingUpload)
            Container(
              color: Colors.black87,
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Color(0xFFE91E63)),
                    SizedBox(height: 14),
                    Text(
                      'Memvalidasi posisi wajah & arah pandang...',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),

          if (_isEngineLoading)
            Container(
              color: Colors.black87,
              child: const Center(
                child: CircularProgressIndicator(color: Color(0xFFE91E63)),
              ),
            ),

          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  _buildCircleIconBtn(
                    icon: Icons.arrow_back_ios_new_rounded,
                    tooltip: 'Kembali',
                    onTap: () => Navigator.pop(context),
                  ),
                  const Spacer(),
                  Container(
                    constraints: const BoxConstraints(maxWidth: 190),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.42),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Text(
                      widget.initialProductName ??
                          (_isFreeExperiment
                              ? 'Free Experiment'
                              : '${widget.undertone.toUpperCase()} Tone'),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  const Spacer(),
                  _buildCircleIconBtn(
                    icon: Icons.help_outline_rounded,
                    color: Colors.amberAccent,
                    tooltip: 'Panduan Try-On',
                    onTap: _showTryOnGuideSheet,
                  ),
                  const SizedBox(width: 8),
                  _buildOverflowMenuButton(activeLayersCount),
                ],
              ),
            ),
          ),

          if (_isUploadedImageMode && !_isComparingBefore)
            Positioned(
              top: MediaQuery.of(context).padding.top + 58,
              left: 0,
              right: 0,
              child: Center(
                child: GestureDetector(
                  onTap: _switchBackToLiveCamera,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.75),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.amberAccent, width: 1),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.photo_camera_front_rounded,
                            size: 13, color: Colors.amberAccent),
                        SizedBox(width: 5),
                        Text(
                          'Foto Upload • Kembali ke Live',
                          style: TextStyle(
                            color: Colors.amberAccent,
                            fontWeight: FontWeight.bold,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          if (_isComparingBefore)
            Positioned(
              top: MediaQuery.of(context).padding.top + 58,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.7),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.amberAccent, width: 1),
                  ),
                  child: const Text(
                    'BEFORE',
                    style: TextStyle(
                      color: Colors.amberAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ),
            ),

          if (!_isEngineLoading)
            Align(
              alignment: Alignment.bottomCenter,
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 22, vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          hasAnyActiveMakeup
                              ? _buildPillActionBtn(
                                  icon: Icons.refresh_rounded,
                                  label: 'Reset',
                                  onTap: _clearAllMakeup,
                                )
                              : const SizedBox(width: 78),
                          GestureDetector(
                            onTap: _captureTryOnAndShowReportCard,
                            child: Container(
                              width: 56,
                              height: 56,
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 2.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.35),
                                    blurRadius: 10,
                                  ),
                                ],
                              ),
                              child: Container(
                                decoration: const BoxDecoration(
                                  color: Color(0xFFE91E63),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.camera_alt_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                              ),
                            ),
                          ),
                          hasAnyActiveMakeup
                              ? GestureDetector(
                                  onTap: () => _setBeforeComparison(
                                      !_isComparingBefore),
                                  onLongPressStart: (_) =>
                                      _setBeforeComparison(true),
                                  onLongPressEnd: (_) =>
                                      _setBeforeComparison(false),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: _isComparingBefore
                                          ? Colors.amberAccent
                                          : Colors.black.withOpacity(0.55),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: _isComparingBefore
                                            ? Colors.amberAccent
                                            : Colors.white24,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.compare_rounded,
                                          size: 14,
                                          color: _isComparingBefore
                                              ? Colors.black
                                              : Colors.white,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Compare',
                                          style: TextStyle(
                                            color: _isComparingBefore
                                                ? Colors.black
                                                : Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : const SizedBox(width: 78),
                        ],
                      ),
                    ),
                    Container(
                      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141013).withOpacity(0.86),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _buildPanelSubTab('Warna', 0),
                              const SizedBox(width: 6),
                              _buildPanelSubTab('Gaya', 1),
                              const SizedBox(width: 6),
                              _buildPanelSubTab('Look', 2),
                              const Spacer(),
                              if (hasAnyActiveMakeup) ...[
                                GestureDetector(
                                  onTap: () => _showPublishToCommunityDialog(
                                      postType: 'preset'),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 9, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE91E63)
                                          .withOpacity(0.22),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                          color: const Color(0xFFE91E63)
                                              .withOpacity(0.6)),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.ios_share_rounded,
                                            size: 12, color: Color(0xFFFF80AB)),
                                        SizedBox(width: 4),
                                        Text(
                                          'Share',
                                          style: TextStyle(
                                            color: Color(0xFFFF80AB),
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              GestureDetector(
                                onTap: () => setState(() =>
                                    _isPanelExpanded = !_isPanelExpanded),
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.08),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    _isPanelExpanded
                                        ? Icons.keyboard_arrow_down_rounded
                                        : Icons.keyboard_arrow_up_rounded,
                                    color: Colors.white70,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_isPanelExpanded) ...[
                            const SizedBox(height: 10),
                            if (_activeControlTab == 0 ||
                                _activeControlTab == 1) ...[
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: _categories.map((cat) {
                                    final String catId = cat['id'].toString();
                                    final String catLabel =
                                        cat['label'].toString();
                                    final bool isSelected =
                                        _selectedCategory == catId;
                                    final bool hasActiveMakeup =
                                        _activeMakeupStates[catId] != null;

                                    return GestureDetector(
                                      onTap: () {
                                        if (isSelected && hasActiveMakeup) {
                                          _clearSpecificCategory(catId);
                                        } else {
                                          setState(
                                              () => _selectedCategory = catId);
                                          _updateMatchedProduct();
                                        }
                                      },
                                      child: Container(
                                        margin: const EdgeInsets.only(right: 6),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? const Color(0xFFE91E63)
                                              : Colors.white.withOpacity(0.08),
                                          borderRadius:
                                              BorderRadius.circular(16),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              catLabel,
                                              style: TextStyle(
                                                color: isSelected
                                                    ? Colors.white
                                                    : Colors.white70,
                                                fontWeight: isSelected
                                                    ? FontWeight.bold
                                                    : FontWeight.w500,
                                                fontSize: 11,
                                              ),
                                            ),
                                            if (hasActiveMakeup) ...[
                                              const SizedBox(width: 5),
                                              Container(
                                                width: 5,
                                                height: 5,
                                                decoration: const BoxDecoration(
                                                  color: Colors.amberAccent,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (_activeControlTab == 0) ...[
                              SizedBox(
                                height: 54,
                                child: ListView.builder(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: palettes.length,
                                  itemBuilder: (context, idx) {
                                    final item = palettes[idx];
                                    final String hex = item['hex'].toString();
                                    final String shadeName =
                                        item['name'].toString();
                                    final bool isSelected =
                                        isCurrentCategoryActive &&
                                            activeColorForCurrentCat
                                                    ?.toLowerCase() ==
                                                hex.toLowerCase();
                                    final Color colorObj = Color(int.parse(
                                        hex.replaceFirst('#', '0xFF')));

                                    return GestureDetector(
                                      onTap: () => _toggleColorPushPull(hex),
                                      child: Container(
                                        margin:
                                            const EdgeInsets.only(right: 12),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            AnimatedContainer(
                                              duration: const Duration(
                                                  milliseconds: 150),
                                              width: isSelected ? 34 : 28,
                                              height: isSelected ? 34 : 28,
                                              decoration: BoxDecoration(
                                                color: colorObj,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: isSelected
                                                      ? Colors.white
                                                      : Colors.white30,
                                                  width: isSelected ? 2.4 : 1.0,
                                                ),
                                              ),
                                              child: isSelected
                                                  ? const Icon(
                                                      Icons.close_rounded,
                                                      size: 14,
                                                      color: Colors.white)
                                                  : null,
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              shadeName,
                                              style: TextStyle(
                                                color: isSelected
                                                    ? Colors.white
                                                    : Colors.white60,
                                                fontSize: 9,
                                                fontWeight: isSelected
                                                    ? FontWeight.bold
                                                    : FontWeight.normal,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                            if (_activeControlTab == 1) ...[
                              SizedBox(
                                height: 34,
                                child: ListView.builder(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: sdkPatterns.length,
                                  itemBuilder: (context, index) {
                                    final pat = sdkPatterns[index];
                                    final int pIdx =
                                        (pat['index'] as int?) ?? index;
                                    final String pLabel =
                                        pat['label'].toString();
                                    final String? pImage =
                                        pat['image']?.toString();
                                    final bool isPatternSelected =
                                        isCurrentCategoryActive &&
                                            activePatternIdx == pIdx;

                                    return GestureDetector(
                                      onTap: () => _togglePatternPushPull(pIdx),
                                      child: Container(
                                        margin: const EdgeInsets.only(right: 8),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: isPatternSelected
                                              ? Colors.white
                                              : Colors.white.withOpacity(0.08),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: isPatternSelected
                                                ? Colors.white
                                                : Colors.white12,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (pImage != null &&
                                                pImage.isNotEmpty) ...[
                                              ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                child: Image.network(
                                                  pImage,
                                                  width: 16,
                                                  height: 16,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      const SizedBox.shrink(),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                            ],
                                            Text(
                                              pLabel,
                                              style: TextStyle(
                                                color: isPatternSelected
                                                    ? Colors.black
                                                    : Colors.white70,
                                                fontSize: 11,
                                                fontWeight: isPatternSelected
                                                    ? FontWeight.bold
                                                    : FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  const Text(
                                    'Intensitas',
                                    style: TextStyle(
                                        color: Colors.white60, fontSize: 10.5),
                                  ),
                                  Expanded(
                                    child: SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        trackHeight: 2.5,
                                        thumbShape:
                                            const RoundSliderThumbShape(
                                                enabledThumbRadius: 6),
                                        overlayShape:
                                            const RoundSliderOverlayShape(
                                                overlayRadius: 11),
                                      ),
                                      child: Slider(
                                        activeColor: const Color(0xFFE91E63),
                                        inactiveColor: Colors.white12,
                                        value: _makeupOpacity,
                                        min: 0.1,
                                        max: 1.0,
                                        onChanged: (val) {
                                          setState(() => _makeupOpacity = val);
                                          _syncLayersToSdk();
                                        },
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${(_makeupOpacity * 100).toInt()}%',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if ((_makeupOpacity - _defaultMakeupOpacity)
                                          .abs() >
                                      0.005) ...[
                                    const SizedBox(width: 6),
                                    GestureDetector(
                                      onTap: () {
                                        setState(() => _makeupOpacity =
                                            _defaultMakeupOpacity);
                                        _syncLayersToSdk();
                                      },
                                      child: const Icon(
                                        Icons.restart_alt_rounded,
                                        size: 16,
                                        color: Color(0xFFFF80AB),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                            if (_activeControlTab == 2) ...[
                              if (_isFreeExperiment) ...[
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      _buildModeChip('Semua Preset', 'preset'),
                                      const SizedBox(width: 6),
                                      _buildModeChip('Warm', 'warm'),
                                      const SizedBox(width: 6),
                                      _buildModeChip('Cool', 'cool'),
                                      const SizedBox(width: 6),
                                      _buildModeChip('Neutral', 'neutral'),
                                      const SizedBox(width: 6),
                                      _buildModeChip('Custom RGB', 'custom'),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                if (_experimentMode == 'custom') ...[
                                  Row(
                                    children: [
                                      _buildMiniRgbSlider(
                                          'R',
                                          _customRed,
                                          Colors.redAccent,
                                          (v) => _customRed = v),
                                      _buildMiniRgbSlider(
                                          'G',
                                          _customGreen,
                                          Colors.greenAccent,
                                          (v) => _customGreen = v),
                                      _buildMiniRgbSlider(
                                          'B',
                                          _customBlue,
                                          Colors.blueAccent,
                                          (v) => _customBlue = v),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                ],
                              ],
                              SizedBox(
                                height: 32,
                                child: ListView.builder(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: _makeupTemplates.length,
                                  itemBuilder: (context, idx) {
                                    final tpl = _makeupTemplates[idx];
                                    final bool isCommunity =
                                        tpl['is_community'] == true;
                                    return GestureDetector(
                                      onTap: () => _applyTemplate(tpl),
                                      child: Container(
                                        margin: const EdgeInsets.only(right: 8),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: isCommunity
                                              ? Colors.amberAccent
                                                  .withOpacity(0.20)
                                              : const Color(0xFFE91E63)
                                                  .withOpacity(0.20),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: isCommunity
                                                ? Colors.amberAccent
                                                    .withOpacity(0.55)
                                                : const Color(0xFFE91E63)
                                                    .withOpacity(0.45),
                                          ),
                                        ),
                                        child: Text(
                                          tpl['name'].toString(),
                                          style: TextStyle(
                                            color: isCommunity
                                                ? Colors.amberAccent
                                                : Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                            if (isCurrentCategoryActive) ...[
                              const SizedBox(height: 10),
                              GestureDetector(
                                onTap: _showMatchedProductDetail,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.07),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.shopping_bag_outlined,
                                          size: 13, color: Color(0xFFFF80AB)),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          _matchedProduct != null
                                              ? '${_matchedProduct!['brand']} • ${_matchedProduct!['product_name']}'
                                              : 'Rekomendasi ${_selectedCategory.toUpperCase()}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      const Text(
                                        'Detail ›',
                                        style: TextStyle(
                                          color: Color(0xFFFF80AB),
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPanelSubTab(String label, int index) {
    final bool isSelected = _activeControlTab == index;
    return GestureDetector(
      onTap: () {
        setState(() {
          _activeControlTab = index;
          _isPanelExpanded = true;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.black : Colors.white60,
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildPillActionBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.55),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverflowMenuButton(int activeLayersCount) {
    return PopupMenuButton<String>(
      tooltip: 'Opsi Lainnya',
      color: const Color(0xFF1E171B),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Colors.white12),
      ),
      onSelected: (value) async {
        if (value == 'upload') {
          _pickAndValidateUploadImage();
        } else if (value == 'mirror') {
          _toggleCameraMirror();
        } else if (value == 'products') {
          _showAllActiveProducts();
        } else if (value == 'community') {
          await _navigateToCommunityAndRecalibrate();
        }
      },
      itemBuilder: (ctx) => [
        const PopupMenuItem<String>(
          value: 'upload',
          child: Row(
            children: [
              Icon(Icons.add_photo_alternate_outlined,
                  color: Colors.white, size: 19),
              SizedBox(width: 10),
              Text('Try-On dari Foto Galeri',
                  style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        if (!_isUploadedImageMode)
          PopupMenuItem<String>(
            value: 'mirror',
            child: Row(
              children: [
                Icon(
                  Icons.flip_rounded,
                  color: _isMirrorLocked ? Colors.amberAccent : Colors.white,
                  size: 19,
                ),
                const SizedBox(width: 10),
                Text(
                  _isMirrorLocked
                      ? 'Matikan Mirror Kamera'
                      : 'Aktifkan Mirror Kamera',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ],
            ),
          ),
        PopupMenuItem<String>(
          value: 'products',
          child: Row(
            children: [
              const Icon(Icons.shopping_bag_outlined,
                  color: Color(0xFFFF80AB), size: 19),
              const SizedBox(width: 10),
              Text(
                'Makeup Digunakan ($activeLayersCount)',
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'community',
          child: Row(
            children: [
              Icon(Icons.groups_rounded, color: Colors.amberAccent, size: 19),
              SizedBox(width: 10),
              Text('Jelajahi Community',
                  style: TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
      ],
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.45),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white12),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Icon(Icons.more_vert_rounded, color: Colors.white, size: 19),
            if (activeLayersCount > 0)
              Positioned(
                top: 7,
                right: 7,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE91E63),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCircleIconBtn({
    required IconData icon,
    required VoidCallback onTap,
    Color color = Colors.white,
    String? tooltip,
  }) {
    final btn = GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.45),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white12),
        ),
        child: Icon(icon, color: color, size: 18),
      ),
    );
    if (tooltip != null) {
      return Tooltip(message: tooltip, child: btn);
    }
    return btn;
  }

  Widget _buildMiniRgbSlider(
    String label,
    double currentVal,
    Color activeColor,
    void Function(double) onUpdate,
  ) {
    return Expanded(
      child: Row(
        children: [
          Text(label,
              style: TextStyle(
                  color: activeColor,
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold)),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 4.5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
              ),
              child: Slider(
                activeColor: activeColor,
                inactiveColor: Colors.white12,
                value: currentVal,
                min: 0,
                max: 255,
                onChanged: (val) {
                  setState(() {
                    onUpdate(val);
                    final hex = _rgbToHex(_customRed.toInt(),
                        _customGreen.toInt(), _customBlue.toInt());
                    _selectedColor = hex;
                    _activeMakeupStates[_selectedCategory] = hex;
                  });
                  _updateMatchedProduct();
                  _syncLayersToSdk();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeChip(String label, String modeVal) {
    final bool isSelected = _experimentMode == modeVal;
    return GestureDetector(
      onTap: () {
        setState(() => _experimentMode = modeVal);
        _fetchProductsFromBackend();
        _loadCommunityPresetsForMode();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFFE91E63)
              : Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white70,
            fontSize: 10,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}