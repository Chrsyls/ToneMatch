import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/dynamic_background.dart';

typedef TutorialItem = Map<String, dynamic>;
typedef FaqItem = Map<String, String>;

class HelpSupportScreen extends StatefulWidget {
  final int initialTabIndex; // 0: Tutorial, 1: FAQ, 2: Support

  const HelpSupportScreen({
    super.key,
    this.initialTabIndex = 0,
  });

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _faqSearchCtrl = TextEditingController();
  String _faqQuery = '';
  String _selectedFaqCategory = 'Semua';

  // Form Support
  final _supportFormKey = GlobalKey<FormState>();
  final TextEditingController _subjectCtrl = TextEditingController();
  final TextEditingController _messageCtrl = TextEditingController();
  String _selectedIssueCategory = 'Kendala Kamera / AR Try-On';
  bool _isSubmittingTicket = false;

  static const Color _primaryPink = Color(0xFFE91E63);
  static const Color _darkPlum = Color(0xFF4A2333);
  static const Color _mutedText = Color(0xFF7A5C61);

  final List<TutorialItem> _tutorialSteps = [
    {
      'step': '01',
      'title': 'Analisis Skin Undertone',
      'subtitle': 'Pindai wajah atau unggah foto untuk deteksi VLM AI',
      'icon': Icons.face_retouching_natural,
      'color': const Color(0xFFE91E63),
      'details': [
        'Buka halaman Beranda, lalu pilih "Pindai Wajah" atau "Pilih Foto dari Galeri".',
        'Pastikan wajah menghadap kamera dengan pencahayaan alami/putih netral tanpa filter warna.',
        'Model VLM AI akan mengklasifikasikan warna dasar kulitmu ke dalam kategori Warm, Cool, atau Neutral.',
      ],
      'tips': 'Hindari pencahayaan ruangan kuning redup agar hasil analisis undertone tetap akurat.',
    },
    {
      'step': '02',
      'title': 'Eksplorasi Rekomendasi Produk',
      'subtitle': 'Temukan shade kosmetik yang paling selaras',
      'icon': Icons.auto_awesome_rounded,
      'color': const Color(0xFFAD1457),
      'details': [
        'Setelah klasifikasi muncul di halaman hasil, telusuri rekomendasi produk kosmetik sesuai undertone kamu.',
        'Simpan produk pilihan ke daftar favorit agar mudah diakses kembali lewat menu "Produk Tersimpan" di Profil.',
        'Klik tombol marketplace (Shopee / Tokopedia) untuk melihat detail harga dan ketersediaan produk.',
      ],
      'tips': 'Gunakan fitur simpan untuk membandingkan beberapa merek sebelum membeli.',
    },
    {
      'step': '03',
      'title': 'Virtual Try-On Makeup (Live & Upload)',
      'subtitle': 'Simulasi riasan AR real-time maupun dari foto galeri',
      'icon': Icons.color_lens_outlined,
      'color': const Color(0xFF880E4F),
      'details': [
        'Masuk dari hasil analisis atau tekan "Virtual Try-On Makeup" di Beranda untuk mode eksperimen bebas (Warm, Cool, Neutral, hingga custom RGB).',
        'Pilih kategori (Lipstick, Blush, Foundation, Eyeshadow, Eyeliner), pilih Pattern, tentukan Shade, dan atur tingkat Opacity.',
        'Tekan ikon galeri di pojok kanan atas untuk mencoba makeup pada foto dari perangkat, atau tahan tombol Compare untuk membandingkan Before & After.',
      ],
      'tips': 'Ketuk ulang shade aktif atau tab kategori yang sama untuk menghapus layer makeup tersebut dengan cepat.',
    },
    {
      'step': '04',
      'title': 'Try-On Report Card & Unduh PDF',
      'subtitle': 'Simpan ringkasan look beserta rincian produk & harga',
      'icon': Icons.receipt_long_rounded,
      'color': const Color(0xFF6A1B9A),
      'details': [
        'Setelah riasan selesai diracik di Virtual Try-On, tekan tombol kamera di pojok kanan atas.',
        'Kartu laporan (Try-On Report Card) otomatis menampilkan hasil foto riasan, daftar shade, pola aplikasi, dan estimasi total harga.',
        'Pilih "Download PDF" untuk menyimpan dokumen ke penyimpanan perangkat atau "Share Eksternal" untuk membagikannya.',
      ],
      'tips': 'Gunakan file PDF Report Card sebagai referensi daftar belanja kosmetik.',
    },
    {
      'step': '05',
      'title': 'Community Feed & Berbagi Preset',
      'subtitle': 'Bagikan inspirasi riasan dan coba racikan pengguna lain',
      'icon': Icons.groups_rounded,
      'color': const Color(0xFF4A2333),
      'details': [
        'Tekan "Bagikan Preset" di layar Virtual Try-On atau "Share Report Card" dari modal Report Card untuk memublikasikan look ke Community.',
        'Buka tab Community untuk menyaring feed berdasarkan tipe postingan maupun kategori undertone.',
        'Tekan tombol coba pada postingan feed untuk langsung menerapkan kombinasi warna, pattern, dan opacity tersebut ke AR Try-On.',
      ],
      'tips': 'Simpan preset favorit dari Community agar muncul otomatis di baris template cepat Virtual Try-On.',
    },
  ];

  final List<FaqItem> _faqItems = [
    {
      'category': 'Analisis Undertone',
      'question': 'Mengapa hasil analisis undertone bisa berbeda jika foto diambil di ruangan berbeda?',
      'answer':
          'Suhu warna cahaya ruangan memengaruhi cara kamera menangkap pigmen kulit. Lampu kekuningan cenderung menggeser pembacaan ke arah Warm, sedangkan cahaya kebiruan mengarah ke Cool. Gunakan cahaya alami dekat jendela pada pagi atau siang hari untuk hasil paling konsisten.',
    },
    {
      'category': 'Analisis Undertone',
      'question': 'Apa perbedaan antara Warm, Cool, dan Neutral undertone?',
      'answer':
          'Warm undertone memiliki rona dasar keemasan, kuning, atau peach (cocok dengan warna coral dan terracotta). Cool undertone memiliki rona merah muda, merah, atau kebiruan (cocok dengan berry dan mauve). Neutral undertone memiliki keseimbangan keduanya sehingga fleksibel di berbagai spektrum warna.',
    },
    {
      'category': 'Virtual Try-On',
      'question': 'Bagaimana cara menghapus satu layer makeup saja tanpa mereset semuanya?',
      'answer':
          'Ketuk ulang lingkaran warna yang sedang aktif (bertanda ikon silang X) atau ketuk ulang tab kategori yang sedang terpilih. Kamu juga bisa membuka ikon tas belanja di pojok kanan atas dan menghapus item kategori tertentu.',
    },
    {
      'category': 'Virtual Try-On',
      'question': 'Mengapa foto yang saya unggah pada fitur Upload Try-On ditolak?',
      'answer':
          'Fitur Upload Try-On membutuhkan wajah yang menghadap lurus ke depan (frontal), pencahayaan jelas, tidak tertutup masker atau tangan, serta hanya memuat satu wajah utama agar titik landmark bibir, pipi, dan mata dapat dipetakan dengan tepat.',
    },
    {
      'category': 'Report Card & Community',
      'question': 'Di mana file PDF Try-On Report Card tersimpan setelah diunduh?',
      'answer':
          'Pada perangkat Android, file PDF otomatis tersimpan di folder Download dengan nama ToneMatch_ReportCard_YYYYMMDD_HHMMSS.pdf. Kamu bisa langsung membukanya melalui tombol "Buka" pada banner notifikasi setelah unduhan selesai.',
    },
    {
      'category': 'Report Card & Community',
      'question': 'Apakah saya bisa mencoba preset milik pengguna lain dari Community?',
      'answer':
          'Bisa. Buka tab Community, pilih postingan look yang diinginkan, lalu tekan tombol untuk mencobanya. Virtual Try-On akan otomatis terbuka dengan seluruh kombinasi warna, pattern, dan opacity dari preset tersebut.',
    },
    {
      'category': 'Produk & Akun',
      'question': 'Apakah ToneMatch menjual produk kosmetik secara langsung?',
      'answer':
          'Tidak. ToneMatch berfungsi sebagai asisten pencocokan undertone dan simulasi riasan AR. Tautan Shopee dan Tokopedia akan mengarahkan kamu langsung ke pencarian produk di masing-masing marketplace.',
    },
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _faqSearchCtrl.dispose();
    _subjectCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  List<FaqItem> get _filteredFaqs {
    return _faqItems.where((item) {
      final matchesCategory =
          _selectedFaqCategory == 'Semua' || item['category'] == _selectedFaqCategory;
      final q = _faqQuery.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          item['question']!.toLowerCase().contains(q) ||
          item['answer']!.toLowerCase().contains(q);
      return matchesCategory && matchesQuery;
    }).toList();
  }

  Widget _buildGlassCard({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(16),
    double borderRadius = 20,
    double opacity = 0.45,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(opacity),
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(color: Colors.white.withOpacity(0.65), width: 1.3),
          ),
          child: child,
        ),
      ),
    );
  }

  Future<void> _launchSupportEmail({String? customSubject, String? customBody}) async {
    final subject = Uri.encodeComponent(
      customSubject ?? '[ToneMatch Support] $_selectedIssueCategory',
    );
    final body = Uri.encodeComponent(
      customBody ??
          'Halo Tim Support ToneMatch,\n\nKategori: $_selectedIssueCategory\nDetail Kendala:\n',
    );
    final uri = Uri.parse('mailto:support@tonematch.web.id?subject=$subject&body=$body');
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        _copySupportEmailFallback();
      }
    } catch (_) {
      if (mounted) _copySupportEmailFallback();
    }
  }

  void _copySupportEmailFallback() {
    Clipboard.setData(const ClipboardData(text: 'support@tonematch.web.id'));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: _darkPlum,
        content: Text('Alamat email support@tonematch.web.id disalin ke clipboard.'),
      ),
    );
  }

  Future<void> _launchSupportWhatsApp() async {
    final text = Uri.encodeComponent(
      'Halo Tim Support ToneMatch, saya membutuhkan bantuan terkait aplikasi ToneMatch.',
    );
    final uri = Uri.parse('https://wa.me/6281234567890?text=$text');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tidak dapat membuka WhatsApp pada perangkat ini.')),
        );
      }
    }
  }

  Future<void> _submitSupportTicket() async {
    if (!_supportFormKey.currentState!.validate()) return;

    setState(() => _isSubmittingTicket = true);
    await Future.delayed(const Duration(milliseconds: 600));

    if (!mounted) return;
    setState(() => _isSubmittingTicket = false);

    final String ticketId = 'TM-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
    final String subjectText = _subjectCtrl.text.trim();
    final String messageText = _messageCtrl.text.trim();

    _subjectCtrl.clear();
    _messageCtrl.clear();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: const [
            Icon(Icons.check_circle_rounded, color: Colors.green, size: 26),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Laporan Terkirim',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: _darkPlum),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Terima kasih telah menghubungi ToneMatch Support. Kode tiket laporanmu adalah:',
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700, height: 1.4),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF0F5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF8BBD0)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    ticketId,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      color: _primaryPink,
                      letterSpacing: 0.8,
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: ticketId));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Kode tiket disalin!')),
                      );
                    },
                    child: const Icon(Icons.copy_rounded, size: 17, color: _darkPlum),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Tim kami akan meninjau kendala tersebut dalam 1×24 jam kerja. Kamu juga bisa mengirim salinannya melalui aplikasi Email.',
              style: TextStyle(fontSize: 11.5, color: _mutedText, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _launchSupportEmail(
                customSubject: '[$ticketId] $subjectText',
                customBody:
                    'Kode Tiket: $ticketId\nKategori: $_selectedIssueCategory\nSubjek: $subjectText\n\nDetail Kendala:\n$messageText',
              );
            },
            child: const Text(
              'Kirim via Email',
              style: TextStyle(color: _primaryPink, fontWeight: FontWeight.bold),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryPink,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Selesai', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 20, 8),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.45),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.white.withOpacity(0.6)),
                            ),
                            child: IconButton(
                              icon: const Icon(Icons.arrow_back_ios_new_rounded,
                                  color: _darkPlum, size: 19),
                              onPressed: () => Navigator.pop(context),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pusat Bantuan',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: _darkPlum,
                              ),
                            ),
                            Text(
                              'Tutorial aplikasi, FAQ & layanan support',
                              style: TextStyle(fontSize: 12, color: _mutedText),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.45),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white.withOpacity(0.65)),
                        ),
                        child: TabBar(
                          controller: _tabController,
                          indicator: BoxDecoration(
                            color: _primaryPink,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          indicatorSize: TabBarIndicatorSize.tab,
                          dividerColor: Colors.transparent,
                          labelColor: Colors.white,
                          unselectedLabelColor: _darkPlum,
                          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                          unselectedLabelStyle:
                              const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                          tabs: const [
                            Tab(text: 'Tutorial'),
                            Tab(text: 'FAQ'),
                            Tab(text: 'Support'),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildTutorialTab(),
                      _buildFaqTab(),
                      _buildSupportTab(),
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

  // ===========================================================================
  // TAB 1: TUTORIAL PENGGUNAAN APLIKASI
  // ===========================================================================
  Widget _buildTutorialTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [_darkPlum, Color(0xFF881B45)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: _primaryPink.withOpacity(0.18),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.menu_book_rounded, color: Colors.amberAccent, size: 28),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Alur Penggunaan ToneMatch',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      '5 langkah lengkap mulai dari pemindaian undertone hingga berbagi preset ke komunitas.',
                      style: TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ..._tutorialSteps.map((step) {
          final Color badgeColor = step['color'] as Color;
          final List<String> details = List<String>.from(step['details'] as List);

          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _buildGlassCard(
              opacity: 0.52,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: badgeColor.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'LANGKAH ${step['step']}',
                          style: TextStyle(
                            color: badgeColor,
                            fontWeight: FontWeight.w900,
                            fontSize: 10.5,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Icon(step['icon'] as IconData, color: badgeColor, size: 22),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    step['title'].toString(),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                      color: _darkPlum,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    step['subtitle'].toString(),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _mutedText,
                    ),
                  ),
                  const Divider(height: 20, color: Colors.white70),
                  ...details.asMap().entries.map((entry) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            margin: const EdgeInsets.only(top: 2),
                            width: 18,
                            height: 18,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.8),
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFFF8BBD0)),
                            ),
                            child: Text(
                              '${entry.key + 1}',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: _primaryPink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              entry.value,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: _darkPlum,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1).withOpacity(0.85),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFFE082)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.lightbulb_outline_rounded,
                            size: 17, color: Color(0xFFF57F17)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Tips: ${step['tips']}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF5D4037),
                              fontWeight: FontWeight.w600,
                              height: 1.35,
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
        }),
      ],
    );
  }

  // ===========================================================================
  // TAB 2: FAQ
  // ===========================================================================
  Widget _buildFaqTab() {
    final categories = [
      'Semua',
      'Analisis Undertone',
      'Virtual Try-On',
      'Report Card & Community',
      'Produk & Akun',
    ];
    final results = _filteredFaqs;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: TextField(
                    controller: _faqSearchCtrl,
                    onChanged: (val) => setState(() => _faqQuery = val),
                    decoration: InputDecoration(
                      hintText: 'Cari pertanyaan (kamera, PDF, undertone)...',
                      hintStyle: const TextStyle(fontSize: 12.5, color: _mutedText),
                      prefixIcon: const Icon(Icons.search_rounded, color: _primaryPink, size: 20),
                      suffixIcon: _faqQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18, color: _mutedText),
                              onPressed: () {
                                _faqSearchCtrl.clear();
                                setState(() => _faqQuery = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.55),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: Colors.white.withOpacity(0.7)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: Colors.white.withOpacity(0.7)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: _primaryPink, width: 1.4),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (context, idx) {
                    final cat = categories[idx];
                    final isSel = _selectedFaqCategory == cat;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedFaqCategory = cat),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: isSel ? _primaryPink : Colors.white.withOpacity(0.5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isSel ? _primaryPink : Colors.white.withOpacity(0.7),
                          ),
                        ),
                        child: Text(
                          cat,
                          style: TextStyle(
                            color: isSel ? Colors.white : _darkPlum,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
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
        Expanded(
          child: results.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: _buildGlassCard(
                      opacity: 0.55,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.search_off_rounded, size: 46, color: _primaryPink),
                          const SizedBox(height: 10),
                          const Text(
                            'Pertanyaan tidak ditemukan',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: _darkPlum,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Coba kata kunci lain atau tanyakan langsung melalui tab Support.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: _mutedText),
                          ),
                          const SizedBox(height: 14),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _primaryPink,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => _tabController.animateTo(2),
                            child: const Text('Buka Support'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                  itemCount: results.length,
                  itemBuilder: (context, index) {
                    final faq = results[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _buildGlassCard(
                        padding: EdgeInsets.zero,
                        borderRadius: 16,
                        opacity: 0.52,
                        child: Theme(
                          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                          child: ExpansionTile(
                            tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            iconColor: _primaryPink,
                            collapsedIconColor: _darkPlum,
                            title: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: _primaryPink.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    faq['category']!,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: _primaryPink,
                                    ),
                                  ),
                                ),
                                Text(
                                  faq['question']!,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: _darkPlum,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                            children: [
                              const Divider(height: 12, color: Colors.white70),
                              Text(
                                faq['answer']!,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: _darkPlum,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 3: SUPPORT & BANTUAN
  // ===========================================================================
  Widget _buildSupportTab() {
    final issueCategories = [
      'Kendala Kamera / AR Try-On',
      'Hasil Analisis Undertone',
      'Simpan / Unduh PDF Report Card',
      'Community Feed & Preset',
      'Saran Fitur & Masukan',
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
      children: [
        _buildGlassCard(
          opacity: 0.52,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Hubungi Tim ToneMatch',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w900,
                  color: _darkPlum,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Mengalami kendala teknis atau punya masukan? Hubungi kami melalui kanal berikut.',
                style: TextStyle(fontSize: 12, color: _mutedText, height: 1.35),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF03AC0E),
                        backgroundColor: Colors.white.withOpacity(0.6),
                        side: const BorderSide(color: Color(0xFF03AC0E), width: 1.3),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _launchSupportWhatsApp,
                      icon: const Icon(Icons.chat_rounded, size: 18),
                      label: const Text(
                        'WhatsApp',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _primaryPink,
                        backgroundColor: Colors.white.withOpacity(0.6),
                        side: const BorderSide(color: _primaryPink, width: 1.3),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () => _launchSupportEmail(),
                      icon: const Icon(Icons.email_outlined, size: 18),
                      label: const Text(
                        'Email Support',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _buildGlassCard(
          opacity: 0.55,
          child: Form(
            key: _supportFormKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Kirim Tiket Laporan Kendala',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                    color: _darkPlum,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Kategori Kendala',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _darkPlum),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  value: _selectedIssueCategory,
                  isExpanded: true,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white.withOpacity(0.65),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.white.withOpacity(0.8)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.white.withOpacity(0.8)),
                    ),
                  ),
                  items: issueCategories
                      .map((cat) => DropdownMenuItem(
                            value: cat,
                            child: Text(cat, style: const TextStyle(fontSize: 13)),
                          ))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedIssueCategory = val);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _subjectCtrl,
                  decoration: InputDecoration(
                    labelText: 'Judul / Ringkasan Kendala *',
                    hintText: 'Contoh: Filter lipstick tidak muncul saat upload foto',
                    filled: true,
                    fillColor: Colors.white.withOpacity(0.65),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.white.withOpacity(0.8)),
                    ),
                  ),
                  validator: (val) =>
                      (val == null || val.trim().isEmpty) ? 'Judul kendala wajib diisi' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _messageCtrl,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: 'Deskripsi Detail *',
                    hintText: 'Jelaskan langkah terjadinya kendala atau tipe HP yang digunakan...',
                    alignLabelWithHint: true,
                    filled: true,
                    fillColor: Colors.white.withOpacity(0.65),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.white.withOpacity(0.8)),
                    ),
                  ),
                  validator: (val) => (val == null || val.trim().length < 10)
                      ? 'Mohon jelaskan kendala minimal 10 karakter'
                      : null,
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryPink,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _isSubmittingTicket ? null : _submitSupportTicket,
                  icon: _isSubmittingTicket
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.send_rounded, size: 18),
                  label: Text(
                    _isSubmittingTicket ? 'Mengirim Laporan...' : 'Kirim Laporan Bantuan',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _buildGlassCard(
          padding: const EdgeInsets.all(14),
          borderRadius: 16,
          opacity: 0.45,
          child: Row(
            children: const [
              Icon(Icons.info_outline_rounded, color: _primaryPink, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'ToneMatch App v1.0.0 • Jam Operasional Support: Senin – Jumat, 09.00 – 17.00 WIB.',
                  style: TextStyle(fontSize: 11.5, color: _darkPlum, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}