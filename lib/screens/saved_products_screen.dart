import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../utils/app_notifier.dart';
import 'virtual_try_on_screen.dart';

class SavedProductsScreen extends StatefulWidget {
  const SavedProductsScreen({super.key});

  @override
  State<SavedProductsScreen> createState() => _SavedProductsScreenState();
}

class _SavedProductsScreenState extends State<SavedProductsScreen> {
  final String baseUrl = 'http://10.4.89.111:8000';
  String _currentUid = 'usr_dummy_01';
  List<dynamic> _favorites = [];
  bool _isLoading = true;
  String _selectedCategory = 'Semua';

  // State Fitur Compare Produk (Max 2)
  bool _isCompareMode = false;
  final List<dynamic> _selectedForCompare = [];

  final List<String> _categories = [
    'Semua',
    'lipstick',
    'blush',
    'foundation',
    'eyeshadow',
    'eyeliner',
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _currentUid = prefs.getString('user_uid') ?? 'usr_dummy_01';
    });
    await _fetchFavorites();
  }

  Future<void> _fetchFavorites() async {
    setState(() => _isLoading = true);
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/v1/products/saved?user_uid=$_currentUid'))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded['success'] == true && mounted) {
          setState(() {
            _favorites = decoded['data'] ?? [];
            _selectedForCompare.clear();
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetch favorites: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _removeFavorite(String productId) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/api/v1/products/$productId/save'),
        headers: {
          'Content-Type': 'application/json',
          'X-User-Uid': _currentUid,
        },
        body: jsonEncode({'user_uid': _currentUid}),
      );
      if (response.statusCode == 200) {
        AppNotifier.info(
          'Produk dihapus dari daftar favorit.',
          title: 'Dihapus',
        );
        _fetchFavorites();
      }
    } catch (e) {
      AppNotifier.error('Gagal menghapus produk favorit.');
    }
  }

  Future<void> _launchMarketplace(
      String platform, String productName, String brand) async {
    final q = Uri.encodeComponent('$brand $productName');
    final uri = platform == 'shopee'
        ? Uri.parse('[https://shopee.co.id/search?keyword=$q](https://shopee.co.id/search?keyword=$q)')
        : Uri.parse('[https://www.tokopedia.com/search?st=product&q=$q](https://www.tokopedia.com/search?st=product&q=$q)');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      AppNotifier.error('Tidak dapat membuka browser/aplikasi.');
    }
  }

  void _toggleCompareSelection(dynamic product) {
    setState(() {
      final exists = _selectedForCompare
          .any((p) => p['product_id'] == product['product_id']);
      if (exists) {
        _selectedForCompare
            .removeWhere((p) => p['product_id'] == product['product_id']);
      } else {
        if (_selectedForCompare.length >= 2) {
          AppNotifier.warning(
            'Maksimal pilih 2 produk untuk dibandingkan.',
            title: 'Batas Perbandingan',
          );
          return;
        }
        _selectedForCompare.add(product);
      }
    });
  }

  String _formatRupiah(dynamic val) {
    final num number = val is num ? val : (num.tryParse(val.toString()) ?? 0);
    final str = number.toInt().toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
  }

  void _showComparisonModal() {
    if (_selectedForCompare.length < 2) return;
    final p1 = _selectedForCompare[0];
    final p2 = _selectedForCompare[1];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          top: 20,
          left: 20,
          right: 20,
          bottom: MediaQuery.of(context).padding.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Perbandingan Produk Favorit',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF4A2333),
                ),
              ),
              const SizedBox(height: 16),
              Table(
                border: TableBorder.all(
                  color: const Color(0xFFF8BBD0),
                  borderRadius: BorderRadius.circular(12),
                ),
                columnWidths: const {
                  0: FlexColumnWidth(1.1),
                  1: FlexColumnWidth(1.5),
                  2: FlexColumnWidth(1.5),
                },
                children: [
                  _buildCompareRow('Item', p1['product_name'] ?? '-',
                      p2['product_name'] ?? '-',
                      isHeader: true),
                  _buildCompareRow(
                      'Brand', p1['brand'] ?? '-', p2['brand'] ?? '-'),
                  _buildCompareRow(
                      'Harga',
                      _formatRupiah(p1['price']),
                      _formatRupiah(p2['price']),
                      highlightCheaper: true,
                      p1Price: p1['price'],
                      p2Price: p2['price']),
                  _buildCompareRow(
                      'Kategori',
                      (p1['category'] ?? '-').toString().toUpperCase(),
                      (p2['category'] ?? '-').toString().toUpperCase()),
                  _buildCompareRow(
                      'Undertone',
                      (p1['undertone'] ?? 'All').toString().toUpperCase(),
                      (p2['undertone'] ?? 'All').toString().toUpperCase()),
                  _buildCompareRow('Shade', p1['shade'] ?? 'Standard',
                      p2['shade'] ?? 'Standard'),
                ],
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE91E63),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text('Tutup Perbandingan',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  TableRow _buildCompareRow(
    String label,
    String val1,
    String val2, {
    bool isHeader = false,
    bool highlightCheaper = false,
    dynamic p1Price,
    dynamic p2Price,
  }) {
    final num n1 = p1Price is num ? p1Price : 0;
    final num n2 = p2Price is num ? p2Price : 0;

    return TableRow(
      decoration: BoxDecoration(
        color: isHeader ? const Color(0xFFFFF5F8) : Colors.white,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: Color(0xFF7A5C61),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Text(
            val1,
            style: TextStyle(
              fontWeight: isHeader || (highlightCheaper && n1 > 0 && n1 <= n2)
                  ? FontWeight.bold
                  : FontWeight.normal,
              fontSize: 12,
              color: highlightCheaper && n1 > 0 && n1 <= n2
                  ? Colors.green.shade700
                  : const Color(0xFF4A2333),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Text(
            val2,
            style: TextStyle(
              fontWeight: isHeader || (highlightCheaper && n2 > 0 && n2 <= n1)
                  ? FontWeight.bold
                  : FontWeight.normal,
              fontSize: 12,
              color: highlightCheaper && n2 > 0 && n2 <= n1
                  ? Colors.green.shade700
                  : const Color(0xFF4A2333),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _selectedCategory == 'Semua'
        ? _favorites
        : _favorites
            .where((p) =>
                (p['category'] ?? '').toString().toLowerCase() ==
                _selectedCategory.toLowerCase())
            .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFFFF5F8),
      appBar: AppBar(
        title: const Text('Produk Favorit'),
        actions: [
          if (_favorites.length >= 2)
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _isCompareMode = !_isCompareMode;
                  _selectedForCompare.clear();
                });
                if (_isCompareMode) {
                  AppNotifier.info(
                    'Pilih 2 produk untuk dibandingkan spesifikasinya.',
                    title: 'Mode Bandingkan',
                  );
                }
              },
              icon: Icon(
                _isCompareMode ? Icons.close : Icons.compare_arrows,
                color: const Color(0xFFE91E63),
                size: 20,
              ),
              label: Text(
                _isCompareMode ? 'Batal' : 'Bandingkan',
                style: const TextStyle(
                  color: Color(0xFFE91E63),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: _isCompareMode && _selectedForCompare.length == 2
          ? FloatingActionButton.extended(
              backgroundColor: const Color(0xFFE91E63),
              foregroundColor: Colors.white,
              onPressed: _showComparisonModal,
              icon: const Icon(Icons.analytics_outlined),
              label: const Text('Bandingkan 2 Produk',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            )
          : null,
      body: Column(
        children: [
          // Filter Kategori Horizontal
          SizedBox(
            height: 46,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _categories.length,
              itemBuilder: (context, index) {
                final cat = _categories[index];
                final isSelected = _selectedCategory == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      cat == 'Semua'
                          ? 'Semua (${_favorites.length})'
                          : cat[0].toUpperCase() + cat.substring(1),
                    ),
                    selected: isSelected,
                    selectedColor: const Color(0xFFE91E63),
                    labelStyle: TextStyle(
                      color:
                          isSelected ? Colors.white : const Color(0xFF4A2333),
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                    backgroundColor: Colors.white,
                    side: BorderSide(
                      color: isSelected
                          ? const Color(0xFFE91E63)
                          : const Color(0xFFF8BBD0),
                    ),
                    onSelected: (_) => setState(() => _selectedCategory = cat),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),

          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFFE91E63)),
                  )
                : filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.favorite_border,
                                size: 64, color: Colors.pink.shade200),
                            const SizedBox(height: 12),
                            const Text(
                              'Belum ada produk favorit tersimpan',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF4A2333),
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Simpan produk dari hasil scan atau Virtual Try-On!',
                              style: TextStyle(
                                  fontSize: 12, color: Color(0xFF7A5C61)),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        color: const Color(0xFFE91E63),
                        onRefresh: _fetchFavorites,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final item = filtered[index];
                            final bool isSelectedForCompare =
                                _selectedForCompare.any((p) =>
                                    p['product_id'] == item['product_id']);
                            final String imgUrl =
                                (item['image_url'] ?? '').toString();

                            return GestureDetector(
                              onTap: _isCompareMode
                                  ? () => _toggleCompareSelection(item)
                                  : null,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: isSelectedForCompare
                                        ? const Color(0xFFE91E63)
                                        : const Color(0xFFF8BBD0),
                                    width: isSelectedForCompare ? 2 : 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.pink.withOpacity(0.05),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        if (_isCompareMode)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                                right: 10),
                                            child: Icon(
                                              isSelectedForCompare
                                                  ? Icons.check_circle
                                                  : Icons
                                                      .radio_button_unchecked,
                                              color: const Color(0xFFE91E63),
                                            ),
                                          ),
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          child: imgUrl.isNotEmpty
                                              ? Image.network(
                                                  imgUrl,
                                                  width: 68,
                                                  height: 68,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      Container(
                                                    width: 68,
                                                    height: 68,
                                                    color: Colors.pink.shade50,
                                                    child: const Icon(
                                                        Icons.brush,
                                                        color:
                                                            Color(0xFFE91E63)),
                                                  ),
                                                )
                                              : Container(
                                                  width: 68,
                                                  height: 68,
                                                  color: Colors.pink.shade50,
                                                  child: const Icon(Icons.brush,
                                                      color: Color(0xFFE91E63)),
                                                ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                (item['brand'] ?? 'Brand')
                                                    .toString(),
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: Color(0xFFE91E63),
                                                ),
                                              ),
                                              Text(
                                                (item['product_name'] ??
                                                        'Produk')
                                                    .toString(),
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.bold,
                                                  color: Color(0xFF4A2333),
                                                ),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                _formatRupiah(item['price']),
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF4A2333),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.favorite,
                                              color: Color(0xFFE91E63)),
                                          onPressed: () => _removeFavorite(
                                              item['product_id'].toString()),
                                        ),
                                      ],
                                    ),
                                    const Divider(
                                        height: 18, color: Color(0xFFFFF0F5)),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor:
                                                  const Color(0xFFE91E63),
                                              side: const BorderSide(
                                                  color: Color(0xFFF8BBD0)),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 8),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          10)),
                                            ),
                                            onPressed: () {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      VirtualTryOnScreen(
                                                    undertone:
                                                        (item['undertone'] ??
                                                                'neutral')
                                                            .toString(),
                                                    initialCategory:
                                                        (item['category'] ??
                                                                'lipstick')
                                                            .toString(),
                                                    initialColorHex:
                                                        (item['color_hex'] ??
                                                                '#E05A47')
                                                            .toString(),
                                                    initialProductName:
                                                        item['product_name']
                                                            ?.toString(),
                                                  ),
                                                ),
                                              );
                                            },
                                            icon: const Icon(
                                                Icons.face_retouching_natural,
                                                size: 16),
                                            label: const Text('Try-On',
                                                style: TextStyle(fontSize: 12)),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  const Color(0xFFEE4D2D),
                                              foregroundColor: Colors.white,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 8),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          10)),
                                            ),
                                            onPressed: () => _launchMarketplace(
                                                'shopee',
                                                item['product_name'] ?? '',
                                                item['brand'] ?? ''),
                                            icon: const Icon(
                                                Icons.shopping_bag_outlined,
                                                size: 16),
                                            label: const Text('Shopee',
                                                style: TextStyle(fontSize: 12)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}