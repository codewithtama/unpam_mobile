import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/theme_provider.dart';
import '../../theme/app_theme.dart';

/// Header melengkung biru Royal Cobalt terpadu (identik gaya referensi MAU):
/// - Gradasi Royal Cobalt (#355CEB -> #2845C7) di Light Mode & Deep Indigo di Dark Mode.
/// - Aksen geometris diagonal transparan lembut di sudut kanan atas.
/// - Sudut melengkung bawah konsisten (24px) dengan dukungan tombol kembali, aksi, & toggle Dark Mode.
class CampusCurvedHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool showBackButton;
  final VoidCallback? onBack;
  final bool showThemeToggle;
  final List<Widget> actions;
  final Widget? bottom;
  final double bottomRadius;

  const CampusCurvedHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.showBackButton = false,
    this.onBack,
    this.showThemeToggle = true,
    this.actions = const [],
    this.bottom,
    this.bottomRadius = 24,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    final themeProv = Provider.of<ThemeProvider?>(context);
    final topPad = MediaQuery.paddingOf(context).top;

    final gradientColors = isDark
        ? const [Color(0xFF162454), Color(0xFF1E3A8A)]
        : const [Color(0xFF355CEB), Color(0xFF2845C7)];

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(bottomRadius),
        ),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: gradientColors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _HeaderGeometricAccentPainter(isDark: isDark),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  showBackButton ? 8 : 20,
                  topPad + 12,
                  10,
                  bottom != null ? 16 : 20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (showBackButton)
                          IconButton(
                            tooltip: 'Kembali',
                            onPressed:
                                onBack ?? () => Navigator.of(context).maybePop(),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                  height: 1.2,
                                ),
                              ),
                              if (subtitle != null &&
                                  subtitle!.trim().isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.80),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        ...actions,
                        if (showThemeToggle && themeProv != null)
                          IconButton(
                            tooltip: themeProv.isDarkMode
                                ? 'Mode Terang'
                                : 'Mode Gelap',
                            onPressed: themeProv.toggleTheme,
                            icon: Icon(
                              themeProv.isDarkMode
                                  ? Icons.light_mode_rounded
                                  : Icons.dark_mode_outlined,
                              color: Colors.white,
                              size: 21,
                            ),
                          ),
                      ],
                    ),
                    if (bottom != null) ...[
                      const SizedBox(height: 14),
                      bottom!,
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderGeometricAccentPainter extends CustomPainter {
  final bool isDark;

  const _HeaderGeometricAccentPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: isDark ? 0.05 : 0.08)
      ..style = PaintingStyle.fill;

    // Aksen pita diagonal halus di sisi kanan seperti header referensi MAU
    final band1 = Path()
      ..moveTo(size.width * 0.54, 0)
      ..lineTo(size.width * 0.78, 0)
      ..lineTo(size.width * 0.62, size.height)
      ..lineTo(size.width * 0.38, size.height)
      ..close();
    canvas.drawPath(band1, paint);

    final band2 = Path()
      ..moveTo(size.width * 0.82, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.85)
      ..lineTo(size.width * 0.74, size.height)
      ..close();
    canvas.drawPath(
      band2,
      Paint()
        ..color = Colors.white.withValues(alpha: isDark ? 0.035 : 0.055)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _HeaderGeometricAccentPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
