import 'package:flutter/material.dart';

import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../theme/app_theme.dart';

class HomeHeroLoadingSkeleton extends StatelessWidget {
  const HomeHeroLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const ThePamsMiniLoader(
                size: 22,
                assetPath: ThePamsLottieAssets.runRex,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Menghubungkan & memuat ringkasan Mentari...',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colors.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const ThePamsShimmer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShimmerSkeletonBox(width: 140, height: 22, borderRadius: 999),
                SizedBox(height: 12),
                ShimmerSkeletonBox(width: 210, height: 20, borderRadius: 8),
                SizedBox(height: 8),
                ShimmerSkeletonBox(
                  width: double.infinity,
                  height: 14,
                  borderRadius: 8,
                ),
                SizedBox(height: 16),
                ShimmerSkeletonBox(width: 132, height: 36, borderRadius: 11),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class HomeCourseListSkeleton extends StatelessWidget {
  final String statusMessage;
  final int itemCount;

  const HomeCourseListSkeleton({
    super.key,
    required this.statusMessage,
    this.itemCount = 3,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: colors.accentMuted,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Color.lerp(colors.surface, colors.accent, 0.2)!,
            ),
          ),
          child: Row(
            children: [
              const ThePamsMiniLoader(
                size: 22,
                assetPath: ThePamsLottieAssets.runRex,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  statusMessage,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ThePamsShimmer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < itemCount; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: colors.border),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerSkeletonBox(width: 4, height: 54, borderRadius: 4),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: ShimmerSkeletonBox(
                                    height: 14,
                                    borderRadius: 6,
                                  ),
                                ),
                                SizedBox(width: 12),
                                ShimmerSkeletonBox(
                                  width: 78,
                                  height: 20,
                                  borderRadius: 8,
                                ),
                              ],
                            ),
                            SizedBox(height: 8),
                            ShimmerSkeletonBox(
                              width: 120,
                              height: 11,
                              borderRadius: 6,
                            ),
                            SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: ShimmerSkeletonBox(
                                    height: 24,
                                    borderRadius: 8,
                                  ),
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: ShimmerSkeletonBox(
                                    height: 24,
                                    borderRadius: 8,
                                  ),
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: ShimmerSkeletonBox(
                                    height: 24,
                                    borderRadius: 8,
                                  ),
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: ShimmerSkeletonBox(
                                    height: 24,
                                    borderRadius: 8,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
