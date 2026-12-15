import 'dart:io';
import 'dart:ui';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/dynamic_background.dart';
import '../utils/app_notifier.dart';
import 'edit_profile_screen.dart';
import 'saved_products_screen.dart';
import 'admin_product_screen.dart';
import 'super_admin_dashboard_screen.dart';
import 'auth_screen.dart';
import 'help_support_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  ProfileScreenState createState() => ProfileScreenState();
}

class ProfileScreenState extends State<ProfileScreen> {
  static Map<String, dynamic>? _userData;
  static String? _localImagePath;
  static bool _isEditedLocally = false;

  bool _isLoading = true;
  String _currentUid = 'usr_dummy_01';
  final String baseUrl = 'http://10.4.89.111:8000';

  static void resetCache() {
    _userData = null;
    _localImagePath = null;
    _isEditedLocally = false;
  }

  @override
  void initState() {
    super.initState();
    loadUserProfile();
  }

  Future<void> loadUserProfile() async {
    final prefs = await SharedPreferences.getInstance();
    _currentUid = prefs.getString('user_uid') ?? 'usr_dummy_01';

    if (_isEditedLocally && _userData != null) {
      setState(() => _isLoading = false);
      return;
    }

    setState(() => _isLoading = true);
    try {
      final response = await http.get(Uri.parse('$baseUrl/api/v1/users/$_currentUid'));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded['success'] == true) {
          if (mounted) {
            setState(() {
              _userData = decoded['data'];
              _isLoading = false;
            });
            await prefs.setString('user_role', _userData?['role'] ?? 'user');
          }
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Keluar Akun',
          style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF4A2333)),
        ),
        content: const Text('Apakah Anda yakin ingin keluar dari akun ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Keluar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      resetCache();

      if (mounted) {
        AppNotifier.info('Anda telah keluar dari akun');
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => const AuthScreen()),
          (route) => false,
        );
      }
    }
  }

  void _openHelpSupport(int tabIndex) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => HelpSupportScreen(initialTabIndex: tabIndex),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _userData == null) {
      return const Scaffold(
        body: Stack(
          children: [
            DynamicBackground(),
            Center(child: CircularProgressIndicator(color: Color(0xFFE91E63))),
          ],
        ),
      );
    }

    final name = _userData?['name'] ?? 'Pengguna ToneMatch';
    final email = _userData?['email'] ?? 'user@tonematch.com';
    final role = _userData?['role'] ?? 'user';
    final String cleanServerAvatar =
        (_userData?['avatar_url'] ?? '').toString().replaceFirst(RegExp(r'^/+'), '');

    return Scaffold(
      body: Stack(
        children: [
          const DynamicBackground(),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              children: [
                const Text(
                  'Profil Saya',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF4A2333),
                  ),
                ),
                const SizedBox(height: 24),
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.4),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white.withOpacity(0.6), width: 1.5),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 70,
                            height: 70,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              image: _localImagePath != null
                                  ? DecorationImage(
                                      image: FileImage(File(_localImagePath!)),
                                      fit: BoxFit.cover,
                                    )
                                  : (cleanServerAvatar.isNotEmpty
                                      ? DecorationImage(
                                          image: NetworkImage('$baseUrl/$cleanServerAvatar'),
                                          fit: BoxFit.cover,
                                        )
                                      : null),
                              gradient: (_localImagePath == null && cleanServerAvatar.isEmpty)
                                  ? const LinearGradient(
                                      colors: [Color(0xFFE91E63), Color(0xFFff9a9e)],
                                    )
                                  : null,
                            ),
                            child: (_localImagePath == null && cleanServerAvatar.isEmpty)
                                ? const Icon(Icons.person, size: 35, color: Colors.white)
                                : null,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF4A2333),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  email,
                                  style: const TextStyle(fontSize: 13, color: Color(0xFF7A5C61)),
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE91E63).withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'Role: ${role.toUpperCase()}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFE91E63),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Menu Utama',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF4A2333),
                  ),
                ),
                const SizedBox(height: 12),
                _buildMenuTile(
                  icon: Icons.edit_outlined,
                  title: 'Edit Profil',
                  onTap: () async {
                    final result = await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const EditProfileScreen()),
                    );

                    if (result != null && result is Map<String, dynamic>) {
                      setState(() {
                        _isEditedLocally = true;
                        _userData ??= {};
                        _userData!['name'] = result['name'];
                        _userData!['email'] = result['email'];

                        if (result['isAvatarRemoved'] == true) {
                          _userData!['avatar_url'] = null;
                          _localImagePath = null;
                        } else {
                          if (result['serverAvatarUrl'] != null) {
                            _userData!['avatar_url'] = result['serverAvatarUrl'];
                          }
                          if (result['imagePath'] != null) {
                            _localImagePath = result['imagePath'];
                          }
                        }
                      });
                    }
                  },
                ),
                _buildMenuTile(
                  icon: Icons.favorite_outline,
                  title: 'Produk Tersimpan',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const SavedProductsScreen()),
                    );
                  },
                ),
                const SizedBox(height: 16),
                const Text(
                  'Bantuan & Informasi',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF4A2333),
                  ),
                ),
                const SizedBox(height: 12),
                _buildMenuTile(
                  icon: Icons.menu_book_outlined,
                  title: 'Tutorial Penggunaan Aplikasi',
                  onTap: () => _openHelpSupport(0),
                ),
                _buildMenuTile(
                  icon: Icons.quiz_outlined,
                  title: 'FAQ (Pertanyaan Umum)',
                  onTap: () => _openHelpSupport(1),
                ),
                _buildMenuTile(
                  icon: Icons.support_agent_rounded,
                  title: 'Support & Pusat Bantuan',
                  onTap: () => _openHelpSupport(2),
                ),
                if (role == 'admin' || role == 'super_admin') ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Panel Admin',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF4A2333),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildMenuTile(
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'Manajemen Katalog Produk',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const AdminProductScreen()),
                      );
                    },
                  ),
                ],
                if (role == 'super_admin') ...[
                  _buildMenuTile(
                    icon: Icons.supervisor_account_outlined,
                    title: 'Super Admin Dashboard',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const SuperAdminDashboardScreen(),
                        ),
                      );
                    },
                  ),
                ],
                const SizedBox(height: 30),
                OutlinedButton(
                  onPressed: _handleLogout,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent, width: 1.5),
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text('Keluar Akun', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuTile({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.4),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withOpacity(0.6)),
            ),
            child: ListTile(
              leading: Icon(icon, color: const Color(0xFFE91E63)),
              title: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF4A2333)),
              ),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Color(0xFF7A5C61)),
              onTap: onTap,
            ),
          ),
        ),
      ),
    );
  }
}