import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class PamsSegmentedTabItem {
  final String label;
  final int badgeCount;

  const PamsSegmentedTabItem({
    required this.label,
    this.badgeCount = 0,
  });
}

/// Unified segmented pill switcher matching Clean Soft-Elevated Academic design.
class PamsSegmentedTabs extends StatelessWidget {
  final List<PamsSegmentedTabItem> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool enabled;

  const PamsSegmentedTabs({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: List.generate(tabs.length, (idx) {
          final tab = tabs[idx];
          final isSelected = idx == selectedIndex;
          return Expanded(
            child: GestureDetector(
              onTap: enabled ? () => onSelected(idx) : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
                decoration: BoxDecoration(
                  color: isSelected ? colors.accent : colors.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        tab.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                          color: isSelected ? Colors.white : colors.textMuted,
                        ),
                      ),
                    ),
                    if (tab.badgeCount > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected ? Colors.white : AppTheme.dangerRed,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          tab.badgeCount > 99 ? '99+' : '${tab.badgeCount}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: isSelected ? colors.accent : Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
