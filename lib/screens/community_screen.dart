import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/dynamic_background.dart';
import 'virtual_try_on_screen.dart';

typedef JsonMap = Map<String, dynamic>;

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  final String baseUrl = 'http://10.4.89.111:8000';
  final TextEditingController _searchCtrl = TextEditingController();

  List<JsonMap> _posts = [];
  bool _isLoading = true;
  String _currentUid = '';
  String _selectedFeedTab = 'all'; // 'all', 'report_card', 'preset'
  String _selectedToneFilter = 'all'; // 'all', 'warm', 'cool', 'neutral', 'saved'

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    _initAndFetch();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _initAndFetch() async {
    final prefs = await SharedPreferences.getInstance();
    _currentUid = prefs.getString('user_uid') ?? 'usr_dummy_01';
    await _fetchCommunityPosts();
  }

  Future<void> _fetchCommunityPosts() async {
    setState(() => _isLoading = true);
    try {
      final res = await http
          .get(
            Uri.parse('$baseUrl/api/v1/community/posts?user_uid=$_currentUid'),
            headers: {'X-User-Uid': _currentUid},
          )
          .timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        final decoded = json.decode(res.body);
        if (decoded['success'] == true && decoded['data'] is List) {
          final List<JsonMap> rawList = (decoded['data'] as List)
              .map((e) => JsonMap.from(e as Map))
              .toList();

          for (final post in rawList) {
            if (post['liked_by'] is List) {
              final likedList = (post['liked_by'] as List)
                  .map((e) => e.toString())
                  .toList();
              post['likes_count'] = likedList.length;
              post['is_liked'] = likedList.contains(_currentUid);
            } else {
              post['likes_count'] =
                  int.tryParse((post['likes_count'] ?? 0).toString()) ?? 0;
              post['is_liked'] = post['is_liked'] == true;
            }
          }
          if (mounted) {
            setState(() {
              _posts = rawList;
              _isLoading = false;
            });
          }
          return;
        }
      }
    } catch (e) {
      debugPrint('Error fetch community posts: $e');
    }
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleLike(JsonMap post) async {
    final postId = (post['post_id'] ?? post['id'] ?? '').toString();
    if (postId.isEmpty) return;

    final bool prevLiked = post['is_liked'] == true;
    final int prevCount =
        int.tryParse((post['likes_count'] ?? 0).toString()) ?? 0;

    setState(() {
      post['is_liked'] = !prevLiked;
      post['likes_count'] =
          !prevLiked ? prevCount + 1 : (prevCount > 0 ? prevCount - 1 : 0);
    });

    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/v1/community/posts/$postId/like'),
        headers: {
          'Content-Type': 'application/json',
          'X-User-Uid': _currentUid,
        },
        body: jsonEncode({'user_uid': _currentUid}),
      );
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data['success'] == true && mounted) {
          setState(() {
            post['is_liked'] = data['is_liked'] ?? !prevLiked;
            if (data['likes_count'] != null) {
              post['likes_count'] = data['likes_count'];
            }
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          post['is_liked'] = prevLiked;
          post['likes_count'] = prevCount;
        });
      }
    }
  }

  Future<void> _toggleSavePost(JsonMap post) async {
    final postId = (post['post_id'] ?? post['id'] ?? '').toString();
    if (postId.isEmpty) return;

    final bool prevSaved = post['is_saved'] == true;
    setState(() => post['is_saved'] = !prevSaved);

    try {
      await http.post(
        Uri.parse('$baseUrl/api/v1/community/posts/$postId/save'),
        headers: {
          'Content-Type': 'application/json',
          'X-User-Uid': _currentUid,
        },
        body: jsonEncode({'user_uid': _currentUid}),
      );
    } catch (_) {
      if (mounted) setState(() => post['is_saved'] = prevSaved);
    }
  }

  Future<void> _deletePost(JsonMap post) async {
    final postId = (post['post_id'] ?? post['id'] ?? '').toString();
    if (postId.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Hapus Postingan?',
          style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF4A2333)),
        ),
        content: const Text('Postingan ini akan dihapus permanen dari Makeup Community.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        final res = await http.delete(
          Uri.parse('$baseUrl/api/v1/community/posts/$postId'),
          headers: {'X-User-Uid': _currentUid},
        );
        if (res.statusCode == 200) {
          setState(() {
            _posts.removeWhere((p) => (p['post_id'] ?? p['id']).toString() == postId);
          });
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Postingan berhasil dihapus'),
                backgroundColor: Colors.green,
              ),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Gagal menghapus: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  List<JsonMap> get _filteredPosts {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _posts.where((p) {
      final type = (p['post_type'] ?? 'preset').toString().toLowerCase();
      final tone = (p['undertone'] ?? 'all').toString().toLowerCase();
      final isSaved = p['is_saved'] == true;

      if (_selectedFeedTab == 'report_card' && type != 'report_card') return false;
      if (_selectedFeedTab == 'preset' && type != 'preset') return false;

      if (_selectedToneFilter == 'saved' && !isSaved) return false;
      if (_selectedToneFilter != 'all' &&
          _selectedToneFilter != 'saved' &&
          !tone.contains(_selectedToneFilter)) {
        return false;
      }

      if (q.isNotEmpty) {
        final title = (p['title'] ?? '').toString().toLowerCase();
        final desc = (p['description'] ?? '').toString().toLowerCase();
        final author = (p['author_name'] ?? '').toString().toLowerCase();
        return title.contains(q) || desc.contains(q) || author.contains(q);
      }
      return true;
    }).toList();
  }

  String _formatRupiah(dynamic val) {
    final num number = val is num ? val : (num.tryParse(val.toString()) ?? 0);
    final str = number.toInt().toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
  }

  @override
  Widget build(BuildContext context) {
    final displayed = _filteredPosts;

    return Scaffold(
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          const DynamicBackground(),
          SafeArea(
            child: Column(
              children: [
                // HEADER
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(12),
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(Icons.arrow_back_ios_new_rounded,
                              color: Color(0xFF4A2333), size: 20),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Makeup Community',
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF4A2333),
                              ),
                            ),
                            Text(
                              'Feed hasil Try-On Report Card & preset look dari sesama pengguna',
                              style: TextStyle(fontSize: 11, color: Color(0xFF7A5C61)),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const VirtualTryOnScreen(
                                undertone: 'all',
                                isFreeExperiment: true,
                              ),
                            ),
                          ).then((_) => _fetchCommunityPosts());
                        },
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.85),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.face_retouching_natural,
                              color: Color(0xFFE91E63), size: 21),
                        ),
                      ),
                    ],
                  ),
                ),

                // FEED TYPE TABS
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.75),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      _buildFeedTab('Semua Feed', 'all', Icons.auto_awesome_rounded),
                      _buildFeedTab('Report Card', 'report_card', Icons.receipt_long_rounded),
                      _buildFeedTab('Preset Look', 'preset', Icons.palette_outlined),
                    ],
                  ),
                ),

                // SEARCH BAR
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      hintText: 'Cari report card, nama preset, atau kreator...',
                      hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF7A5C61)),
                      prefixIcon: const Icon(Icons.search_rounded,
                          color: Color(0xFFE91E63), size: 20),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () => _searchCtrl.clear(),
                            )
                          : null,
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.8),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),

                // FILTER TONE CHIPS
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _buildToneFilterChip('Semua Tone', 'all'),
                      _buildToneFilterChip('Warm', 'warm'),
                      _buildToneFilterChip('Cool', 'cool'),
                      _buildToneFilterChip('Neutral', 'neutral'),
                      _buildToneFilterChip('Tersimpan', 'saved'),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // LIST FEED
                Expanded(
                  child: _isLoading
                      ? const Center(
                          child: CircularProgressIndicator(color: Color(0xFFE91E63)),
                        )
                      : RefreshIndicator(
                          color: const Color(0xFFE91E63),
                          onRefresh: _fetchCommunityPosts,
                          child: displayed.isEmpty
                              ? ListView(
                                  children: const [
                                    SizedBox(height: 80),
                                    Center(
                                      child: Text(
                                        'Belum ada postingan pada kategori ini.',
                                        style: TextStyle(color: Color(0xFF7A5C61), fontSize: 13),
                                      ),
                                    ),
                                  ],
                                )
                              : ListView.builder(
                                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                                  itemCount: displayed.length,
                                  itemBuilder: (context, idx) =>
                                      _buildCommunityPostCard(displayed[idx]),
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

  Widget _buildFeedTab(String label, String tabVal, IconData icon) {
    final bool isSelected = _selectedFeedTab == tabVal;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedFeedTab = tabVal),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF4A2333) : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 13, color: isSelected ? Colors.amberAccent : const Color(0xFF4A2333)),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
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

  Widget _buildToneFilterChip(String label, String val) {
    final bool isSelected = _selectedToneFilter == val;
    return GestureDetector(
      onTap: () => setState(() => _selectedToneFilter = val),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFE91E63) : Colors.white.withOpacity(0.85),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isSelected) ...[
              const Icon(Icons.check_rounded, size: 13, color: Colors.white),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : const Color(0xFF4A2333),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommunityPostCard(JsonMap post) {
    final String authorName = (post['author_name'] ?? 'V').toString();
    final String initial = authorName.isNotEmpty ? authorName[0].toUpperCase() : 'U';
    final String postType = (post['post_type'] ?? 'preset').toString().toLowerCase();
    final bool isReportCard = postType == 'report_card';
    final String toneLabel = (post['undertone'] ?? 'ALL / FREE EXPERIMENT').toString().toUpperCase();
    final String createdAt = (post['created_at_label'] ?? 'Baru saja').toString();
    final String title = (post['title'] ?? 'Custom Makeup Look').toString();
    final String description = (post['description'] ?? '').toString();
    final int likesCount = int.tryParse((post['likes_count'] ?? 0).toString()) ?? 0;
    final bool isLiked = post['is_liked'] == true;
    final bool isSaved = post['is_saved'] == true;
    final bool isOwner = (post['user_uid'] ?? '').toString() == _currentUid;
    final List<dynamic> items = post['items'] is List ? post['items'] : [];
    final double opacityVal = double.tryParse((post['opacity'] ?? 0.80).toString()) ?? 0.80;

    Uint8List? imageBytes;
    final String? imgBase64 = post['image_base64']?.toString();
    final String? imgUrl = post['image_url']?.toString();
    if (imgBase64 != null && imgBase64.isNotEmpty) {
      try {
        final cleanB64 = imgBase64.contains(',') ? imgBase64.split(',').last : imgBase64;
        imageBytes = base64Decode(cleanB64);
      } catch (_) {}
    }

    double totalEstimated = 0;
    for (final it in items) {
      final prod = it['product'] is Map ? it['product'] : it;
      final price = num.tryParse((prod['price'] ?? 0).toString()) ?? 0;
      totalEstimated += price.toDouble();
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.88),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFE91E63).withOpacity(0.06),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: const Color(0xFF4A2333),
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: isReportCard ? const Color(0xFF4A2333) : const Color(0xFFFCE4EC),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isReportCard ? 'REPORT CARD' : 'PRESET LOOK',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: isReportCard ? Colors.amberAccent : const Color(0xFFE91E63),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF0F5),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFF8BBD0)),
                          ),
                          child: Text(
                            toneLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFE91E63),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$authorName • $createdAt',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF7A5C61)),
                    ),
                  ],
                ),
              ),
              if (isOwner)
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.more_vert_rounded, color: Color(0xFF4A2333), size: 20),
                  onSelected: (val) {
                    if (val == 'delete') _deletePost(post);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 18),
                          SizedBox(width: 8),
                          Text('Hapus Post', style: TextStyle(color: Colors.redAccent)),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),

          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: Color(0xFF4A2333),
            ),
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              description,
              style: const TextStyle(fontSize: 12, color: Color(0xFF7A5C61), height: 1.35),
            ),
          ],
          const SizedBox(height: 12),

          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFF8BBD0), width: 1.2),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  color: const Color(0xFF6D213C),
                  child: Row(
                    children: [
                      const Icon(Icons.auto_awesome, color: Colors.amberAccent, size: 14),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          'TONEMATCH LOOK REPORT',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      Text(
                        '${items.length} Layer • ${(opacityVal * 100).toInt()}%',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),

                if (isReportCard && (imageBytes != null || (imgUrl != null && imgUrl.isNotEmpty)))
                  Container(
                    width: double.infinity,
                    color: const Color(0xFF1A1417),
                    child: AspectRatio(
                      aspectRatio: 3 / 3.6,
                      child: imageBytes != null
                          ? Image.memory(
                              imageBytes,
                              fit: BoxFit.contain,
                              alignment: Alignment.center,
                            )
                          : Image.network(
                              imgUrl!,
                              fit: BoxFit.contain,
                              alignment: Alignment.center,
                              errorBuilder: (_, __, ___) => const SizedBox(
                                height: 180,
                                child: Center(
                                  child: Icon(Icons.broken_image_outlined, color: Colors.white54),
                                ),
                              ),
                            ),
                    ),
                  ),

                if (items.isNotEmpty)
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
                            letterSpacing: 0.8,
                            color: Color(0xFF7A5C61),
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...items.map((rawItem) {
                          final item = JsonMap.from(rawItem as Map);
                          final prod = item['product'] is Map
                              ? JsonMap.from(item['product'])
                              : item;
                          final String hex = (item['color'] ?? '#E91E63').toString();
                          Color swatchColor = const Color(0xFFE91E63);
                          try {
                            swatchColor = Color(int.parse(hex.replaceFirst('#', '0xFF')));
                          } catch (_) {}

                          return Container(
                            margin: const EdgeInsets.only(bottom: 7),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF8FA),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFFCE4EC)),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: swatchColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.black12),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${(item['category'] ?? '').toString().toUpperCase()} • ${item['shade_name'] ?? ''} (${item['pattern_label'] ?? 'Pattern 1'})',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFFE91E63),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${prod['brand'] ?? ''} — ${prod['product_name'] ?? ''}',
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
                                const SizedBox(width: 6),
                                Text(
                                  _formatRupiah(prod['price'] ?? 0),
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF4A2333),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        const Divider(height: 16, color: Color(0xFFF8BBD0)),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Estimasi Total Produk',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF7A5C61),
                              ),
                            ),
                            Text(
                              _formatRupiah(totalEstimated),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFE91E63),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          Row(
            children: [
              InkWell(
                onTap: () => _toggleLike(post),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: isLiked ? const Color(0xFFE91E63) : const Color(0xFF7A5C61),
                        size: 20,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '$likesCount',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: Color(0xFF4A2333),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => _toggleSavePost(post),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: isSaved ? const Color(0xFFFCE4EC) : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isSaved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                        size: 16,
                        color: isSaved ? const Color(0xFFE91E63) : const Color(0xFF4A2333),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isSaved ? 'Tersimpan' : 'Simpan',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: isSaved ? const Color(0xFFE91E63) : const Color(0xFF4A2333),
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
                onPressed: () {
                  final Map<String, String> presetLayers = {};
                  final Map<String, int> presetPatterns = {};
                  for (final it in items) {
                    final cat = (it['category'] ?? '').toString();
                    final col = (it['color'] ?? '').toString();
                    if (cat.isNotEmpty && col.isNotEmpty) {
                      presetLayers[cat] = col;
                      presetPatterns[cat] =
                          int.tryParse((it['pattern_index'] ?? 0).toString()) ?? 0;
                    }
                  }
                  final rawTone = (post['undertone'] ?? 'all').toString().toLowerCase();
                  final isFree = rawTone.contains('all') || rawTone.contains('free');
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => VirtualTryOnScreen(
                        undertone: isFree ? 'all' : rawTone,
                        isFreeExperiment: isFree,
                        initialPresetLayers: presetLayers,
                        initialPresetPatterns: presetPatterns,
                        initialOpacity: opacityVal,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.face_retouching_natural, size: 16),
                label: const Text(
                  'Coba Look Ini',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}