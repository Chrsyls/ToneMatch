import 'dart:ui';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../widgets/dynamic_background.dart';
import '../utils/app_notifier.dart';

class AdminProductScreen extends StatefulWidget {
  const AdminProductScreen({super.key});

  @override
  State<AdminProductScreen> createState() => _AdminProductScreenState();
}

class _AdminProductScreenState extends State<AdminProductScreen> {
  List<dynamic> _products = [];
  bool _isLoading = true;
  final String baseUrl = 'http://10.4.89.111:8000';

  @override
  void initState() {
    super.initState();
    _fetchProducts();
  }

  Future<void> _fetchProducts() async {
    setState(() => _isLoading = true);
    try {
      final res = await http.get(Uri.parse('$baseUrl/api/v1/products'));
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data['success'] == true) {
          setState(() {
            _products = data['data'] ?? [];
            _isLoading = false;
          });
          return;
        }
      }
      setState(() => _isLoading = false);
    } catch (e) {
      debugPrint('Error fetching products: $e');
      setState(() => _isLoading = false);
    }
  }

  // MODAL PENARIKAN KATALOG OTOMATIS
  Future<void> _showScrapeDialog() async {
    final TextEditingController brandController = TextEditingController();
    bool isScraping = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: const Text(
                'Tarik Data Kosmetik',
                style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF4A2333)),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Ketik nama brand (contoh: Maybelline, Wardah, Emina, Skintific, Make Over). Kategori undertone akan dideteksi oleh sistem secara otomatis.',
                      style: TextStyle(fontSize: 13, color: Colors.black87),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: brandController,
                      decoration: const InputDecoration(
                        labelText: 'Nama Brand',
                        border: OutlineInputBorder(),
                        isDense: true,
                        hintText: 'Cth: Wardah',
                      ),
                    ),
                    if (isScraping)
                      const Padding(
                        padding: EdgeInsets.only(top: 24.0),
                        child: Center(child: CircularProgressIndicator(color: Color(0xFFE91E63))),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isScraping ? null : () => Navigator.pop(context),
                  child: const Text('Batal', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE91E63)),
                  onPressed: isScraping
                      ? null
                      : () async {
                          if (brandController.text.trim().isEmpty) {
                            AppNotifier.warning('Nama Brand tidak boleh kosong!');
                            return;
                          }

                          setStateDialog(() => isScraping = true);
                          try {
                            final response = await http.post(
                              Uri.parse('$baseUrl/api/v1/admin/products/scrape'),
                              headers: {'Content-Type': 'application/json'},
                              body: jsonEncode({
                                'brand': brandController.text.trim(),
                              }),
                            );

                            final data = json.decode(response.body);
                            if (response.statusCode == 200 && data['success'] == true) {
                              if (mounted) Navigator.pop(context);
                              AppNotifier.success(data['message'] ?? 'Katalog berhasil ditarik!');
                              _fetchProducts();
                            } else {
                              throw Exception(
                                data['error'] ?? data['message'] ?? 'Gagal memproses data',
                              );
                            }
                          } catch (e) {
                            AppNotifier.error(e.toString().replaceAll('Exception: ', ''));
                          } finally {
                            if (mounted && isScraping) {
                              setStateDialog(() => isScraping = false);
                            }
                          }
                        },
                  child: const Text('Tarik Katalog', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // MODAL TAMBAH / EDIT PRODUK MANUAL
  void _showAddEditModal({Map<String, dynamic>? product}) {
    final nameController = TextEditingController(text: product?['product_name'] ?? '');
    final brandController = TextEditingController(text: product?['brand'] ?? '');
    final priceController = TextEditingController(text: product?['price']?.toString() ?? '');
    final imageController = TextEditingController(text: product?['image_url'] ?? '');
    String undertone = product?['undertone'] ?? 'warm';
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 24,
                right: 24,
                top: 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product == null ? 'Tambah Produk Baru' : 'Edit Produk',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF4A2333),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Nama Produk',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: brandController,
                      decoration: const InputDecoration(
                        labelText: 'Brand',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: priceController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Harga (Rp)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: imageController,
                      decoration: const InputDecoration(
                        labelText: 'URL Gambar Produk (Opsional)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Target Undertone:',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF7A5C61)),
                    ),
                    DropdownButtonFormField<String>(
                      value: undertone,
                      items: const [
                        DropdownMenuItem(value: 'warm', child: Text('Warm')),
                        DropdownMenuItem(value: 'cool', child: Text('Cool')),
                        DropdownMenuItem(value: 'neutral', child: Text('Neutral')),
                      ],
                      onChanged: (val) => undertone = val ?? 'warm',
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE91E63),
                        minimumSize: const Size(double.infinity, 50),
                      ),
                      onPressed: isSaving
                          ? null
                          : () async {
                              if (nameController.text.trim().isEmpty ||
                                  brandController.text.trim().isEmpty) {
                                AppNotifier.warning('Nama produk dan brand wajib diisi!');
                                return;
                              }
                              setModalState(() => isSaving = true);
                              try {
                                final body = json.encode({
                                  "product_name": nameController.text.trim(),
                                  "brand": brandController.text.trim(),
                                  "price": double.tryParse(priceController.text) ?? 0,
                                  "undertone": undertone,
                                  "image_url": imageController.text.trim(),
                                });
                                final url = product == null
                                    ? Uri.parse('$baseUrl/api/v1/admin/products')
                                    : Uri.parse(
                                        '$baseUrl/api/v1/admin/products/${product['product_id']}',
                                      );
                                final response = await (product == null
                                    ? http.post(
                                        url,
                                        headers: {"Content-Type": "application/json"},
                                        body: body,
                                      )
                                    : http.put(
                                        url,
                                        headers: {"Content-Type": "application/json"},
                                        body: body,
                                      ));

                                if (response.statusCode == 200) {
                                  if (mounted) Navigator.pop(context);
                                  AppNotifier.success('Produk berhasil disimpan!');
                                  _fetchProducts();
                                } else {
                                  final errData = json.decode(response.body);
                                  AppNotifier.error('Gagal: ${errData['error']}');
                                }
                              } catch (e) {
                                AppNotifier.error('Koneksi Gagal: $e');
                              }
                              setModalState(() => isSaving = false);
                            },
                      child: isSaving
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Text(
                              'Simpan Produk',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _deleteProduct(String id) async {
    try {
      final res = await http.delete(Uri.parse('$baseUrl/api/v1/admin/products/$id'));
      if (res.statusCode == 200) {
        AppNotifier.success('Produk berhasil dihapus');
        _fetchProducts();
      } else {
        AppNotifier.error('Gagal menghapus produk');
      }
    } catch (e) {
      AppNotifier.error('Koneksi gagal: $e');
    }
  }

  Color _getUndertoneColor(String undertone) {
    switch (undertone.toLowerCase()) {
      case 'warm':
        return Colors.orange.shade700;
      case 'cool':
        return Colors.blue.shade700;
      default:
        return Colors.purple.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const DynamicBackground(),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back, color: Color(0xFF4A2333), size: 26),
                        tooltip: 'Keluar',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Text(
                          'Manajemen Produk',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF4A2333),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.download_for_offline,
                              color: Colors.blueAccent,
                              size: 28,
                            ),
                            tooltip: 'Tarik Katalog',
                            onPressed: _showScrapeDialog,
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.add_circle,
                              color: Color(0xFFE91E63),
                              size: 32,
                            ),
                            tooltip: 'Tambah Produk',
                            onPressed: () => _showAddEditModal(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFFE91E63)))
                      : _products.isEmpty
                          ? const Center(
                              child: Text(
                                "Belum ada produk tersimpan.",
                                style: TextStyle(color: Colors.black54),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(horizontal: 24),
                              itemCount: _products.length,
                              itemBuilder: (context, index) {
                                final p = _products[index];
                                final undertoneVal = p['undertone'] ?? 'neutral';

                                return Card(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: ListTile(
                                      leading: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: p['image_url'] != null &&
                                                p['image_url'].toString().isNotEmpty
                                            ? Image.network(
                                                p['image_url'],
                                                width: 50,
                                                height: 50,
                                                fit: BoxFit.cover,
                                                errorBuilder: (context, error, stackTrace) =>
                                                    const Icon(
                                                  Icons.broken_image,
                                                  size: 40,
                                                  color: Colors.grey,
                                                ),
                                              )
                                            : Container(
                                                width: 50,
                                                height: 50,
                                                color: Colors.pink.shade50,
                                                child: const Icon(
                                                  Icons.face_retouching_natural,
                                                  color: Color(0xFFE91E63),
                                                ),
                                              ),
                                      ),
                                      title: Text(
                                        p['product_name'] ?? '',
                                        style: const TextStyle(fontWeight: FontWeight.bold),
                                      ),
                                      subtitle: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const SizedBox(height: 4),
                                          Text('${p['brand'] ?? '-'} • Rp ${p['price'] ?? 0}'),
                                          const SizedBox(height: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _getUndertoneColor(undertoneVal)
                                                  .withOpacity(0.12),
                                              borderRadius: BorderRadius.circular(6),
                                              border: Border.all(
                                                color: _getUndertoneColor(undertoneVal),
                                                width: 0.8,
                                              ),
                                            ),
                                            child: Text(
                                              'Undertone: ${undertoneVal.toUpperCase()}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: _getUndertoneColor(undertoneVal),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      isThreeLine: true,
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            icon: const Icon(Icons.edit, color: Colors.blue),
                                            onPressed: () => _showAddEditModal(product: p),
                                          ),
                                          IconButton(
                                            icon: const Icon(Icons.delete, color: Colors.red),
                                            onPressed: () =>
                                                _deleteProduct(p['product_id'].toString()),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}