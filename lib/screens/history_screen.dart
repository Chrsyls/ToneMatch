import 'dart:ui';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/dynamic_background.dart';
import '../utils/app_notifier.dart';
import 'result_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<dynamic> _historyData = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _currentUid = 'usr_dummy_01';
  final String baseUrl = 'http://10.4.89.111:8000';

  Map<String, String> _customLabels = {};

  @override
  void initState() {
    super.initState();
    _initAndFetchHistory();
  }

  Future<void> _initAndFetchHistory() async {
    final prefs = await SharedPreferences.getInstance();
    _currentUid = prefs.getString('user_uid') ?? 'usr_dummy_01';

    final String? rawLabels = prefs.getString('tonematch_history_labels_$_currentUid');
    if (rawLabels != null) {
      try {
        final decoded = json.decode(rawLabels) as Map<String, dynamic>;
        _customLabels = decoded.map((k, v) => MapEntry(k, v.toString()));
      } catch (_) {}
    }

    await _fetchHistoryFromMySQL();
  }

  Future<void> _saveLabelsToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('tonematch_history_labels_$_currentUid', json.encode(_customLabels));
  }

  String _getDefaultLabelForIndex(int index) {
    final int personNumber = _historyData.length - index;
    return 'Person ${personNumber > 0 ? personNumber : index + 1}';
  }

  String _getEffectiveLabel(Map<String, dynamic> item, int index) {
    final String historyId = item['history_id'].toString();
    final String? savedCustom = _customLabels[historyId];
    if (savedCustom != null && savedCustom.trim().isNotEmpty) {
      return savedCustom.trim();
    }
    final String? backendLabel = item['person_name']?.toString();
    if (backendLabel != null && backendLabel.trim().isNotEmpty) {
      return backendLabel.trim();
    }
    return _getDefaultLabelForIndex(index);
  }

  bool _hasCustomLabel(Map<String, dynamic> item) {
    final String historyId = item['history_id'].toString();
    final String? savedCustom = _customLabels[historyId];
    if (savedCustom != null && savedCustom.trim().isNotEmpty) return true;
    final String? backendLabel = item['person_name']?.toString();
    return backendLabel != null && backendLabel.trim().isNotEmpty;
  }

  void _showEditHistoryLabelDialog(Map<String, dynamic> item, int index) {
    final String historyId = item['history_id'].toString();
    final String defaultName = _getDefaultLabelForIndex(index);
    final bool isCustom = _hasCustomLabel(item);
    final TextEditingController labelCtrl = TextEditingController(
      text: isCustom ? _getEffectiveLabel(item, index) : '',
    );

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: Colors.white,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFCE4EC),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.person_pin_rounded, color: Color(0xFFE91E63), size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Label Nama Orang',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF4A2333),
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Beri nama untuk hasil klasifikasi ini (kosongkan jika ingin memakai nama default).',
                  style: TextStyle(fontSize: 12, color: Color(0xFF7A5C61), height: 1.35),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: labelCtrl,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 32,
                  decoration: InputDecoration(
                    labelText: 'Nama / Label Orang',
                    hintText: 'Contoh: $defaultName, Kirana, Klien A',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    prefixIcon: const Icon(Icons.badge_outlined, color: Color(0xFFE91E63), size: 20),
                    filled: true,
                    fillColor: const Color(0xFFFFF5F8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFF8BBD0)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE91E63), width: 1.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                TextButton(
                  onPressed: () async {
                    setState(() {
                      _customLabels.remove(historyId);
                      item['person_name'] = null;
                    });
                    await _saveLabelsToPrefs();
                    if (ctx.mounted) Navigator.pop(ctx);
                    AppNotifier.info('Label dikembalikan ke $defaultName');
                  },
                  child: Text(
                    'Pakai Default ($defaultName)',
                    style: const TextStyle(color: Color(0xFF7A5C61), fontSize: 12),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE91E63),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () async {
                    final String input = labelCtrl.text.trim();
                    setState(() {
                      if (input.isEmpty) {
                        _customLabels.remove(historyId);
                        item['person_name'] = null;
                      } else {
                        _customLabels[historyId] = input;
                        item['person_name'] = input;
                      }
                    });
                    await _saveLabelsToPrefs();
                    if (ctx.mounted) Navigator.pop(ctx);
                    AppNotifier.success(
                      input.isEmpty
                          ? 'Label dikembalikan ke default'
                          : 'Label "$input" berhasil disimpan',
                    );
                  },
                  child: const Text(
                    'Simpan',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _fetchHistoryFromMySQL() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final uri = Uri.parse('$baseUrl/api/v1/history/$_currentUid');
      final response = await http.get(uri).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final decodedData = json.decode(response.body);
        if (decodedData['success'] == true) {
          if (mounted) setState(() => _historyData = decodedData['data'] ?? []);
        } else {
          if (mounted) setState(() => _errorMessage = decodedData['error'] ?? 'Gagal memuat data');
        }
      } else {
        if (mounted) setState(() => _errorMessage = 'Gagal terhubung ke server.');
      }
    } catch (e) {
      if (mounted) setState(() => _errorMessage = 'Pastikan server backend Python aktif.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteHistory(String historyId) async {
    try {
      final response = await http.delete(Uri.parse('$baseUrl/api/v1/history/$historyId'));
      if (response.statusCode == 200) {
        setState(() {
          _historyData.removeWhere((item) => item['history_id'] == historyId);
          _customLabels.remove(historyId);
        });
        await _saveLabelsToPrefs();
        AppNotifier.success('Riwayat berhasil dihapus');
      } else {
        AppNotifier.error('Gagal menghapus riwayat');
      }
    } catch (e) {
      AppNotifier.error('Gagal menghapus: $e');
    }
  }

  String _formatDate(String isoString) {
    try {
      DateTime date = DateTime.parse(isoString);
      return "${date.day}-${date.month}-${date.year}";
    } catch (_) {
      return isoString;
    }
  }

  String _resolveHistoryImageUrl(Map<String, dynamic> item) {
    final raw = (item['full_image_url'] ?? item['image_url'] ?? '').toString().trim();
    if (raw.isEmpty || raw.toLowerCase() == 'null') return '';
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw.replaceFirstMapped(RegExp(r'^(https?://[^/]+)/+'), (m) => '${m[1]}/');
    }
    final clean = raw.replaceFirst(RegExp(r'^/+'), '');
    return '$baseUrl/$clean';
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
                const Padding(
                  padding: EdgeInsets.all(24.0),
                  child: Text(
                    'Riwayat Analisis',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF4A2333),
                    ),
                  ),
                ),
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFFE91E63)))
                      : _errorMessage != null
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24.0),
                                child: Text(
                                  _errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Color(0xFF7A5C61),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            )
                          : _historyData.isEmpty
                              ? Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(24),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withOpacity(0.5),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.history_rounded,
                                          size: 70,
                                          color: Color(0xFFE91E63),
                                        ),
                                      ),
                                      const SizedBox(height: 24),
                                      const Text(
                                        'Belum Ada Riwayat',
                                        style: TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF4A2333),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      const Text(
                                        'Yuk, coba ambil foto dan temukan\nundertone wajahmu sekarang!',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Color(0xFF7A5C61),
                                          fontSize: 15,
                                          height: 1.5,
                                        ),
                                      ),
                                      const SizedBox(height: 80),
                                    ],
                                  ),
                                )
                              : ListView.builder(
                                  padding: const EdgeInsets.symmetric(horizontal: 24),
                                  itemCount: _historyData.length,
                                  itemBuilder: (context, index) {
                                    final item = Map<String, dynamic>.from(_historyData[index]);
                                    final historyId = item['history_id'].toString();
                                    final rawUndertone = item['detected_undertone'].toString();
                                    final undertoneDisplay = rawUndertone.toUpperCase();
                                    final date = _formatDate(item['created_at']);
                                    final imageUrl = _resolveHistoryImageUrl(item);
                                    final String personLabel = _getEffectiveLabel(item, index);
                                    final bool isCustom = _hasCustomLabel(item);

                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 16.0),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(20),
                                        onTap: () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) => ResultScreen(
                                                detectedUndertone: rawUndertone.toLowerCase(),
                                                imagePath: item['image_url'],
                                                personName: personLabel,
                                              ),
                                            ),
                                          );
                                        },
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(20),
                                          child: BackdropFilter(
                                            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                                            child: Container(
                                              padding: const EdgeInsets.all(14),
                                              decoration: BoxDecoration(
                                                color: Colors.white.withOpacity(0.45),
                                                borderRadius: BorderRadius.circular(20),
                                                border: Border.all(
                                                  color: Colors.white.withOpacity(0.65),
                                                  width: 1.5,
                                                ),
                                              ),
                                              child: Row(
                                                children: [
                                                  Container(
                                                    width: 62,
                                                    height: 62,
                                                    decoration: BoxDecoration(
                                                      color: Colors.white.withOpacity(0.6),
                                                      borderRadius: BorderRadius.circular(14),
                                                    ),
                                                    child: ClipRRect(
                                                      borderRadius: BorderRadius.circular(14),
                                                      child: imageUrl.isNotEmpty
                                                          ? Image.network(
                                                              imageUrl,
                                                              fit: BoxFit.cover,
                                                              errorBuilder: (c, e, s) =>
                                                                  const Icon(Icons.broken_image),
                                                            )
                                                          : const Icon(
                                                              Icons.image_outlined,
                                                              color: Color(0xFFE91E63),
                                                            ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 14),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        GestureDetector(
                                                          onTap: () =>
                                                              _showEditHistoryLabelDialog(
                                                            _historyData[index]
                                                                as Map<String, dynamic>,
                                                            index,
                                                          ),
                                                          child: Container(
                                                            padding: const EdgeInsets.symmetric(
                                                              horizontal: 9,
                                                              vertical: 3,
                                                            ),
                                                            decoration: BoxDecoration(
                                                              color: isCustom
                                                                  ? const Color(0xFFE91E63)
                                                                      .withOpacity(0.14)
                                                                  : Colors.white.withOpacity(0.75),
                                                              borderRadius:
                                                                  BorderRadius.circular(10),
                                                              border: Border.all(
                                                                color: const Color(0xFFE91E63)
                                                                    .withOpacity(0.35),
                                                              ),
                                                            ),
                                                            child: Row(
                                                              mainAxisSize: MainAxisSize.min,
                                                              children: [
                                                                const Icon(
                                                                  Icons.person_rounded,
                                                                  size: 13,
                                                                  color: Color(0xFFE91E63),
                                                                ),
                                                                const SizedBox(width: 4),
                                                                Flexible(
                                                                  child: Text(
                                                                    personLabel,
                                                                    maxLines: 1,
                                                                    overflow: TextOverflow.ellipsis,
                                                                    style: const TextStyle(
                                                                      fontSize: 12,
                                                                      fontWeight: FontWeight.w800,
                                                                      color: Color(0xFF4A2333),
                                                                    ),
                                                                  ),
                                                                ),
                                                                const SizedBox(width: 4),
                                                                const Icon(
                                                                  Icons.edit_rounded,
                                                                  size: 12,
                                                                  color: Color(0xFFE91E63),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(height: 5),
                                                        Text(
                                                          'Undertone: $undertoneDisplay',
                                                          style: const TextStyle(
                                                            fontWeight: FontWeight.bold,
                                                            fontSize: 15,
                                                            color: Color(0xFF4A2333),
                                                          ),
                                                        ),
                                                        const SizedBox(height: 2),
                                                        Text(
                                                          date,
                                                          style: const TextStyle(
                                                            color: Color(0xFF7A5C61),
                                                            fontSize: 12.5,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  IconButton(
                                                    icon: const Icon(
                                                      Icons.delete_outline,
                                                      color: Colors.redAccent,
                                                    ),
                                                    onPressed: () => _deleteHistory(historyId),
                                                  ),
                                                ],
                                              ),
                                            ),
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