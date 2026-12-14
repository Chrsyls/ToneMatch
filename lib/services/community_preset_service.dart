import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

typedef JsonMap = Map<String, dynamic>;

class CommunityPresetPost {
  final String id;
  final String postType; // 'report_card' atau 'preset'
  final String authorName;
  final String authorUid;
  final String presetName;
  final String description;
  final String targetUndertone; // 'warm', 'cool', 'neutral', 'all'
  final Map<String, String> layers; // category -> hex
  final Map<String, int> patterns; // category -> patternIndex
  final double opacity;
  final List<JsonMap> breakdownItems; // Detail produk/shade untuk Report Card
  final String? previewBase64;
  final String? previewImageUrl;
  final int likesCount;
  final bool isLiked;
  final bool isSavedToTryOn;
  final String createdAt;

  CommunityPresetPost({
    required this.id,
    this.postType = 'preset',
    required this.authorName,
    required this.authorUid,
    required this.presetName,
    required this.description,
    required this.targetUndertone,
    required this.layers,
    required this.patterns,
    required this.opacity,
    this.breakdownItems = const [],
    this.previewBase64,
    this.previewImageUrl,
    this.likesCount = 0,
    this.isLiked = false,
    this.isSavedToTryOn = false,
    required this.createdAt,
  });

  bool get isReportCard => postType == 'report_card';

  CommunityPresetPost copyWith({
    int? likesCount,
    bool? isLiked,
    bool? isSavedToTryOn,
  }) {
    return CommunityPresetPost(
      id: id,
      postType: postType,
      authorName: authorName,
      authorUid: authorUid,
      presetName: presetName,
      description: description,
      targetUndertone: targetUndertone,
      layers: layers,
      patterns: patterns,
      opacity: opacity,
      breakdownItems: breakdownItems,
      previewBase64: previewBase64,
      previewImageUrl: previewImageUrl,
      likesCount: likesCount ?? this.likesCount,
      isLiked: isLiked ?? this.isLiked,
      isSavedToTryOn: isSavedToTryOn ?? this.isSavedToTryOn,
      createdAt: createdAt,
    );
  }

  JsonMap toJson() {
    return {
      'id': id,
      'post_type': postType,
      'author_name': authorName,
      'author_uid': authorUid,
      'preset_name': presetName,
      'description': description,
      'target_undertone': targetUndertone,
      'layers': layers,
      'patterns': patterns,
      'opacity': opacity,
      'breakdown_items': breakdownItems,
      'preview_base64': previewBase64,
      'preview_image_url': previewImageUrl,
      'likes_count': likesCount,
      'is_liked': isLiked,
      'is_saved_to_try_on': isSavedToTryOn,
      'created_at': createdAt,
    };
  }

  factory CommunityPresetPost.fromJson(JsonMap map) {
    final JsonMap rawLayers = map['layers'] is Map ? JsonMap.from(map['layers']) : <String, dynamic>{};
    final Map<String, String> parsedLayers = {};
    rawLayers.forEach((k, v) {
      if (v != null && v.toString().isNotEmpty) {
        parsedLayers[k] = v.toString();
      }
    });

    final JsonMap rawPatterns = map['patterns'] is Map ? JsonMap.from(map['patterns']) : <String, dynamic>{};
    final Map<String, int> parsedPatterns = {};
    rawPatterns.forEach((k, v) {
      parsedPatterns[k] = int.tryParse(v.toString()) ?? 0;
    });

    final List<JsonMap> parsedBreakdown = [];
    if (map['breakdown_items'] is List) {
      for (final item in (map['breakdown_items'] as List)) {
        if (item is Map) {
          parsedBreakdown.add(JsonMap.from(item));
        }
      }
    }

    return CommunityPresetPost(
      id: (map['id'] ?? map['post_id'] ?? DateTime.now().millisecondsSinceEpoch.toString()).toString(),
      postType: (map['post_type'] ?? 'preset').toString().toLowerCase(),
      authorName: (map['author_name'] ?? 'Beauty Enthusiast').toString(),
      authorUid: (map['author_uid'] ?? 'usr_community').toString(),
      presetName: (map['preset_name'] ?? 'Custom Look').toString(),
      description: (map['description'] ?? '').toString(),
      targetUndertone: (map['target_undertone'] ?? 'all').toString().toLowerCase(),
      layers: parsedLayers,
      patterns: parsedPatterns,
      opacity: double.tryParse((map['opacity'] ?? 0.80).toString()) ?? 0.80,
      breakdownItems: parsedBreakdown,
      previewBase64: map['preview_base64']?.toString(),
      previewImageUrl: map['preview_image_url']?.toString(),
      likesCount: int.tryParse((map['likes_count'] ?? 0).toString()) ?? 0,
      isLiked: map['is_liked'] == true,
      isSavedToTryOn: map['is_saved_to_try_on'] == true,
      createdAt: (map['created_at'] ?? DateTime.now().toIso8601String()).toString(),
    );
  }
}

class CommunityPresetService {
  static const String _storageKey = 'tonematch_community_presets_v4';
  static const String baseUrl = 'http://10.4.89.111:8000';

  static List<CommunityPresetPost> _seedDefaultPosts() {
    return [
      CommunityPresetPost(
        id: 'seed_nailah_neutral_1',
        postType: 'report_card',
        authorName: 'Nailah',
        authorUid: 'usr_nailah',
        presetName: 'Soft Dusty Rose Neutral Look',
        description:
            'Hasil Try-On untuk neutral undertone! Perpaduan lipstik dusty rose, blushing nude, dan eyeshadow taupe silk yang natural dipakai sehari-hari.',
        targetUndertone: 'neutral',
        layers: {
          'lipstick': '#C05C67',
          'blush': '#D97E82',
          'foundation': '#F4D9C6',
          'eyeshadow': '#A66F65',
          'eyeliner': '#6E473B',
        },
        patterns: {'lipstick': 0, 'blush': 0, 'foundation': 0, 'eyeshadow': 0, 'eyeliner': 0},
        opacity: 0.78,
        breakdownItems: [
          {
            'category': 'lipstick',
            'color': '#C05C67',
            'shade_name': 'Dusty Rose',
            'pattern_label': 'Pattern 1',
            'brand': 'Make Over',
            'product_name': 'Powerstay Transferproof Matte Lip Cream',
            'price': 125000,
          },
          {
            'category': 'blush',
            'color': '#D97E82',
            'shade_name': 'Blushing Nude',
            'pattern_label': 'Pattern 1',
            'brand': 'Emina',
            'product_name': 'Cheek Lit Pressed Blush On',
            'price': 45000,
          },
          {
            'category': 'foundation',
            'color': '#F4D9C6',
            'shade_name': 'Natural Ivory',
            'pattern_label': 'Pattern 1',
            'brand': 'Skintific',
            'product_name': 'Cover All Perfect Cushion',
            'price': 159000,
          },
          {
            'category': 'eyeshadow',
            'color': '#A66F65',
            'shade_name': 'Taupe Silk',
            'pattern_label': 'Pattern 1',
            'brand': 'ESQA',
            'product_name': 'Goddess Eyeshadow Palette',
            'price': 135000,
          },
        ],
        likesCount: 38,
        isSavedToTryOn: true,
        createdAt: DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
      ),
    ];
  }

  static Future<List<CommunityPresetPost>> loadPosts() async {
    final prefs = await SharedPreferences.getInstance();
    List<CommunityPresetPost> localPosts = [];

    final String? rawLocal = prefs.getString(_storageKey);
    if (rawLocal != null && rawLocal.isNotEmpty) {
      try {
        final decoded = json.decode(rawLocal) as List<dynamic>;
        localPosts = decoded
            .map((e) => CommunityPresetPost.fromJson(JsonMap.from(e)))
            .toList();
      } catch (_) {}
    }

    if (localPosts.isEmpty) {
      localPosts = _seedDefaultPosts();
      await savePosts(localPosts);
    }

    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/v1/community/presets'))
          .timeout(const Duration(seconds: 3));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded['success'] == true && decoded['data'] is List) {
          final remotePosts = (decoded['data'] as List)
              .map((e) => CommunityPresetPost.fromJson(JsonMap.from(e)))
              .toList();
          final existingIds = localPosts.map((e) => e.id).toSet();
          for (final rp in remotePosts) {
            if (!existingIds.contains(rp.id)) {
              localPosts.insert(0, rp);
            }
          }
          await savePosts(localPosts);
        }
      }
    } catch (_) {}

    return localPosts;
  }

  static Future<void> savePosts(List<CommunityPresetPost> posts) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = json.encode(posts.map((e) => e.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }

  static Future<CommunityPresetPost> publishPost({
    String postType = 'preset',
    required String presetName,
    required String description,
    required String targetUndertone,
    required Map<String, String?> activeLayers,
    required Map<String, int> activePatterns,
    required double opacity,
    List<JsonMap> breakdownItems = const [],
    Uint8List? snapshotBytes,
    String? customAuthorName,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final String uid = prefs.getString('user_uid') ?? 'usr_dummy_01';
    final String authorName = (customAuthorName != null && customAuthorName.trim().isNotEmpty)
        ? customAuthorName.trim()
        : (prefs.getString('user_name') ?? 'ToneMatch Creator');

    final Map<String, String> cleanLayers = {};
    final Map<String, int> cleanPatterns = {};
    activeLayers.forEach((cat, hex) {
      if (hex != null && hex.trim().isNotEmpty) {
        cleanLayers[cat] = hex.trim();
        cleanPatterns[cat] = activePatterns[cat] ?? 0;
      }
    });

    final String? b64Image = (snapshotBytes != null && snapshotBytes.isNotEmpty)
        ? base64Encode(snapshotBytes)
        : null;

    final newPost = CommunityPresetPost(
      id: 'comm_${DateTime.now().millisecondsSinceEpoch}',
      postType: postType,
      authorName: authorName,
      authorUid: uid,
      presetName: presetName.trim().isEmpty
          ? (postType == 'report_card' ? 'My Try-On Report Card' : 'My Signature Look')
          : presetName.trim(),
      description: description.trim().isEmpty
          ? (postType == 'report_card'
              ? 'Hasil Virtual Try-On Report Card lengkap dengan rekomendasi produk.'
              : 'Racikan preset makeup custom dari Virtual Try-On ToneMatch.')
          : description.trim(),
      targetUndertone: targetUndertone.toLowerCase(),
      layers: cleanLayers,
      patterns: cleanPatterns,
      opacity: opacity,
      breakdownItems: breakdownItems,
      previewBase64: b64Image,
      likesCount: 1,
      isLiked: true,
      isSavedToTryOn: true,
      createdAt: DateTime.now().toIso8601String(),
    );

    final posts = await loadPosts();
    posts.insert(0, newPost);
    await savePosts(posts);

    try {
      await http
          .post(
            Uri.parse('$baseUrl/api/v1/community/presets'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode(newPost.toJson()),
          )
          .timeout(const Duration(seconds: 4));
    } catch (e) {
      debugPrint('Sync community post offline fallback: $e');
    }

    return newPost;
  }

  static Future<List<CommunityPresetPost>> toggleLike(String postId) async {
    final posts = await loadPosts();
    final updated = posts.map((p) {
      if (p.id == postId) {
        final nextLiked = !p.isLiked;
        final nextCount = nextLiked ? p.likesCount + 1 : (p.likesCount - 1).clamp(0, 999999);
        return p.copyWith(isLiked: nextLiked, likesCount: nextCount);
      }
      return p;
    }).toList();
    await savePosts(updated);
    return updated;
  }

  static Future<List<CommunityPresetPost>> toggleSaveToTryOn(String postId) async {
    final posts = await loadPosts();
    final updated = posts.map((p) {
      if (p.id == postId) {
        return p.copyWith(isSavedToTryOn: !p.isSavedToTryOn);
      }
      return p;
    }).toList();
    await savePosts(updated);
    return updated;
  }

  static Future<List<CommunityPresetPost>> getSavedPresetsForTryOn(String undertoneMode) async {
    final posts = await loadPosts();
    final mode = undertoneMode.toLowerCase();
    return posts.where((p) {
      if (!p.isSavedToTryOn) return false;
      if (mode == 'free_experiment' || mode == 'preset' || mode == 'all') return true;
      return p.targetUndertone == mode || p.targetUndertone == 'all';
    }).toList();
  }
}