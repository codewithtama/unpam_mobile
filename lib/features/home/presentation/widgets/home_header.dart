import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../theme/app_theme.dart';

class HomeHeader extends StatelessWidget {
  final String greeting;
  final String studentName;
  final String initials;
  final Uint8List? photoBytes;
  final bool isLoadingBiodata;
  final bool isDarkMode;
  final bool hasNotif;
  final VoidCallback onTapProfile;
  final VoidCallback onToggleTheme;
  final VoidCallback onTapNotif;

  const HomeHeader({
    super.key,
    required this.greeting,
    required this.studentName,
    required this.initials,
    this.photoBytes,
    this.isLoadingBiodata = false,
    required this.isDarkMode,
    required this.hasNotif,
    required this.onTapProfile,
    required this.onToggleTheme,
    required this.onTapNotif,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final hasPhoto = photoBytes != null && photoBytes!.isNotEmpty;
    final avatarCircle = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: colors.accentMuted,
        shape: BoxShape.circle,
        border: Border.all(
          color: Color.lerp(colors.accentMuted, colors.accent, 0.28)!,
          width: 1.5,
        ),
      ),
      alignment: Alignment.center,
      child: hasPhoto
          ? ClipOval(
              child: Image.memory(
                photoBytes!,
                width: 42,
                height: 42,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => Text(
                  initials,
                  style: TextStyle(
                    color: colors.accent,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
            )
          : Text(
              initials,
              style: TextStyle(
                color: colors.accent,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
    );

    return Row(
      children: [
        InkWell(
          onTap: onTapProfile,
          borderRadius: BorderRadius.circular(26),
          child: !hasPhoto && isLoadingBiodata
              ? ThePamsShimmer(child: avatarCircle)
              : avatarCircle,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: InkWell(
            onTap: onTapProfile,
            borderRadius: BorderRadius.circular(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  greeting,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: isLoadingBiodata
                      ? const ThePamsShimmer(
                          key: ValueKey('header-name-shimmer'),
                          child: Padding(
                            padding: EdgeInsets.only(top: 4),
                            child: ShimmerSkeletonBox(
                              width: 148,
                              height: 16,
                              borderRadius: 6,
                            ),
                          ),
                        )
                      : Text(
                          studentName,
                          key: const ValueKey('header-name-text'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                            letterSpacing: -0.25,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: isDarkMode ? 'Mode Terang' : 'Mode Gelap',
          onPressed: onToggleTheme,
          icon: Icon(
            isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_outlined,
            color: colors.textPrimary,
            size: 22,
          ),
        ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              tooltip: 'Notifikasi',
              onPressed: onTapNotif,
              icon: Icon(
                Icons.notifications_none_rounded,
                color: colors.textPrimary,
                size: 23,
              ),
            ),
            if (hasNotif)
              Positioned(
                right: 11,
                top: 11,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppTheme.dangerRed,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class HomeGlobalSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final String query;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const HomeGlobalSearchBar({
    super.key,
    required this.controller,
    required this.query,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: TextStyle(color: colors.textPrimary, fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Cari mata kuliah Mentari...',
          hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: colors.textMuted,
            size: 20,
          ),
          suffixIcon: query.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.close_rounded, color: colors.textMuted),
                  onPressed: onClear,
                )
              : null,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        ),
      ),
    );
  }
}
