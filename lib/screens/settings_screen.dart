import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/dynamic_background.dart';
import '../utils/app_notifier.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _notificationsEnabled = true;
  bool _darkMode = false;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _notificationsEnabled = prefs.getBool('pref_notifications') ?? true;
      _darkMode = prefs.getBool('pref_dark_mode') ?? false;
    });
  }

  Future<void> _onToggleNotifications(bool val) async {
    setState(() => _notificationsEnabled = val);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pref_notifications', val);

    if (!mounted) return;
    if (val) {
      AppNotifier.success(
        'Notifikasi analisis dan tips kecantikan diaktifkan.',
        title: 'Notifikasi Aktif',
        context: context,
      );
    } else {
      AppNotifier.info(
        'Notifikasi analisis telah dinonaktifkan.',
        title: 'Notifikasi Nonaktif',
        context: context,
      );
    }
  }

  Future<void> _onToggleDarkMode(bool val) async {
    setState(() => _darkMode = val);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pref_dark_mode', val);

    if (!mounted) return;
    AppNotifier.info(
      val
          ? 'Mode gelap simulasi diaktifkan.'
          : 'Mode terang standar diaktifkan.',
      title: 'Tampilan Diperbarui',
      context: context,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Pengaturan',
            style: TextStyle(
                color: Color(0xFF4A2333), fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Color(0xFF4A2333)),
      ),
      body: Stack(
        children: [
          const DynamicBackground(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: ListView(
                children: [
                  const Text('Preferensi Aplikasi',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF7A5C61))),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.4),
                          borderRadius: BorderRadius.circular(16),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.6)),
                        ),
                        child: Column(
                          children: [
                            SwitchListTile(
                              title: const Text('Notifikasi Analisis',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF4A2333))),
                              subtitle: const Text(
                                  'Terima pemberitahuan tips kecantikan',
                                  style: TextStyle(color: Color(0xFF7A5C61))),
                              value: _notificationsEnabled,
                              activeColor: const Color(0xFFE91E63),
                              onChanged: _onToggleNotifications,
                            ),
                            const Divider(height: 1, color: Colors.white30),
                            SwitchListTile(
                              title: const Text('Mode Gelap (Simulasi)',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF4A2333))),
                              subtitle: const Text('Sesuaikan tema antarmuka',
                                  style: TextStyle(color: Color(0xFF7A5C61))),
                              value: _darkMode,
                              activeColor: const Color(0xFFE91E63),
                              onChanged: _onToggleDarkMode,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text('Tentang',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF7A5C61))),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.4),
                          borderRadius: BorderRadius.circular(16),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.6)),
                        ),
                        child: ListTile(
                          title: const Text('Versi Aplikasi',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF4A2333))),
                          trailing: const Text('1.0.0 (MVP)',
                              style: TextStyle(
                                  color: Color(0xFF7A5C61),
                                  fontWeight: FontWeight.w600)),
                          onTap: () {
                            AppNotifier.info(
                              'ToneMatch v1.0.0 (MVP) — Sistem Rekomendasi Makeup berbasis Undertone.',
                              title: 'Info Aplikasi',
                              context: context,
                            );
                          },
                        ),
                      ),
                    ),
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