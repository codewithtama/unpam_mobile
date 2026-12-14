import 'package:flutter/material.dart';

import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../theme/app_theme.dart';

class ProfileIdentitySkeleton extends StatelessWidget {
  const ProfileIdentitySkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const ThePamsShimmer(
      child: Column(
        children: [
          ShimmerSkeletonBox(width: 184, height: 18, borderRadius: 6),
          SizedBox(height: 6),
          ShimmerSkeletonBox(width: 132, height: 12, borderRadius: 6),
          SizedBox(height: 10),
          ShimmerSkeletonBox(width: 152, height: 24, borderRadius: 10),
        ],
      ),
    );
  }
}

class ProfileMetricCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;
  final int toneIndex;
  final bool isLoading;
  final VoidCallback onTap;

  const ProfileMetricCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
    this.toneIndex = 0,
    this.isLoading = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, toneIndex);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: tone.background,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Color.lerp(tone.background, tone.accent, 0.14)!,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: tone.accent, size: 18),
            ),
            const SizedBox(height: 8),
            isLoading
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 3),
                    child: ThePamsShimmer(
                      child: ShimmerSkeletonBox(
                        width: 44,
                        height: 18,
                        borderRadius: 6,
                      ),
                    ),
                  )
                : Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                    ),
                  ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 11.5, color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class AcademicDataRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final bool showDivider;
  final bool isLoading;

  const AcademicDataRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
    this.showDivider = true,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colors.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 17, color: colors.textMuted),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(fontSize: 11, color: colors.textMuted),
                    ),
                    const SizedBox(height: 1),
                    isLoading
                        ? const Padding(
                            padding: EdgeInsets.only(top: 3),
                            child: ThePamsShimmer(
                              child: ShimmerSkeletonBox(
                                width: 132,
                                height: 14,
                                borderRadius: 6,
                              ),
                            ),
                          )
                        : Text(
                            value,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: valueColor ?? colors.textPrimary,
                            ),
                          ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (showDivider) Divider(height: 1, color: colors.border),
      ],
    );
  }
}

class ProfileActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool isDanger;
  final bool showChevron;
  final bool isLoading;
  final String? subtitle;
  final VoidCallback onTap;

  const ProfileActionTile({
    super.key,
    required this.icon,
    required this.title,
    this.isDanger = false,
    this.showChevron = true,
    this.isLoading = false,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final fg = isDanger ? AppTheme.dangerRed : colors.textPrimary;
    return ListTile(
      leading: Icon(
        icon,
        color: isDanger ? AppTheme.dangerRed : colors.textMuted,
        size: 20,
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: TextStyle(fontSize: 12, color: colors.textMuted),
            ),
      trailing: isLoading
          ? const ThePamsMiniLoader(
              size: 18,
              assetPath: ThePamsLottieAssets.refresh,
            )
          : showChevron
              ? Icon(
                  Icons.chevron_right_rounded,
                  color: colors.textMuted,
                  size: 20,
                )
              : null,
      onTap: onTap,
    );
  }
}
