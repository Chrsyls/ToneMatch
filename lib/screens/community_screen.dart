import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/community_preset_service.dart';
import '../widgets/dynamic_background.dart';
import 'virtual_try_on_screen.dart';

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  List<CommunityPresetPost> _allPosts = [];
  bool _isLoading = true;
  String _selectedPostTypeFilter = 'all'; // 'all', 'report_card', 'preset'
  String _selectedUndertoneFilter = 'all';
  bool _onlySavedPresets = false;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadCommunityPosts();
    _searchCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCommunityPosts() async {
    setState(() => _isLoading = true);
    final data = await CommunityPresetService.loadPosts();
    if (mounted) {
      setState(() {
        _allPosts = data;
        _isLoading = false;
      });
    }
  }

  List<CommunityPresetPost> get _filteredPosts {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _allPosts.where((post) {
      if (_selectedPostTypeFilter != 'all' && post.postType != _selectedPostTypeFilter) {
        return false;
      }
      if (_onlySavedPresets && !post.isSavedToTryOn) return false;
      if (_selectedUndertoneFilter != 'all' &&
          post.targetUndertone != _selectedUndertoneFilter &&
          post.targetUndertone != 'all') {
        return false;
      }
      if (q.isNotEmpty) {
        final matchName = post.presetName.toLowerCase().contains(q);
        final matchAuthor = post.authorName.toLowerCase().contains(q);
        final matchDesc = post.description.toLowerCase().contains(q);
        return matchName || matchAuthor || matchDesc;
      }
      return true;
    }).toList();
  }

  String _formatRelativeTime(String isoString) {
    try {
      final dt = DateTime.parse(isoString);
      final diff = DateTime.now().difference(dt);
      if (diff.inMinutes < 1) return 'Baru saja';
      if (diff.inMinutes < 60) return '${diff.inMinutes} mnt lalu';
      if (diff.inHours < 24) return '${diff.inHours} jam lalu';
      if (diff.inDays < 7) return '${diff.inDays} hari lalu';
      return DateFormat('dd MMM yyyy').format(dt);
    } catch (_) {
      return 'Baru saja';
    }
  }

  String _formatRupiah(dynamic price) {
    final currencyFormatter = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    double parsedPrice = double.tryParse(price.toString()) ?? 0.0;
    return currencyFormatter.format(parsedPrice);
  }

  Color _parseHexColor(String hex) {
    try {
      return Color(int.parse(hex.replaceFirst('#', '0xFF')));
    } catch (_) {
      return const Color(0xFFE91E63);
    }
  }

  String _undertoneBadgeLabel(String tone) {
    switch (tone.toLowerCase()) {
      case 'warm':
        return 'WARM TONE';
      case 'cool':
        return 'COOL TONE';
      case 'neutral':
        return 'NEUTRAL TONE';
      default:
        return 'ALL / FREE EXPERIMENT';
    }
  }

  /// Membuka pilihan apakah user ingin memakai preset dari postingan/Report Card ini pada klasifikasi tertentu atau Free Experiment
  void _openTryPresetLauncher(CommunityPresetPost post) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            22,
            18,
            22,
            MediaQuery.of(ctx).padding.bottom + 22,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                post.isReportCard
                    ? 'Coba Look dari Report Card "${post.presetName}"'
                    : 'Coba Preset "${post.presetName}"',
                style: const TextStyle(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF4A2333),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Oleh ${post.authorName} • ${post.layers.length} Layer Makeup',
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF7A5C61)),
              ),
              const SizedBox(height: 18),
              if (post.targetUndertone != 'all') ...[
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: Color(0xFFF8BBD0), width: 1.4),
                  ),
                  tileColor: const Color(0xFFFFF5F8),
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFE91E63),
                    child: Icon(Icons.face_retouching_natural, color: Colors.white, size: 20),
                  ),
                  title: Text(
                    'Try-On Klasifikasi ${post.targetUndertone.toUpperCase()}',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF4A2333), fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Aplikasikan seluruh layer & palet sesuai klasifikasi undertone ini',
                    style: TextStyle(fontSize: 11.5, color: Color(0xFF7A5C61)),
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Color(0xFFE91E63)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => VirtualTryOnScreen(
                          undertone: post.targetUndertone,
                          initialProductName: '${post.presetName} (${post.authorName})',
                          initialPresetLayers: post.layers,
                          initialPresetPatterns: post.patterns,
                          initialPresetName: post.presetName,
                          initialOpacity: post.opacity,
                        ),
                      ),
                    );
                    _loadCommunityPosts();
                  },
                ),
                const SizedBox(height: 10),
              ],
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: Color(0xFF4A2333), width: 1.2),
                ),
                tileColor: const Color(0xFF4A2333).withOpacity(0.05),
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFF4A2333),
                  child: Icon(Icons.auto_fix_high_rounded, color: Colors.amberAccent, size: 20),
                ),
                title: const Text(
                  'Coba di Free Experiment',
                  style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF4A2333), fontSize: 14),
                ),
                subtitle: const Text(
                  'Bebas modifikasi warna, RGB, & semua kategori tanpa batas undertone',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF7A5C61)),
                ),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Color(0xFF4A2333)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => VirtualTryOnScreen(
                        undertone: 'free_experiment',
                        isFreeExperiment: true,
                        initialProductName: '${post.presetName} (${post.authorName})',
                        initialPresetLayers: post.layers,
                        initialPresetPatterns: post.patterns,
                        initialPresetName: post.presetName,
                        initialOpacity: post.opacity,
                      ),
                    ),
                  );
                  _loadCommunityPosts();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final posts = _filteredPosts;

    return Scaffold(
      body: Stack(
        children: [
          const DynamicBackground(),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Row(
                    children: [
                      if (Navigator.canPop(context)) ...[
                        IconButton(
                          icon: const Icon(Icons.arrow_back_ios_new, color: Color(0xFF4A2333)),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Makeup Community',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF4A2333),
                              ),
                            ),
                            Text(
                              'Feed hasil Try-On Report Card & preset look dari sesama pengguna',
                              style: TextStyle(fontSize: 12, color: Color(0xFF7A5C61)),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.7),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white),
                        ),
                        child: IconButton(
                          tooltip: 'Buka Virtual Try-On (Free Experiment)',
                          icon: const Icon(Icons.face_retouching_natural, color: Color(0xFFE91E63)),
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const VirtualTryOnScreen(
                                  undertone: 'free_experiment',
                                  isFreeExperiment: true,
                                ),
                              ),
                            );
                            _loadCommunityPosts();
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                // Tab Kategori Feed: Semua Feed / Report Card / Preset Look
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.55),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withOpacity(0.8)),
                    ),
                    child: Row(
                      children: [
                        _buildFeedTypeTab('Semua Feed', 'all', Icons.dynamic_feed_rounded),
                        _buildFeedTypeTab('Report Card', 'report_card', Icons.receipt_long_rounded),
                        _buildFeedTypeTab('Preset Look', 'preset', Icons.palette_outlined),
                      ],
                    ),
                  ),
                ),

                // Search Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      hintText: 'Cari report card, nama preset, atau kreator...',
                      prefixIcon: const Icon(Icons.search, color: Color(0xFFE91E63)),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.6),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      isDense: true,
                    ),
                  ),
                ),

                // Filter Undertone & Tersimpan
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  child: Row(
                    children: [
                      _buildToneChip('Semua Tone', 'all'),
                      const SizedBox(width: 6),
                      _buildToneChip('Warm', 'warm'),
                      const SizedBox(width: 6),
                      _buildToneChip('Cool', 'cool'),
                      const SizedBox(width: 6),
                      _buildToneChip('Neutral', 'neutral'),
                      const SizedBox(width: 6),
                      FilterChip(
                        avatar: Icon(
                          _onlySavedPresets ? Icons.bookmark : Icons.bookmark_border,
                          size: 15,
                          color: _onlySavedPresets ? Colors.white : const Color(0xFF4A2333),
                        ),
                        label: const Text('Tersimpan'),
                        selected: _onlySavedPresets,
                        selectedColor: const Color(0xFF4A2333),
                        backgroundColor: Colors.white.withOpacity(0.55),
                        labelStyle: TextStyle(
                          color: _onlySavedPresets ? Colors.white : const Color(0xFF4A2333),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                        onSelected: (v) => setState(() => _onlySavedPresets = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),

                // Feed Postingan Community
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFFE91E63)))
                      : posts.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24.0),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.auto_awesome_mosaic_outlined, size: 54, color: Color(0xFFE91E63)),
                                    const SizedBox(height: 12),
                                    const Text(
                                      'Belum ada postingan pada filter ini',
                                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF4A2333)),
                                    ),
                                    const SizedBox(height: 6),
                                    const Text(
                                      'Coba aplikasikan makeup di halaman Virtual Try-On lalu bagikan Report Card atau Preset kamu ke feed!',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: 12.5, color: Color(0xFF7A5C61)),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : RefreshIndicator(
                              color: const Color(0xFFE91E63),
                              onRefresh: _loadCommunityPosts,
                              child: ListView.builder(
                                padding: EdgeInsets.fromLTRB(
                                  20,
                                  6,
                                  20,
                                  MediaQuery.of(context).padding.bottom + 24,
                                ),
                                itemCount: posts.length,
                                itemBuilder: (context, index) {
                                  final post = posts[index];
                                  return _buildCommunityCard(post);
                                },
                              ),
                            ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeedTypeTab(String label, String typeValue, IconData icon) {
    final bool isSelected = _selectedPostTypeFilter == typeValue;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedPostTypeFilter = typeValue),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF4A2333) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: isSelected ? Colors.amberAccent : const Color(0xFF4A2333),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? Colors.white : const Color(0xFF4A2333),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildToneChip(String label, String value) {
    final isSelected = _selectedUndertoneFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      selectedColor: const Color(0xFFE91E63),
      backgroundColor: Colors.white.withOpacity(0.55),
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : const Color(0xFF4A2333),
        fontWeight: FontWeight.bold,
        fontSize: 12,
      ),
      onSelected: (_) => setState(() => _selectedUndertoneFilter = value),
    );
  }

  Widget _buildCommunityCard(CommunityPresetPost post) {
    Uint8List? previewBytes;
    if (post.previewBase64 != null && post.previewBase64!.isNotEmpty) {
      try {
        previewBytes = base64Decode(post.previewBase64!);
      } catch (_) {}
    }

    double totalEstimatedPrice = 0;
    for (final item in post.breakdownItems) {
      totalEstimatedPrice += double.tryParse((item['price'] ?? 0).toString()) ?? 0.0;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.62),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: post.isReportCard
                    ? const Color(0xFFE91E63).withOpacity(0.35)
                    : Colors.white.withOpacity(0.85),
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Kreator + Badge Jenis Postingan & Undertone
                Row(
                  children: [
                    CircleAvatar(
                      radius: 19,
                      backgroundColor: post.isReportCard ? const Color(0xFF4A2333) : const Color(0xFFE91E63),
                      child: Text(
                        post.authorName.isNotEmpty ? post.authorName[0].toUpperCase() : 'T',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  post.authorName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                    color: Color(0xFF4A2333),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: post.isReportCard
                                      ? const Color(0xFF4A2333)
                                      : const Color(0xFFE91E63).withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  post.isReportCard ? 'REPORT CARD' : 'PRESET LOOK',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    color: post.isReportCard ? Colors.amberAccent : const Color(0xFFE91E63),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _formatRelativeTime(post.createdAt),
                            style: const TextStyle(fontSize: 11, color: Color(0xFF7A5C61)),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFCE4EC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFF8BBD0)),
                      ),
                      child: Text(
                        _undertoneBadgeLabel(post.targetUndertone),
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFE91E63),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Judul & Caption Postingan
                Text(
                  post.presetName,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF4A2333),
                  ),
                ),
                if (post.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    post.description,
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF5D4047), height: 1.4),
                  ),
                ],
                const SizedBox(height: 12),

                // KARTU VISUAL REPORT CARD (Jika postType == 'report_card')
                if (post.isReportCard) ...[
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFF8BBD0), width: 1.3),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFF4A2333), Color(0xFF881B45)],
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                            ),
                            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: const [
                                  Icon(Icons.auto_awesome, color: Colors.amberAccent, size: 14),
                                  SizedBox(width: 5),
                                  Text(
                                    'TONEMATCH LOOK REPORT',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                '${post.layers.length} Layer • ${(post.opacity * 100).toInt()}%',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (previewBytes != null)
                          Image.memory(
                            previewBytes,
                            width: double.infinity,
                            height: 230,
                            fit: BoxFit.cover,
                          )
                        else if (post.previewImageUrl != null && post.previewImageUrl!.isNotEmpty)
                          Image.network(
                            post.previewImageUrl!,
                            width: double.infinity,
                            height: 230,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                          ),
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'MAKEUP BREAKDOWN',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF7A5C61),
                                  letterSpacing: 0.7,
                                ),
                              ),
                              const SizedBox(height: 8),
                              if (post.breakdownItems.isNotEmpty)
                                ...post.breakdownItems.map((item) {
                                  final hex = (item['color'] ?? '#E91E63').toString();
                                  final cat = (item['category'] ?? '').toString().toUpperCase();
                                  final shade = (item['shade_name'] ?? '').toString();
                                  final pat = (item['pattern_label'] ?? '').toString();
                                  final brand = (item['brand'] ?? '').toString();
                                  final prodName = (item['product_name'] ?? '').toString();
                                  final price = item['price'];

                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFF8FA),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFFCE4EC)),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 22,
                                          height: 22,
                                          decoration: BoxDecoration(
                                            color: _parseHexColor(hex),
                                            shape: BoxShape.circle,
                                            border: Border.all(color: Colors.black12),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '$cat • $shade${pat.isNotEmpty ? ' ($pat)' : ''}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFFE91E63),
                                                ),
                                              ),
                                              Text(
                                                '$brand — $prodName',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: Color(0xFF4A2333),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (price != null) ...[
                                          const SizedBox(width: 6),
                                          Text(
                                            _formatRupiah(price),
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF4A2333),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                })
                              else
                                _buildSwatchesWrap(post),
                              if (totalEstimatedPrice > 0) ...[
                                const Divider(height: 14, color: Color(0xFFF8BBD0)),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Estimasi Total Produk',
                                      style: TextStyle(fontSize: 11, color: Color(0xFF7A5C61), fontWeight: FontWeight.w600),
                                    ),
                                    Text(
                                      _formatRupiah(totalEstimatedPrice),
                                      style: const TextStyle(
                                        fontSize: 13,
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
                ] else ...[
                  // TAMPILAN PRESET LOOK
                  if (previewBytes != null) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.memory(
                        previewBytes,
                        width: double.infinity,
                        height: 210,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ] else if (post.previewImageUrl != null && post.previewImageUrl!.isNotEmpty) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.network(
                        post.previewImageUrl!,
                        width: double.infinity,
                        height: 210,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _buildSwatchesWrap(post),
                ],

                const Divider(height: 22, color: Color(0xFFF8BBD0)),

                // Action Bar: Like, Simpan Preset ke Try-On, & Tombol Coba Look/Preset
                Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        final updated = await CommunityPresetService.toggleLike(post.id);
                        if (mounted) setState(() => _allPosts = updated);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Row(
                          children: [
                            Icon(
                              post.isLiked ? Icons.favorite : Icons.favorite_border,
                              color: const Color(0xFFE91E63),
                              size: 20,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${post.likesCount}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12.5,
                                color: Color(0xFF4A2333),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        final updated = await CommunityPresetService.toggleSaveToTryOn(post.id);
                        if (mounted) {
                          setState(() => _allPosts = updated);
                          final nowSaved = updated.firstWhere((e) => e.id == post.id).isSavedToTryOn;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                nowSaved
                                    ? 'Preset "${post.presetName}" disimpan ke daftar Try-On!'
                                    : 'Preset dihapus dari daftar Try-On.',
                              ),
                            ),
                          );
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: post.isSavedToTryOn
                              ? const Color(0xFF4A2333).withOpacity(0.12)
                              : Colors.white.withOpacity(0.75),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              post.isSavedToTryOn ? Icons.bookmark : Icons.bookmark_border,
                              size: 16,
                              color: const Color(0xFF4A2333),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              post.isSavedToTryOn ? 'Tersimpan' : 'Simpan Preset',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF4A2333),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE91E63),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () => _openTryPresetLauncher(post),
                      icon: const Icon(Icons.face_retouching_natural, size: 16),
                      label: Text(
                        post.isReportCard ? 'Coba Look Ini' : 'Coba Preset',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSwatchesWrap(CommunityPresetPost post) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: post.layers.entries.map((entry) {
        final cat = entry.key.toUpperCase();
        final hex = entry.value;
        final patIdx = (post.patterns[entry.key] ?? 0) + 1;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.85),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFF8BBD0)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: _parseHexColor(hex),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black12),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '$cat • P$patIdx',
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF4A2333),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}