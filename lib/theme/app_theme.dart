// Diperlukan untuk Shorebird Flutter 3.50+ (CupertinoPageTransitionsBuilder)
// ignore: unnecessary_import
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Role-based Clean Soft-Elevated Academic color tokens supporting Light and Dark themes.
@immutable
class AppColorTokens extends ThemeExtension<AppColorTokens> {
  final Color canvas;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color textPrimary;
  final Color textMuted;
  final Color accent;
  final Color accentMuted;
  final Color successMuted;
  final Color dangerMuted;
  final Color warningMuted;
  final Color headerSurface;
  final Color headerTextMuted;
  final Color headerChipBg;

  const AppColorTokens({
    required this.canvas,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.textPrimary,
    required this.textMuted,
    required this.accent,
    required this.accentMuted,
    required this.successMuted,
    required this.dangerMuted,
    required this.warningMuted,
    required this.headerSurface,
    required this.headerTextMuted,
    required this.headerChipBg,
  });

  static const AppColorTokens light = AppColorTokens(
    canvas: Color(0xFFF4F6FA),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFEEF2F8),
    border: Color(0xFFE6ECF5),
    textPrimary: Color(0xFF0F172A),
    textMuted: Color(0xFF64748B),
    accent: Color(0xFF355CEB),
    accentMuted: Color(0xFFEBF0FF),
    successMuted: Color(0xFFE2F7F0),
    dangerMuted: Color(0xFFFDEAEA),
    warningMuted: Color(0xFFFEF3C7),
    headerSurface: Color(0xFF355CEB),
    headerTextMuted: Color(0xFFDCE4FC),
    headerChipBg: Color(0xFF5979EF),
  );

  static const AppColorTokens dark = AppColorTokens(
    canvas: Color(0xFF0B1120),
    surface: Color(0xFF131D31),
    surfaceAlt: Color(0xFF1A2740),
    border: Color(0xFF22314E),
    textPrimary: Color(0xFFF8FAFC),
    textMuted: Color(0xFF94A3B8),
    accent: Color(0xFF4E7BFF),
    accentMuted: Color(0xFF1E2E5C),
    successMuted: Color(0xFF13303A),
    dangerMuted: Color(0xFF2E2235),
    warningMuted: Color(0xFF2B2A2C),
    headerSurface: Color(0xFF162454),
    headerTextMuted: Color(0xFFCBD5E1),
    headerChipBg: Color(0xFF313E68),
  );

  @override
  AppColorTokens copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceAlt,
    Color? border,
    Color? textPrimary,
    Color? textMuted,
    Color? accent,
    Color? accentMuted,
    Color? successMuted,
    Color? dangerMuted,
    Color? warningMuted,
    Color? headerSurface,
    Color? headerTextMuted,
    Color? headerChipBg,
  }) {
    return AppColorTokens(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentMuted: accentMuted ?? this.accentMuted,
      successMuted: successMuted ?? this.successMuted,
      dangerMuted: dangerMuted ?? this.dangerMuted,
      warningMuted: warningMuted ?? this.warningMuted,
      headerSurface: headerSurface ?? this.headerSurface,
      headerTextMuted: headerTextMuted ?? this.headerTextMuted,
      headerChipBg: headerChipBg ?? this.headerChipBg,
    );
  }

  @override
  AppColorTokens lerp(ThemeExtension<AppColorTokens>? other, double t) {
    if (other is! AppColorTokens) return this;
    return AppColorTokens(
      canvas: Color.lerp(canvas, other.canvas, t) ?? canvas,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t) ?? surfaceAlt,
      border: Color.lerp(border, other.border, t) ?? border,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentMuted: Color.lerp(accentMuted, other.accentMuted, t) ?? accentMuted,
      successMuted: Color.lerp(successMuted, other.successMuted, t) ?? successMuted,
      dangerMuted: Color.lerp(dangerMuted, other.dangerMuted, t) ?? dangerMuted,
      warningMuted: Color.lerp(warningMuted, other.warningMuted, t) ?? warningMuted,
      headerSurface: Color.lerp(headerSurface, other.headerSurface, t) ?? headerSurface,
      headerTextMuted: Color.lerp(headerTextMuted, other.headerTextMuted, t) ?? headerTextMuted,
      headerChipBg: Color.lerp(headerChipBg, other.headerChipBg, t) ?? headerChipBg,
    );
  }
}

extension AppThemeContextX on BuildContext {
  AppColorTokens get appColors =>
      Theme.of(this).extension<AppColorTokens>() ?? AppColorTokens.light;

  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}

class AppTheme {
  static const String fontFamily = 'PlusJakartaSans';

  // Brand Colors The PAMs (Royal Cobalt academic identity, backward-compatible constants)
  static const Color primaryDark = Color(0xFF0F172A);
  static const Color primaryBlue = Color(0xFF2845C7);
  static const Color primaryLight = Color(0xFF355CEB);
  static const Color accentGold = Color(0xFFD97706);
  static const Color accentGoldLight = Color(0xFFFEF3C7);
  static const Color bgGrey = Color(0xFFF4F6FA);
  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color textDark = Color(0xFF0F172A);
  static const Color textMuted = Color(0xFF64748B);
  static const Color successGreen = Color(0xFF10B981);
  static const Color dangerRed = Color(0xFFEF4444);
  static const Color cardBorder = Color(0xFFE6ECF5);

  static const PageTransitionsTheme _iosTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    },
  );

  static ThemeData get lightTheme {
    const tokens = AppColorTokens.light;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: fontFamily,
      extensions: const [tokens],
      pageTransitionsTheme: _iosTransitions,
      colorScheme: ColorScheme.fromSeed(
        seedColor: tokens.accent,
        brightness: Brightness.light,
        primary: tokens.accent,
        secondary: accentGold,
        surface: tokens.surface,
      ),
      scaffoldBackgroundColor: tokens.canvas,
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF355CEB),
        foregroundColor: Colors.white,
        surfaceTintColor: Color(0xFF355CEB),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.25,
        ),
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        surfaceTintColor: tokens.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: tokens.border, width: 1.0),
        ),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: tokens.border, width: 1.0),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: tokens.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: tokens.surface,
        indicatorColor: tokens.accentMuted,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? tokens.accent : tokens.textMuted,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: tokens.surface,
        indicatorColor: tokens.accentMuted,
        selectedIconTheme: IconThemeData(color: tokens.accent, size: 22),
        unselectedIconTheme: IconThemeData(color: tokens.textMuted, size: 22),
        selectedLabelTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: tokens.accent,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: tokens.textMuted,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: tokens.accent,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: tokens.textPrimary,
          side: BorderSide(color: tokens.border),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surfaceAlt,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.accent, width: 1.6),
        ),
        labelStyle: TextStyle(color: tokens.textMuted, fontSize: 13.5),
      ),
    );
  }

  static ThemeData get darkTheme {
    const tokens = AppColorTokens.dark;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      extensions: const [tokens],
      pageTransitionsTheme: _iosTransitions,
      colorScheme: ColorScheme.fromSeed(
        seedColor: tokens.accent,
        brightness: Brightness.dark,
        primary: tokens.accent,
        secondary: accentGold,
        surface: tokens.surface,
      ),
      scaffoldBackgroundColor: tokens.canvas,
      appBarTheme: AppBarTheme(
        backgroundColor: const Color(0xFF162454),
        foregroundColor: tokens.textPrimary,
        surfaceTintColor: const Color(0xFF162454),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: tokens.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.25,
        ),
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        surfaceTintColor: tokens.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: tokens.border, width: 1.0),
        ),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: tokens.border, width: 1.0),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: tokens.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: tokens.surface,
        indicatorColor: tokens.accentMuted,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? tokens.accent : tokens.textMuted,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: tokens.surface,
        indicatorColor: tokens.accentMuted,
        selectedIconTheme: IconThemeData(color: tokens.accent, size: 22),
        unselectedIconTheme: IconThemeData(color: tokens.textMuted, size: 22),
        selectedLabelTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: tokens.accent,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: tokens.textMuted,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: tokens.accent,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: tokens.textPrimary,
          side: BorderSide(color: tokens.border),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surfaceAlt,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.accent, width: 1.6),
        ),
        labelStyle: TextStyle(color: tokens.textMuted, fontSize: 13.5),
      ),
    );
  }
}
