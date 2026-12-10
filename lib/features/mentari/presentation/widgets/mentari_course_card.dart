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

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, toneIndex);

    return Container(
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Material(
        color: tone.background,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.cleanTitle.toUpperCase(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    if (course.namaHari != null && course.namaHari!.isNotEmpty)
                      course.namaHari!,
                    course.cleanCode,
                    if (course.sks != null) '${course.sks} SKS',
                  ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 16,
                      color: tone.accent,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        course.namaDosen?.isNotEmpty == true
                            ? course.namaDosen!
                            : 'Dosen Pengampu',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: tone.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: Color.lerp(tone.background, tone.accent, 0.7)!,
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
