import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';

enum AppNoticeType {
  success,
  error,
  warning,
  info,
}

class AppNotifier {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static OverlayEntry? _currentEntry;
  static Timer? _dismissTimer;

  /// Menampilkan pop-up notifikasi dari atas layar (tanpa perlu BuildContext jika navigatorKey terpasang)
  static void show(
    String message, {
    String? title,
    AppNoticeType type = AppNoticeType.info,
    Duration duration = const Duration(seconds: 3),
    BuildContext? context,
  }) {
    final OverlayState? overlayState = context != null
        ? Overlay.maybeOf(context, rootOverlay: true)
        : navigatorKey.currentState?.overlay;

    if (overlayState == null) return;

    _dismissTimer?.cancel();
    _currentEntry?.remove();
    _currentEntry = null;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _TopToastOverlay(
        title: title,
        message: message,
        type: type,
        duration: duration,
        onDismissed: () {
          if (_currentEntry == entry) {
            _currentEntry?.remove();
            _currentEntry = null;
          }
        },
      ),
    );

    _currentEntry = entry;
    overlayState.insert(entry);
  }

  /// Shortcut untuk notifikasi sukses (Pink Rose / Emerald Soft)
  static void success(
    String message, {
    String? title,
    BuildContext? context,
    Duration duration = const Duration(seconds: 3),
  }) {
    show(
      message,
      title: title ?? 'Berhasil',
      type: AppNoticeType.success,
      context: context,
      duration: duration,
    );
  }

  /// Shortcut untuk notifikasi error (Crimson Soft)
  static void error(
    String message, {
    String? title,
    BuildContext? context,
    Duration duration = const Duration(seconds: 4),
  }) {
    show(
      message,
      title: title ?? 'Terjadi Kesalahan',
      type: AppNoticeType.error,
      context: context,
      duration: duration,
    );
  }

  /// Shortcut untuk notifikasi peringatan (Peach / Amber Soft)
  static void warning(
    String message, {
    String? title,
    BuildContext? context,
    Duration duration = const Duration(seconds: 3),
  }) {
    show(
      message,
      title: title ?? 'Perhatian',
      type: AppNoticeType.warning,
      context: context,
      duration: duration,
    );
  }

  /// Shortcut untuk notifikasi informasi umum (Blush Pink)
  static void info(
    String message, {
    String? title,
    BuildContext? context,
    Duration duration = const Duration(seconds: 3),
  }) {
    show(
      message,
      title: title ?? 'Informasi',
      type: AppNoticeType.info,
      context: context,
      duration: duration,
    );
  }
}

class _TopToastOverlay extends StatefulWidget {
  final String? title;
  final String message;
  final AppNoticeType type;
  final Duration duration;
  final VoidCallback onDismissed;

  const _TopToastOverlay({
    required this.message,
    required this.type,
    required this.duration,
    required this.onDismissed,
    this.title,
  });

  @override
  State<_TopToastOverlay> createState() => _TopToastOverlayState();
}

class _TopToastOverlayState extends State<_TopToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;
  Timer? _autoCloseTimer;
  bool _isClosing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      reverseDuration: const Duration(milliseconds: 240),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -1.15),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );

    _controller.forward();

    _autoCloseTimer = Timer(widget.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (_isClosing || !mounted) return;
    _isClosing = true;
    _autoCloseTimer?.cancel();
    await _controller.reverse();
    if (mounted) {
      widget.onDismissed();
    }
  }

  @override
  void dispose() {
    _autoCloseTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  _NoticePalette _getPalette() {
    switch (widget.type) {
      case AppNoticeType.success:
        return const _NoticePalette(
          bgTint: Color(0xFFFDF0F5),
          border: Color(0xFFF48FB1),
          accent: Color(0xFFD81B60),
          badgeBg: Color(0xFFFCE4EC),
          icon: Icons.check_circle_rounded,
        );
      case AppNoticeType.error:
        return const _NoticePalette(
          bgTint: Color(0xFFFFEBEE),
          border: Color(0xFFEF9A9A),
          accent: Color(0xFFC62828),
          badgeBg: Color(0xFFFFCDD2),
          icon: Icons.error_rounded,
        );
      case AppNoticeType.warning:
        return const _NoticePalette(
          bgTint: Color(0xFFFFF8E1),
          border: Color(0xFFFFCC80),
          accent: Color(0xFFEF6C00),
          badgeBg: Color(0xFFFFECB3),
          icon: Icons.warning_amber_rounded,
        );
      case AppNoticeType.info:
        return const _NoticePalette(
          bgTint: Color(0xFFFCE4EC),
          border: Color(0xFFF8BBD0),
          accent: Color(0xFF880E4F),
          badgeBg: Color(0xFFF8BBD0),
          icon: Icons.auto_awesome_rounded,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = _getPalette();
    final topPadding = MediaQuery.of(context).padding.top;

    return Positioned(
      top: topPadding + 10,
      left: 16,
      right: 16,
      child: Material(
        color: Colors.transparent,
        child: SlideTransition(
          position: _slideAnimation,
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Dismissible(
              key: UniqueKey(),
              direction: DismissDirection.up,
              onDismissed: (_) {
                _autoCloseTimer?.cancel();
                widget.onDismissed();
              },
              child: GestureDetector(
                onTap: _dismiss,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: palette.bgTint.withOpacity(0.92),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: palette.border,
                          width: 1.3,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF4A2333).withOpacity(0.14),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: palette.badgeBg,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              palette.icon,
                              color: palette.accent,
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (widget.title != null &&
                                    widget.title!.trim().isNotEmpty)
                                  Text(
                                    widget.title!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: palette.accent,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                Text(
                                  widget.message,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF4A2333),
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: _dismiss,
                            borderRadius: BorderRadius.circular(20),
                            child: const Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: Color(0xFF8C5368),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NoticePalette {
  final Color bgTint;
  final Color border;
  final Color accent;
  final Color badgeBg;
  final IconData icon;

  const _NoticePalette({
    required this.bgTint,
    required this.border,
    required this.accent,
    required this.badgeBg,
    required this.icon,
  });
}