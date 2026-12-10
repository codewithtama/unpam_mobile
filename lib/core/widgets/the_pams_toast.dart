import 'dart:async';
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'the_pams_loading.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';
/// Notifikasi melayang modern dari bagian atas layar (Top Floating Toast)
/// dengan animasi Lottie sesuai konteks aksi agar tidak menutupi keyboard,
/// kotak komentar, maupun bar navigasi di bagian bawah.
class ThePamsToast {
  ThePamsToast._();

  static OverlayEntry? _activeEntry;
  static Timer? _dismissTimer;

  static void dismiss() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
    try {
      _activeEntry?.remove();
    } catch (err) {
      AppLogger.warn('ThePamsToast', err);
    }
    _activeEntry = null;
  }

  static void success(
    BuildContext context,
    String message, {
    String assetPath = ThePamsLottieAssets.checkBlue,
    Duration duration = const Duration(milliseconds: 2800),
  }) {
    show(
      context,
      message: message,
      assetPath: assetPath,
      accentColor: AppTheme.successGreen,
      fallbackIcon: Icons.check_circle_rounded,
      repeat: assetPath != ThePamsLottieAssets.checkBlue,
      duration: duration,
    );
  }

  static void error(
    BuildContext context,
    String message, {
    String assetPath = ThePamsLottieAssets.warning,
    Duration duration = const Duration(milliseconds: 3400),
  }) {
    show(
      context,
      message: message,
      assetPath: assetPath,
      accentColor: AppTheme.dangerRed,
      fallbackIcon: Icons.error_outline_rounded,
      repeat: true,
      duration: duration,
    );
  }

  static void info(
    BuildContext context,
    String message, {
    String assetPath = ThePamsLottieAssets.notification,
    Duration duration = const Duration(milliseconds: 2600),
  }) {
    show(
      context,
      message: message,
      assetPath: assetPath,
      accentColor: AppTheme.primaryLight,
      fallbackIcon: Icons.notifications_active_rounded,
      repeat: true,
      duration: duration,
    );
  }

  static void show(
    BuildContext context, {
    required String message,
    required String assetPath,
    required Color accentColor,
    IconData fallbackIcon = Icons.info_outline_rounded,
    bool repeat = true,
    Duration duration = const Duration(milliseconds: 2800),
  }) {
    final cleanMsg = message.trim();
    if (cleanMsg.isEmpty) return;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    dismiss();

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _TopToastOverlayWidget(
        message: cleanMsg,
        assetPath: assetPath,
        accentColor: accentColor,
        fallbackIcon: fallbackIcon,
        repeat: repeat,
        onDismiss: () {
          if (_activeEntry == entry) {
            dismiss();
          }
        },
      ),
    );

    _activeEntry = entry;
    overlay.insert(entry);
    _dismissTimer = Timer(duration, () {
      if (_activeEntry == entry) {
        dismiss();
      }
    });
  }
}

class _TopToastOverlayWidget extends StatefulWidget {
  final String message;
  final String assetPath;
  final Color accentColor;
  final IconData fallbackIcon;
  final bool repeat;
  final VoidCallback onDismiss;

  const _TopToastOverlayWidget({
    required this.message,
    required this.assetPath,
    required this.accentColor,
    required this.fallbackIcon,
    required this.repeat,
    required this.onDismiss,
  });

  @override
  State<_TopToastOverlayWidget> createState() => _TopToastOverlayWidgetState();
}

class _TopToastOverlayWidgetState extends State<_TopToastOverlayWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  late final Animation<Offset> _slideAnim;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, -1.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic));
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _animCtrl.forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final topPad = MediaQuery.of(context).padding.top;

    return Positioned(
      top: topPad + 10,
      left: 14,
      right: 14,
      child: SlideTransition(
        position: _slideAnim,
        child: FadeTransition(
          opacity: _fadeAnim,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Dismissible(
                key: ValueKey('${widget.message}_${widget.assetPath}'),
                direction: DismissDirection.up,
                onDismissed: (_) => widget.onDismiss(),
                child: Material(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: widget.onDismiss,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Color.lerp(
                            colors.surface,
                            widget.accentColor,
                            0.35,
                          )!,
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: Color.lerp(
                                colors.surface,
                                widget.accentColor,
                                0.12,
                              )!,
                              borderRadius: BorderRadius.circular(13),
                            ),
                            alignment: Alignment.center,
                            child: ThePamsLottie(
                              assetPath: widget.assetPath,
                              size: 46,
                              repeat: widget.repeat,
                              visualScale: 1.35,
                              fallbackIcon: widget.fallbackIcon,
                              fallbackColor: widget.accentColor,
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              widget.message,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                height: 1.35,
                                color: colors.textPrimary,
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
