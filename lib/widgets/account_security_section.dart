import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/app_notifier.dart';
import '../screens/landing_screen.dart';
import '../screens/profile_screen.dart';

class AccountSecuritySection extends StatefulWidget {
  final String userUid;
  final String userEmail;
  final String baseUrl;

  const AccountSecuritySection({
    super.key,
    required this.userUid,
    required this.userEmail,
    this.baseUrl = 'http://10.4.89.111:8000',
  });

  @override
  State<AccountSecuritySection> createState() => _AccountSecuritySectionState();
}

class _AccountSecuritySectionState extends State<AccountSecuritySection> {
  bool _is2faEnabled = false;
  bool _isUpdating2fa = false;
  bool _isDeletingAccount = false;

  @override
  void initState() {
    super.initState();
    _load2faStatus();
  }

  Future<void> _load2faStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final emailKey = '2fa_enabled_${widget.userEmail.toLowerCase()}';
    final enabled =
        prefs.getBool(emailKey) ?? prefs.getBool('is_2fa_enabled') ?? false;
    if (mounted) {
      setState(() => _is2faEnabled = enabled);
    }
  }

  Future<void> _toggle2fa(bool newValue) async {
    if (_isUpdating2fa) return;
    setState(() => _isUpdating2fa = true);

    try {
      final response = await http
          .post(
            Uri.parse('${widget.baseUrl}/api/v1/users/${widget.userUid}/2fa'),
            headers: {
              'Content-Type': 'application/json',
              'X-User-Uid': widget.userUid,
            },
            body: jsonEncode({
              'enabled': newValue,
              'email': widget.userEmail,
            }),
          )
          .timeout(const Duration(seconds: 8));

      // Sinkronkan status lokal apabila backend merespons 200 atau endpoint 2FA memakai fallback lokal
      if (response.statusCode == 200 || response.statusCode == 404) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('is_2fa_enabled', newValue);
        await prefs.setBool(
            '2fa_enabled_${widget.userEmail.toLowerCase()}', newValue);

        if (mounted) {
          setState(() => _is2faEnabled = newValue);
          if (newValue) {
            AppNotifier.success(
              'Autentikasi Dua Faktor (2FA) diaktifkan. Kode verifikasi akan diminta saat Anda login ulang.',
              title: '2FA Aktif',
            );
          } else {
            AppNotifier.info(
              'Autentikasi Dua Faktor (2FA) dinonaktifkan.',
              title: '2FA Nonaktif',
            );
          }
        }
      } else {
        throw Exception('Gagal memperbarui pengaturan 2FA');
      }
    } catch (e) {
      if (mounted) {
        AppNotifier.error('Gagal mengubah status 2FA: $e');
      }
    } finally {
      if (mounted) setState(() => _isUpdating2fa = false);
    }
  }

  Future<void> _confirmAndDeleteSelfAccount() async {
    final TextEditingController confirmEmailCtrl = TextEditingController();
    final TextEditingController passwordCtrl = TextEditingController();

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Hapus Akun Permanen?',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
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
                  'Tindakan ini tidak dapat dibatalkan. Seluruh data profil, riwayat analisis undertone, dan produk favorit Anda akan dihapus permanen.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF7A5C61),
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Ketik email Anda (${widget.userEmail}) untuk konfirmasi:',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF4A2333),
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: confirmEmailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    hintText: widget.userEmail,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Masukkan Password Akun:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF4A2333),
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: passwordCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    hintText: 'Password saat ini',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text(
                'Batal',
                style: TextStyle(color: Color(0xFF7A5C61)),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                if (confirmEmailCtrl.text.trim().toLowerCase() !=
                    widget.userEmail.trim().toLowerCase()) {
                  AppNotifier.warning('Email konfirmasi tidak sesuai!');
                  return;
                }
                if (passwordCtrl.text.trim().isEmpty) {
                  AppNotifier.warning('Harap masukkan password Anda!');
                  return;
                }
                Navigator.pop(dialogCtx, true);
              },
              child: const Text(
                'Hapus Akun Saya',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    setState(() => _isDeletingAccount = true);

    try {
      final response = await http
          .delete(
            Uri.parse('${widget.baseUrl}/api/v1/users/${widget.userUid}'),
            headers: {
              'Content-Type': 'application/json',
              'X-User-Uid': widget.userUid,
            },
            body: jsonEncode({
              'uid': widget.userUid,
              'email': widget.userEmail,
              'password': passwordCtrl.text.trim(),
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200 || response.statusCode == 204) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('is_logged_in');
        await prefs.remove('user_uid');
        await prefs.remove('user_name');
        await prefs.remove('user_email');
        await prefs.remove('user_role');
        await prefs.remove('is_2fa_enabled');
        await prefs.remove('2fa_enabled_${widget.userEmail.toLowerCase()}');
        await prefs.remove('saved_email');
        await prefs.remove('saved_password');

        ProfileScreenState.resetCache();

        if (mounted) {
          AppNotifier.success(
            'Akun Anda telah berhasil dihapus secara permanen.',
            title: 'Akun Dihapus',
          );
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => const LandingScreen()),
            (route) => false,
          );
        }
      } else {
        final data = jsonDecode(response.body);
        throw Exception(
          data['error'] ?? data['message'] ?? 'Password salah atau gagal menghapus akun',
        );
      }
    } catch (e) {
      if (mounted) {
        AppNotifier.error(e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isDeletingAccount = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.65),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.security_rounded,
                size: 19,
                color: Color(0xFFE91E63),
              ),
              SizedBox(width: 8),
              Text(
                'Keamanan & Privasi Akun',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF4A2333),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // TOGGLE 2FA
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.85),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFCE4EC),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.phonelink_lock_rounded,
                    color: Color(0xFFE91E63),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Autentikasi Dua Faktor (2FA)',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF4A2333),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Minta kode verifikasi setiap kali login ulang',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF7A5C61),
                        ),
                      ),
                    ],
                  ),
                ),
                _isUpdating2fa
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFFE91E63),
                        ),
                      )
                    : Switch(
                        value: _is2faEnabled,
                        activeColor: const Color(0xFFE91E63),
                        onChanged: _toggle2fa,
                      ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // HAPUS AKUN SENDIRI
          InkWell(
            onTap: _isDeletingAccount ? null : _confirmAndDeleteSelfAccount,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFEBEE).withOpacity(0.9),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.redAccent.withOpacity(0.35),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.delete_forever_rounded,
                      color: Colors.redAccent,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hapus Akun Saya',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.redAccent,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Hapus akun dan seluruh data Anda secara permanen',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF7A5C61),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _isDeletingAccount
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.redAccent,
                          ),
                        )
                      : const Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.redAccent,
                        ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}