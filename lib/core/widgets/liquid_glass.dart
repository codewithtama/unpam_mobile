import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

/// Latar belakang bersih & seragam (Clean Soft-Elevated Academic canvas)
/// yang dipakai lintas seluruh halaman utama maupun sekunder di Mode Terang & Gelap.
class LiquidGlassBackground extends StatelessWidget {
  final Widget child;

  const LiquidGlassBackground({
    super.key,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ColoredBox(
      color: colors.canvas,
      child: child,
    );
  }
}

/// Scaffold seragam di atas [LiquidGlassBackground] sehingga seluruh halaman
/// yang di-push (detail mata kuliah, forum, kuis, keuangan, profil, AI, dll.)
/// mewarisi kanvas bersih dan konsisten 60–120 FPS.
class LiquidGlassScaffold extends StatelessWidget {
  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;
  final Widget? bottomSheet;
  final bool extendBody;
  final bool extendBodyBehindAppBar;
  final bool? resizeToAvoidBottomInset;

  const LiquidGlassScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.floatingActionButton,
    this.bottomNavigationBar,
    this.bottomSheet,
    this.extendBody = false,
    this.extendBodyBehindAppBar = false,
    this.resizeToAvoidBottomInset,
  });

  @override
  Widget build(BuildContext context) {
    return LiquidGlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: appBar,
        body: body,
        floatingActionButton: floatingActionButton,
        bottomNavigationBar: bottomNavigationBar,
        bottomSheet: bottomSheet,
        extendBody: extendBody,
        extendBodyBehindAppBar: extendBodyBehindAppBar,
        resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      ),
    );
  }
}

/// Permukaan kartu bersih dengan border tipis 1px dan bayangan elevasi ultra-halus.
/// Parameter [useOwnLayer] dan [liveShader] dipertahankan demi kompatibilitas penuh pemanggil lama.
class LiquidGlassSurface extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? width;
  final double? height;
  final bool? useOwnLayer;
  final bool liveShader;

  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 18,
    this.padding,
    this.margin,
    this.width,
    this.height,
    this.useOwnLayer,
    this.liveShader = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = context.isDarkMode;

    return Container(
      width: width,
      height: height,
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: colors.border,
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.24)
                : const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Ikon squircle pastel lembut seragam (identik grid menu referensi MAU).
class GlassAppIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color? secondaryColor;
  final double size;
  final double iconSize;

  const GlassAppIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.secondaryColor,
    this.size = 50,
    this.iconSize = 23,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    final radius = size * 0.28;
    final bgColor = isDark
        ? color.withValues(alpha: 0.18)
        : color.withValues(alpha: 0.11);
    final borderColor = isDark
        ? color.withValues(alpha: 0.28)
        : color.withValues(alpha: 0.16);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        color: isDark ? Color.lerp(color, Colors.white, 0.22) : color,
        size: iconSize,
      ),
    );
  }
}
