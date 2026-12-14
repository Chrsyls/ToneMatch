import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

typedef JsonMap = Map<String, dynamic>;
typedef StringMap = Map<String, String>;

class VirtualTryOnScreen extends StatefulWidget {
  final String undertone;
  final String? initialCategory;
  final String? initialColorHex;
  final String? initialProductName;
  final bool isFreeExperiment;

  const VirtualTryOnScreen({
    super.key,
    required this.undertone,
    this.initialCategory,
    this.initialColorHex,
    this.initialProductName,
    this.isFreeExperiment = false,
  });

  @override
  State<VirtualTryOnScreen> createState() => _VirtualTryOnScreenState();
}

class _VirtualTryOnScreenState extends State<VirtualTryOnScreen> with WidgetsBindingObserver {
  WebViewController? _controller;
  final ImagePicker _imagePicker = ImagePicker();

  bool _isPermissionGranted = false;
  bool _isEngineLoading = true;

  bool _isPanelExpanded = true;
  bool _isComparingBefore = false;
  bool _isMirrorLocked = true;
  bool _isCapturing = false;
  bool _showFlashEffect = false;

  // State untuk Mode Upload Image Try-On
  bool _isUploadedImageMode = false;
  bool _isValidatingUpload = false;

  // Key untuk merender Report Card menjadi gambar/PDF
  final GlobalKey _reportCardKey = GlobalKey();

  List<dynamic> _apiProducts = [];
  JsonMap? _matchedProduct;
  String _currentUid = 'usr_dummy_01';
  final String _localBaseUrl = 'http://10.4.89.111:8000';
  final String _sdkBaseUrl = 'https://makeup.tonematch.web.id/filter_baru/';

  bool get _isFreeExperiment =>
      widget.isFreeExperiment || widget.undertone.toLowerCase() == 'free_experiment';

  String _experimentMode = 'preset';
  double _customRed = 224;
  double _customGreen = 90;
  double _customBlue = 71;

  static const double _defaultMakeupOpacity = 0.80;
  double _makeupOpacity = _defaultMakeupOpacity;

  String _selectedCategory = 'lipstick';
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
    'lipstick': [],
    'blush': [],
    'foundation': [],
    'eyeshadow': [],
    'eyeliner': [],
  };

  final List<StringMap> _categories = [
    {'id': 'lipstick', 'label': 'Lipstick'},
    {'id': 'blush', 'label': 'Blush'},
    {'id': 'foundation', 'label': 'Foundation'},
    {'id': 'eyeshadow', 'label': 'Eyeshadow'},
    {'id': 'eyeliner', 'label': 'Eyeliner'},
  ];

  List<JsonMap> _getPatternsForCategory(String category) {
    final loaded = _sdkPatternsByCategory[category];
    if (loaded != null && loaded.isNotEmpty) {
      return loaded;
    }
    return [
      {'index': 0, 'label': 'Pattern 1', 'image': null},
      {'index': 1, 'label': 'Pattern 2', 'image': null},
      {'index': 2, 'label': 'Pattern 3', 'image': null},
      {'index': 3, 'label': 'Pattern 4', 'image': null},
    ];
  }

  String _getPatternLabelFor(String category, int patternIdx) {
    final patterns = _getPatternsForCategory(category);
    for (var p in patterns) {
      if ((p['index'] as int?) == patternIdx) {
        return p['label'].toString();
      }
    }
    return 'Pattern ${patternIdx + 1}';
  }

  List<JsonMap> get _makeupTemplates {
    String targetTone = widget.undertone.toLowerCase();
    if (_isFreeExperiment) {
      if (_experimentMode == 'warm') {
        targetTone = 'warm';
      } else if (_experimentMode == 'cool') {
        targetTone = 'cool';
      } else if (_experimentMode == 'neutral') {
        targetTone = 'neutral';
      } else {
        targetTone = 'all_preset';
      }
    }

    if (targetTone == 'warm') {
      return [
        {'name': 'Latina Baddie', 'layers': {'lipstick': '#8C1D18', 'blush': '#A84A38', 'foundation': '#D6A473', 'eyeshadow': '#542A1C', 'eyeliner': '#1A1A1A'}},
        {'name': 'Arabic Glam', 'layers': {'lipstick': '#915B32', 'blush': '#B86A50', 'foundation': '#E5B88B', 'eyeshadow': '#AD5D3B', 'eyeliner': '#1A1A1A'}},
        {'name': 'Sunkissed Igari', 'layers': {'lipstick': '#E8523A', 'blush': '#E86842', 'foundation': '#F3D6B6', 'eyeshadow': '#D48B6A', 'eyeliner': '#5C3A21'}},
        {'name': 'Warm Sunset', 'layers': {'lipstick': '#E05A47', 'blush': '#D96B43', 'foundation': '#E5B88B', 'eyeshadow': '#B55239', 'eyeliner': '#4A3525'}},
        {'name': 'Golden Glow', 'layers': {'lipstick': '#C67B5C', 'blush': '#E08A68', 'foundation': '#F3D6B6', 'eyeshadow': '#C68B59', 'eyeliner': '#1A1A1A'}},
        {'name': 'Peachy Coral', 'layers': {'lipstick': '#F27961', 'blush': '#F48B72', 'foundation': '#F7E1C6', 'eyeshadow': '#D97B59', 'eyeliner': '#5C3A21'}},
        {'name': 'Spiced Autumn', 'layers': {'lipstick': '#9E2A2B', 'blush': '#B83B2A', 'foundation': '#DCAC80', 'eyeshadow': '#7D3522', 'eyeliner': '#1A1A1A'}},
        {'name': 'Caramel Latte', 'layers': {'lipstick': '#B86A50', 'blush': '#C67B5C', 'foundation': '#EDD0AA', 'eyeshadow': '#8D4E3F', 'eyeliner': '#5C3A21'}},
      ];
    } else if (targetTone == 'cool') {
      return [
        {'name': 'Siren Eyes', 'layers': {'lipstick': '#8E2457', 'blush': '#A83B5E', 'foundation': '#E5B8A8', 'eyeshadow': '#3E4E6C', 'eyeliner': '#1A1A1A'}},
        {'name': 'Soft Goth', 'layers': {'lipstick': '#590822', 'blush': '#821D48', 'foundation': '#FCE8E1', 'eyeshadow': '#3D1430', 'eyeliner': '#1A1A1A'}},
        {'name': 'Douyin Doll', 'layers': {'lipstick': '#E35D82', 'blush': '#F08CAE', 'foundation': '#FDF0EC', 'eyeshadow': '#E8B4C8', 'eyeliner': '#4A1A4B'}},
        {'name': 'Berry Chic', 'layers': {'lipstick': '#B4002E', 'blush': '#C85A7C', 'foundation': '#ECC4B2', 'eyeshadow': '#8E44AD', 'eyeliner': '#1A1A1A'}},
        {'name': 'Cool Mauve', 'layers': {'lipstick': '#7A1C4B', 'blush': '#B95C82', 'foundation': '#F7DFD4', 'eyeshadow': '#7D4E6D', 'eyeliner': '#33333D'}},
        {'name': 'Icy Rose', 'layers': {'lipstick': '#D94E78', 'blush': '#F08CAE', 'foundation': '#E5B8A8', 'eyeshadow': '#A36A8E', 'eyeliner': '#1B2845'}},
        {'name': 'Cherry Blossom', 'layers': {'lipstick': '#E35D82', 'blush': '#F285A2', 'foundation': '#FCE8E1', 'eyeshadow': '#D48BA8', 'eyeliner': '#5A1A32'}},
      ];
    } else if (targetTone == 'neutral') {
      return [
        {'name': 'Clean Girl', 'layers': {'lipstick': '#C86D73', 'blush': '#E89296', 'foundation': '#F4D9C6', 'eyeshadow': '#D8B4A0', 'eyeliner': '#6E473B'}},
        {'name': 'Mob Wife Glam', 'layers': {'lipstick': '#73242B', 'blush': '#964B54', 'foundation': '#DCB294', 'eyeshadow': '#47302B', 'eyeliner': '#1A1A1A'}},
        {'name': 'Y2K Grunge', 'layers': {'lipstick': '#5E2420', 'blush': '#8C3B54', 'foundation': '#EBCAB3', 'eyeshadow': '#5E4B4E', 'eyeliner': '#262626'}},
        {'name': 'Natural Neutral', 'layers': {'lipstick': '#C05C67', 'blush': '#B56B60', 'foundation': '#F4D9C6', 'eyeshadow': '#A84A5C', 'eyeliner': '#33333D'}},
        {'name': 'Soft Rosewood', 'layers': {'lipstick': '#8F2D38', 'blush': '#C46D6E', 'foundation': '#E2B89A', 'eyeshadow': '#8D4E3F', 'eyeliner': '#1A1A1A'}},
        {'name': 'Everyday MLBB', 'layers': {'lipstick': '#C86D73', 'blush': '#D97E82', 'foundation': '#FAE3D4', 'eyeshadow': '#A66F65', 'eyeliner': '#4A3525'}},
      ];
    } else {
      return [
        {'name': 'Clean Girl', 'layers': {'lipstick': '#C86D73', 'blush': '#E89296', 'foundation': '#F4D9C6', 'eyeshadow': '#D8B4A0', 'eyeliner': '#6E473B'}},
        {'name': 'Douyin Doll', 'layers': {'lipstick': '#E35D82', 'blush': '#F08CAE', 'foundation': '#FDF0EC', 'eyeshadow': '#E8B4C8', 'eyeliner': '#4A1A4B'}},
        {'name': 'Latina Baddie', 'layers': {'lipstick': '#8C1D18', 'blush': '#A84A38', 'foundation': '#D6A473', 'eyeshadow': '#542A1C', 'eyeliner': '#1A1A1A'}},
        {'name': 'Igari Blush', 'layers': {'lipstick': '#E05A47', 'blush': '#EA6A57', 'foundation': '#F3D6B6', 'eyeshadow': '#C96A50', 'eyeliner': '#5A1A32'}},
        {'name': 'Siren Eyes', 'layers': {'lipstick': '#8E2457', 'blush': '#A83B5E', 'foundation': '#E5B8A8', 'eyeshadow': '#3E4E6C', 'eyeliner': '#1A1A1A'}},
        {'name': 'Latte Makeup', 'layers': {'lipstick': '#9E5842', 'blush': '#B86A50', 'foundation': '#DCAC80', 'eyeshadow': '#7D4832', 'eyeliner': '#4A3525'}},
      ];
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final String initCat = (widget.initialCategory ?? 'lipstick').toLowerCase();
    _selectedCategory = _activeMakeupStates.containsKey(initCat) ? initCat : 'lipstick';
    if (widget.initialColorHex != null) {
      _selectedColor = widget.initialColorHex;
      _activeMakeupStates[_selectedCategory] = _selectedColor;
    }
    _fetchProductsFromBackend();
    _initCameraPermissionAndWebView();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.runJavaScript("if(window.cleanupToneMatchEngine) window.cleanupToneMatchEngine();");
    super.dispose();
  }

  /// Menangani saat pengguna langsung keluar/minimize aplikasi tanpa menekan tombol back,
  /// sehingga engine WebView/kamera tidak freeze saat aplikasi dibuka kembali.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_controller == null) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _controller!.runJavaScript("if(window.onAppBackgrounded) window.onAppBackgrounded();");
    } else if (state == AppLifecycleState.resumed) {
      _controller!.runJavaScript("if(window.onAppResumed) window.onAppResumed();");
      Future.delayed(const Duration(milliseconds: 350), () {
        if (mounted && _activeMakeupStates.values.any((e) => e != null)) {
          _syncLayersToSdk();
        }
      });
    }
  }

  String _formatRupiah(dynamic price) {
    final currencyFormatter = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    double parsedPrice = double.tryParse(price.toString()) ?? 0.0;
    return currencyFormatter.format(parsedPrice);
  }

  Future<void> _fetchProductsFromBackend() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _currentUid = prefs.getString('user_uid') ?? 'usr_dummy_01';

      String targetTone = widget.undertone.toLowerCase();
      if (_isFreeExperiment) {
        if (_experimentMode == 'warm') {
          targetTone = 'warm';
        } else if (_experimentMode == 'cool') {
          targetTone = 'cool';
        } else if (_experimentMode == 'neutral') {
          targetTone = 'neutral';
        } else {
          targetTone = 'neutral';
        }
      }

      final response = await http
          .get(Uri.parse('$_localBaseUrl/api/v1/recommendations/$targetTone?user_id=$_currentUid'))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded['success'] == true && mounted) {
          setState(() {
            _apiProducts = decoded['data'] ?? [];
            _updateMatchedProduct();
          });
          return;
        }
      }
      _updateMatchedProduct();
    } catch (e) {
      debugPrint("Gagal mengambil produk API: $e");
      _updateMatchedProduct();
    }
  }

  String _getCurrentShadeName(String category, String? colorHex) {
    final List<StringMap> palettes = _getPalettesForCategory(category);
    if (colorHex != null) {
      for (var item in palettes) {
        if (item['hex'].toString().toLowerCase() == colorHex.toLowerCase()) {
          return item['name'].toString();
        }
      }
    }
    return palettes.isNotEmpty ? palettes.first['name'].toString() : 'Default Shade';
  }

  JsonMap _getFallbackProductForCategory(String category, String shadeName) {
    final String activeTone = _isFreeExperiment
        ? (_experimentMode == 'warm' || _experimentMode == 'cool' || _experimentMode == 'neutral'
            ? _experimentMode.toUpperCase()
            : 'ALL TONE')
        : widget.undertone.toUpperCase();

    if (category == 'lipstick') {
      return {
        'product_id': 'fallback_lip',
        'brand': 'Wardah / Make Over',
        'product_name': 'Colorfit Velvet Matte Lip Mousse - $shadeName',
        'price': 79000,
        'undertone': activeTone,
        'image_url': null,
        'is_saved': false,
      };
    } else if (category == 'blush') {
      return {
        'product_id': 'fallback_blush',
        'brand': 'Emina / Somethinc',
        'product_name': 'Cheek Lit Pressed Blush On - $shadeName',
        'price': 45000,
        'undertone': activeTone,
        'image_url': null,
        'is_saved': false,
      };
    } else if (category == 'foundation') {
      return {
        'product_id': 'fallback_found',
        'brand': 'Skintific',
        'product_name': 'Cover All Perfect Cushion - $shadeName',
        'price': 159000,
        'undertone': activeTone,
        'image_url': null,
        'is_saved': false,
      };
    } else if (category == 'eyeshadow') {
      return {
        'product_id': 'fallback_eye',
        'brand': 'ESQA',
        'product_name': 'Goddess Eyeshadow Palette - $shadeName',
        'price': 135000,
        'undertone': activeTone,
        'image_url': null,
        'is_saved': false,
      };
    } else {
      return {
        'product_id': 'fallback_liner',
        'brand': 'Maybelline',
        'product_name': 'Hyper Sharp Power Waterproof Eyeliner - $shadeName',
        'price': 99000,
        'undertone': activeTone,
        'image_url': null,
        'is_saved': false,
      };
    }
  }

  JsonMap _findProductMatchFor(String category, String colorHex) {
    final String shadeName = _getCurrentShadeName(category, colorHex).toLowerCase();

    if (_apiProducts.isEmpty) {
      return _getFallbackProductForCategory(category, shadeName.toUpperCase());
    }

    final List<dynamic> categoryMatches = _apiProducts.where((prod) {
      final name = (prod['product_name'] ?? '').toString().toLowerCase();
      if (category == 'lipstick') {
        return (name.contains('lip') || name.contains('tint') || name.contains('gloss') || name.contains('rouge')) &&
            !name.contains('eye') &&
            !name.contains('cheek');
      } else if (category == 'blush') {
        return name.contains('blush') || name.contains('cheek') || name.contains('flush');
      } else if (category == 'foundation') {
        return name.contains('cushion') || name.contains('foundation') || name.contains('base') || name.contains('powder');
      } else if (category == 'eyeshadow') {
        return name.contains('eye') || name.contains('shadow') || name.contains('palette') || name.contains('crayon');
      } else if (category == 'eyeliner') {
        return name.contains('liner') || name.contains('pen') || name.contains('kohl') || name.contains('pencil');
      }
      return false;
    }).toList();

    if (categoryMatches.isEmpty) {
      return _getFallbackProductForCategory(category, shadeName.toUpperCase());
    }

    dynamic bestMatch = categoryMatches.first;
    for (var prod in categoryMatches) {
      final name = (prod['product_name'] ?? '').toString().toLowerCase();
      final words = shadeName.split(' ');
      if (words.any((w) => w.length > 2 && name.contains(w))) {
        bestMatch = prod;
        break;
      }
    }
    return JsonMap.from(bestMatch as Map);
  }

  void _updateMatchedProduct() {
    String? activeColor = _activeMakeupStates[_selectedCategory] ?? _selectedColor;
    if (activeColor == null) {
      setState(() {
        _matchedProduct = _getFallbackProductForCategory(_selectedCategory, "Default");
      });
      return;
    }
    setState(() {
      _matchedProduct = _findProductMatchFor(_selectedCategory, activeColor);
    });
  }

  Future<void> _launchMarketplace(String platform, String productName, String brand) async {
    final query = Uri.encodeComponent('$brand $productName');
    String url = platform == 'shopee'
        ? 'https://shopee.co.id/search?keyword=$query'
        : 'https://www.tokopedia.com/search?st=product&q=$query';
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Future<void> _toggleSaveProduct(String productId, bool isCurrentlySaved) async {
    if (productId.startsWith('fallback_')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Produk ditandai ke favorit! ❤️')),
      );
      return;
    }
    try {
      http.Response response;
      if (isCurrentlySaved) {
        response = await http.delete(Uri.parse('$_localBaseUrl/api/v1/favorites/$_currentUid/$productId'));
      } else {
        response = await http.post(
          Uri.parse('$_localBaseUrl/api/v1/favorites'),
          headers: {"Content-Type": "application/json"},
          body: json.encode({"user_id": _currentUid, "product_id": productId}),
        );
      }
      if (response.statusCode == 200) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(isCurrentlySaved ? 'Dihapus dari tersimpan' : 'Disimpan ke favorit! ❤️')),
          );
        }
        _fetchProductsFromBackend();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mengubah status simpan')),
        );
      }
    }
  }

  // ===========================================================================
  // FITUR UPLOAD IMAGE TRY-ON DENGAN RULE WAJAH TERLIHAT & MENGHADAP DEPAN
  // ===========================================================================

  Future<void> _pickAndValidateUploadImage() async {
    if (_controller == null || _isValidatingUpload) return;

    try {
      final XFile? pickedFile = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 90,
      );
      if (pickedFile == null) return;

      setState(() => _isValidatingUpload = true);

      final Uint8List imageBytes = await pickedFile.readAsBytes();
      final String base64Image = base64Encode(imageBytes);
      final String ext = pickedFile.path.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
      final String dataUrl = 'data:$ext;base64,$base64Image';

      final String encodedDataUrl = jsonEncode(dataUrl);
      await _controller!.runJavaScript(
        "if(window.validateAndApplyUploadedImage) window.validateAndApplyUploadedImage($encodedDataUrl);",
      );
    } catch (e) {
      debugPrint('Gagal memilih gambar upload: $e');
      if (mounted) {
        setState(() => _isValidatingUpload = false);
        _showUploadRuleViolationDialog(
          title: 'Gagal Memuat Foto',
          reason: 'Terjadi kesalahan saat membaca file gambar dari galeri. Silakan pilih foto lain.',
        );
      }
    }
  }

  void _switchBackToLiveCamera() {
    if (_controller == null) return;
    setState(() {
      _isUploadedImageMode = false;
      _isMirrorLocked = true;
    });
    _controller!.runJavaScript("if(window.restoreLiveCameraMode) window.restoreLiveCameraMode();");
    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted) _syncLayersToSdk();
    });
  }

  void _showUploadRuleViolationDialog({required String title, required String reason}) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F181C),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFFE91E63), width: 1.2),
        ),
        title: Row(
          children: [
            const Icon(Icons.face_retouching_off_rounded, color: Color(0xFFFF80AB), size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              reason,
              style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.06),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Syarat Foto Try-On:',
                    style: TextStyle(color: Colors.amberAccent, fontSize: 11.5, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 4),
                  Text('• Wajah terlihat jelas & tidak tertutup', style: TextStyle(color: Colors.white70, fontSize: 11)),
                  Text('• Wajah menghadap lurus ke depan kamera', style: TextStyle(color: Colors.white70, fontSize: 11)),
                  Text('• Pencahayaan cukup terang', style: TextStyle(color: Colors.white70, fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE91E63),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _pickAndValidateUploadImage();
            },
            child: const Text('Pilih Foto Lain', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // FITUR CAPTURE HASIL TRY-ON, REPORT CARD HASIL, DOWNLOAD PDF, & SHARE HASIL
  // ===========================================================================

  Future<void> _captureTryOnAndShowReportCard() async {
    if (_controller == null || _isCapturing) return;

    setState(() {
      _isCapturing = true;
      _showFlashEffect = true;
    });

    Future.delayed(const Duration(milliseconds: 160), () {
      if (mounted) setState(() => _showFlashEffect = false);
    });

    try {
      await _controller!.runJavaScript("if(window.captureTryOnSnapshot) window.captureTryOnSnapshot();");
    } catch (e) {
      debugPrint('Error trigger capture snapshot: $e');
      if (mounted) {
        setState(() => _isCapturing = false);
        _openReportCardModal(null);
      }
    }
  }

  void _openReportCardModal(Uint8List? capturedImageBytes) {
    if (mounted) {
      setState(() => _isCapturing = false);
    }

    final List<JsonMap> usedItems = [];
    double totalEstimatedPrice = 0;

    _activeMakeupStates.forEach((cat, colorHex) {
      if (colorHex != null) {
        final shadeName = _getCurrentShadeName(cat, colorHex);
        final patternIdx = _activeMakeupPatterns[cat] ?? 0;
        final patternLabel = _getPatternLabelFor(cat, patternIdx);
        final prod = _findProductMatchFor(cat, colorHex);
        final double priceVal = double.tryParse((prod['price'] ?? 0).toString()) ?? 0.0;
        totalEstimatedPrice += priceVal;

        usedItems.add({
          'category': cat,
          'color': colorHex,
          'shade_name': shadeName,
          'pattern_label': patternLabel,
          'product': prod,
        });
      }
    });

    final String displayTone = _isFreeExperiment
        ? (_experimentMode == 'warm' || _experimentMode == 'cool' || _experimentMode == 'neutral'
            ? '${_experimentMode.toUpperCase()} TONE'
            : 'FREE EXPERIMENT')
        : '${widget.undertone.toUpperCase()} UNDERTONE';

    final String formattedDate = DateFormat('dd MMM yyyy • HH:mm').format(DateTime.now());

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        bool isSharing = false;
        bool isDownloadingPdf = false;
        String? modalBannerMessage;
        String? savedPdfPath;
        bool isBannerError = false;

        return StatefulBuilder(
          builder: (ctx, setModalState) {
            void showInsideModalBanner(String msg, {String? filePath, bool isError = false}) {
              if (!modalContext.mounted) return;
              setModalState(() {
                modalBannerMessage = msg;
                savedPdfPath = filePath;
                isBannerError = isError;
              });
              Future.delayed(const Duration(seconds: 5), () {
                if (modalContext.mounted && modalBannerMessage == msg) {
                  setModalState(() {
                    modalBannerMessage = null;
                  });
                }
              });
            }

            return Container(
              height: MediaQuery.of(context).size.height * 0.90,
              decoration: const BoxDecoration(
                color: Color(0xFFFDF8FA),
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
                        padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Try-On Report Card',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF4A2333),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded, color: Color(0xFF4A2333)),
                              onPressed: () => Navigator.pop(modalContext),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
                          child: RepaintBoundary(
                            key: _reportCardKey,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: const Color(0xFFF8BBD0), width: 1.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFE91E63).withOpacity(0.10),
                                    blurRadius: 18,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Header Brand ToneMatch di dalam Report Card
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [Color(0xFF4A2333), Color(0xFF881B45)],
                                        begin: Alignment.centerLeft,
                                        end: Alignment.centerRight,
                                      ),
                                      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: const [
                                            Icon(Icons.auto_awesome, color: Colors.amberAccent, size: 16),
                                            SizedBox(width: 6),
                                            Text(
                                              'TONEMATCH LOOK REPORT',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.9,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Text(
                                          formattedDate,
                                          style: const TextStyle(color: Colors.white70, fontSize: 10),
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Preview Foto Hasil Capture Try-On
                                  Stack(
                                    children: [
                                      Container(
                                        width: double.infinity,
                                        height: 310,
                                        color: const Color(0xFF1A1417),
                                        child: capturedImageBytes != null && capturedImageBytes.isNotEmpty
                                            ? Image.memory(
                                                capturedImageBytes,
                                                fit: BoxFit.cover,
                                              )
                                            : Center(
                                                child: Column(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: const [
                                                    Icon(Icons.face_retouching_natural, size: 48, color: Colors.pinkAccent),
                                                    SizedBox(height: 8),
                                                    Text(
                                                      'Virtual Try-On Look',
                                                      style: TextStyle(color: Colors.white70, fontSize: 12),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                      ),
                                      Positioned(
                                        bottom: 12,
                                        left: 12,
                                        right: 12,
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Flexible(
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                                decoration: BoxDecoration(
                                                  color: Colors.black.withOpacity(0.72),
                                                  borderRadius: BorderRadius.circular(20),
                                                  border: Border.all(color: Colors.pinkAccent.withOpacity(0.6)),
                                                ),
                                                child: Text(
                                                  displayTone,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.bold,
                                                    letterSpacing: 0.6,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFE91E63).withOpacity(0.9),
                                                borderRadius: BorderRadius.circular(20),
                                              ),
                                              child: Text(
                                                '${usedItems.length} Layer • ${(_makeupOpacity * 100).toInt()}% Opacity',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),

                                  // Rincian Makeup & Produk
                                  Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'MAKEUP BREAKDOWN',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF7A5C61),
                                            letterSpacing: 0.8,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        if (usedItems.isEmpty)
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.all(14),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFFF5F8),
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: const Text(
                                              'Bare Face Look (Belum ada layer makeup yang diterapkan).',
                                              style: TextStyle(fontSize: 12, color: Color(0xFF4A2333)),
                                            ),
                                          )
                                        else
                                          ...usedItems.map((item) {
                                            final prod = item['product'] as JsonMap;
                                            final Color swatchColor = Color(
                                              int.parse(item['color'].toString().replaceFirst('#', '0xFF')),
                                            );
                                            return Container(
                                              margin: const EdgeInsets.only(bottom: 8),
                                              padding: const EdgeInsets.all(10),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFFF8FA),
                                                borderRadius: BorderRadius.circular(12),
                                                border: Border.all(color: const Color(0xFFFCE4EC)),
                                              ),
                                              child: Row(
                                                children: [
                                                  Container(
                                                    width: 28,
                                                    height: 28,
                                                    decoration: BoxDecoration(
                                                      color: swatchColor,
                                                      shape: BoxShape.circle,
                                                      border: Border.all(color: Colors.black12, width: 1.5),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        Row(
                                                          children: [
                                                            Text(
                                                              item['category'].toString().toUpperCase(),
                                                              style: const TextStyle(
                                                                fontSize: 9.5,
                                                                fontWeight: FontWeight.w800,
                                                                color: Color(0xFFE91E63),
                                                              ),
                                                            ),
                                                            Expanded(
                                                              child: Text(
                                                                ' • ${item['shade_name']} (${item['pattern_label']})',
                                                                maxLines: 1,
                                                                overflow: TextOverflow.ellipsis,
                                                                style: const TextStyle(
                                                                  fontSize: 9.5,
                                                                  fontWeight: FontWeight.w600,
                                                                  color: Color(0xFF7A5C61),
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        const SizedBox(height: 2),
                                                        Text(
                                                          '${prod['brand']} — ${prod['product_name']}',
                                                          style: const TextStyle(
                                                            fontSize: 11.5,
                                                            fontWeight: FontWeight.bold,
                                                            color: Color(0xFF4A2333),
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    _formatRupiah(prod['price']),
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w800,
                                                      color: Color(0xFF4A2333),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          }),

                                        if (usedItems.isNotEmpty) ...[
                                          const Divider(height: 20, color: Color(0xFFF8BBD0)),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                                                _formatRupiah(totalEstimatedPrice),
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

                      // Tombol Aksi di Bawah Modal: Download PDF & Share Report Card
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
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF4A2333),
                                  side: const BorderSide(color: Color(0xFF4A2333), width: 1.4),
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                onPressed: isDownloadingPdf
                                    ? null
                                    : () async {
                                        setModalState(() => isDownloadingPdf = true);
                                        final String? resultPath = await _downloadReportCardAsPdf();
                                        if (modalContext.mounted) {
                                          setModalState(() => isDownloadingPdf = false);
                                          if (resultPath != null) {
                                            final fileName = resultPath.split('/').last;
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
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF4A2333)),
                                      )
                                    : const Icon(Icons.picture_as_pdf_rounded, size: 18),
                                label: Text(
                                  isDownloadingPdf ? 'Menyimpan...' : 'Download PDF',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFE91E63),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                onPressed: isSharing
                                    ? null
                                    : () async {
                                        setModalState(() => isSharing = true);
                                        await _shareReportCardImage(
                                          displayTone,
                                          usedItems,
                                          totalEstimatedPrice,
                                          onStatusBanner: (msg) => showInsideModalBanner(msg),
                                        );
                                        if (modalContext.mounted) {
                                          setModalState(() => isSharing = false);
                                        }
                                      },
                                icon: isSharing
                                    ? const SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Icon(Icons.share_rounded, size: 18),
                                label: Text(
                                  isSharing ? 'Menyiapkan...' : 'Share Hasil',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // NOTIFIKASI BANNER DI DALAM HALAMAN REPORT CARD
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
                        color: isBannerError ? Colors.red.shade800 : const Color(0xFF4A2333),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          child: Row(
                            children: [
                              Icon(
                                isBannerError ? Icons.error_outline_rounded : Icons.check_circle_rounded,
                                color: isBannerError ? Colors.white : Colors.greenAccent,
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
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
                                onTap: () => setModalState(() => modalBannerMessage = null),
                                child: const Icon(Icons.close_rounded, color: Colors.white70, size: 17),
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
    );
  }

  Future<String?> _downloadReportCardAsPdf() async {
    try {
      final boundary = _reportCardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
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
      final ui.Image flattenedImage = await recorder.endRecording().toImage(imgWidth, imgHeight);

      final ByteData? rgbaData = await flattenedImage.toByteData(format: ui.ImageByteFormat.rawRgba);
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

      final String timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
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

      savedFile ??= await File('${Directory.systemTemp.path}/$fileName').writeAsBytes(pdfBytes, flush: true);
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
    final Uint8List contentBytes = Uint8List.fromList(latin1.encode(contentCmd));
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

  String _buildShareSummaryText(String displayTone, List<JsonMap> usedItems, double totalEstimatedPrice) {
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
      buffer.writeln('\nEstimasi Total: ${_formatRupiah(totalEstimatedPrice)}');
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
    final String summaryText = _buildShareSummaryText(displayTone, usedItems, totalEstimatedPrice);
    try {
      final boundary = _reportCardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary != null) {
        final ui.Image image = await boundary.toImage(pixelRatio: 2.5);
        final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final Uint8List pngBytes = byteData.buffer.asUint8List();
          final String fileName = 'tonematch_report_${DateTime.now().millisecondsSinceEpoch}.png';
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
            await _fallbackShareWithSavedFile(tempFile.path, summaryText, onStatusBanner: onStatusBanner);
            return;
          }
        }
      }
    } catch (e) {
      debugPrint('Gagal merender Report Card PNG: $e');
    }

    await _fallbackShareWithSavedFile(null, summaryText, onStatusBanner: onStatusBanner);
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

    final waUri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(summaryText)}');
    try {
      await launchUrl(waUri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  // ===========================================================================
  // DETAIL PRODUK AKTIF & DETAIL SATU PRODUK
  // ===========================================================================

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

    if (activeItems.isEmpty) return;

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
                      decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Makeup yang Digunakan',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF4A2333)),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Navigator.pop(modalContext);
                          _captureTryOnAndShowReportCard();
                        },
                        icon: const Icon(Icons.receipt_long_rounded, size: 16, color: Color(0xFFE91E63)),
                        label: const Text(
                          'Report Card',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFE91E63)),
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
                        final Color shadeColor = Color(int.parse(item['color'].replaceFirst('#', '0xFF')));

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
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFE91E63)),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      prod['product_name'].toString(),
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Color(0xFF4A2333)),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      '${prod['brand']} • ${_formatRupiah(prod['price'])}',
                                      style: const TextStyle(fontSize: 11, color: Colors.black54),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close_rounded, color: Colors.redAccent, size: 20),
                                onPressed: () {
                                  setModalState(() => activeItems.removeAt(idx));
                                  _clearSpecificCategory(catKey);
                                  if (activeItems.isEmpty) Navigator.pop(modalContext);
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.shopping_bag_outlined, color: Color(0xFFE91E63), size: 20),
                                onPressed: () => _launchMarketplace('shopee', prod['product_name'].toString(), prod['brand'].toString()),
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
        _getFallbackProductForCategory(
            _selectedCategory, _getCurrentShadeName(_selectedCategory, _selectedColor));
    final imageUrl = prod['image_url'];
    final String shadeName = _getCurrentShadeName(_selectedCategory, _selectedColor);
    final String productName = (prod['product_name'] ?? 'Makeup Item').toString();
    final String brand = (prod['brand'] ?? 'Brand Kosmetik').toString();
    final String price = _formatRupiah(prod['price'] ?? 0);
    final String undertone = (prod['undertone'] ??
            (_isFreeExperiment ? _experimentMode.toUpperCase() : widget.undertone))
        .toString()
        .toUpperCase();
    final bool isSaved = prod['is_saved'] == true;
    final String activeHex =
        _activeMakeupStates[_selectedCategory] ?? _selectedColor ?? '#E05A47';
    final Color shadeColorObj = Color(int.parse(activeHex.replaceFirst('#', '0xFF')));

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
                                child: const Icon(Icons.brush, size: 32, color: Color(0xFFE91E63)),
                              ),
                            )
                          : Container(
                              width: 72,
                              height: 72,
                              color: Colors.pink.shade50,
                              child: const Icon(Icons.brush, size: 32, color: Color(0xFFE91E63)),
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
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                            decoration: BoxDecoration(color: shadeColorObj, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Shade: $shadeName',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF4A2333)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFCE4EC),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        undertone,
                        style: const TextStyle(color: Color(0xFFE91E63), fontWeight: FontWeight.bold, fontSize: 11),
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
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => _launchMarketplace('shopee', productName, brand),
                        icon: const Icon(Icons.shopping_bag_outlined, size: 17),
                        label: const Text('Shopee', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF03AC0E),
                          side: const BorderSide(color: Color(0xFF03AC0E)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => _launchMarketplace('tokopedia', productName, brand),
                        icon: const Icon(Icons.storefront_outlined, size: 17),
                        label: const Text('Tokopedia', style: TextStyle(fontWeight: FontWeight.bold)),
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
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    Navigator.pop(modalContext);
                    _toggleSaveProduct((prod['product_id'] ?? 'fallback_id').toString(), isSaved);
                  },
                  icon: Icon(isSaved ? Icons.favorite : Icons.favorite_border, size: 18),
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
      final customHex = _rgbToHex(_customRed.toInt(), _customGreen.toInt(), _customBlue.toInt());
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
          {'name': 'Golden Butter', 'hex': '#EDD0AA'},
          {'name': 'Warm Vanilla', 'hex': '#E9C49B'},
          {'name': 'Golden Beige', 'hex': '#E5B88B'},
          {'name': 'Sunlit Sand', 'hex': '#DCAC80'},
          {'name': 'Honey Ochre', 'hex': '#D6A473'},
          {'name': 'Warm Honey', 'hex': '#D19C67'},
          {'name': 'Golden Amber', 'hex': '#C68A53'},
          {'name': 'Warm Tan', 'hex': '#B87D4B'},
          {'name': 'Toasted Bronze', 'hex': '#A66D3F'},
        ];
      } else if (effectiveTone == 'cool') {
        return [
          {'name': 'Pearl Ivory', 'hex': '#FDF0EC'},
          {'name': 'Cool Alabaster', 'hex': '#FCE8E1'},
          {'name': 'Porcelain Rose', 'hex': '#F7DFD4'},
          {'name': 'Pink Petal', 'hex': '#F2D2C4'},
          {'name': 'Cool Vanilla', 'hex': '#ECC4B2'},
          {'name': 'Shell Beige', 'hex': '#E5B8A8'},
          {'name': 'Rose Beige', 'hex': '#D8A590'},
          {'name': 'Fawn Rose', 'hex': '#CA947F'},
          {'name': 'Cool Almond', 'hex': '#BC846E'},
          {'name': 'Rose Cocoa', 'hex': '#A36B56'},
          {'name': 'Deep Espresso', 'hex': '#8C5642'},
        ];
      } else if (effectiveTone == 'neutral') {
        return [
          {'name': 'Cloud Ivory', 'hex': '#FCF0E6'},
          {'name': 'Pure Linen', 'hex': '#FAE3D4'},
          {'name': 'Natural Ivory', 'hex': '#F4D9C6'},
          {'name': 'Soft Buff', 'hex': '#EBCAB3'},
          {'name': 'Neutral Beige', 'hex': '#E2B89A'},
          {'name': 'Cashew Nude', 'hex': '#DCB294'},
          {'name': 'Medium Sand', 'hex': '#CCA07C'},
          {'name': 'Toasted Hazelnut', 'hex': '#BE8F6B'},
          {'name': 'Neutral Caramel', 'hex': '#B07F59'},
          {'name': 'Rich Pecan', 'hex': '#996845'},
          {'name': 'Deep Walnut', 'hex': '#73482D'},
        ];
      } else {
        return [
          {'name': 'Pearl Ivory', 'hex': '#FDF0EC'},
          {'name': 'Warm Alabaster', 'hex': '#FBF0D9'},
          {'name': 'Pure Linen', 'hex': '#FAE3D4'},
          {'name': 'Warm Ivory', 'hex': '#F3D6B6'},
          {'name': 'Porcelain Rose', 'hex': '#F7DFD4'},
          {'name': 'Natural Ivory', 'hex': '#F4D9C6'},
          {'name': 'Golden Beige', 'hex': '#E5B88B'},
          {'name': 'Cool Vanilla', 'hex': '#ECC4B2'},
          {'name': 'Neutral Beige', 'hex': '#E2B89A'},
          {'name': 'Warm Honey', 'hex': '#D19C67'},
          {'name': 'Rose Beige', 'hex': '#D8A590'},
          {'name': 'Medium Sand', 'hex': '#CCA07C'},
          {'name': 'Warm Tan', 'hex': '#B87D4B'},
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
        {'name': 'Bronze Copper', 'hex': '#8C5230'},
        {'name': 'Charcoal', 'hex': '#33333D'},
        {'name': 'Burgundy', 'hex': '#5A1A32'},
        {'name': 'Deep Plum', 'hex': '#4A1A4B'},
        {'name': 'Midnight Navy', 'hex': '#1B2845'},
        {'name': 'Forest Emerald', 'hex': '#1E3F2D'},
      ];
    }

    if (category == 'eyeshadow') {
      if (effectiveTone == 'warm') {
        return [
          {'name': 'Champagne Gold', 'hex': '#E5C39C'},
          {'name': 'Sunlit Amber', 'hex': '#E0A96D'},
          {'name': 'Peach Shimmer', 'hex': '#E28B6B'},
          {'name': 'Honey Mustard', 'hex': '#C68B59'},
          {'name': 'Warm Bronze', 'hex': '#B56B45'},
          {'name': 'Copper Penny', 'hex': '#AD5D3B'},
          {'name': 'Cinnamon Spice', 'hex': '#B55239'},
          {'name': 'Terracotta Clay', 'hex': '#9E4732'},
          {'name': 'Warm Mocha', 'hex': '#7D3522'},
          {'name': 'Dark Espresso', 'hex': '#542A1C'},
        ];
      } else if (effectiveTone == 'cool') {
        return [
          {'name': 'Frosty Pearl', 'hex': '#F2E6EE'},
          {'name': 'Icy Pink', 'hex': '#E8B4C8'},
          {'name': 'Rose Quartz', 'hex': '#D48BA8'},
          {'name': 'Ballet Mauve', 'hex': '#B5728D'},
          {'name': 'Cool Lilac', 'hex': '#9B59B6'},
          {'name': 'Dusty Lavender', 'hex': '#8E6A9E'},
          {'name': 'Amethyst', 'hex': '#8E44AD'},
          {'name': 'Berry Wine', 'hex': '#7A284B'},
          {'name': 'Ocean Twilight', 'hex': '#3E4E6C'},
          {'name': 'Midnight Berry', 'hex': '#3D1430'},
        ];
      } else if (effectiveTone == 'neutral') {
        return [
          {'name': 'Ivory Satin', 'hex': '#EBDDD4'},
          {'name': 'Soft Cashmere', 'hex': '#D8B4A0'},
          {'name': 'Champagne Rose', 'hex': '#D9A99A'},
          {'name': 'Nude Rose', 'hex': '#C48B84'},
          {'name': 'Taupe Silk', 'hex': '#A66F65'},
          {'name': 'Rosewood', 'hex': '#A84A5C'},
          {'name': 'Choco Latte', 'hex': '#8D4E3F'},
          {'name': 'Velvet Cocoa', 'hex': '#6E453B'},
          {'name': 'Dark Truffle', 'hex': '#47302B'},
        ];
      } else {
        return [
          {'name': 'Champagne Gold', 'hex': '#E5C39C'},
          {'name': 'Icy Pink', 'hex': '#E8B4C8'},
          {'name': 'Soft Cashmere', 'hex': '#D8B4A0'},
          {'name': 'Peach Shimmer', 'hex': '#E28B6B'},
          {'name': 'Cool Lilac', 'hex': '#9B59B6'},
          {'name': 'Nude Rose', 'hex': '#C48B84'},
          {'name': 'Cinnamon Spice', 'hex': '#B55239'},
          {'name': 'Berry Wine', 'hex': '#7A284B'},
          {'name': 'Choco Latte', 'hex': '#8D4E3F'},
          {'name': 'Terracotta', 'hex': '#9E4732'},
        ];
      }
    }

    if (category == 'blush') {
      if (effectiveTone == 'warm') {
        return [
          {'name': 'Apricot Nectar', 'hex': '#F48B72'},
          {'name': 'Peach Coral', 'hex': '#E05A47'},
          {'name': 'Tangerine Pop', 'hex': '#E86842'},
          {'name': 'Coral Reef', 'hex': '#EA6A57'},
          {'name': 'Honey Peach', 'hex': '#E08A68'},
          {'name': 'Sunlit Terracotta', 'hex': '#D96B43'},
          {'name': 'Cinnamon Flush', 'hex': '#B83B2A'},
          {'name': 'Golden Bronze', 'hex': '#C67B5C'},
          {'name': 'Spiced Chai', 'hex': '#A84A38'},
        ];
      } else if (effectiveTone == 'cool') {
        return [
          {'name': 'Sakura Pink', 'hex': '#F7A1BA'},
          {'name': 'Baby Doll Pink', 'hex': '#F285A2'},
          {'name': 'Icy Petals', 'hex': '#F08CAE'},
          {'name': 'Cotton Candy', 'hex': '#E06C9F'},
          {'name': 'Mauve Pink', 'hex': '#C85A7C'},
          {'name': 'Rose Berry', 'hex': '#B95C82'},
          {'name': 'Fuchsia Flush', 'hex': '#D81B60'},
          {'name': 'Plum Sorbet', 'hex': '#A83B5E'},
          {'name': 'Sangria Wine', 'hex': '#7A1C4B'},
        ];
      } else if (effectiveTone == 'neutral') {
        return [
          {'name': 'Cashmere Pink', 'hex': '#E89296'},
          {'name': 'Soft Peony', 'hex': '#E2726E'},
          {'name': 'Blushing Nude', 'hex': '#D97E82'},
          {'name': 'Tea Rose', 'hex': '#CF767E'},
          {'name': 'Dusty Rose', 'hex': '#C05C67'},
          {'name': 'Classic Nude', 'hex': '#B56B60'},
          {'name': 'Soft Mauve', 'hex': '#A84A5C'},
          {'name': 'Desert Rose', 'hex': '#964B54'},
        ];
      } else {
        return [
          {'name': 'Apricot Nectar', 'hex': '#F48B72'},
          {'name': 'Baby Doll Pink', 'hex': '#F285A2'},
          {'name': 'Soft Peony', 'hex': '#E2726E'},
          {'name': 'Peach Coral', 'hex': '#E05A47'},
          {'name': 'Mauve Pink', 'hex': '#C85A7C'},
          {'name': 'Dusty Rose', 'hex': '#C05C67'},
          {'name': 'Sunlit Terracotta', 'hex': '#D96B43'},
          {'name': 'Fuchsia Flush', 'hex': '#D81B60'},
          {'name': 'Classic Nude', 'hex': '#B56B60'},
        ];
      }
    }

    if (effectiveTone == 'warm') {
      return [
        {'name': 'Apricot Nude', 'hex': '#F48B72'},
        {'name': 'Peachy Nude', 'hex': '#F27961'},
        {'name': 'Peach Coral', 'hex': '#E05A47'},
        {'name': 'Papaya Punch', 'hex': '#E8523A'},
        {'name': 'Warm Nude', 'hex': '#C67B5C'},
        {'name': 'Caramel Latte', 'hex': '#B86A50'},
        {'name': 'Cinnamon', 'hex': '#B55239'},
        {'name': 'Terracotta', 'hex': '#B83B2A'},
        {'name': 'Spiced Brick', 'hex': '#9E2A2B'},
        {'name': 'Chili Pepper', 'hex': '#8C1D18'},
      ];
    } else if (effectiveTone == 'cool') {
      return [
        {'name': 'Ballet Slipper', 'hex': '#F08CAE'},
        {'name': 'Cherry Blossom', 'hex': '#E35D82'},
        {'name': 'Rosy Pink', 'hex': '#D94E78'},
        {'name': 'Mauve Pink', 'hex': '#C85A7C'},
        {'name': 'Fuchsia Pop', 'hex': '#D81B60'},
        {'name': 'Berry Rose', 'hex': '#B4002E'},
        {'name': 'Cranberry Crush', 'hex': '#9E143B'},
        {'name': 'Plum Velvet', 'hex': '#8E2457'},
        {'name': 'Deep Wine', 'hex': '#6B0F2B'},
        {'name': 'Vampy Maroon', 'hex': '#590822'},
      ];
    } else if (effectiveTone == 'neutral') {
      return [
        {'name': 'Nude Cashmere', 'hex': '#D98284'},
        {'name': 'Tea Rose', 'hex': '#D47A7E'},
        {'name': 'Blush Petal', 'hex': '#C86D73'},
        {'name': 'Dusty Rose', 'hex': '#C05C67'},
        {'name': 'Classic Nude', 'hex': '#B56B60'},
        {'name': 'Soft Mauve', 'hex': '#A84A5C'},
        {'name': 'Coral Crush', 'hex': '#D9534F'},
        {'name': 'Rosewood', 'hex': '#8F2D38'},
        {'name': 'Mocha Truffle', 'hex': '#7A3E37'},
        {'name': 'Brick Velvet', 'hex': '#73242B'},
      ];
    } else {
      return [
        {'name': 'Peachy Nude', 'hex': '#F27961'},
        {'name': 'Cherry Blossom', 'hex': '#E35D82'},
        {'name': 'Blush Petal', 'hex': '#C86D73'},
        {'name': 'Peach Coral', 'hex': '#E05A47'},
        {'name': 'Mauve Pink', 'hex': '#C85A7C'},
        {'name': 'Classic Nude', 'hex': '#B56B60'},
        {'name': 'Caramel Latte', 'hex': '#B86A50'},
        {'name': 'Berry Rose', 'hex': '#B4002E'},
        {'name': 'Rosewood', 'hex': '#8F2D38'},
        {'name': 'Terracotta', 'hex': '#B83B2A'},
        {'name': 'Plum Velvet', 'hex': '#8E2457'},
        {'name': 'Deep Wine', 'hex': '#6B0F2B'},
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
            if (widget.initialColorHex != null) {
              _syncLayersToSdk();
            } else {
              _controller?.runJavaScript("if(window.clearToneMatchMakeup) window.clearToneMatchMakeup();");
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
                  content: Text('Wajah tervalidasi! Silakan aplikasikan makeup pada foto Anda ✨'),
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
                _openReportCardModal(bytes);
              } else {
                _openReportCardModal(null);
              }
            } catch (e) {
              debugPrint('Gagal decode snapshot image: $e');
              _openReportCardModal(null);
            }
          } else if (msg.startsWith('PATTERNS:')) {
            try {
              final rawJson = msg.substring('PATTERNS:'.length);
              final decoded = json.decode(rawJson) as Map<String, dynamic>;
              if (mounted) {
                setState(() {
                  decoded.forEach((catKey, listVal) {
                    if (listVal is List) {
                      final normalizedCat = catKey == 'eyeline' ? 'eyeliner' : catKey;
                      if (_sdkPatternsByCategory.containsKey(normalizedCat)) {
                        _sdkPatternsByCategory[normalizedCat] = listVal.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final item = entry.value;
                          if (item is Map) {
                            final rawImg = (item['image'] ?? item['src'] ?? item['url'] ?? item['path'] ?? '').toString();
                            String? fullImgUrl;
                            if (rawImg.isNotEmpty) {
                              fullImgUrl = rawImg.startsWith('http')
                                  ? rawImg
                                  : '$_sdkBaseUrl${rawImg.replaceFirst(RegExp(r'^/+'), '')}';
                            }
                            return <String, dynamic>{
                              'index': idx,
                              'id': item['id'] ?? idx,
                              'label': (item['name'] ?? item['label'] ?? 'Pattern ${idx + 1}').toString(),
                              'image': fullImgUrl,
                            };
                          } else {
                            final strVal = item.toString();
                            String? fullImgUrl;
                            if (strVal.contains('.png') || strVal.contains('.jpg') || strVal.contains('.webp')) {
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
          .catch(function(err) {
            console.log('Fetch patterns.json error:', err);
          });

        // Helper menggambar foto dengan center-crop presisi agar rasio aspek identik dengan stream kamera SDK
        function drawImageCoverAligned(ctx, img, targetW, targetH) {
          var imgRatio = img.width / img.height;
          var targetRatio = targetW / targetH;
          var sx = 0, sy = 0, sWidth = img.width, sHeight = img.height;

          if (imgRatio > targetRatio) {
            sWidth = img.height * targetRatio;
            sx = (img.width - sWidth) / 2;
          } else if (imgRatio < targetRatio) {
            sHeight = img.width / targetRatio;
            sy = (img.height - sHeight) / 2;
          }
          ctx.clearRect(0, 0, targetW, targetH);
          ctx.drawImage(img, sx, sy, sWidth, sHeight, 0, 0, targetW, targetH);
        }

        // =====================================================================
        // VALIDASI & APPLY UPLOADED IMAGE (RULE: WAJAH TERLIHAT & MENGHADAP DEPAN)
        // =====================================================================
        window.validateAndApplyUploadedImage = function(dataUrl) {
          var img = new Image();
          img.crossOrigin = 'anonymous';
          img.onload = async function() {
            try {
              var faceValid = false;

              if ('FaceDetector' in window) {
                try {
                  var detector = new window.FaceDetector({ fastMode: false, maxDetectedFaces: 3 });
                  var faces = await detector.detect(img);
                  if (!faces || faces.length === 0) {
                    if (window.ToneMatchChannel) {
                      window.ToneMatchChannel.postMessage('UPLOAD_FAIL:Wajah tidak ditemukan di dalam foto. Gunakan foto close-up wajah yang jelas.');
                    }
                    return;
                  }
                  var face = faces[0];
                  var box = face.boundingBox;
                  var faceRatio = (box.width * box.height) / (img.width * img.height);
                  if (faceRatio < 0.03) {
                    if (window.ToneMatchChannel) {
                      window.ToneMatchChannel.postMessage('UPLOAD_FAIL:Ukuran wajah terlalu kecil/jauh. Gunakan foto wajah yang lebih dekat ke kamera.');
                    }
                    return;
                  }

                  if (face.landmarks && face.landmarks.length >= 2) {
                    var eyes = face.landmarks.filter(function(l) { return l.type === 'eye'; });
                    var nose = face.landmarks.find(function(l) { return l.type === 'nose'; });
                    if (eyes.length < 2) {
                      if (window.ToneMatchChannel) {
                        window.ToneMatchChannel.postMessage('UPLOAD_FAIL:Kedua mata harus terlihat jelas dan wajah tidak boleh menyamping.');
                      }
                      return;
                    }
                    var leftEye = eyes[0].locations[0];
                    var rightEye = eyes[1].locations[0];
                    var eyeMidX = (leftEye.x + rightEye.x) / 2;
                    var eyeDist = Math.abs(rightEye.x - leftEye.x);
                    var eyeDy = Math.abs(rightEye.y - leftEye.y);

                    if (eyeDist > 0 && (eyeDy / eyeDist) > 0.25) {
                      if (window.ToneMatchChannel) {
                        window.ToneMatchChannel.postMessage('UPLOAD_FAIL:Posisi kepala terlalu miring. Pastikan kepala tegak menghadap depan.');
                      }
                      return;
                    }
                    if (nose && eyeDist > 0) {
                      var noseX = nose.locations[0].x;
                      var yawOffset = Math.abs(noseX - eyeMidX) / eyeDist;
                      if (yawOffset > 0.24) {
                        if (window.ToneMatchChannel) {
                          window.ToneMatchChannel.postMessage('UPLOAD_FAIL:Wajah terdeteksi menoleh ke samping. Pastikan wajah menghadap lurus ke depan kamera.');
                        }
                        return;
                      }
                    }
                  }
                  faceValid = true;
                } catch (fdErr) {
                  console.log('FaceDetector error fallback:', fdErr);
                }
              }

              if (!faceValid) {
                var testCanvas = document.createElement('canvas');
                var tw = 240;
                var th = Math.round((img.height / img.width) * tw);
                testCanvas.width = tw;
                testCanvas.height = th;
                var tctx = testCanvas.getContext('2d');
                tctx.drawImage(img, 0, 0, tw, th);
                var imgData = tctx.getImageData(0, 0, tw, th).data;

                var leftSkin = 0, rightSkin = 0, centerSkin = 0, totalCenter = 0;
                var xStart = Math.floor(tw * 0.22);
                var xEnd = Math.floor(tw * 0.78);
                var yStart = Math.floor(th * 0.15);
                var yEnd = Math.floor(th * 0.85);
                var midX = Math.floor(tw * 0.5);

                for (var y = yStart; y < yEnd; y++) {
                  for (var x = xStart; x < xEnd; x++) {
                    var idx = (y * tw + x) * 4;
                    var r = imgData[idx], g = imgData[idx + 1], b = imgData[idx + 2];
                    totalCenter++;
                    var isSkin = (r > 65 && g > 40 && b > 20 && r > g && r > b && Math.abs(r - g) > 10);
                    if (isSkin) {
                      centerSkin++;
                      if (x < midX) leftSkin++; else rightSkin++;
                    }
                  }
                }

                var skinCoverage = centerSkin / Math.max(1, totalCenter);
                var symmetryRatio = Math.min(leftSkin, rightSkin) / Math.max(1, Math.max(leftSkin, rightSkin));

                if (skinCoverage < 0.14) {
                  if (window.ToneMatchChannel) {
                    window.ToneMatchChannel.postMessage('UPLOAD_FAIL:Wajah tidak terlihat jelas pada bagian tengah foto. Pastikan wajah berada di tengah & cukup terang.');
                  }
                  return;
                }
                if (symmetryRatio < 0.48) {
                  if (window.ToneMatchChannel) {
                    window.ToneMatchChannel.postMessage('UPLOAD_FAIL:Posisi wajah tidak simetris / tidak menghadap lurus ke depan kamera.');
                  }
                  return;
                }
                faceValid = true;
              }

              // Samakan resolusi canvas foto dengan resolusi stream video kamera aktif agar koordinat AR makeup 100% align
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
              drawImageCoverAligned(lctx, img, targetW, targetH);

              window.__uploadedImageObj = img;
              window.__uploadedTargetW = targetW;
              window.__uploadedTargetH = targetH;
              window.__isUploadedMode = true;
              window.__isCameraMirrored = false;

              if (window.__uploadLoopTimer) clearInterval(window.__uploadLoopTimer);
              window.__uploadLoopTimer = setInterval(function() {
                if (window.__isUploadedMode && window.__uploadedImageObj) {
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

        // Memulihkan stream kamera live secara aman tanpa freeze saat keluar dari mode upload foto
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
              } catch (camErr) {
                console.log('Re-acquire camera error:', camErr);
              }
            }
          }
          window.applyCameraOrientation();
        };

        // Menangani lifecycle aplikasi saat minimize / resume agar WebGL & kamera tidak freeze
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

        // =====================================================================
        // CAPTURE SNAPSHOT (KAMERA LIVE MAUPUN UPLOADED IMAGE + MAKEUP AR)
        // =====================================================================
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

                var w = 720;
                var h = 1280;
                if (window.__isUploadedMode && window.__uploadedTargetW && window.__uploadedTargetH) {
                  w = window.__uploadedTargetW;
                  h = window.__uploadedTargetH;
                } else if (validCanvases.length > 0) {
                  var topC = validCanvases[validCanvases.length - 1];
                  w = topC.width;
                  h = topC.height;
                } else if (activeVideo) {
                  w = activeVideo.videoWidth;
                  h = activeVideo.videoHeight;
                }

                var outCanvas = document.createElement('canvas');
                outCanvas.width = w;
                outCanvas.height = h;
                var ctx = outCanvas.getContext('2d');

                ctx.save();
                if (window.__isCameraMirrored && !window.__isUploadedMode) {
                  ctx.translate(w, 0);
                  ctx.scale(-1, 1);
                }

                if (window.__isUploadedMode && window.__uploadedImageObj) {
                  drawImageCoverAligned(ctx, window.__uploadedImageObj, w, h);
                } else if (activeVideo) {
                  ctx.drawImage(activeVideo, 0, 0, w, h);
                }

                for (var j = 0; j < validCanvases.length; j++) {
                  try {
                    ctx.drawImage(validCanvases[j], 0, 0, w, h);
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
            }, 30);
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
            var btns = document.querySelectorAll('button, [role="tab"], [role="button"]');
            for (var i = 0; i < btns.length; i++) {
              var txt = (btns[i].textContent || '').trim().toLowerCase();
              if (txt === 'shape' || txt === 'reshape' || txt === 'face shape' || txt === 'morph' || txt === 'beauty') {
                btns[i].click();
                var resetBtns = document.querySelectorAll('button');
                for (var j = 0; j < resetBtns.length; j++) {
                  var rt = (resetBtns[j].textContent || '').trim().toLowerCase();
                  if (rt.includes('reset') || rt.includes('default') || rt.includes('clear') || rt === '0') {
                    resetBtns[j].click();
                  }
                }
                var sliders = document.querySelectorAll('input[type="range"]');
                for (var s = 0; s < sliders.length; s++) {
                  if (sliders[s].value !== '0') {
                    sliders[s].value = '0';
                    sliders[s].dispatchEvent(new Event('input', { bubbles: true }));
                    sliders[s].dispatchEvent(new Event('change', { bubbles: true }));
                  }
                }
              }
            }
          } catch (e) {}
        };

        window.applyCameraOrientation = function() {
          var shouldMirror = window.__isCameraMirrored && !window.__isUploadedMode;
          var scaleVal = shouldMirror ? 'scaleX(-1)' : 'scaleX(1)';
          var mediaEls = document.querySelectorAll('video, canvas');
          for (var i = 0; i < mediaEls.length; i++) {
            if (mediaEls[i].id === 'tonematch-uploaded-source-canvas') continue;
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
            } else {
              if (isBefore) {
                window.clearToneMatchMakeup();
              } else if (activeList) {
                window.syncAndApplyLayers(activeList, 0.80);
              }
            }
          } catch (e) {}
        };

        window.syncAndApplyLayers = function(activeList, opacityVal) {
          try {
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
          window.clearToneMatchMakeup();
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
    _controller!.runJavaScript("if(window.setCameraMirror) window.setCameraMirror($_isMirrorLocked);");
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
    if (currentActive != null && currentActive.toLowerCase() == hexColor.toLowerCase()) {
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

  void _applyTemplate(JsonMap templateLayers) {
    setState(() {
      templateLayers.forEach((cat, hex) {
        if (_activeMakeupStates.containsKey(cat)) {
          _activeMakeupStates[cat] = hex.toString();
        }
      });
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
    _controller!.runJavaScript("if(window.clearToneMatchMakeup) window.clearToneMatchMakeup();");
  }

  @override
  Widget build(BuildContext context) {
    final List<StringMap> palettes = _getPalettesForCategory(_selectedCategory);
    final List<JsonMap> sdkPatterns = _getPatternsForCategory(_selectedCategory);
    final bool isCurrentCategoryActive = _activeMakeupStates[_selectedCategory] != null;
    final bool hasAnyActiveMakeup = _activeMakeupStates.values.any((e) => e != null);
    final String? activeColorForCurrentCat = _activeMakeupStates[_selectedCategory];
    final int activePatternIdx = _activeMakeupPatterns[_selectedCategory] ?? 0;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Kamera & WebView AR
          if (_isPermissionGranted && _controller != null)
            Positioned.fill(
              child: WebViewWidget(controller: _controller!),
            )
          else if (!_isEngineLoading && !_isPermissionGranted)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.videocam_off_outlined, size: 54, color: Colors.white54),
                    const SizedBox(height: 12),
                    const Text(
                      'Izin Kamera Diperlukan',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE91E63)),
                      onPressed: () => openAppSettings(),
                      child: const Text('Buka Pengaturan', style: TextStyle(color: Colors.white)),
                    ),
                  ],
                ),
              ),
            ),

          // Efek Flash Kamera saat Capture
          if (_showFlashEffect)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(color: Colors.white.withOpacity(0.85)),
              ),
            ),

          // Overlay Loading Validasi Wajah saat Upload Image
          if (_isValidatingUpload)
            Container(
              color: Colors.black87,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    CircularProgressIndicator(color: Color(0xFFE91E63)),
                    SizedBox(height: 14),
                    Text(
                      'Memvalidasi posisi wajah & arah pandang...',
                      style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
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

          // HEADER MINIMALIS
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  _buildCircleIconBtn(
                    icon: Icons.arrow_back_ios_new_rounded,
                    onTap: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.45),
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
                  ),
                  const SizedBox(width: 8),
                  _buildCircleIconBtn(
                    icon: Icons.add_photo_alternate_outlined,
                    color: _isUploadedImageMode ? Colors.amberAccent : Colors.white,
                    onTap: _pickAndValidateUploadImage,
                  ),
                  const SizedBox(width: 6),
                  if (!_isUploadedImageMode) ...[
                    _buildCircleIconBtn(
                      icon: Icons.flip_rounded,
                      color: _isMirrorLocked ? Colors.amberAccent : Colors.white,
                      onTap: _toggleCameraMirror,
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (hasAnyActiveMakeup) ...[
                    _buildCircleIconBtn(
                      icon: Icons.shopping_bag_outlined,
                      onTap: _showAllActiveProducts,
                    ),
                    const SizedBox(width: 6),
                  ],
                  _buildCircleIconBtn(
                    icon: Icons.camera_alt_rounded,
                    color: const Color(0xFFFF80AB),
                    onTap: _captureTryOnAndShowReportCard,
                  ),
                ],
              ),
            ),
          ),

          // BANNER MODE UPLOADED IMAGE (Opsi kembali ke Kamera Live)
          if (_isUploadedImageMode && !_isComparingBefore)
            Positioned(
              top: MediaQuery.of(context).padding.top + 62,
              left: 0,
              right: 0,
              child: Center(
                child: GestureDetector(
                  onTap: _switchBackToLiveCamera,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.75),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.amberAccent, width: 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.photo_camera_front_rounded, size: 14, color: Colors.amberAccent),
                        SizedBox(width: 6),
                        Text(
                          'MODE FOTO UPLOAD • Kembali ke Kamera Live',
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

          // BADGE MODE BEFORE
          if (_isComparingBefore)
            Positioned(
              top: MediaQuery.of(context).padding.top + 64,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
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

          // PANEL KONTROL MINIMALIS DI BAWAH
          if (!_isEngineLoading)
            Align(
              alignment: Alignment.bottomCenter,
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasAnyActiveMakeup)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            GestureDetector(
                              onTap: _clearAllMakeup,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.55),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: Colors.white24),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Icon(Icons.refresh_rounded, size: 14, color: Colors.white),
                                    SizedBox(width: 5),
                                    Text(
                                      'Reset',
                                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => _setBeforeComparison(!_isComparingBefore),
                              onLongPressStart: (_) => _setBeforeComparison(true),
                              onLongPressEnd: (_) => _setBeforeComparison(false),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                decoration: BoxDecoration(
                                  color: _isComparingBefore
                                      ? Colors.amberAccent
                                      : Colors.black.withOpacity(0.55),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: _isComparingBefore ? Colors.amberAccent : Colors.white24,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.compare_rounded,
                                      size: 14,
                                      color: _isComparingBefore ? Colors.black : Colors.white,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      'Compare',
                                      style: TextStyle(
                                        color: _isComparingBefore ? Colors.black : Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Kartu Panel Kontrol
                    Container(
                      margin: const EdgeInsets.fromLTRB(12, 2, 12, 10),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141013).withOpacity(0.88),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() => _isPanelExpanded = !_isPanelExpanded),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: isCurrentCategoryActive ? const Color(0xFFE91E63) : Colors.white38,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _selectedCategory.toUpperCase(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                  ],
                                ),
                                Icon(
                                  _isPanelExpanded
                                      ? Icons.keyboard_arrow_down_rounded
                                      : Icons.keyboard_arrow_up_rounded,
                                  color: Colors.white70,
                                  size: 22,
                                ),
                              ],
                            ),
                          ),

                          if (_isPanelExpanded) ...[
                            const SizedBox(height: 8),

                            // 1. Tab Kategori Minimalis
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: _categories.map((cat) {
                                  final String catId = cat['id'].toString();
                                  final String catLabel = cat['label'].toString();
                                  final bool isSelected = _selectedCategory == catId;
                                  final bool hasActiveMakeup = _activeMakeupStates[catId] != null;

                                  return GestureDetector(
                                    onTap: () {
                                      if (isSelected && hasActiveMakeup) {
                                        _clearSpecificCategory(catId);
                                      } else {
                                        setState(() => _selectedCategory = catId);
                                        _updateMatchedProduct();
                                      }
                                    },
                                    child: Container(
                                      margin: const EdgeInsets.only(right: 6),
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: isSelected ? const Color(0xFFE91E63) : Colors.white.withOpacity(0.08),
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            catLabel,
                                            style: TextStyle(
                                              color: isSelected ? Colors.white : Colors.white70,
                                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                              fontSize: 11,
                                            ),
                                          ),
                                          if (hasActiveMakeup) ...[
                                            const SizedBox(width: 4),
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
                            const SizedBox(height: 10),

                            // 2. Pilihan Pattern Asli dari SDK
                            SizedBox(
                              height: 32,
                              child: ListView.builder(
                                scrollDirection: Axis.horizontal,
                                itemCount: sdkPatterns.length,
                                itemBuilder: (context, index) {
                                  final pat = sdkPatterns[index];
                                  final int pIdx = (pat['index'] as int?) ?? index;
                                  final String pLabel = pat['label'].toString();
                                  final String? pImage = pat['image']?.toString();
                                  final bool isPatternSelected =
                                      isCurrentCategoryActive && activePatternIdx == pIdx;

                                  return GestureDetector(
                                    onTap: () => _togglePatternPushPull(pIdx),
                                    child: Container(
                                      margin: const EdgeInsets.only(right: 6),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: isPatternSelected
                                            ? Colors.white
                                            : Colors.white.withOpacity(0.07),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: isPatternSelected ? Colors.white : Colors.white12,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (pImage != null && pImage.isNotEmpty) ...[
                                            ClipRRect(
                                              borderRadius: BorderRadius.circular(4),
                                              child: Image.network(
                                                pImage,
                                                width: 16,
                                                height: 16,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                          ],
                                          Text(
                                            pLabel,
                                            style: TextStyle(
                                              color: isPatternSelected ? Colors.black : Colors.white70,
                                              fontSize: 10.5,
                                              fontWeight: isPatternSelected ? FontWeight.bold : FontWeight.w500,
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

                            // 3. Pilihan Warna (Swatches Minimalis)
                            SizedBox(
                              height: 50,
                              child: ListView.builder(
                                scrollDirection: Axis.horizontal,
                                itemCount: palettes.length,
                                itemBuilder: (context, idx) {
                                  final item = palettes[idx];
                                  final String hex = item['hex'].toString();
                                  final String shadeName = item['name'].toString();
                                  final bool isSelected = isCurrentCategoryActive &&
                                      activeColorForCurrentCat?.toLowerCase() == hex.toLowerCase();
                                  final Color colorObj = Color(int.parse(hex.replaceFirst('#', '0xFF')));

                                  return GestureDetector(
                                    onTap: () => _toggleColorPushPull(hex),
                                    child: Container(
                                      margin: const EdgeInsets.only(right: 10),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          AnimatedContainer(
                                            duration: const Duration(milliseconds: 150),
                                            width: isSelected ? 30 : 26,
                                            height: isSelected ? 30 : 26,
                                            decoration: BoxDecoration(
                                              color: colorObj,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: isSelected ? Colors.white : Colors.white30,
                                                width: isSelected ? 2.2 : 1.0,
                                              ),
                                            ),
                                            child: isSelected
                                                ? const Icon(Icons.close_rounded, size: 13, color: Colors.white)
                                                : null,
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            shadeName,
                                            style: TextStyle(
                                              color: isSelected ? Colors.white : Colors.white54,
                                              fontSize: 8.5,
                                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 6),

                            // 4. Slider Opacity + Tombol Return Default (80%)
                            Row(
                              children: [
                                const Text(
                                  'Opacity',
                                  style: TextStyle(color: Colors.white54, fontSize: 10),
                                ),
                                Expanded(
                                  child: SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 2.5,
                                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
                                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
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
                                  style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(width: 6),
                                GestureDetector(
                                  onTap: () {
                                    if ((_makeupOpacity - _defaultMakeupOpacity).abs() > 0.005) {
                                      setState(() => _makeupOpacity = _defaultMakeupOpacity);
                                      _syncLayersToSdk();
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: (_makeupOpacity - _defaultMakeupOpacity).abs() > 0.005
                                          ? const Color(0xFFE91E63).withOpacity(0.25)
                                          : Colors.white.withOpacity(0.06),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: (_makeupOpacity - _defaultMakeupOpacity).abs() > 0.005
                                            ? const Color(0xFFFF80AB)
                                            : Colors.white12,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.restart_alt_rounded,
                                          size: 12,
                                          color: (_makeupOpacity - _defaultMakeupOpacity).abs() > 0.005
                                              ? const Color(0xFFFF80AB)
                                              : Colors.white38,
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          'Default',
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w600,
                                            color: (_makeupOpacity - _defaultMakeupOpacity).abs() > 0.005
                                                ? const Color(0xFFFF80AB)
                                                : Colors.white38,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            // 5. Mode Free Experiment & Preset (Ringkas)
                            if (_isFreeExperiment) ...[
                              const SizedBox(height: 4),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    _buildModeChip('Preset', 'preset'),
                                    const SizedBox(width: 5),
                                    _buildModeChip('Warm', 'warm'),
                                    const SizedBox(width: 5),
                                    _buildModeChip('Cool', 'cool'),
                                    const SizedBox(width: 5),
                                    _buildModeChip('Neutral', 'neutral'),
                                    const SizedBox(width: 5),
                                    _buildModeChip('RGB', 'custom'),
                                  ],
                                ),
                              ),
                              if (_experimentMode == 'custom') ...[
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    _buildMiniRgbSlider('R', _customRed, Colors.redAccent, (v) => _customRed = v),
                                    _buildMiniRgbSlider('G', _customGreen, Colors.greenAccent, (v) => _customGreen = v),
                                    _buildMiniRgbSlider('B', _customBlue, Colors.blueAccent, (v) => _customBlue = v),
                                  ],
                                ),
                              ],
                            ],

                            const SizedBox(height: 6),

                            // 6. Preset Look Instan
                            SizedBox(
                              height: 26,
                              child: ListView.builder(
                                scrollDirection: Axis.horizontal,
                                itemCount: _makeupTemplates.length,
                                itemBuilder: (context, idx) {
                                  final tpl = _makeupTemplates[idx];
                                  return GestureDetector(
                                    onTap: () => _applyTemplate(JsonMap.from(tpl['layers'] as Map)),
                                    child: Container(
                                      margin: const EdgeInsets.only(right: 6),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE91E63).withOpacity(0.18),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: const Color(0xFFE91E63).withOpacity(0.35)),
                                      ),
                                      child: Text(
                                        tpl['name'].toString(),
                                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),

                            const SizedBox(height: 8),

                            // 7. Kartu Produk Terkait
                            GestureDetector(
                              onTap: _showMatchedProductDetail,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.06),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _matchedProduct != null
                                            ? '${_matchedProduct!['brand']} • ${_matchedProduct!['product_name']}'
                                            : 'Rekomendasi ${_selectedCategory.toUpperCase()}',
                                        style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w500),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    const Text(
                                      'Detail ›',
                                      style: TextStyle(color: Color(0xFFFF80AB), fontSize: 10.5, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                            ),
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

  Widget _buildCircleIconBtn({
    required IconData icon,
    required VoidCallback onTap,
    Color color = Colors.white,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.45),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white12),
        ),
        child: Icon(icon, color: color, size: 17),
      ),
    );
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
          Text(label, style: TextStyle(color: activeColor, fontSize: 9.5, fontWeight: FontWeight.bold)),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4.5),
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
                    final hex = _rgbToHex(_customRed.toInt(), _customGreen.toInt(), _customBlue.toInt());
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
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFE91E63) : Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white70,
            fontSize: 9.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}