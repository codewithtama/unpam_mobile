import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

/// Pasangan warna kartu pastel lembut (Light & Dark mode) yang seragam di seluruh tab.
class PastelCardTone {
  final Color background;
  final Color accent;

  const PastelCardTone({
    required this.background,
    required this.accent,
  });

  static PastelCardTone of(BuildContext context, int index) {
    final isDark = context.isDarkMode;
    switch (index % 4) {
      case 0:
        return isDark
            ? const PastelCardTone(
                background: Color(0xFF2B1C1E),
                accent: Color(0xFFFCA5A5),
              )
            : const PastelCardTone(
                background: Color(0xFFFCECEC),
                accent: Color(0xFFC2410C),
              );
      case 1:
        return isDark
            ? const PastelCardTone(
                background: Color(0xFF17281E),
                accent: Color(0xFF86EFAC),
              )
            : const PastelCardTone(
                background: Color(0xFFEAF6EA),
                accent: Color(0xFF15803D),
              );
      case 2:
        return isDark
            ? const PastelCardTone(
                background: Color(0xFF172536),
                accent: Color(0xFF93C5FD),
              )
            : const PastelCardTone(
                background: Color(0xFFE8F3FC),
                accent: Color(0xFF1D4ED8),
              );
      default:
        return isDark
            ? const PastelCardTone(
                background: Color(0xFF2B2416),
                accent: Color(0xFFFCD34D),
              )
            : const PastelCardTone(
                background: Color(0xFFFEF6E7),
                accent: Color(0xFFB45309),
              );
    }
  }
}
