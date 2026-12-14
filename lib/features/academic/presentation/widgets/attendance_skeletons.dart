import 'package:flutter/material.dart';

import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../theme/app_theme.dart';

class AttendanceLoadingSkeleton extends StatelessWidget {
  final double horizontalPadding;

  const AttendanceLoadingSkeleton({
    super.key,
    this.horizontalPadding = 16,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(horizontalPadding, 14, horizontalPadding, 28),
      children: [
        const ThePamsStatusPill(
          message: 'Memuat ringkasan & daftar presensi semester ini...',
        ),
        const SizedBox(height: 12),
        ThePamsShimmer(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: colors.border),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ShimmerSkeletonBox(height: 16, borderRadius: 6),
                        ),
                        SizedBox(width: 16),
                        ShimmerSkeletonBox(
                          width: 52,
                          height: 22,
                          borderRadius: 8,
                        ),
                      ],
                    ),
                    SizedBox(height: 8),
                    ShimmerSkeletonBox(
                      width: 180,
                      height: 12,
                      borderRadius: 6,
                    ),
                    SizedBox(height: 12),
                    ShimmerSkeletonBox(
                      width: double.infinity,
                      height: 7,
                      borderRadius: 99,
                    ),
                    SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: ShimmerSkeletonBox(
                            height: 28,
                            borderRadius: 10,
                          ),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: ShimmerSkeletonBox(
                            height: 28,
                            borderRadius: 10,
                          ),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: ShimmerSkeletonBox(
                            height: 28,
                            borderRadius: 10,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: colors.border),
                  ),
                  child: const Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ShimmerSkeletonBox(
                            width: 42,
                            height: 42,
                            borderRadius: 12,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ShimmerSkeletonBox(
                                  width: double.infinity,
                                  height: 14,
                                  borderRadius: 6,
                                ),
                                SizedBox(height: 8),
                                Row(
                                  children: [
                                    ShimmerSkeletonBox(
                                      width: 68,
                                      height: 18,
                                      borderRadius: 8,
                                    ),
                                    SizedBox(width: 6),
                                    ShimmerSkeletonBox(
                                      width: 52,
                                      height: 18,
                                      borderRadius: 8,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ShimmerSkeletonBox(
                              height: 6,
                              borderRadius: 6,
                            ),
                          ),
                          SizedBox(width: 10),
                          ShimmerSkeletonBox(
                            width: 34,
                            height: 12,
                            borderRadius: 6,
                          ),
                        ],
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

class AttendanceMeetingsSkeleton extends StatelessWidget {
  const AttendanceMeetingsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        children: [
          const ThePamsStatusPill(
            message: 'Memuat rincian pertemuan...',
            loaderSize: 20,
          ),
          const SizedBox(height: 8),
          ThePamsShimmer(
            child: Column(
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.border),
                    ),
                    child: const Row(
                      children: [
                        ShimmerSkeletonBox(
                          width: 36,
                          height: 32,
                          borderRadius: 8,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ShimmerSkeletonBox(
                                width: double.infinity,
                                height: 12,
                                borderRadius: 6,
                              ),
                              SizedBox(height: 6),
                              ShimmerSkeletonBox(
                                width: 110,
                                height: 10,
                                borderRadius: 6,
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: 8),
                        ShimmerSkeletonBox(
                          width: 58,
                          height: 22,
                          borderRadius: 8,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
