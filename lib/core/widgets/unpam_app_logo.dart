import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

/// Widget reusable untuk menampilkan logo resmi ekosistem Satu UNPAM
/// (`assets/logos/*.png`) dengan fallback aman ke [IconData].
class UnpamAppLogo extends StatelessWidget {
  final String? assetPath;
  final IconData fallbackIcon;
  final Color fallbackColor;
  final double size;
  final double? padding;
  final Color? containerColor;
  final double borderRadius;

  const UnpamAppLogo({
    super.key,
    required this.assetPath,
    required this.fallbackIcon,
    required this.fallbackColor,
    this.size = 44,
    this.padding,
    this.containerColor,
    this.borderRadius = 12,
  });

  static const String wisuda = 'assets/logos/wisuda.png';

  @override
  Widget build(BuildContext context) {
    final effectivePadding = padding ?? (size * 0.14);
    final bg = containerColor ??
        Color.lerp(context.appColors.surface, fallbackColor, 0.12)!;
    final path = assetPath;

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(effectivePadding),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: path != null && path.isNotEmpty
          ? Image.asset(
              path,
              fit: BoxFit.contain,
              cacheWidth: 192,
              filterQuality: FilterQuality.high,
              errorBuilder: (_, __, ___) => Icon(
                fallbackIcon,
                color: fallbackColor,
                size: size * 0.52,
              ),
            )
          : Icon(
              fallbackIcon,
              color: fallbackColor,
              size: size * 0.52,
            ),
    );
  }
}
