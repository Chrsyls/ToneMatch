import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/dynamic_background.dart';
import '../utils/app_notifier.dart';

typedef JsonMap = Map<String, dynamic>;

class SuperAdminDashboardScreen extends StatefulWidget {
  const SuperAdminDashboardScreen({super.key});

  @override
  State<SuperAdminDashboardScreen> createState() =>
      _SuperAdminDashboardScreenState();
}

class _SuperAdminDashboardScreenState extends State<SuperAdminDashboardScreen> {
  final String backendBaseUrl = 'http://10.4.89.111:8000';
  final String vlmServerUrl = 'https://api.tonematch.web.id';
  final String tryOnServerUrl = 'https://makeup.tonematch.web.id/filter_baru/';

  final TextEditingController _searchCtrl = TextEditingController();

  String _currentUid = '';
  bool _isCheckingServers = false;
  bool _isLoadingData = true;

  // Status masing-masing server
  bool _vlmOnline = true;
  int _vlmLatencyMs = 0;
  bool _vlmLoading = false;

  bool _tryOnOnline = true;
  int _tryOnLatencyMs = 0;
  bool _tryOnLoading = false;

  bool _backendOnline = true;
  int _backendLatencyMs = 0;
  bool _backendLoading = false;

  // Statistik sistem (tersinkronisasi penuh)
  int _totalUsers = 0;
  int _totalScans = 0;
  int _totalProducts = 0;
  int _totalCommunityPosts = 0;

  // Daftar user
  List<JsonMap> _users = [];

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    _initDashboard();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _initDashboard() async {
    final prefs = await SharedPreferences.getInstance();
    _currentUid = prefs.getString('user_uid') ?? '';
    await Future.wait([
      _checkAllServers(),
      _syncAllDashboardData(),
    ]);
  }

  Future<void> _checkAllServers({bool showToast = false}) async {
    if (_isCheckingServers) return;
    setState(() => _isCheckingServers = true);
    await Future.wait([
      _pingSingleServer('vlm'),
      _pingSingleServer('tryon'),
      _pingSingleServer('backend'),
    ]);
    if (mounted) {
      setState(() => _isCheckingServers = false);
      if (showToast) {
        final allOnline = _vlmOnline && _tryOnOnline && _backendOnline;
        if (allOnline) {
          AppNotifier.success(
            'Seluruh infrastruktur server dalam kondisi Online.',
            title: 'Status Server Normal',
          );
        } else {
          AppNotifier.warning(
            'Beberapa server terdeteksi Offline atau mengalami timeout.',
            title: 'Peringatan Infrastruktur',
          );
        }
      }
    }
  }

  Future<void> _pingSingleServer(String type, {bool showToast = false}) async {
    setState(() {
      if (type == 'vlm') _vlmLoading = true;
      if (type == 'tryon') _tryOnLoading = true;
      if (type == 'backend') _backendLoading = true;
    });

    final String targetUrl = type == 'vlm'
        ? vlmServerUrl
        : (type == 'tryon' ? tryOnServerUrl : '$backendBaseUrl/api/v1/products');

    final String serverLabel = type == 'vlm'
        ? 'Server VLM AI'
        : (type == 'tryon' ? 'Server Virtual Try-On' : 'Server Backend API');

    final stopwatch = Stopwatch()..start();
    bool isUp = false;

    try {
      final res = await http
          .get(Uri.parse(targetUrl))
          .timeout(const Duration(seconds: 6));
      stopwatch.stop();
      isUp = res.statusCode < 500;
    } catch (_) {
      stopwatch.stop();
      isUp = false;
    }

    if (!mounted) return;
    setState(() {
      if (type == 'vlm') {
        _vlmOnline = isUp;
        _vlmLatencyMs = stopwatch.elapsedMilliseconds;
        _vlmLoading = false;
      } else if (type == 'tryon') {
        _tryOnOnline = isUp;
        _tryOnLatencyMs = stopwatch.elapsedMilliseconds;
        _tryOnLoading = false;
      } else {
        _backendOnline = isUp;
        _backendLatencyMs = stopwatch.elapsedMilliseconds;
        _backendLoading = false;
      }
    });

    if (showToast) {
      if (isUp) {
        AppNotifier.success(
          '$serverLabel merespons dalam ${stopwatch.elapsedMilliseconds} ms.',
          title: 'Server Online',
        );
      } else {
        AppNotifier.error(
          '$serverLabel tidak dapat dijangkau (Timeout/Offline).',
          title: 'Server Offline',
        );
      }
    }
  }

  int _extractInt(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      if (map[k] != null) {
        final parsed = int.tryParse(map[k].toString());
        if (parsed != null && parsed > 0) return parsed;
      }
    }
    return 0;
  }

  int _countItemsFromResponse(dynamic decoded) {
    if (decoded is List) return decoded.length;
    if (decoded is Map) {
      final direct = _extractInt(Map<String, dynamic>.from(decoded), [
        'total',
        'count',
        'total_scans',
        'total_analyses',
        'total_history',
      ]);
      if (direct > 0) return direct;

      if (decoded['data'] is List) return (decoded['data'] as List).length;
      if (decoded['analyses'] is List) {
        return (decoded['analyses'] as List).length;
      }
      if (decoded['history'] is List) {
        return (decoded['history'] as List).length;
      }
      if (decoded['scans'] is List) return (decoded['scans'] as List).length;
      if (decoded['items'] is List) return (decoded['items'] as List).length;
      if (decoded['results'] is List) {
        return (decoded['results'] as List).length;
      }
    }
    return 0;
  }

  Future<void> _syncAllDashboardData() async {
    setState(() => _isLoadingData = true);
    final headers = {
      'Content-Type': 'application/json',
      'X-User-Uid': _currentUid,
    };

    int syncedUsers = 0;
    int syncedScans = 0;
    int syncedProducts = 0;
    int syncedCommunity = 0;
    List<JsonMap> loadedUsers = [];

    final List<String> statsEndpoints = [
      '$backendBaseUrl/api/v1/admin/stats',
      '$backendBaseUrl/api/v1/admin/dashboard',
      '$backendBaseUrl/api/v1/admin/overview',
      '$backendBaseUrl/api/v1/stats',
    ];

    for (final url in statsEndpoints) {
      try {
        final res = await http
            .get(Uri.parse(url), headers: headers)
            .timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final decoded = json.decode(res.body);
          if (decoded is Map) {
            final JsonMap payload = decoded['data'] is Map
                ? JsonMap.from(decoded['data'])
                : (decoded['stats'] is Map
                    ? JsonMap.from(decoded['stats'])
                    : JsonMap.from(decoded));

            syncedUsers = _extractInt(
                payload, ['total_users', 'users_count', 'total_user', 'users']);
            syncedScans = _extractInt(payload, [
              'total_scans',
              'total_analyses',
              'scans_count',
              'analyses_count',
              'total_scan',
              'total_history',
              'scans'
            ]);
            syncedProducts = _extractInt(payload, [
              'total_products',
              'products_count',
              'total_product',
              'products'
            ]);
            syncedCommunity = _extractInt(payload, [
              'total_posts',
              'total_community_posts',
              'community_count',
              'posts_count'
            ]);

            if (payload['users'] is List) {
              loadedUsers = (payload['users'] as List)
                  .map((e) => JsonMap.from(e as Map))
                  .toList();
            }
            if (syncedUsers > 0 || syncedScans > 0) break;
          }
        }
      } catch (_) {}
    }

    if (loadedUsers.isEmpty) {
      final List<String> usersEndpoints = [
        '$backendBaseUrl/api/v1/admin/users',
        '$backendBaseUrl/api/v1/users',
      ];
      for (final url in usersEndpoints) {
        try {
          final res = await http
              .get(Uri.parse(url), headers: headers)
              .timeout(const Duration(seconds: 4));
          if (res.statusCode == 200) {
            final decoded = json.decode(res.body);
            List<dynamic>? rawUsers;
            if (decoded is List) {
              rawUsers = decoded;
            } else if (decoded is Map) {
              if (decoded['data'] is List) {
                rawUsers = decoded['data'];
              } else if (decoded['users'] is List) {
                rawUsers = decoded['users'];
              }
            }
            if (rawUsers != null) {
              loadedUsers =
                  rawUsers.map((e) => JsonMap.from(e as Map)).toList();
              break;
            }
          }
        } catch (_) {}
      }
    }
    if (syncedUsers < loadedUsers.length) {
      syncedUsers = loadedUsers.length;
    }

    if (syncedScans == 0) {
      final List<String> globalScanEndpoints = [
        '$backendBaseUrl/api/v1/admin/analyses',
        '$backendBaseUrl/api/v1/admin/scans',
        '$backendBaseUrl/api/v1/admin/history',
        '$backendBaseUrl/api/v1/analyses',
        '$backendBaseUrl/api/v1/analysis',
        '$backendBaseUrl/api/v1/scans',
        '$backendBaseUrl/api/v1/scan-history',
        '$backendBaseUrl/api/v1/scan_history',
        '$backendBaseUrl/api/v1/history',
      ];

      for (final url in globalScanEndpoints) {
        try {
          final res = await http
              .get(Uri.parse(url), headers: headers)
              .timeout(const Duration(seconds: 4));
          if (res.statusCode == 200) {
            final decoded = json.decode(res.body);
            final count = _countItemsFromResponse(decoded);
            if (count > syncedScans) {
              syncedScans = count;
            }
            if (syncedScans > 0) break;
          }
        } catch (_) {}
      }
    }

    if (syncedScans == 0 && loadedUsers.isNotEmpty) {
      int sumAcrossUsers = 0;
      for (final u in loadedUsers) {
        final uid = (u['uid'] ?? u['user_uid'] ?? u['id'] ?? '').toString();
        if (uid.isEmpty) continue;

        final perUserEndpoints = [
          '$backendBaseUrl/api/v1/analyses?user_uid=$uid',
          '$backendBaseUrl/api/v1/history?user_uid=$uid',
          '$backendBaseUrl/api/v1/scans?user_uid=$uid',
          '$backendBaseUrl/api/v1/scan-history?user_uid=$uid',
        ];

        for (final url in perUserEndpoints) {
          try {
            final res = await http
                .get(Uri.parse(url), headers: headers)
                .timeout(const Duration(seconds: 4));
            if (res.statusCode == 200) {
              final decoded = json.decode(res.body);
              final c = _countItemsFromResponse(decoded);
              if (c > 0) {
                sumAcrossUsers += c;
                break;
              }
            }
          } catch (_) {}
        }
      }
      if (sumAcrossUsers > 0) {
        syncedScans = sumAcrossUsers;
      }
    }

    if (syncedScans == 0) {
      try {
        final prefs = await SharedPreferences.getInstance();
        for (final key in prefs.getKeys()) {
          if (key.contains('history') ||
              key.contains('analysis') ||
              key.contains('analyses') ||
              key.contains('scan')) {
            final raw = prefs.getString(key);
            if (raw != null && raw.startsWith('[')) {
              final list = json.decode(raw);
              if (list is List && list.length > syncedScans) {
                syncedScans = list.length;
              }
            }
          }
        }
      } catch (_) {}
    }

    if (syncedProducts == 0) {
      try {
        final prodRes = await http
            .get(Uri.parse('$backendBaseUrl/api/v1/products?undertone=all'))
            .timeout(const Duration(seconds: 5));
        if (prodRes.statusCode == 200) {
          final pDecoded = json.decode(prodRes.body);
          syncedProducts = _countItemsFromResponse(pDecoded);
        }
      } catch (_) {}
    }

    if (syncedCommunity == 0) {
      try {
        final commRes = await http
            .get(Uri.parse('$backendBaseUrl/api/v1/community/posts'))
            .timeout(const Duration(seconds: 4));
        if (commRes.statusCode == 200) {
          final cDecoded = json.decode(commRes.body);
          syncedCommunity = _countItemsFromResponse(cDecoded);
        }
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _users = loadedUsers;
        _totalUsers = syncedUsers;
        _totalScans = syncedScans;
        _totalProducts = syncedProducts;
        _totalCommunityPosts = syncedCommunity;
        _isLoadingData = false;
      });
    }
  }

  Future<void> _updateUserRole(JsonMap user, String newRole) async {
    final targetUid =
        (user['uid'] ?? user['user_uid'] ?? user['id'] ?? '').toString();
    if (targetUid.isEmpty) return;

    try {
      final res = await http.post(
        Uri.parse('$backendBaseUrl/api/v1/admin/users/$targetUid/role'),
        headers: {
          'Content-Type': 'application/json',
          'X-User-Uid': _currentUid,
        },
        body: jsonEncode({'role': newRole, 'admin_uid': _currentUid}),
      );

      if (res.statusCode == 200) {
        setState(() {
          user['role'] = newRole;
        });
        if (mounted) {
          AppNotifier.success(
            'Role ${user['name']} berhasil diubah menjadi ${newRole.toUpperCase()}.',
            title: 'Role Diperbarui',
          );
        }
      } else {
        if (mounted) {
          AppNotifier.error(
            'Server menolak perubahan role (Status ${res.statusCode}).',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        AppNotifier.error(
          'Gagal mengubah role: $e',
        );
      }
    }
  }

  Future<void> _deleteUserAccount(JsonMap user) async {
    final targetUid =
        (user['uid'] ?? user['user_uid'] ?? user['id'] ?? '').toString();
    if (targetUid.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Hapus Akun Pengguna?',
          style:
              TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF4A2333)),
        ),
        content: Text(
          'Akun ${user['name'] ?? user['email']} akan dihapus permanen dari sistem.',
        ),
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
          Uri.parse('$backendBaseUrl/api/v1/admin/users/$targetUid'),
          headers: {'X-User-Uid': _currentUid},
        );
        if (res.statusCode == 200) {
          setState(() {
            _users.removeWhere((u) =>
                (u['uid'] ?? u['user_uid'] ?? u['id']).toString() == targetUid);
            _totalUsers = _users.length;
          });
          if (mounted) {
            AppNotifier.success(
              'Akun ${user['name'] ?? user['email']} berhasil dihapus permanen.',
              title: 'Akun Dihapus',
            );
          }
        } else {
          if (mounted) {
            AppNotifier.error(
              'Gagal menghapus akun (Status ${res.statusCode}).',
            );
          }
        }
      } catch (e) {
        if (mounted) {
          AppNotifier.error(
            'Gagal menghapus akun: $e',
          );
        }
      }
    }
  }

  List<JsonMap> get _filteredUsers {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return _users;
    return _users.where((u) {
      final name = (u['name'] ?? u['username'] ?? '').toString().toLowerCase();
      final email = (u['email'] ?? '').toString().toLowerCase();
      final role = (u['role'] ?? 'user').toString().toLowerCase();
      return name.contains(q) || email.contains(q) || role.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final displayedUsers = _filteredUsers;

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
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(12),
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.arrow_back_rounded,
                            color: Color(0xFF4A2333),
                            size: 24,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Super Admin Dashboard',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF4A2333),
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Monitoring server, statistik sistem & manajemen akun',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF7A5C61),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // KONTEN UTAMA DENGAN PULL-TO-REFRESH
                Expanded(
                  child: RefreshIndicator(
                    color: const Color(0xFFE91E63),
                    onRefresh: () async {
                      await Future.wait([
                        _checkAllServers(),
                        _syncAllDashboardData(),
                      ]);
                      if (mounted) {
                        AppNotifier.info(
                          'Data dashboard dan status server berhasil disinkronkan.',
                          title: 'Data Diperbarui',
                        );
                      }
                    },
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                      children: [
                        // KARTU STATUS INFRASTRUKTUR SERVER
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.88),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: Colors.white, width: 1.5),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    const Color(0xFFE91E63).withOpacity(0.06),
                                blurRadius: 14,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.dns_rounded,
                                    size: 18,
                                    color: Color(0xFF4A2333),
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Status Infrastruktur Server',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFF4A2333),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  InkWell(
                                    onTap: _isCheckingServers
                                        ? null
                                        : () =>
                                            _checkAllServers(showToast: true),
                                    borderRadius: BorderRadius.circular(18),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF4A2333),
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          _isCheckingServers
                                              ? const SizedBox(
                                                  width: 12,
                                                  height: 12,
                                                  child:
                                                      CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                    color: Colors.amberAccent,
                                                  ),
                                                )
                                              : const Icon(
                                                  Icons.wifi_tethering_rounded,
                                                  size: 13,
                                                  color: Colors.amberAccent,
                                                ),
                                          const SizedBox(width: 5),
                                          const Text(
                                            'Cek Server',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              _buildServerStatusTile(
                                title: 'Server VLM AI\n(Deteksi Undertone)',
                                url: vlmServerUrl,
                                icon: Icons.psychology_rounded,
                                isOnline: _vlmOnline,
                                latencyMs: _vlmLatencyMs,
                                isLoading: _vlmLoading,
                                onRefreshTap: () =>
                                    _pingSingleServer('vlm', showToast: true),
                              ),
                              const SizedBox(height: 10),
                              _buildServerStatusTile(
                                title: 'Server Virtual Try-On\n(AR Engine)',
                                url: tryOnServerUrl,
                                icon: Icons.face_retouching_natural_rounded,
                                isOnline: _tryOnOnline,
                                latencyMs: _tryOnLatencyMs,
                                isLoading: _tryOnLoading,
                                onRefreshTap: () => _pingSingleServer('tryon',
                                    showToast: true),
                              ),
                              const SizedBox(height: 10),
                              _buildServerStatusTile(
                                title: 'Server Database &\nBackend API',
                                url: backendBaseUrl,
                                icon: Icons.storage_rounded,
                                isOnline: _backendOnline,
                                latencyMs: _backendLatencyMs,
                                isLoading: _backendLoading,
                                onRefreshTap: () => _pingSingleServer('backend',
                                    showToast: true),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // RINGKASAN DATA SISTEM (2x2 Grid Tersinkronisasi)
                        const Text(
                          'Ringkasan Data Sistem',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF4A2333),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _buildStatCard(
                              icon: Icons.people_alt_rounded,
                              iconColor: const Color(0xFFE91E63),
                              value: '$_totalUsers',
                              label: 'Total User',
                            ),
                            const SizedBox(width: 10),
                            _buildStatCard(
                              icon: Icons.center_focus_strong_rounded,
                              iconColor: const Color(0xFF8E24AA),
                              value: '$_totalScans',
                              label: 'Scan Wajah',
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _buildStatCard(
                              icon: Icons.shopping_bag_rounded,
                              iconColor: const Color(0xFFFB8C00),
                              value: '$_totalProducts',
                              label: 'Produk',
                            ),
                            const SizedBox(width: 10),
                            _buildStatCard(
                              icon: Icons.forum_rounded,
                              iconColor: const Color(0xFF00897B),
                              value: '$_totalCommunityPosts',
                              label: 'Community Post',
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),

                        // KELOLA AKUN PENGGUNA HEADER
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Kelola Akun Pengguna',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF4A2333),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.9),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                '${displayedUsers.length} dari ${_users.length} Akun',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF4A2333),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // SEARCH USER
                        TextField(
                          controller: _searchCtrl,
                          decoration: InputDecoration(
                            hintText: 'Cari nama, email, atau role pengguna...',
                            hintStyle: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF7A5C61),
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              color: Color(0xFFE91E63),
                              size: 21,
                            ),
                            suffixIcon: _searchCtrl.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close_rounded,
                                        size: 18),
                                    onPressed: () => _searchCtrl.clear(),
                                  )
                                : null,
                            filled: true,
                            fillColor: Colors.white.withOpacity(0.88),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 13,
                              horizontal: 14,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // DAFTAR PENGGUNA
                        if (_isLoadingData)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 32),
                            child: Center(
                              child: CircularProgressIndicator(
                                color: Color(0xFFE91E63),
                              ),
                            ),
                          )
                        else if (displayedUsers.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.82),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Center(
                              child: Text(
                                'Tidak ada akun pengguna yang sesuai.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFF7A5C61),
                                ),
                              ),
                            ),
                          )
                        else
                          ...displayedUsers.map(_buildUserAccountCard),
                      ],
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

  Widget _buildServerStatusTile({
    required String title,
    required String url,
    required IconData icon,
    required bool isOnline,
    required int latencyMs,
    required bool isLoading,
    required VoidCallback onRefreshTap,
  }) {
    final Color statusColor =
        isOnline ? const Color(0xFF2E7D32) : const Color(0xFFC62828);
    final Color borderColor =
        isOnline ? const Color(0xFFA5D6A7) : const Color(0xFFEF9A9A);
    final Color badgeBg =
        isOnline ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.1),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: statusColor, size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF4A2333),
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: Color(0xFF7A5C61),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isOnline ? 'Online' : 'Offline',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isOnline ? '$latencyMs ms' : 'Timeout',
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF7A5C61),
                ),
              ),
            ],
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: isLoading ? null : onRefreshTap,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: isLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF4A2333),
                      ),
                    )
                  : const Icon(
                      Icons.refresh_rounded,
                      size: 18,
                      color: Color(0xFF4A2333),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.88),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFE91E63).withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Icon(icon, color: iconColor, size: 24),
            const SizedBox(height: 8),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: Color(0xFF4A2333),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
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
    );
  }

  Widget _buildUserAccountCard(JsonMap user) {
    final String name =
        (user['name'] ?? user['username'] ?? 'Pengguna').toString();
    final String email = (user['email'] ?? '-').toString();
    final String role = (user['role'] ?? 'user').toString().toLowerCase();
    final bool isSuperAdmin = role == 'super_admin' || role == 'superadmin';
    final bool isAdmin = role == 'admin' || isSuperAdmin;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 20,
            backgroundColor: Color(0xFFFCE4EC),
            child: Icon(
              Icons.person_rounded,
              color: Color(0xFFE91E63),
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF4A2333),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isAdmin
                            ? const Color(0xFF4A2333)
                            : const Color(0xFFFCE4EC),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        role.toUpperCase(),
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: isAdmin
                              ? Colors.amberAccent
                              : const Color(0xFFE91E63),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF7A5C61),
                  ),
                ),
              ],
            ),
          ),
          if (!isSuperAdmin)
            PopupMenuButton<String>(
              icon: const Icon(
                Icons.more_vert_rounded,
                color: Color(0xFF4A2333),
                size: 20,
              ),
              onSelected: (val) {
                if (val == 'make_admin') {
                  _updateUserRole(user, 'admin');
                } else if (val == 'make_user') {
                  _updateUserRole(user, 'user');
                } else if (val == 'delete') {
                  _deleteUserAccount(user);
                }
              },
              itemBuilder: (_) => [
                if (role != 'admin')
                  const PopupMenuItem(
                    value: 'make_admin',
                    child: Text('Jadikan Admin'),
                  ),
                if (role == 'admin')
                  const PopupMenuItem(
                    value: 'make_user',
                    child: Text('Ubah ke User Biasa'),
                  ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text(
                    'Hapus Akun',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}