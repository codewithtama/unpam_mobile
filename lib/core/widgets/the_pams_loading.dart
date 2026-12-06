import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import '../../theme/app_theme.dart';

/// Daftar lengkap 20 path aset animasi Lottie resmi aplikasi The PAMs
/// (4 file `.json` + 16 file `.lottie` terkompresi).
class ThePamsLottieAssets {
  ThePamsLottieAssets._();

  // 4 Aset JSON awal
  static const String runRex = 'assets/animations/run_rex.json';
  static const String underMaintenance =
      'assets/animations/under_maintenance.json';
  static const String error404 = 'assets/animations/error_404.json';
  static const String checkBlue = 'assets/animations/check_blue.json';

  // 16 Aset dotLottie (.lottie)
  static const String delete = 'assets/animations/delete.lottie';
  static const String edit = 'assets/animations/edit.lottie';
  static const String refresh = 'assets/animations/refresh.lottie';
  static const String submit = 'assets/animations/submit.lottie';
  static const String upload = 'assets/animations/upload.lottie';
  static const String empty = 'assets/animations/empty.lottie';
  static const String offline = 'assets/animations/offline.lottie';
  static const String warning = 'assets/animations/warning.lottie';
  static const String login = 'assets/animations/login.lottie';
  static const String updateApp = 'assets/animations/update_app.lottie';
  static const String aiThinking = 'assets/animations/ai_thinking.lottie';
  static const String celebration = 'assets/animations/celebration.lottie';
  static const String fingerprint = 'assets/animations/fingerprint.lottie';
  static const String permission = 'assets/animations/permission.lottie';
  static const String unduhPdf = 'assets/animations/unduh_pdf.lottie';
  static const String notification = 'assets/animations/notification.lottie';

  static const List<String> all = [
    runRex,
    underMaintenance,
    error404,
    checkBlue,
    delete,
    edit,
    refresh,
    submit,
    upload,
    empty,
    offline,
    warning,
    login,
    updateApp,
    aiThinking,
    celebration,
    fingerprint,
    permission,
    unduhPdf,
    notification,
  ];
}

/// Decoder resmi untuk berkas `.lottie` (dotLottie ZIP) menggunakan
/// `LottieComposition.decodeZip` bawaan package `lottie`.
Future<LottieComposition?> decodeDotLottie(List<int> bytes) {
  return LottieComposition.decodeZip(
    bytes,
    filePicker: (files) {
      for (final f in files) {
        if (f.name.startsWith('animations/') && f.name.endsWith('.json')) {
          return f;
        }
      }
      for (final f in files) {
        if (f.name.endsWith('.json') && !f.name.endsWith('manifest.json')) {
          return f;
        }
      }
      return null;
    },
  );
}

/// Wrapper aman untuk menampilkan animasi vektor Lottie (`.json` maupun `.lottie`)
/// dari `assets/animations/`. Dilengkapi fallback ikon apabila aset gagal dibaca.
class ThePamsLottie extends StatelessWidget {
  final String assetPath;
  final double size;
  final bool repeat;
  final BoxFit fit;
  final IconData fallbackIcon;
  final Color? fallbackColor;
  final double? visualScale;

  const ThePamsLottie({
    super.key,
    required this.assetPath,
    this.size = 156,
    this.repeat = true,
    this.fit = BoxFit.contain,
    this.fallbackIcon = Icons.auto_awesome_rounded,
    this.fallbackColor,
    this.visualScale,
  });

  double get _effectiveScale {
    if (visualScale != null) return visualScale!;
    if (assetPath == ThePamsLottieAssets.aiThinking) return 1.0;
    return 1.28;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDotLottie = assetPath.toLowerCase().endsWith('.lottie');
    final scale = _effectiveScale;
    final lottieWidget = Lottie.asset(
      assetPath,
      width: size,
      height: size,
      fit: fit,
      repeat: repeat,
      decoder: isDotLottie ? decodeDotLottie : null,
      errorBuilder: (_, __, ___) => Center(
        child: Container(
          width: size * 0.56,
          height: size * 0.56,
          decoration: BoxDecoration(
            color: (fallbackColor ?? colors.accent).withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(
            fallbackIcon,
            size: size * 0.28,
            color: fallbackColor ?? colors.accent,
          ),
        ),
      ),
    );

    return SizedBox(
      width: size,
      height: size,
      child: scale == 1.0
          ? lottieWidget
          : ClipRect(
              child: Transform.scale(
                scale: scale,
                child: lottieWidget,
              ),
            ),
    );
  }
}

/// Animasi loading layar penuh / panel (default `run_rex.json`, bisa memakai
/// `aiThinking`, `submit`, `upload`, `unduhPdf`, dll.) dengan pesan status jelas.
class ThePamsLottieLoader extends StatelessWidget {
  final String message;
  final String? subtitle;
  final double size;
  final String assetPath;

  const ThePamsLottieLoader({
    super.key,
    this.message = 'Sedang memuat data...',
    this.subtitle,
    this.size = 172,
    this.assetPath = ThePamsLottieAssets.runRex,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ThePamsLottie(
              assetPath: assetPath,
              size: size,
              repeat: true,
              fallbackIcon: Icons.hourglass_top_rounded,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.textMuted,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Dialog konfirmasi modern di tengah layar dengan animasi Lottie
/// (untuk aksi hapus komentar, keluar akun, atau peringatan penting).
class ThePamsConfirmDialog extends StatelessWidget {
  final String assetPath;
  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final Color confirmColor;
  final IconData fallbackIcon;
  final bool showCancel;

  const ThePamsConfirmDialog({
    super.key,
    required this.assetPath,
    required this.title,
    required this.message,
    this.confirmLabel = 'Lanjutkan',
    this.cancelLabel = 'Batal',
    this.confirmColor = AppTheme.dangerRed,
    this.fallbackIcon = Icons.warning_amber_rounded,
    this.showCancel = true,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String assetPath,
    required String title,
    required String message,
    String confirmLabel = 'Lanjutkan',
    String cancelLabel = 'Batal',
    Color confirmColor = AppTheme.dangerRed,
    IconData fallbackIcon = Icons.warning_amber_rounded,
    bool showCancel = true,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (_) => ThePamsConfirmDialog(
        assetPath: assetPath,
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        confirmColor: confirmColor,
        fallbackIcon: fallbackIcon,
        showCancel: showCancel,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Dialog(
      backgroundColor: colors.surface,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ThePamsLottie(
              assetPath: assetPath,
              size: 148,
              repeat: true,
              fallbackIcon: fallbackIcon,
              fallbackColor: confirmColor,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: colors.textMuted,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                if (showCancel) ...[
                  Expanded(
                    child: SizedBox(
                      height: 46,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: colors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => Navigator.of(context).pop(false),
                        child: Text(
                          cancelLabel,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: confirmColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => Navigator.of(context).pop(true),
                      child: Text(
                        confirmLabel,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Loader mini berbasis Lottie untuk tombol, ikon aksi, atau indikator kecil
/// sebagai pengganti 100% `CircularProgressIndicator`.
class ThePamsMiniLoader extends StatelessWidget {
  final double size;
  final String assetPath;

  const ThePamsMiniLoader({
    super.key,
    this.size = 20,
    this.assetPath = ThePamsLottieAssets.runRex,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedSize = size >= 30 ? (size < 56 ? 56.0 : size) : size;
    final miniScale = assetPath == ThePamsLottieAssets.aiThinking
        ? 1.15
        : (size < 30 ? 1.55 : 1.32);
    return SizedBox(
      width: resolvedSize,
      height: resolvedSize,
      child: ThePamsLottie(
        assetPath: assetPath,
        size: resolvedSize,
        repeat: true,
        visualScale: miniScale,
        fallbackIcon: Icons.hourglass_top_rounded,
      ),
    );
  }
}

/// Kartu overlay mengambang dengan animasi `ai_thinking.lottie` saat AI
/// sedang menganalisis soal Pretest/Posttest, menyusun jawaban Forum,
/// Kuesioner, atau Tugas agar pengguna langsung melihat proses AI dengan jelas.
class ThePamsAiThinkingOverlay extends StatelessWidget {
  final String title;
  final String subtitle;

  const ThePamsAiThinkingOverlay({
    super.key,
    this.title = 'AI sedang menganalisis...',
    this.subtitle = 'Mohon tunggu sebentar, jawaban terbaik sedang disusun.',
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.36),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 340),
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: colors.accent.withValues(alpha: 0.35),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ThePamsLottie(
                assetPath: ThePamsLottieAssets.aiThinking,
                size: 120,
                repeat: true,
                fallbackIcon: Icons.auto_awesome_rounded,
              ),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pengganti `RefreshIndicator` bawaan Android dengan animasi Lottie `refresh.lottie`
/// berbentuk kapsul mengambang di bagian atas layar.
class ThePamsRefreshIndicator extends StatefulWidget {
  final Future<void> Function() onRefresh;
  final Widget child;
  final Color? color;
  final double triggerDistance;

  const ThePamsRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.color,
    this.triggerDistance = 72.0,
  });

  @override
  State<ThePamsRefreshIndicator> createState() =>
      _ThePamsRefreshIndicatorState();
}

class _ThePamsRefreshIndicatorState extends State<ThePamsRefreshIndicator> {
  double _pullOffset = 0.0;
  bool _isRefreshing = false;

  Future<void> _triggerRefresh() async {
    if (_isRefreshing) return;
    setState(() {
      _isRefreshing = true;
      _pullOffset = widget.triggerDistance;
    });
    try {
      await Future.wait<void>([
        widget.onRefresh(),
        Future<void>.delayed(const Duration(milliseconds: 650)),
      ]);
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshing = false;
          _pullOffset = 0.0;
        });
      }
    }
  }

  bool _handleScroll(ScrollNotification notification) {
    if (_isRefreshing) return false;
    if (notification.metrics.axis != Axis.vertical) return false;

    if (notification is OverscrollNotification) {
      if (notification.overscroll < 0) {
        setState(() {
          _pullOffset = (_pullOffset - notification.overscroll)
              .clamp(0.0, widget.triggerDistance * 1.6);
        });
      } else if (_pullOffset > 0) {
        setState(() => _pullOffset = 0.0);
      }
    } else if (notification is ScrollUpdateNotification) {
      if (notification.metrics.pixels < 0) {
        setState(() {
          _pullOffset = (-notification.metrics.pixels)
              .clamp(0.0, widget.triggerDistance * 1.6);
        });
      } else if (_pullOffset > 0 && notification.metrics.pixels > 0) {
        setState(() => _pullOffset = 0.0);
      }
    } else if (notification is ScrollEndNotification) {
      if (_pullOffset >= widget.triggerDistance) {
        _triggerRefresh();
      } else if (_pullOffset > 0) {
        setState(() => _pullOffset = 0.0);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final visible = _isRefreshing || _pullOffset > 6.0;
    final progress = (_pullOffset / widget.triggerDistance).clamp(0.0, 1.0);
    final isReady = _pullOffset >= widget.triggerDistance;

    return NotificationListener<ScrollNotification>(
      onNotification: _handleScroll,
      child: Stack(
        children: [
          widget.child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: AnimatedSlide(
                duration: Duration(milliseconds: visible ? 180 : 220),
                curve: Curves.easeOutCubic,
                offset: visible ? const Offset(0, 0.25) : const Offset(0, -1.4),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: visible ? (_isRefreshing ? 1.0 : progress.clamp(0.35, 1.0)) : 0.0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: (widget.color ?? colors.accent)
                              .withValues(alpha: 0.35),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ThePamsLottie(
                            assetPath: ThePamsLottieAssets.refresh,
                            size: 36,
                            repeat: _isRefreshing || isReady,
                            visualScale: 1.4,
                            fallbackIcon: Icons.refresh_rounded,
                            fallbackColor: widget.color ?? colors.accent,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _isRefreshing
                                ? 'Menyegarkan...'
                                : (isReady
                                    ? 'Lepaskan untuk segarkan'
                                    : 'Tarik untuk segarkan'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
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
        ],
      ),
    );
  }
}

/// Efek kilau shimmer 60fps tanpa dependency tambahan, otomatis mengikuti
/// tema Terang dan Gelap Royal Cobalt.
class ThePamsShimmer extends StatefulWidget {
  final Widget child;

  const ThePamsShimmer({super.key, required this.child});

  @override
  State<ThePamsShimmer> createState() => _ThePamsShimmerState();
}

class _ThePamsShimmerState extends State<ThePamsShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor =
        isDark ? const Color(0xFF1F273B) : const Color(0xFFE7ECF6);
    final highlightColor =
        isDark ? const Color(0xFF2D3854) : const Color(0xFFF6F8FD);

    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (_, child) {
        final slide = (_controller.value * 2.4) - 1.2;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment(slide - 0.8, -0.2),
              end: Alignment(slide + 0.8, 0.2),
              colors: [baseColor, highlightColor, baseColor],
              stops: const [0.15, 0.5, 0.85],
            ).createShader(bounds);
          },
          child: child,
        );
      },
    );
  }
}

/// Kotak placeholder membulat untuk menyusun tampilan Skeleton Shimmer.
class ShimmerSkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double borderRadius;

  const ShimmerSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 10,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1F273B) : const Color(0xFFE7ECF6),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }
}

/// Daftar kartu Skeleton Shimmer untuk halaman daftar (KRS, KHS, Jadwal, Forum,
/// Nilai, Presensi, dll.) disertai keterangan teks yang sedang dimuat.
class ShimmerSkeletonList extends StatelessWidget {
  final String? message;
  final int itemCount;
  final bool showHeaderCard;
  final EdgeInsetsGeometry padding;

  const ShimmerSkeletonList({
    super.key,
    this.message,
    this.itemCount = 4,
    this.showHeaderCard = true,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 24),
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      padding: padding,
      children: [
        if (message != null && message!.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                const SizedBox(
                  width: 46,
                  height: 46,
                  child: ThePamsLottie(
                    assetPath: ThePamsLottieAssets.runRex,
                    size: 46,
                    repeat: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    message!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: colors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ThePamsShimmer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showHeaderCard) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: colors.border),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerSkeletonBox(width: 140, height: 14),
                      SizedBox(height: 10),
                      ShimmerSkeletonBox(width: double.infinity, height: 22),
                      SizedBox(height: 8),
                      ShimmerSkeletonBox(width: 210, height: 12),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              for (var i = 0; i < itemCount; i++) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.border),
                  ),
                  child: const Row(
                    children: [
                      ShimmerSkeletonBox(
                        width: 44,
                        height: 44,
                        borderRadius: 12,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ShimmerSkeletonBox(
                              width: double.infinity,
                              height: 13,
                            ),
                            SizedBox(height: 8),
                            ShimmerSkeletonBox(width: 160, height: 11),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < itemCount - 1) const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Kapsul status loading kontekstual dengan animasi Lottie mini di luar ShaderMask.
class ThePamsStatusPill extends StatelessWidget {
  final String message;
  final String assetPath;
  final double loaderSize;
  final bool onDarkHeader;

  const ThePamsStatusPill({
    super.key,
    required this.message,
    this.assetPath = ThePamsLottieAssets.runRex,
    this.loaderSize = 22,
    this.onDarkHeader = false,
  });

  @override
  Widget build(BuildContext context) {
    if (onDarkHeader) {
      return Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ThePamsMiniLoader(
              size: 16,
              assetPath: assetPath,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                message,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.accentMuted.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.accent.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          ThePamsMiniLoader(
            size: loaderSize,
            assetPath: assetPath,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Animasi masuk fade + slide-up sekali jalan berbasis Ticker (tanpa Timer).
class ThePamsStaggeredEntry extends StatefulWidget {
  final int index;
  final Widget child;

  const ThePamsStaggeredEntry({
    super.key,
    required this.index,
    required this.child,
  });

  @override
  State<ThePamsStaggeredEntry> createState() => _ThePamsStaggeredEntryState();
}

class _ThePamsStaggeredEntryState extends State<ThePamsStaggeredEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    final start = (widget.index.clamp(0, 5) * 0.08).toDouble();
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, 1.0, curve: Curves.easeOutCubic),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(_curved),
        child: widget.child,
      ),
    );
  }
}
