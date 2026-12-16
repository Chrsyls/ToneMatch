import 'dart:async';
import 'dart:ui';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/dynamic_background.dart';
import '../utils/app_notifier.dart';
import 'landing_screen.dart';
import 'main_navigation.dart';
import 'profile_screen.dart';

enum _AuthStep {
  credentials,
  signupOtp,
  login2fa,
}

class AuthScreen extends StatefulWidget {
  final bool initialIsLogin;

  const AuthScreen({
    super.key,
    this.initialIsLogin = true,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late bool _isLogin;
  _AuthStep _currentStep = _AuthStep.credentials;

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _rememberMe = true;
  final String baseUrl = 'http://10.4.89.111:8000';

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();

  // Data sementara sebelum OTP / 2FA selesai diverifikasi
  Map<String, dynamic>? _pendingUserData;
  String? _pendingChallengeToken;
  int _resendCooldown = 0;
  Timer? _resendTimer;

  @override
  void initState() {
    super.initState();
    _isLogin = widget.initialIsLogin;
    _loadSavedCredentials();
  }

  Future<void> _loadSavedCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    final savedEmail = prefs.getString('saved_email') ?? '';
    final savedPassword = prefs.getString('saved_password') ?? '';
    final remember = prefs.getBool('remember_me') ?? true;

    if (!mounted) return;
    setState(() {
      _rememberMe = remember;
      if (remember && savedEmail.isNotEmpty) {
        _emailController.text = savedEmail;
        _passwordController.text = savedPassword;
      }
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendCooldown = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown--);
      }
    });
  }

  Future<void> _completeAuthentication({
    required Map<String, dynamic> user,
    required String fallbackName,
    required String email,
    required String password,
    required bool is2faEnabled,
    String? successMessage,
  }) async {
    final String resolvedUid =
        (user['uid'] ?? user['user_uid'] ?? user['id'] ?? '').toString();
    final String resolvedName =
        (user['name'] ?? user['username'] ?? fallbackName).toString();
    final String resolvedEmail = (user['email'] ?? email).toString();
    final String resolvedRole = (user['role'] ?? 'user').toString();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_logged_in', true);
    await prefs.setBool('has_seen_landing', true);
    if (resolvedUid.isNotEmpty) {
      await prefs.setString('user_uid', resolvedUid);
    }
    await prefs.setString('user_name', resolvedName);
    await prefs.setString('user_email', resolvedEmail);
    await prefs.setString('user_role', resolvedRole);
    await prefs.setBool('is_2fa_enabled', is2faEnabled);
    await prefs.setBool('2fa_enabled_${resolvedEmail.toLowerCase()}', is2faEnabled);

    await prefs.setBool('remember_me', _rememberMe);
    if (_rememberMe) {
      await prefs.setString('saved_email', email);
      await prefs.setString('saved_password', password);
    } else {
      await prefs.remove('saved_email');
      await prefs.remove('saved_password');
    }

    ProfileScreenState.resetCache();

    if (mounted) {
      AppNotifier.success(successMessage ?? 'Autentikasi berhasil!');
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const MainNavigation()),
      );
    }
  }

  Future<void> _submitAuth() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty || (!_isLogin && name.isEmpty)) {
      AppNotifier.warning('Harap lengkapi semua kolom!');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final endpoint =
          _isLogin ? '/api/v1/auth/login' : '/api/v1/auth/register';
      final body = _isLogin
          ? {'email': email, 'password': password}
          : {
              'name': name,
              'email': email,
              'password': password,
              'require_otp': true,
            };

      final response = await http
          .post(
            Uri.parse('$baseUrl$endpoint'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 10));

      final data = jsonDecode(response.body);

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          data['success'] == true) {
        final dynamic rawUser = data['data'] ?? data['user'] ?? {};
        final Map<String, dynamic> user =
            rawUser is Map ? Map<String, dynamic>.from(rawUser) : {};

        final prefs = await SharedPreferences.getInstance();
        final bool local2fa =
            prefs.getBool('2fa_enabled_${email.toLowerCase()}') ?? false;
        final bool server2fa = user['two_factor_enabled'] == true ||
            user['is_2fa_enabled'] == true ||
            data['requires_2fa'] == true;

        // 1. Jika Sign Up baru -> arahkan ke verifikasi OTP terlebih dahulu
        if (!_isLogin) {
          _pendingUserData = user;
          _pendingChallengeToken =
              (data['otp_token'] ?? data['challenge_token'] ?? '').toString();
          _otpController.clear();
          _startResendCooldown();

          // Minta backend mengirim OTP jika belum otomatis terkirim saat /register
          try {
            await http.post(
              Uri.parse('$baseUrl/api/v1/auth/send-otp'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'email': email, 'purpose': 'signup'}),
            );
          } catch (_) {}

          if (mounted) {
            setState(() => _currentStep = _AuthStep.signupOtp);
            AppNotifier.info(
              'Kode OTP telah dikirim ke $email. Masukkan kode untuk mengaktifkan akun.',
              title: 'Verifikasi OTP',
            );
          }
          return;
        }

        // 2. Jika Login dan 2FA aktif -> minta verifikasi 2FA sebelum masuk
        if (_isLogin && (server2fa || local2fa)) {
          _pendingUserData = user;
          _pendingChallengeToken =
              (data['two_factor_token'] ?? data['challenge_token'] ?? '')
                  .toString();
          _otpController.clear();
          _startResendCooldown();

          try {
            await http.post(
              Uri.parse('$baseUrl/api/v1/auth/2fa/send'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'email': email,
                'uid': user['uid'] ?? user['id'] ?? '',
              }),
            );
          } catch (_) {}

          if (mounted) {
            setState(() => _currentStep = _AuthStep.login2fa);
            AppNotifier.info(
              'Akun Anda dilindungi 2FA. Masukkan kode verifikasi yang dikirim ke $email.',
              title: 'Autentikasi 2FA',
            );
          }
          return;
        }

        // 3. Login normal tanpa 2FA
        await _completeAuthentication(
          user: user,
          fallbackName: name,
          email: email,
          password: password,
          is2faEnabled: false,
          successMessage: data['message'] ?? 'Login berhasil!',
        );
      } else {
        if (mounted) {
          AppNotifier.error(
              data['error'] ?? data['message'] ?? 'Autentikasi gagal');
        }
      }
    } catch (e) {
      if (mounted) {
        AppNotifier.error('Gagal terhubung ke server: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _verifyOtpOr2fa() async {
    final code = _otpController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final name = _nameController.text.trim();

    if (code.length < 4) {
      AppNotifier.warning('Masukkan kode verifikasi 6 digit dengan lengkap!');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final bool isSignupStep = _currentStep == _AuthStep.signupOtp;
      final String verifyEndpoint = isSignupStep
          ? '/api/v1/auth/verify-otp'
          : '/api/v1/auth/2fa/verify';

      final response = await http
          .post(
            Uri.parse('$baseUrl$verifyEndpoint'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email,
              'otp': code,
              'code': code,
              'challenge_token': _pendingChallengeToken ?? '',
              'uid': _pendingUserData?['uid'] ?? _pendingUserData?['id'] ?? '',
            }),
          )
          .timeout(const Duration(seconds: 10));

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        final dynamic rawUser = data['data'] ?? _pendingUserData ?? {};
        final Map<String, dynamic> user =
            rawUser is Map ? Map<String, dynamic>.from(rawUser) : {};

        await _completeAuthentication(
          user: user,
          fallbackName: name,
          email: email,
          password: password,
          is2faEnabled: !isSignupStep,
          successMessage: isSignupStep
              ? 'Verifikasi OTP berhasil! Selamat datang di ToneMatch.'
              : 'Verifikasi 2FA berhasil!',
        );
      } else {
        if (mounted) {
          AppNotifier.error(
            data['error'] ?? data['message'] ?? 'Kode verifikasi salah atau kedaluwarsa.',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        AppNotifier.error('Gagal memverifikasi kode: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resendCode() async {
    if (_resendCooldown > 0) return;
    final email = _emailController.text.trim();
    final isSignupStep = _currentStep == _AuthStep.signupOtp;

    _startResendCooldown();
    try {
      final url = isSignupStep
          ? '$baseUrl/api/v1/auth/send-otp'
          : '$baseUrl/api/v1/auth/2fa/send';
      await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'purpose': isSignupStep ? 'signup' : '2fa',
        }),
      );
      if (mounted) {
        AppNotifier.success('Kode baru telah dikirim ulang ke $email');
      }
    } catch (e) {
      if (mounted) {
        AppNotifier.error('Gagal mengirim ulang kode: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isVerificationMode = _currentStep != _AuthStep.credentials;

    return Scaffold(
      body: Stack(
        children: [
          const DynamicBackground(),
          SafeArea(
            child: Column(
              children: [
                // TOMBOL KEMBALI
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () {
                        if (isVerificationMode) {
                          setState(() {
                            _currentStep = _AuthStep.credentials;
                            _otpController.clear();
                          });
                        } else {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const LandingScreen(),
                            ),
                          );
                        }
                      },
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 16,
                        color: Color(0xFF4A2333),
                      ),
                      label: Text(
                        isVerificationMode
                            ? 'Kembali ke Form Akun'
                            : 'Tentang ToneMatch',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF4A2333),
                        ),
                      ),
                    ),
                  ),
                ),

                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.65),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color:
                                      const Color(0xFFE91E63).withOpacity(0.2),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Icon(
                              isVerificationMode
                                  ? Icons.verified_user_rounded
                                  : Icons.face_retouching_natural,
                              size: 54,
                              color: const Color(0xFFE91E63),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            isVerificationMode
                                ? (_currentStep == _AuthStep.signupOtp
                                    ? 'Verifikasi OTP'
                                    : 'Verifikasi 2FA')
                                : 'ToneMatch',
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF4A2333),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isVerificationMode
                                ? 'Masukkan 6 digit kode keamanan yang dikirim ke\n${_emailController.text.trim()}'
                                : (_isLogin
                                    ? 'Masuk untuk melihat rekomendasi kecantikanmu'
                                    : 'Buat akun baru dan temukan undertone kulitmu'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF7A5C61),
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 26),

                          ClipRRect(
                            borderRadius: BorderRadius.circular(28),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                              child: Container(
                                padding: const EdgeInsets.all(24),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.58),
                                  borderRadius: BorderRadius.circular(28),
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.85),
                                    width: 1.5,
                                  ),
                                ),
                                child: isVerificationMode
                                    ? _buildVerificationCardContent()
                                    : _buildCredentialsCardContent(),
                              ),
                            ),
                          ),
                        ],
                      ),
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

  Widget _buildVerificationCardContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFCE4EC).withOpacity(0.75),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.shield_outlined,
                color: Color(0xFFE91E63),
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _currentStep == _AuthStep.signupOtp
                      ? 'Langkah wajib untuk memverifikasi kepemilikan email sebelum akun aktif.'
                      : 'Autentikasi Dua Faktor (2FA) aktif pada akun Anda.',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF4A2333),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _otpController,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            letterSpacing: 10,
            color: Color(0xFF4A2333),
          ),
          decoration: InputDecoration(
            counterText: '',
            hintText: '••••••',
            hintStyle: TextStyle(
              color: Colors.grey.shade400,
              letterSpacing: 10,
            ),
            filled: true,
            fillColor: Colors.white.withOpacity(0.9),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 18),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFE91E63),
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: _isLoading ? null : _verifyOtpOr2fa,
          child: _isLoading
              ? const SizedBox(
                  height: 22,
                  width: 22,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.5,
                  ),
                )
              : Text(
                  _currentStep == _AuthStep.signupOtp
                      ? 'Verifikasi & Aktifkan Akun'
                      : 'Verifikasi Kode 2FA',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
        ),
        const SizedBox(height: 12),
        Center(
          child: TextButton(
            onPressed: _resendCooldown > 0 ? null : _resendCode,
            child: Text(
              _resendCooldown > 0
                  ? 'Kirim ulang kode dalam ${_resendCooldown}d'
                  : 'Tidak menerima kode? Kirim Ulang',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: _resendCooldown > 0
                    ? const Color(0xFF7A5C61)
                    : const Color(0xFFE91E63),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCredentialsCardContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.6),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _isLogin = true),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: _isLogin
                          ? const Color(0xFFE91E63)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Masuk',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color:
                            _isLogin ? Colors.white : const Color(0xFF4A2333),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _isLogin = false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: !_isLogin
                          ? const Color(0xFFE91E63)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Daftar Akun',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color:
                            !_isLogin ? Colors.white : const Color(0xFF4A2333),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        if (!_isLogin) ...[
          TextField(
            controller: _nameController,
            decoration: InputDecoration(
              labelText: 'Nama Lengkap',
              prefixIcon: const Icon(
                Icons.person_outline,
                color: Color(0xFFE91E63),
              ),
              filled: true,
              fillColor: Colors.white.withOpacity(0.8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: 'Alamat Email',
            prefixIcon: const Icon(
              Icons.email_outlined,
              color: Color(0xFFE91E63),
            ),
            filled: true,
            fillColor: Colors.white.withOpacity(0.8),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          decoration: InputDecoration(
            labelText: 'Password',
            prefixIcon: const Icon(
              Icons.lock_outline,
              color: Color(0xFFE91E63),
            ),
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword ? Icons.visibility_off : Icons.visibility,
                color: Colors.grey,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
            filled: true,
            fillColor: Colors.white.withOpacity(0.8),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            SizedBox(
              height: 24,
              width: 24,
              child: Checkbox(
                value: _rememberMe,
                activeColor: const Color(0xFFE91E63),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
                onChanged: (val) {
                  setState(() => _rememberMe = val ?? true);
                },
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => setState(() => _rememberMe = !_rememberMe),
              child: const Text(
                'Ingat akun & password saya',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF4A2333),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFE91E63),
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: _isLoading ? null : _submitAuth,
          child: _isLoading
              ? const SizedBox(
                  height: 22,
                  width: 22,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.5,
                  ),
                )
              : Text(
                  _isLogin ? 'Masuk Sekarang' : 'Lanjut Verifikasi OTP',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
        ),
      ],
    );
  }
}