import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/dynamic_background.dart';
import 'auth_screen.dart';

typedef LandingSlide = Map<String, dynamic>;

class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<LandingSlide> _slides = [
    {
      'badge': 'AI UNDERTONE ANALYSIS',
      'icon': Icons.face_retouching_natural,
      'imageUrl':
          'https://images.unsplash.com/photo-1596462502278-27bfdc403348?auto=format&fit=crop&w=800&q=80',
      'title': 'Kenali Undertone Kulitmu Secara Akurat',
      'description':
          'Cukup ambil foto wajah atau unggah dari galeri. Teknologi AI ToneMatch menganalisis rona dasar kulitmu (Warm, Cool, atau Neutral) dalam hitungan detik.',
      'highlights': [
        'Deteksi otomatis Warm, Cool & Neutral',
        'Panduan palet warna outfit & perhiasan',
      ],
    },
    {
      'badge': 'AR VIRTUAL TRY-ON',
      'icon': Icons.camera_enhance_rounded,
      'imageUrl':
          'https://images.unsplash.com/photo-1522335789203-aabd1fc54bc9?auto=format&fit=crop&w=800&q=80',
      'title': 'Coba Makeup Secara Virtual Real-Time',
      'description':
          'Eksplorasi berbagai warna lipstik, blush, eyeshadow, hingga foundation langsung di wajahmu sebelum membeli produk.',
      'highlights': [
        'Simulasi warna makeup real-time',
        'Simpan & bagikan preset tampilan favorit',
      ],
    },
    {
      'badge': 'PERSONALIZED BEAUTY',
      'icon': Icons.auto_awesome_rounded,
      'imageUrl':
          'https://images.unsplash.com/photo-1512496015851-a90fb38ba796?auto=format&fit=crop&w=800&q=80',
      'title': 'Rekomendasi Produk & Smart Budget',
      'description':
          'Temukan produk kosmetik yang paling cocok dengan undertone kulitmu, lengkap dengan fitur peracik paket makeup sesuai anggaran.',
      'highlights': [
        'Katalog produk terkurasi sesuai undertone',
        'Smart Makeup Budget Builder & Komunitas',
      ],
    },
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _goToAuth({required bool startWithLogin}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('has_seen_landing', true);

    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => AuthScreen(initialIsLogin: startWithLogin),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const DynamicBackground(),
          SafeArea(
            child: Column(
              children: [
                // TOP BAR: BRAND SAJA (TOMBOL LEWATI DIHAPUS)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 14, 24, 6),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE91E63),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.face_retouching_natural,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'ToneMatch',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF4A2333),
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),

                // SLIDER PENGENALAN FITUR (PAGEVIEW)
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: _slides.length,
                    onPageChanged: (index) {
                      setState(() => _currentPage = index);
                    },
                    itemBuilder: (context, index) {
                      final slide = _slides[index];
                      final List<String> highlights =
                          List<String>.from(slide['highlights'] as List);

                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 8,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(28),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.62),
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.85),
                                  width: 1.5,
                                ),
                              ),
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final imageHeight =
                                      (constraints.maxHeight * 0.34)
                                          .clamp(120.0, 185.0);

                                  return SingleChildScrollView(
                                    physics: const BouncingScrollPhysics(),
                                    padding: const EdgeInsets.all(18),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minHeight: constraints.maxHeight - 36,
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          // STOCK PHOTO HEADER DENGAN BADGE
                                          Stack(
                                            children: [
                                              ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                                child: SizedBox(
                                                  width: double.infinity,
                                                  height: imageHeight,
                                                  child: Image.network(
                                                    slide['imageUrl']
                                                        .toString(),
                                                    fit: BoxFit.cover,
                                                    loadingBuilder: (context,
                                                        child, progress) {
                                                      if (progress == null) {
                                                        return child;
                                                      }
                                                      return Container(
                                                        color: const Color(
                                                            0xFFFCE4EC),
                                                        child: const Center(
                                                          child:
                                                              CircularProgressIndicator(
                                                            strokeWidth: 2.5,
                                                            color: Color(
                                                                0xFFE91E63),
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                    errorBuilder: (context,
                                                        error, stackTrace) {
                                                      return Container(
                                                        decoration:
                                                            const BoxDecoration(
                                                          gradient:
                                                              LinearGradient(
                                                            colors: [
                                                              Color(0xFFFFF0F5),
                                                              Color(0xFFF8BBD0),
                                                            ],
                                                          ),
                                                        ),
                                                        child: Center(
                                                          child: Icon(
                                                            slide['icon']
                                                                as IconData,
                                                            size: 48,
                                                            color: const Color(
                                                                0xFFE91E63),
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                  ),
                                                ),
                                              ),
                                              Positioned(
                                                top: 10,
                                                left: 10,
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 11,
                                                    vertical: 5,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white
                                                        .withOpacity(0.92),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            20),
                                                  ),
                                                  child: Text(
                                                    slide['badge'].toString(),
                                                    style: const TextStyle(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      letterSpacing: 0.9,
                                                      color: Color(0xFFE91E63),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),

                                          const SizedBox(height: 14),

                                          // JUDUL & DESKRIPSI
                                          Column(
                                            children: [
                                              Text(
                                                slide['title'].toString(),
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.w900,
                                                  color: Color(0xFF4A2333),
                                                  height: 1.22,
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                slide['description'].toString(),
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 12.8,
                                                  color: Color(0xFF7A5C61),
                                                  height: 1.45,
                                                ),
                                              ),
                                            ],
                                          ),

                                          const SizedBox(height: 12),

                                          // HIGHLIGHT POIN FITUR
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color:
                                                  Colors.white.withOpacity(0.8),
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                            ),
                                            child: Column(
                                              children: highlights
                                                  .map(
                                                    (point) => Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          vertical: 3),
                                                      child: Row(
                                                        children: [
                                                          const Icon(
                                                            Icons
                                                                .check_circle_rounded,
                                                            color: Color(
                                                                0xFFE91E63),
                                                            size: 17,
                                                          ),
                                                          const SizedBox(
                                                              width: 8),
                                                          Expanded(
                                                            child: Text(
                                                              point,
                                                              style:
                                                                  const TextStyle(
                                                                fontSize: 12,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: Color(
                                                                    0xFF4A2333),
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  )
                                                  .toList(),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // INDIKATOR HALAMAN (DOTS)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      _slides.length,
                      (index) => AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        height: 8,
                        width: _currentPage == index ? 26 : 8,
                        decoration: BoxDecoration(
                          color: _currentPage == index
                              ? const Color(0xFFE91E63)
                              : const Color(0xFFE91E63).withOpacity(0.28),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ),

                // TOMBOL AKSI UTAMA (DAFTAR / LANJUT & MASUK)
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 4, 22, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE91E63),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 3,
                        ),
                        onPressed: () {
                          if (_currentPage < _slides.length - 1) {
                            _pageController.nextPage(
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeOutCubic,
                            );
                          } else {
                            _goToAuth(startWithLogin: false);
                          }
                        },
                        child: Text(
                          _currentPage < _slides.length - 1
                              ? 'Lanjut'
                              : 'Mulai Sekarang — Daftar Gratis',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF4A2333),
                          backgroundColor: Colors.white.withOpacity(0.65),
                          side: BorderSide(
                            color: const Color(0xFF4A2333).withOpacity(0.25),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () => _goToAuth(startWithLogin: true),
                        child: const Text(
                          'Sudah Punya Akun? Masuk',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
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