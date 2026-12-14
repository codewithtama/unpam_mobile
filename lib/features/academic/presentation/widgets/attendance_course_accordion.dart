import 'package:flutter/material.dart';

import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/attendance_model.dart';
import 'attendance_skeletons.dart';

class AttendanceCourseAccordion extends StatelessWidget {
  final AttendanceCourseItem course;
  final int toneIndex;
  final bool isExpanded;
  final List<AttendanceMeetingItem>? meetings;
  final bool isLoadingMeetings;
  final String? errorMeetings;
  final VoidCallback onToggle;
  final String Function(AttendanceMeetingItem) shortDateRange;
  final String Function(String?) formatJam;

  const AttendanceCourseAccordion({
    super.key,
    required this.course,
    this.toneIndex = 0,
    required this.isExpanded,
    required this.meetings,
    required this.isLoadingMeetings,
    required this.errorMeetings,
    required this.onToggle,
    required this.shortDateRange,
    required this.formatJam,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, toneIndex);
    final list = meetings ?? const <AttendanceMeetingItem>[];
    final attended = list.where((m) => m.isAttended).length;
    final total = list.length;
    final ratio = total == 0 ? 0.0 : (attended / total).clamp(0.0, 1.0);

    return Container(
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              course.namaMataKuliah.toUpperCase(),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${course.idKelas} • ${course.sks} SKS',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        isExpanded
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 18,
                        color: colors.textMuted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 16,
                        color: tone.accent,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          total == 0
                              ? (isLoadingMeetings
                                  ? 'Memuat presensi...'
                                  : 'Belum ada data pertemuan')
                              : '$attended/$total pertemuan hadir (${(ratio * 100).round()}%)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: tone.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            Divider(height: 1, color: colors.border),
            if (isLoadingMeetings && list.isEmpty)
              const AttendanceMeetingsSkeleton()
            else if (errorMeetings != null && list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  errorMeetings!,
                  style: const TextStyle(fontSize: 12, color: AppTheme.dangerRed),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  children: list.asMap().entries.map((entry) {
                    final idx = entry.key + 1;
                    final m = entry.value;
                    return _MeetingTile(
                      code: 'P${idx.toString().padLeft(2, '0')}',
                      meeting: m,
                      jamText: formatJam(m.ketJam),
                      dateText: shortDateRange(m),
                    );
                  }).toList(),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _MeetingTile extends StatelessWidget {
  final String code;
  final AttendanceMeetingItem meeting;
  final String jamText;
  final String dateText;

  const _MeetingTile({
    required this.code,
    required this.meeting,
    required this.jamText,
    required this.dateText,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isOnline = meeting.isOnline;
    final modeLabel =
        (meeting.jenisPerkuliahan ?? (isOnline ? 'E-LEARNING' : 'TATAP MUKA'))
            .toUpperCase();

    final Color badgeBg;
    final Color badgeFg;
    final IconData badgeIcon;
    final String badgeText;

    if (meeting.isAttended) {
      badgeBg = colors.successMuted;
      badgeFg = AppTheme.successGreen;
      badgeIcon = Icons.check_rounded;
      badgeText = 'HADIR';
    } else if (meeting.isAbsent) {
      badgeBg = colors.dangerMuted;
      badgeFg = AppTheme.dangerRed;
      badgeIcon = Icons.cancel_outlined;
      badgeText = 'ALPA';
    } else {
      badgeBg = colors.warningMuted;
      badgeFg = AppTheme.accentGold;
      badgeIcon = Icons.schedule_rounded;
      badgeText = 'BELUM';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.accentMuted,
              borderRadius: BorderRadius.circular(11),
            ),
            alignment: Alignment.center,
            child: Text(
              code,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: colors.accent,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  modeLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: isOnline ? colors.accent : colors.textMuted,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  jamText,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 11,
                      color: colors.textMuted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      dateText,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(badgeIcon, size: 12, color: badgeFg),
                const SizedBox(width: 4),
                Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: badgeFg,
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
