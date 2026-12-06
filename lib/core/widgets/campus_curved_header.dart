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
    final colors = context.appColors;
    final themeProv = Provider.of<ThemeProvider?>(context);
    final topPad = MediaQuery.paddingOf(context).top;

    return RepaintBoundary(
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(
            bottom: BorderSide(color: colors.border),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            showBackButton ? 8 : 20,
            topPad + 12,
            10,
            bottom != null ? 16 : 16,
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
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: colors.textPrimary,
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
                          style: TextStyle(
                            color: colors.textPrimary,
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
                              color: colors.textMuted,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconTheme(
                    data: IconThemeData(color: colors.textPrimary),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: actions,
                    ),
                  ),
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
                        color: colors.textPrimary,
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
      ),
    );
  }
}
