import 'package:flutter/material.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/mentari_course_model.dart';

class MentariCourseCard extends StatelessWidget {
  final MentariCourseModel course;
  final int? progressPercent;
  final int toneIndex;
  final VoidCallback onTap;

  const MentariCourseCard({
    super.key,
    required this.course,
    this.progressPercent,
    this.toneIndex = 0,
    required this.onTap,
  });

  bool _isCodingCourse(String title) {
    final lower = title.toLowerCase();
    return lower.contains('pemrograman') ||
        lower.contains('algoritma') ||
        lower.contains('struktur data') ||
        lower.contains('basis data') ||
        lower.contains('web') ||
        lower.contains('mobile') ||
        lower.contains('komputer') ||
        lower.contains('grafika') ||
        lower.contains('jaringan');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, toneIndex);
    final accent = tone.accent;
    final isCoding = _isCodingCourse(course.cleanTitle);

    return Container(
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: isCoding
                          ? Icon(
                              Icons.code_rounded,
                              color: accent,
                              size: 22,
                            )
                          : Text(
                              course.initials,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: accent,
                              ),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            course.cleanTitle.toUpperCase(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: colors.textPrimary,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Icon(
                                Icons.person_outline_rounded,
                                size: 14,
                                color: colors.textMuted,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  course.namaDosen?.isNotEmpty == true
                                      ? course.namaDosen!
                                      : 'Dosen Pengampu',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: colors.textMuted,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(height: 1, color: colors.border),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (course.namaHari != null &&
                              course.namaHari!.isNotEmpty)
                            _MetaChip(
                              icon: Icons.calendar_today_outlined,
                              label: course.namaHari!,
                            ),
                          _MetaChip(
                            icon: Icons.badge_outlined,
                            label: course.cleanCode,
                          ),
                          if (course.sks != null)
                            _MetaChip(
                              icon: Icons.menu_book_outlined,
                              label: '${course.sks} SKS',
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.accent,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 9,
                        ),
                        minimumSize: const Size(0, 36),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: onTap,
                      child: const Text(
                        'Masuk',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetaChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: colors.textMuted),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
