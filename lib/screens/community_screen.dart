import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'virtual_try_on_screen.dart';

typedef JsonMap = Map<String, dynamic>;

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen>
    with WidgetsBindingObserver {
  final String baseUrl = 'http://10.4.89.111:8000';

  String _currentUid = 'usr_dummy_01';
  String _currentUserName = 'User ToneMatch';
  String _currentUserPhoto = '';

  bool _isLoading = true;
  String? _errorMessage;
  List<JsonMap> _posts = [];
  Set<String> _savedPostIds = {};

  final Map<String, String> _userPhotoCache = {};

  String _selectedTypeFilter = 'all'; // 'all', 'report_card', 'preset', 'saved'
  String _selectedToneFilter = 'all'; // 'all', 'warm', 'cool', 'neutral'
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  static const List<String> _indonesianMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initAndFetch();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Auto-refresh setiap kali tab Community kembali aktif setelah membuat post baru
    if (!_isLoading) {
      _fetchPosts(silent: true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _fetchPosts(silent: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initAndFetch() async {
    final prefs = await SharedPreferences.getInstance();
    _currentUid = prefs.getString('user_uid') ??
        prefs.getString('uid') ??
        'usr_dummy_01';
    _currentUserName = prefs.getString('user_name') ??
        prefs.getString('name') ??
        prefs.getString('full_name') ??
        'User ToneMatch';

    final candidatePrefKeys = [
      'profile_photo_base64',
      'user_photo_base64',
      'photo_base64',
      'avatar_base64',
      'profile_image_base64',
      'profile_photo',
      'user_photo',
      'photo_url',
      'avatar_url',
      'profile_image',
      'profile_picture',
      'image_path',
    ];
    for (final k in candidatePrefKeys) {
      final val = prefs.getString(k);
      if (val != null && val.trim().isNotEmpty) {
        _currentUserPhoto = val.trim();
        break;
      }
    }

    if (_currentUserPhoto.isNotEmpty) {
      _userPhotoCache[_currentUid] = _currentUserPhoto;
    }

    _savedPostIds =
        (prefs.getStringList('saved_community_posts_$_currentUid') ?? [])
            .toSet();

    // Muat cache feed terakhir lebih dulu agar tampilan langsung terisi
    final cachedFeed = prefs.getString('cached_community_posts');
    if (cachedFeed != null && cachedFeed.isNotEmpty) {
      try {
        final decoded = json.decode(cachedFeed);
        if (decoded is List && mounted) {
          setState(() {
            _posts = decoded
                .whereType()
                .map((e) => JsonMap.from(e))
                .toList();
          });
        }
      } catch (_) {}
    }

    await _syncUserProfile(_currentUid, saveToPrefs: true, prefs: prefs);
    await _fetchPosts();
  }

  Future<void> _syncUserProfile(
    String uid, {
    bool saveToPrefs = false,
    SharedPreferences? prefs,
  }) async {
    if (uid.isEmpty) return;
    final endpoints = [
      '$baseUrl/api/v1/users/$uid',
      '$baseUrl/api/v1/profile/$uid',
    ];

    for (final ep in endpoints) {
      try {
        final res =
            await http.get(Uri.parse(ep)).timeout(const Duration(seconds: 5));
        if (res.statusCode == 200) {
          final decoded = json.decode(res.body);
          final data = decoded is Map
              ? (decoded['data'] is Map ? decoded['data'] as Map : decoded)
              : null;

          if (data != null) {
            final map = JsonMap.from(data);
            final String photo = _findFirstImageValue(map, const [
              'avatar_url',
              'photo_base64',
              'profile_photo_base64',
              'avatar_base64',
              'user_photo_base64',
              'photo_url',
              'profile_photo_url',
              'photo',
              'avatar',
              'profile_photo',
            ]);

            if (photo.isNotEmpty) {
              _userPhotoCache[uid] = photo;
              if (uid == _currentUid) {
                _currentUserPhoto = photo;
                if (saveToPrefs) {
                  final p = prefs ?? await SharedPreferences.getInstance();
                  await p.setString('profile_photo_base64', photo);
                }
              }
              if (mounted) setState(() {});
              return;
            }
          }
        }
      } catch (_) {}
    }
  }

  Future<void> _fetchPosts({bool silent = false}) async {
    if (mounted && !silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      final queryParams = <String, String>{
        'user_uid': _currentUid,
        if (_selectedTypeFilter != 'all' && _selectedTypeFilter != 'saved')
          'post_type': _selectedTypeFilter,
        if (_selectedToneFilter != 'all') 'undertone': _selectedToneFilter,
      };
      final uri = Uri.parse('$baseUrl/api/v1/community/posts')
          .replace(queryParameters: queryParams);

      final res = await http.get(uri).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final decoded = json.decode(res.body);
        if (decoded['success'] == true && decoded['data'] is List) {
          final list = (decoded['data'] as List).map((e) {
            final map = JsonMap.from(e as Map);
            final pid = (map['post_id'] ?? map['id'] ?? '').toString();
            if (map['is_saved'] == true && pid.isNotEmpty) {
              _savedPostIds.add(pid);
            } else if (_savedPostIds.contains(pid)) {
              map['is_saved'] = true;
            }
            return map;
          }).toList();

          if (_selectedTypeFilter == 'all' && _selectedToneFilter == 'all') {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('cached_community_posts', json.encode(list));
          }

          if (mounted) {
            setState(() {
              _posts = list;
              _isLoading = false;
              _errorMessage = null;
            });
          }

          _hydrateMissingPostMedia(list);
          return;
        } else {
          if (mounted) {
            setState(() {
              _isLoading = false;
              _errorMessage =
                  (decoded['error'] ?? 'Gagal memuat feed komunitas').toString();
            });
          }
          return;
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = 'Server error (${res.statusCode}) saat memuat feed';
          });
        }
        return;
      }
    } catch (e) {
      debugPrint('Error fetch community posts: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (_posts.isEmpty) {
            _errorMessage = 'Koneksi ke server terputus. Tarik ke bawah untuk memuat ulang.';
          }
        });
      }
    }
  }

  Future<void> _hydrateMissingPostMedia(List<JsonMap> posts) async {
    final Set<String> uidsToSync = {};
    final Set<String> historyUidsToCheck = {};

    for (final post in posts) {
      final String ownerUid =
          (post['user_uid'] ?? post['uid'] ?? '').toString();
      final String postId = (post['post_id'] ?? post['id'] ?? '').toString();
      final String postType = (post['post_type'] ?? '').toString();

      final String existingAuthorPhoto = _findFirstImageValue(post, const [
        'author_avatar_url',
        'author_photo_url',
        'author_photo_base64',
        'author_photo',
        'user_photo_base64',
        'user_photo',
        'profile_photo_base64',
        'profile_photo',
        'avatar_base64',
        'profile_photo_url',
        'avatar_url',
      ]);
      if (existingAuthorPhoto.isNotEmpty && ownerUid.isNotEmpty) {
        _userPhotoCache[ownerUid] = existingAuthorPhoto;
      } else if (ownerUid.isNotEmpty && !_userPhotoCache.containsKey(ownerUid)) {
        uidsToSync.add(ownerUid);
      }

      if (postType == 'report_card') {
        final String existingReportImg = _extractReportImageString(post);
        if (existingReportImg.isEmpty) {
          if (postId.isNotEmpty) {
            _fetchSinglePostImage(post, postId);
          }
          if (ownerUid.isNotEmpty) {
            historyUidsToCheck.add(ownerUid);
          }
        }
      }
    }

    for (final uid in uidsToSync) {
      await _syncUserProfile(uid);
    }

    for (final uid in historyUidsToCheck) {
      await _hydrateReportFromUserHistory(uid, posts);
    }
  }

  Future<void> _fetchSinglePostImage(JsonMap post, String postId) async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/v1/community/posts/$postId'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = json.decode(res.body);
        final data = decoded is Map ? (decoded['data'] ?? decoded) : null;
        if (data is Map) {
          final img = _extractReportImageString(JsonMap.from(data));
          if (img.isNotEmpty && mounted) {
            setState(() {
              post['image_url'] = img;
            });
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _hydrateReportFromUserHistory(
      String ownerUid, List<JsonMap> posts) async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/v1/history/$ownerUid'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return;

      final decoded = json.decode(res.body);
      final List<dynamic> rawList = decoded is List
          ? decoded
          : (decoded is Map && decoded['data'] is List
              ? decoded['data'] as List
              : []);
      if (rawList.isEmpty) return;

      final historyItems =
          rawList.whereType().map((e) => JsonMap.from(e)).toList();

      bool updatedAny = false;
      for (final post in posts) {
        final String pUid = (post['user_uid'] ?? post['uid'] ?? '').toString();
        if (pUid != ownerUid || post['post_type'] != 'report_card') continue;
        if (_extractReportImageString(post).isNotEmpty) continue;

        final String postTitle =
            (post['title'] ?? '').toString().trim().toLowerCase();
        final String postHistoryId =
            (post['history_id'] ?? post['report_id'] ?? '').toString();

        JsonMap? matchedHistory;
        for (final h in historyItems) {
          final String hId = (h['history_id'] ?? h['id'] ?? '').toString();
          final String hTitle = (h['title'] ?? h['look_name'] ?? '')
              .toString()
              .trim()
              .toLowerCase();
          final String hImg = _extractReportImageString(h);
          if (hImg.isEmpty) continue;

          if (postHistoryId.isNotEmpty && hId == postHistoryId) {
            matchedHistory = h;
            break;
          }
          if (postTitle.isNotEmpty && hTitle == postTitle) {
            matchedHistory = h;
            break;
          }
          matchedHistory ??= h;
        }

        if (matchedHistory != null) {
          final String foundImg = _extractReportImageString(matchedHistory);
          if (foundImg.isNotEmpty) {
            post['image_url'] = foundImg;
            updatedAny = true;
          }
        }
      }

      if (updatedAny && mounted) {
        setState(() {});
      }
    } catch (_) {}
  }

  String _extractReportImageString(JsonMap map) {
    const keys = [
      'image_url',
      'image_base64',
      'snapshot_base64',
      'photo_base64',
      'result_image_base64',
      'look_image_base64',
      'tryon_image_base64',
      'capture_base64',
      'image',
      'snapshot',
      'photo',
      'result_image',
      'snapshot_url',
      'photo_url',
      'result_image_url',
    ];

    final direct = _findFirstImageValue(map, keys);
    if (direct.isNotEmpty) return direct;

    for (final nestedKey in [
      'report_card',
      'report',
      'metadata',
      'result',
      'data',
      'look',
    ]) {
      if (map[nestedKey] is Map) {
        final nestedVal =
            _findFirstImageValue(JsonMap.from(map[nestedKey] as Map), keys);
        if (nestedVal.isNotEmpty) return nestedVal;
      }
    }
    return '';
  }

  String _findFirstImageValue(JsonMap map, List<String> keys) {
    for (final k in keys) {
      final raw = map[k];
      if (raw == null) continue;
      if (raw is String && raw.trim().isNotEmpty) {
        return raw.trim();
      }
    }
    return '';
  }

  Widget? _buildFlexibleImageWidget(
    String rawSource, {
    BoxFit fit = BoxFit.cover,
    double? width,
    double? height,
  }) {
    final str = rawSource.trim();
    if (str.isEmpty) return null;

    if (str.startsWith('http://') || str.startsWith('https://')) {
      return Image.network(
        str,
        fit: fit,
        width: width,
        height: height,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }

    if (str.startsWith('uploads/') ||
        str.startsWith('/uploads/') ||
        str.startsWith('/static/') ||
        str.startsWith('/media/')) {
      final normalized = str.startsWith('/') ? str : '/$str';
      return Image.network(
        '$baseUrl$normalized',
        fit: fit,
        width: width,
        height: height,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }

    if (str.startsWith('/') || str.startsWith('file://')) {
      final cleanPath = str.replaceFirst('file://', '');
      final file = File(cleanPath);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: fit,
          width: width,
          height: height,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        );
      }
    }

    try {
      final int commaIdx = str.indexOf(',');
      String cleanB64 = commaIdx != -1 ? str.substring(commaIdx + 1) : str;
      cleanB64 = cleanB64.replaceAll(RegExp(r'\s+'), '');
      final int mod = cleanB64.length % 4;
      if (mod > 0) {
        cleanB64 += '=' * (4 - mod);
      }
      final Uint8List bytes = base64Decode(cleanB64);
      if (bytes.isNotEmpty) {
        return Image.memory(
          bytes,
          fit: fit,
          width: width,
          height: height,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        );
      }
    } catch (_) {}

    return null;
  }

  ImageProvider? _buildImageProvider(String rawSource) {
    final str = rawSource.trim();
    if (str.isEmpty) return null;

    if (str.startsWith('http://') || str.startsWith('https://')) {
      return NetworkImage(str);
    }
    if (str.startsWith('uploads/') ||
        str.startsWith('/uploads/') ||
        str.startsWith('/static/') ||
        str.startsWith('/media/')) {
      final normalized = str.startsWith('/') ? str : '/$str';
      return NetworkImage('$baseUrl$normalized');
    }
    if (str.startsWith('/') || str.startsWith('file://')) {
      final file = File(str.replaceFirst('file://', ''));
      if (file.existsSync()) return FileImage(file);
    }

    try {
      final int commaIdx = str.indexOf(',');
      String cleanB64 = commaIdx != -1 ? str.substring(commaIdx + 1) : str;
      cleanB64 = cleanB64.replaceAll(RegExp(r'\s+'), '');
      final int mod = cleanB64.length % 4;
      if (mod > 0) cleanB64 += '=' * (4 - mod);
      final bytes = base64Decode(cleanB64);
      if (bytes.isNotEmpty) return MemoryImage(bytes);
    } catch (_) {}
    return null;
  }

  Widget _buildSyncedUserAvatar({
    required JsonMap sourceMap,
    required String name,
    String? ownerUid,
    double radius = 20,
  }) {
    final String initial = name.isNotEmpty ? name[0].toUpperCase() : 'U';

    String photoRaw = _findFirstImageValue(sourceMap, const [
      'author_avatar_url',
      'author_photo_url',
      'author_photo_base64',
      'author_photo',
      'user_photo_base64',
      'user_photo',
      'profile_photo_base64',
      'profile_photo',
      'avatar_base64',
      'profile_photo_url',
      'avatar_url',
      'photo_base64',
      'photo_url',
    ]);

    if (photoRaw.isEmpty &&
        ownerUid != null &&
        _userPhotoCache.containsKey(ownerUid)) {
      photoRaw = _userPhotoCache[ownerUid]!;
    }

    if (photoRaw.isEmpty &&
        ownerUid != null &&
        ownerUid == _currentUid &&
        _currentUserPhoto.isNotEmpty) {
      photoRaw = _currentUserPhoto;
    }

    final ImageProvider? provider = _buildImageProvider(photoRaw);
    if (provider != null) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: const Color(0xFF4A2333),
        backgroundImage: provider,
        onBackgroundImageError: (_, __) {},
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFF4A2333),
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: radius * 0.78,
        ),
      ),
    );
  }

  String _formatValidDateTime(JsonMap post) {
    final dynamic rawTs = post['created_at'] ??
        post['timestamp'] ??
        post['updated_at'] ??
        post['date'];

    DateTime? parsedDate;

    if (rawTs != null) {
      if (rawTs is int) {
        parsedDate = rawTs > 1000000000000
            ? DateTime.fromMillisecondsSinceEpoch(rawTs).toLocal()
            : DateTime.fromMillisecondsSinceEpoch(rawTs * 1000).toLocal();
      } else if (rawTs is double) {
        final int ms = rawTs > 1000000000000
            ? rawTs.toInt()
            : (rawTs * 1000).toInt();
        parsedDate = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
      } else if (rawTs is Map) {
        final int? sec = int.tryParse(
            (rawTs['_seconds'] ?? rawTs['seconds'] ?? '').toString());
        if (sec != null) {
          parsedDate =
              DateTime.fromMillisecondsSinceEpoch(sec * 1000).toLocal();
        }
      } else if (rawTs is String && rawTs.trim().isNotEmpty) {
        final cleanStr = rawTs.trim();
        if (cleanStr.toLowerCase() != 'baru saja' &&
            cleanStr.toLowerCase() != 'just now') {
          parsedDate = DateTime.tryParse(cleanStr)?.toLocal();
        }
      }
    }

    parsedDate ??= DateTime.now().toLocal();

    final String day = parsedDate.day.toString().padLeft(2, '0');
    final String month = _indonesianMonths[parsedDate.month - 1];
    final String year = parsedDate.year.toString();
    final String hour = parsedDate.hour.toString().padLeft(2, '0');
    final String minute = parsedDate.minute.toString().padLeft(2, '0');

    return '$day $month $year, $hour:$minute';
  }

  String _formatRupiah(dynamic val) {
    final num number = val is num ? val : (num.tryParse(val.toString()) ?? 0);
    final str = number.toInt().toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
  }

  Future<void> _toggleLikePost(JsonMap post) async {
    final String postId = (post['post_id'] ?? post['id'] ?? '').toString();
    if (postId.isEmpty) return;

    final bool wasLiked = post['is_liked'] == true;
    final int currentLikes =
        int.tryParse((post['likes_count'] ?? 0).toString()) ?? 0;

    setState(() {
      post['is_liked'] = !wasLiked;
      post['likes_count'] = wasLiked
          ? (currentLikes > 0 ? currentLikes - 1 : 0)
          : currentLikes + 1;
    });

    try {
      await http.post(
        Uri.parse('$baseUrl/api/v1/community/posts/$postId/like'),
        headers: {
          'Content-Type': 'application/json',
          'X-User-Uid': _currentUid,
        },
        body: jsonEncode({'user_uid': _currentUid}),
      );
    } catch (e) {
      debugPrint('Error toggle like: $e');
    }
  }

  Future<void> _toggleSavePost(JsonMap post) async {
    final String postId = (post['post_id'] ?? post['id'] ?? '').toString();
    if (postId.isEmpty) return;

    final bool wasSaved =
        post['is_saved'] == true || _savedPostIds.contains(postId);

    setState(() {
      if (wasSaved) {
        post['is_saved'] = false;
        _savedPostIds.remove(postId);
      } else {
        post['is_saved'] = true;
        _savedPostIds.add(postId);
      }
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        'saved_community_posts_$_currentUid', _savedPostIds.toList());

    if (mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            wasSaved
                ? 'Dihapus dari postingan tersimpan'
                : 'Postingan disimpan ke koleksi Anda',
          ),
          duration: const Duration(seconds: 2),
          backgroundColor: const Color(0xFF4A2333),
        ),
      );
    }

    try {
      await http.post(
        Uri.parse('$baseUrl/api/v1/community/posts/$postId/save'),
        headers: {
          'Content-Type': 'application/json',
          'X-User-Uid': _currentUid,
        },
        body: jsonEncode({
          'user_uid': _currentUid,
          'saved': !wasSaved,
        }),
      );
    } catch (e) {
      debugPrint('Error toggle save post: $e');
    }
  }

  Future<void> _deletePost(String postId) async {
    try {
      final res = await http.delete(
        Uri.parse(
            '$baseUrl/api/v1/community/posts/$postId?user_uid=$_currentUid'),
        headers: {'X-User-Uid': _currentUid},
      );
      if (res.statusCode == 200 || res.statusCode == 204) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Postingan berhasil dihapus'),
              backgroundColor: Color(0xFF4A2333),
            ),
          );
        }
        _fetchPosts();
      }
    } catch (e) {
      debugPrint('Error delete post: $e');
    }
  }

  void _openTryOnWithPreset(JsonMap post) {
    final List<dynamic> presetItems =
        post['items'] is List ? List<dynamic>.from(post['items']) : [];
    final String rawTone = (post['undertone'] ?? 'all').toString().toLowerCase();
    final bool isFree = rawTone.contains('all') || rawTone.contains('free');
    final double opacity =
        double.tryParse((post['opacity'] ?? 0.80).toString()) ?? 0.80;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VirtualTryOnScreen(
          undertone: isFree ? 'all' : rawTone,
          isFreeExperiment: isFree,
          initialProductName: (post['title'] ?? 'Community Look').toString(),
          initialPresetItems: presetItems,
          initialOpacity: opacity,
        ),
      ),
    ).then((_) => _fetchPosts());
  }

  void _openCommentsSheet(JsonMap post) {
    final String postId = (post['post_id'] ?? post['id'] ?? '').toString();
    final TextEditingController commentCtrl = TextEditingController();
    bool isSendingComment = false;

    List<JsonMap> comments = [];
    if (post['comments'] is List) {
      comments = (post['comments'] as List)
          .whereType()
          .map((e) => JsonMap.from(e))
          .toList();
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            Future<void> submitComment() async {
              final text = commentCtrl.text.trim();
              if (text.isEmpty || isSendingComment) return;

              setModalState(() => isSendingComment = true);

              final String nowIso = DateTime.now().toIso8601String();
              final JsonMap optimisticComment = {
                'comment_id': 'cmt_${DateTime.now().millisecondsSinceEpoch}',
                'user_uid': _currentUid,
                'author_name': _currentUserName,
                if (_currentUserPhoto.isNotEmpty)
                  'author_photo_url': _currentUserPhoto,
                'text': text,
                'created_at': nowIso,
              };

              setModalState(() {
                comments.add(optimisticComment);
                commentCtrl.clear();
              });

              if (mounted) {
                setState(() {
                  post['comments'] = comments;
                  post['comments_count'] = comments.length;
                });
              }

              try {
                if (postId.isNotEmpty) {
                  final res = await http
                      .post(
                        Uri.parse(
                            '$baseUrl/api/v1/community/posts/$postId/comments'),
                        headers: {
                          'Content-Type': 'application/json',
                          'X-User-Uid': _currentUid,
                        },
                        body: jsonEncode({
                          'user_uid': _currentUid,
                          'author_name': _currentUserName,
                          'text': text,
                          'created_at': nowIso,
                        }),
                      )
                      .timeout(const Duration(seconds: 8));

                  if (res.statusCode == 200 || res.statusCode == 201) {
                    final decoded = json.decode(res.body);
                    if (decoded['data'] is List && modalCtx.mounted) {
                      final updated = (decoded['data'] as List)
                          .whereType()
                          .map((e) => JsonMap.from(e))
                          .toList();
                      setModalState(() => comments = updated);
                      if (mounted) {
                        setState(() {
                          post['comments'] = updated;
                          post['comments_count'] = updated.length;
                        });
                      }
                    }
                  }
                }
              } catch (e) {
                debugPrint('Error post comment: $e');
              } finally {
                if (modalCtx.mounted) {
                  setModalState(() => isSendingComment = false);
                }
              }
            }

            Future<void> deleteComment(int idx) async {
              final target = comments[idx];
              final String cmtId =
                  (target['comment_id'] ?? target['id'] ?? '').toString();

              setModalState(() {
                comments.removeAt(idx);
              });
              if (mounted) {
                setState(() {
                  post['comments'] = comments;
                  post['comments_count'] = comments.length;
                });
              }

              if (postId.isNotEmpty && cmtId.isNotEmpty) {
                try {
                  await http.delete(
                    Uri.parse(
                        '$baseUrl/api/v1/community/posts/$postId/comments/$cmtId?user_uid=$_currentUid'),
                    headers: {'X-User-Uid': _currentUid},
                  );
                } catch (_) {}
              }
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(modalCtx).viewInsets.bottom,
              ),
              child: Container(
                height: MediaQuery.of(context).size.height * 0.72,
                decoration: const BoxDecoration(
                  color: Color(0xFFFFF5F8),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Column(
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
                      padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                      child: Row(
                        children: [
                          const Icon(Icons.forum_rounded,
                              color: Color(0xFFE91E63), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Komentar (${comments.length})',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF4A2333),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded,
                                color: Color(0xFF4A2333)),
                            onPressed: () => Navigator.pop(modalCtx),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFF8BBD0)),
                    Expanded(
                      child: comments.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.chat_bubble_outline_rounded,
                                      size: 42, color: Colors.pink.shade200),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'Belum ada komentar',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF4A2333),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Jadilah yang pertama mengomentari look ini!',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF7A5C61)),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: comments.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, idx) {
                                final cmt = comments[idx];
                                final String author =
                                    (cmt['author_name'] ?? 'Pengguna')
                                        .toString();
                                final String cmtUid =
                                    (cmt['user_uid'] ?? '').toString();
                                final String cmtText =
                                    (cmt['text'] ?? cmt['comment'] ?? '')
                                        .toString();
                                final String cmtDate =
                                    _formatValidDateTime(cmt);
                                final bool isMine = cmtUid == _currentUid;

                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                        color: const Color(0xFFFCE4EC)),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _buildSyncedUserAvatar(
                                        sourceMap: cmt,
                                        name: author,
                                        ownerUid: cmtUid,
                                        radius: 16,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    author,
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 12.5,
                                                      color: Color(0xFF4A2333),
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                Text(
                                                  cmtDate,
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    color: Color(0xFF9E7B82),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              cmtText,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                color: Color(0xFF3E272B),
                                                height: 1.35,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isMine) ...[
                                        const SizedBox(width: 4),
                                        GestureDetector(
                                          onTap: () => deleteComment(idx),
                                          child: const Padding(
                                            padding: EdgeInsets.all(4),
                                            child: Icon(
                                              Icons.delete_outline_rounded,
                                              size: 16,
                                              color: Colors.redAccent,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                    Container(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        10,
                        12,
                        MediaQuery.of(modalCtx).padding.bottom + 12,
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
                            child: TextField(
                              controller: commentCtrl,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => submitComment(),
                              decoration: InputDecoration(
                                hintText: 'Tulis komentar yang suportif...',
                                hintStyle: const TextStyle(
                                    fontSize: 12.5, color: Color(0xFF9E7B82)),
                                filled: true,
                                fillColor: const Color(0xFFFFF5F8),
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 11),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(22),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: submitComment,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: const BoxDecoration(
                                color: Color(0xFFE91E63),
                                shape: BoxShape.circle,
                              ),
                              child: isSendingComment
                                  ? const Padding(
                                      padding: EdgeInsets.all(10),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.send_rounded,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  List<JsonMap> get _filteredPosts {
    return _posts.where((post) {
      final String pid = (post['post_id'] ?? post['id'] ?? '').toString();
      if (_selectedTypeFilter == 'saved') {
        final bool isSaved =
            post['is_saved'] == true || _savedPostIds.contains(pid);
        if (!isSaved) return false;
      }

      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final title = (post['title'] ?? '').toString().toLowerCase();
      final desc = (post['description'] ?? '').toString().toLowerCase();
      final author = (post['author_name'] ?? '').toString().toLowerCase();
      return title.contains(q) || desc.contains(q) || author.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visiblePosts = _filteredPosts;

    return Scaffold(
      backgroundColor: const Color(0xFFFADAE4),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Makeup Community',
                          style: TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF3E1926),
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Feed hasil Try-On Report Card & preset look dari sesama pengguna',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: const Color(0xFF5D3642).withOpacity(0.85),
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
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
                      ).then((_) => _fetchPosts());
                    },
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFE91E63).withOpacity(0.15),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.face_retouching_natural_rounded,
                        color: Color(0xFFE91E63),
                        size: 22,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Segmented Filter Type
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.9),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  _buildTypeTab('Semua Feed', Icons.auto_awesome, 'all'),
                  _buildTypeTab(
                      'Report Card', Icons.receipt_long_rounded, 'report_card'),
                  _buildTypeTab(
                      'Preset Look', Icons.palette_outlined, 'preset'),
                ],
              ),
            ),

            // Search Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Cari report card, nama preset, atau kreator...',
                    hintStyle: const TextStyle(
                        fontSize: 12.5, color: Color(0xFF9E7B82)),
                    prefixIcon: const Icon(Icons.search_rounded,
                        color: Color(0xFFE91E63), size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded,
                                size: 18, color: Colors.grey),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                ),
              ),
            ),

            // Tone & Saved Filter Chips
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  _buildToneChip('Semua Tone', 'all'),
                  const SizedBox(width: 8),
                  _buildSavedFilterChip(),
                  const SizedBox(width: 8),
                  _buildToneChip('Warm', 'warm'),
                  const SizedBox(width: 8),
                  _buildToneChip('Cool', 'cool'),
                  const SizedBox(width: 8),
                  _buildToneChip('Neutral', 'neutral'),
                ],
              ),
            ),

            const SizedBox(height: 8),

            // Feed List
            Expanded(
              child: RefreshIndicator(
                color: const Color(0xFFE91E63),
                onRefresh: _fetchPosts,
                child: _isLoading && visiblePosts.isEmpty
                    ? const Center(
                        child: CircularProgressIndicator(
                            color: Color(0xFFE91E63)),
                      )
                    : visiblePosts.isEmpty
                        ? ListView(
                            children: [
                              SizedBox(
                                height:
                                    MediaQuery.of(context).size.height * 0.38,
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 32),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _errorMessage ??
                                              (_selectedTypeFilter == 'saved'
                                                  ? 'Belum ada postingan yang Anda simpan.'
                                                  : 'Belum ada postingan untuk filter ini.'),
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: Color(0xFF5D3642),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        TextButton.icon(
                                          onPressed: _fetchPosts,
                                          icon: const Icon(
                                            Icons.refresh_rounded,
                                            color: Color(0xFFE91E63),
                                          ),
                                          label: const Text(
                                            'Muat Ulang Feed',
                                            style: TextStyle(
                                              color: Color(0xFFE91E63),
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                            itemCount: visiblePosts.length,
                            itemBuilder: (context, idx) {
                              return _buildPostCard(visiblePosts[idx], idx);
                            },
                          ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeTab(String label, IconData icon, String value) {
    final bool isSelected = _selectedTypeFilter == value;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_selectedTypeFilter != value) {
            setState(() => _selectedTypeFilter = value);
            _fetchPosts();
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF4A2333) : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: isSelected
                    ? Colors.amberAccent
                    : const Color(0xFF4A2333),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight:
                        isSelected ? FontWeight.bold : FontWeight.w600,
                    color: isSelected
                        ? Colors.white
                        : const Color(0xFF4A2333),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSavedFilterChip() {
    final bool isSelected = _selectedTypeFilter == 'saved';
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedTypeFilter = isSelected ? 'all' : 'saved';
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF4A2333) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              size: 14,
              color: isSelected ? Colors.amberAccent : const Color(0xFF4A2333),
            ),
            const SizedBox(width: 4),
            Text(
              'Tersimpan',
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                color: isSelected ? Colors.white : const Color(0xFF4A2333),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToneChip(String label, String value) {
    final bool isSelected =
        _selectedToneFilter == value && _selectedTypeFilter != 'saved';
    return GestureDetector(
      onTap: () {
        setState(() {
          if (_selectedTypeFilter == 'saved') {
            _selectedTypeFilter = 'all';
          }
          _selectedToneFilter = value;
        });
        _fetchPosts();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFE91E63) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isSelected) ...[
              const Icon(Icons.check_rounded, size: 14, color: Colors.white),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                color: isSelected ? Colors.white : const Color(0xFF4A2333),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPostCard(JsonMap post, int index) {
    final String postId = (post['post_id'] ?? post['id'] ?? '').toString();
    final String ownerUid = (post['user_uid'] ?? post['uid'] ?? '').toString();
    final String authorName =
        (post['author_name'] ?? 'User ToneMatch').toString();
    final String postType = (post['post_type'] ?? 'preset').toString();
    final bool isReportCard = postType == 'report_card';
    final String undertoneLabel =
        (post['undertone'] ?? 'ALL / FREE EXPERIMENT')
            .toString()
            .toUpperCase();
    final String title = (post['title'] ?? 'Custom Look').toString();
    final String description = (post['description'] ?? '').toString();
    final String formattedDateTime = _formatValidDateTime(post);

    final List<JsonMap> items = post['items'] is List
        ? (post['items'] as List)
            .whereType()
            .map((e) => JsonMap.from(e))
            .toList()
        : [];
    final double opacity =
        double.tryParse((post['opacity'] ?? 0.80).toString()) ?? 0.80;

    final String reportImgRaw = _extractReportImageString(post);
    final Widget? reportImgWidget = _buildFlexibleImageWidget(
      reportImgRaw,
      fit: BoxFit.cover,
      width: double.infinity,
    );

    final bool isLiked = post['is_liked'] == true;
    final bool isSaved =
        post['is_saved'] == true || _savedPostIds.contains(postId);
    final int likesCount =
        int.tryParse((post['likes_count'] ?? 0).toString()) ?? 0;
    final int commentsCount = post['comments'] is List
        ? (post['comments'] as List).length
        : (int.tryParse((post['comments_count'] ?? 0).toString()) ?? 0);
    final bool isOwner = ownerUid == _currentUid;

    double totalPrice = 0;
    for (final item in items) {
      if (item['product'] is Map) {
        totalPrice +=
            (num.tryParse((item['product']['price'] ?? 0).toString()) ?? 0)
                .toDouble();
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4A2333).withOpacity(0.06),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Author, Synced Avatar & Side-by-Side Badges Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _buildSyncedUserAvatar(
                sourceMap: post,
                name: authorName,
                ownerUid: ownerUid,
                radius: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: isReportCard
                                ? const Color(0xFF4A2333)
                                : const Color(0xFFE91E63),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isReportCard ? 'REPORT CARD' : 'PRESET LOOK',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFCE4EC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: const Color(0xFFF8BBD0), width: 0.8),
                            ),
                            child: Text(
                              undertoneLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFFD81B60),
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '$authorName • $formattedDateTime',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF7A5C61),
                      ),
                    ),
                  ],
                ),
              ),
              if (isOwner && postId.isNotEmpty)
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: const Icon(Icons.more_vert_rounded,
                      color: Color(0xFF4A2333), size: 20),
                  onSelected: (val) {
                    if (val == 'delete') _deletePost(postId);
                  },
                  itemBuilder: (ctx) => [
                    const PopupMenuItem<String>(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline_rounded,
                              color: Colors.redAccent, size: 18),
                          SizedBox(width: 8),
                          Text('Hapus Postingan',
                              style: TextStyle(color: Colors.redAccent)),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),

          const SizedBox(height: 12),

          // Title & Description
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: Color(0xFF3E1926),
            ),
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              description,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF6E4E55),
                height: 1.4,
              ),
            ),
          ],

          const SizedBox(height: 12),

          // Report Card Snapshot Box
          if (isReportCard)
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8FA),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFF8BBD0), width: 1.2),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    color: const Color(0xFF4A2333),
                    child: Row(
                      children: [
                        const Icon(Icons.auto_awesome,
                            color: Colors.amberAccent, size: 14),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            'TONEMATCH LOOK REPORT',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        Text(
                          '${items.length} Layer • ${(opacity * 100).toInt()}%',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (reportImgWidget != null)
                    AspectRatio(
                      aspectRatio: 3 / 3.4,
                      child: reportImgWidget,
                    ),
                  if (items.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: [
                          ...items.map((item) {
                            final String hex =
                                (item['color'] ?? '#E91E63').toString();
                            final Color swatch = Color(int.parse(
                                hex.replaceFirst('#', '0xFF')));
                            final prod = item['product'] is Map
                                ? item['product'] as Map
                                : null;

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: swatch,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: Colors.black12, width: 1),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${item['category'].toString().toUpperCase()} • ${item['shade_name'] ?? hex}'
                                      '${prod != null ? ' (${prod['brand']})' : ''}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF4A2333),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (prod != null && prod['price'] != null)
                                    Text(
                                      _formatRupiah(prod['price']),
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFFE91E63),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          }),
                          if (totalPrice > 0) ...[
                            const Divider(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Estimasi Total',
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF7A5C61),
                                      fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  _formatRupiah(totalPrice),
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF4A2333)),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            )
          else if (items.isNotEmpty)
            // Preset Swatches Preview
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: items.map((item) {
                final String hex = (item['color'] ?? '#E91E63').toString();
                final Color swatch =
                    Color(int.parse(hex.replaceFirst('#', '0xFF')));
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF5F8),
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
                          color: swatch,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${item['category']}: ${item['shade_name'] ?? hex}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF4A2333),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),

          const SizedBox(height: 12),

          // Footer Actions: Like, Komentar, Simpan Post, & Coba Look
          Row(
            children: [
              // Like Button
              InkWell(
                onTap: () => _toggleLikePost(post),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: isLiked
                        ? const Color(0xFFFCE4EC)
                        : const Color(0xFFFFF8FA),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isLiked
                          ? const Color(0xFFE91E63)
                          : const Color(0xFFF8BBD0),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isLiked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 15,
                        color: const Color(0xFFE91E63),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$likesCount',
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
              const SizedBox(width: 6),

              // Comment Button
              InkWell(
                onTap: () => _openCommentsSheet(post),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8FA),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFF8BBD0)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 14,
                        color: Color(0xFF4A2333),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$commentsCount',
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
              const SizedBox(width: 6),

              // Save / Bookmark Post Button
              InkWell(
                onTap: () => _toggleSavePost(post),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                  decoration: BoxDecoration(
                    color: isSaved
                        ? const Color(0xFF4A2333)
                        : const Color(0xFFFFF8FA),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSaved
                          ? const Color(0xFF4A2333)
                          : const Color(0xFFF8BBD0),
                    ),
                  ),
                  child: Icon(
                    isSaved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    size: 15,
                    color: isSaved
                        ? Colors.amberAccent
                        : const Color(0xFF4A2333),
                  ),
                ),
              ),

              const Spacer(),

              // Try-On Preset Button
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE91E63),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => _openTryOnWithPreset(post),
                icon: const Icon(Icons.face_retouching_natural_rounded,
                    size: 14),
                label: const Text(
                  'Coba Look',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}