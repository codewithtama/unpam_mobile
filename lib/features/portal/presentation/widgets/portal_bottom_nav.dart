import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../theme/app_theme.dart';

class PortalNavTab {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const PortalNavTab({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}

/// Bilah navigasi bawah docked dengan tombol aktif bulat biru Royal Cobalt terangkat
/// (identik gaya referensi MAU) untuk lebar layar compact (< 600dp).
class PortalBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onDestinationSelected;
  final int chatUnreadCount;

  const PortalBottomNav({
    super.key,
    required this.currentIndex,
    required this.onDestinationSelected,
    this.chatUnreadCount = 0,
  });

  static const List<PortalNavTab> tabs = [
    PortalNavTab(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Home',
    ),
    PortalNavTab(
      icon: Icons.calendar_today_outlined,
      activeIcon: Icons.calendar_today_rounded,
      label: 'Jadwal',
    ),
    PortalNavTab(
      icon: Icons.fingerprint_rounded,
      activeIcon: Icons.fingerprint_rounded,
      label: 'Presensi',
    ),
    PortalNavTab(
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      label: 'Profile',
    ),
    PortalNavTab(
      icon: Icons.chat_bubble_outline_rounded,
      activeIcon: Icons.chat_bubble_rounded,
      label: 'Chat',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = context.isDarkMode;
    final activeIdx = currentIndex.clamp(0, tabs.length - 1);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return RepaintBoundary(
      child: Container(
        padding: EdgeInsets.only(bottom: bottomInset),
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(
            top: BorderSide(color: colors.border, width: 1.0),
          ),
        ),
        child: SizedBox(
          height: 66,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: List.generate(tabs.length, (idx) {
              final tab = tabs[idx];
              final isSelected = idx == activeIdx;
              return Expanded(
                child: Semantics(
                  button: true,
                  selected: isSelected,
                  label: tab.label,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onDestinationSelected(idx);
                    },
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        if (isSelected)
                          Positioned(
                            top: -15,
                            child: TweenAnimationBuilder<double>(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOutCubic,
                              tween: Tween(begin: 0.88, end: 1.0),
                              builder: (context, scale, child) =>
                                  Transform.scale(scale: scale, child: child),
                              child: Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: colors.accent,
                                  border: Border.all(
                                    color: colors.surface,
                                    width: 3,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: colors.accent.withValues(
                                        alpha: isDark ? 0.42 : 0.32,
                                      ),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  tab.activeIcon,
                                  size: 22,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (!isSelected) ...[
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Icon(
                                    tab.icon,
                                    size: 22,
                                    color: colors.textMuted,
                                  ),
                                  if (idx == 4 && chatUnreadCount > 0)
                                    Positioned(
                                      top: -4,
                                      right: -8,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 1,
                                        ),
                                        constraints: const BoxConstraints(
                                          minWidth: 16,
                                          minHeight: 16,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppTheme.dangerRed,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: colors.surface,
                                            width: 1.5,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          chatUnreadCount > 9
                                              ? '9+'
                                              : '$chatUnreadCount',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                            height: 1,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                            ] else
                              const SizedBox(height: 30),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                tab.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: isSelected
                                      ? colors.accent
                                      : colors.textMuted,
                                  letterSpacing: -0.1,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
