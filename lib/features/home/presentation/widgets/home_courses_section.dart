import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../theme/app_theme.dart';
import '../../../schedule/domain/models/schedule_model.dart';
import '../../../mentari/domain/models/mentari_course_model.dart';
import '../../../mentari/presentation/providers/mentari_provider.dart';
import '../../../mentari/presentation/screens/mentari_course_detail_screen.dart';
import 'home_loading_skeletons.dart';

class _HomeCourseEntryTransition extends StatefulWidget {
  final int index;
  final Widget child;

  const _HomeCourseEntryTransition({
    super.key,
    required this.index,
    required this.child,
  });

  @override
  State<_HomeCourseEntryTransition> createState() =>
      _HomeCourseEntryTransitionState();
}

class _HomeCourseEntryTransitionState extends State<_HomeCourseEntryTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    final start = (widget.index.clamp(0, 5) * 0.08).toDouble();
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, 1.0, curve: Curves.easeOutCubic),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.045),
          end: Offset.zero,
        ).animate(_curved),
        child: widget.child,
      ),
    );
  }
}

class VerticalMentariCoursesSection extends StatelessWidget {
  final List<MentariCourseModel> courses;
  final MentariProvider mentari;
  final List<CourseSchedule> schedules;
  final String searchQuery;
  final bool isLoading;
  final VoidCallback onRefresh;
  final VoidCallback onOpenAllCourses;

  const VerticalMentariCoursesSection({
    super.key,
    required this.courses,
    required this.mentari,
    required this.schedules,
    required this.searchQuery,
    required this.isLoading,
    required this.onRefresh,
    required this.onOpenAllCourses,
  });

  String? _findCourseTime(MentariCourseModel course) {
    final code = (course.kodeMataKuliah ?? '').trim().toLowerCase();
    final title = course.cleanTitle.trim().toLowerCase();
    for (final s in schedules) {
      if ((code.isNotEmpty && s.kode.toLowerCase() == code) ||
          s.namaMataKuliah.trim().toLowerCase() == title) {
        if (s.jamMulai.isNotEmpty && s.jamSelesai.isNotEmpty) {
          return '${s.jamMulai} - ${s.jamSelesai}'.replaceAll(':', '.');
        }
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    if (courses.isEmpty && !isLoading) {
      return const SizedBox.shrink();
    }
    const dayOrder = [
      'Minggu',
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
    ];
    final sortedCourses = List<MentariCourseModel>.from(courses)
      ..sort((a, b) {
        final idxA = dayOrder.indexOf(a.detectedDayName);
        final idxB = dayOrder.indexOf(b.detectedDayName);
        final normA = idxA == -1 ? 7 : idxA;
        final normB = idxB == -1 ? 7 : idxB;
        return normA.compareTo(normB);
      });

    final openForumCourses =
        sortedCourses.where(mentari.hasActiveCourseSection).toList();

    final filtered = searchQuery.isEmpty
        ? openForumCourses
        : openForumCourses
            .where(
              (c) =>
                  c.cleanTitle.toLowerCase().contains(searchQuery) ||
                  c.cleanCode.toLowerCase().contains(searchQuery),
            )
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                searchQuery.isEmpty ? 'Mata Kuliah Mentari' : 'Hasil Pencarian',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            TextButton(
              onPressed: onOpenAllCourses,
              child: const Text(
                'Lihat Semua',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 240),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: (courses.isEmpty && isLoading) ||
                  (filtered.isEmpty &&
                      searchQuery.isEmpty &&
                      (isLoading || mentari.isSyncingTopicsAndNotifs))
              ? HomeCourseListSkeleton(
                  key: ValueKey('courses-skeleton-${isLoading ? 'mk' : 'forum'}'),
                  statusMessage: isLoading
                      ? 'Memuat daftar mata kuliah Mentari...'
                      : 'Memeriksa forum diskusi yang sedang dibuka...',
                )
              : filtered.isEmpty
                  ? Container(
                      key: const ValueKey('courses-empty'),
                      decoration: BoxDecoration(
                        color: colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        children: [
                          Icon(
                            searchQuery.isEmpty
                                ? Icons.forum_outlined
                                : Icons.search_off_rounded,
                            color: colors.textMuted,
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              searchQuery.isEmpty
                                  ? 'Belum ada mata kuliah dengan forum diskusi atau ujian (UTS/UAS) terbuka saat ini.'
                                  : 'Tidak ada mata kuliah aktif yang cocok dengan "$searchQuery".',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colors.textMuted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      key: const ValueKey('courses-loaded'),
                      children: [
                        for (var idx = 0; idx < filtered.length; idx++) ...[
                          if (idx > 0) const SizedBox(height: 10),
                          Builder(
                            builder: (ctx) {
                              final course = filtered[idx];
                              final stepStatus =
                                  mentari.getCourseStepStatus(course);
                              return _HomeCourseEntryTransition(
                                key: ValueKey('course-entry-${course.id}'),
                                index: idx,
                                child: RepaintBoundary(
                                  child: _VerticalCourseCard(
                                    course: course,
                                    toneIndex: idx,
                                    hasLoadedSections:
                                        stepStatus.hasLoadedSections,
                                    pretestDone: stepStatus.pretestDone,
                                    forumDone: stepStatus.forumDone,
                                    forumNotOpenedByLecturer:
                                        stepStatus.forumNotOpenedByLecturer,
                                    posttestDone: stepStatus.posttestDone,
                                    questionnaireDone:
                                        stepStatus.questionnaireDone,
                                    isActiveSectionExam:
                                        stepStatus.isActiveSectionExam,
                                    examDone: stepStatus.examDone,
                                    activeSectionName:
                                        stepStatus.activeSectionName,
                                    activeExamModuleName:
                                        stepStatus.activeExamModuleName,
                                    activeMeetingNumber:
                                        stepStatus.activeMeetingNumber,
                                    totalMeetingsCount:
                                        stepStatus.totalMeetingsCount,
                                    courseTime: _findCourseTime(course),
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      Navigator.of(ctx).push(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              MentariCourseDetailScreen(
                                            course: course,
                                            initialSectionKode: stepStatus
                                                    .isActiveSectionExam
                                                ? stepStatus.activeSectionKode
                                                : null,
                                            initialMeetingNumber: stepStatus
                                                        .hasLoadedSections &&
                                                    stepStatus
                                                            .activeMeetingNumber >
                                                        0
                                                ? stepStatus.activeMeetingNumber
                                                : null,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
        ),
      ],
    );
  }
}

class _VerticalCourseCard extends StatelessWidget {
  final MentariCourseModel course;
  final int toneIndex;
  final bool hasLoadedSections;
  final bool pretestDone;
  final bool forumDone;
  final bool forumNotOpenedByLecturer;
  final bool posttestDone;
  final bool questionnaireDone;
  final bool isActiveSectionExam;
  final bool examDone;
  final String? activeSectionName;
  final String? activeExamModuleName;
  final int activeMeetingNumber;
  final int totalMeetingsCount;
  final String? courseTime;
  final VoidCallback onTap;

  const _VerticalCourseCard({
    required this.course,
    this.toneIndex = 0,
    required this.hasLoadedSections,
    required this.pretestDone,
    required this.forumDone,
    required this.forumNotOpenedByLecturer,
    required this.posttestDone,
    required this.questionnaireDone,
    this.isActiveSectionExam = false,
    this.examDone = false,
    this.activeSectionName,
    this.activeExamModuleName,
    required this.activeMeetingNumber,
    required this.totalMeetingsCount,
    this.courseTime,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, toneIndex);
    final allStepsDone = isActiveSectionExam
        ? examDone
        : (hasLoadedSections &&
            pretestDone &&
            forumDone &&
            posttestDone &&
            questionnaireDone);
    final isAmber = !isActiveSectionExam && forumNotOpenedByLecturer && !forumDone;

    final Color accentColor;
    if (allStepsDone) {
      accentColor = AppTheme.successGreen;
    } else if (isAmber) {
      accentColor = AppTheme.accentGold;
    } else {
      accentColor = tone.accent;
    }

    final timeOrDay = courseTime ?? course.namaHari ?? course.cleanCode;
    final meetingLabel = isActiveSectionExam
        ? ((activeSectionName != null && activeSectionName!.trim().isNotEmpty)
            ? activeSectionName!.trim()
            : 'Ujian')
        : (hasLoadedSections && activeMeetingNumber > 0
            ? 'Pertemuan $activeMeetingNumber/$totalMeetingsCount'
            : null);

    return Container(
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Material(
        color: tone.background,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Color.lerp(tone.background, tone.accent, 0.08)!,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(18)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(
                            Icons.event_note_rounded,
                            size: 16,
                            color: tone.accent,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              timeOrDay,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (meetingLabel != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Color.lerp(tone.background, accentColor, 0.14)!,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          meetingLabel,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: accentColor,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.cleanTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    if (course.cleanCode.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        course.cleanCode,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontFamily: 'monospace',
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Divider(height: 1, color: colors.border),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: isActiveSectionExam
                              ? Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    _MiniStepChip(
                                      label: examDone
                                          ? '${meetingLabel ?? 'Ujian'} Selesai'
                                          : '${meetingLabel ?? 'Ujian'} Belum Dikumpulkan',
                                      done: examDone,
                                      isWarning: !examDone,
                                    ),
                                    if (activeExamModuleName != null &&
                                        activeExamModuleName!.trim().isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colors.surfaceAlt,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.assignment_outlined,
                                              size: 12,
                                              color: colors.textMuted,
                                            ),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                activeExamModuleName!.trim(),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: colors.textPrimary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                )
                              : Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    _MiniStepChip(
                                      label: 'Pretest',
                                      done: pretestDone,
                                    ),
                                    _MiniStepChip(
                                      label: isAmber ? 'Forum (Belum)' : 'Forum',
                                      done: forumDone,
                                      isWarning: isAmber,
                                    ),
                                    _MiniStepChip(
                                      label: 'Posttest',
                                      done: posttestDone,
                                    ),
                                    _MiniStepChip(
                                      label: 'Kuesioner',
                                      done: questionnaireDone,
                                    ),
                                  ],
                                ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: tone.accent,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStepChip extends StatelessWidget {
  final String label;
  final bool done;
  final bool isWarning;

  const _MiniStepChip({
    required this.label,
    required this.done,
    this.isWarning = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final Color fg;
    final Color bg;
    if (done) {
      fg = AppTheme.successGreen;
      bg = colors.successMuted;
    } else if (isWarning) {
      fg = AppTheme.accentGold;
      bg = colors.warningMuted;
    } else {
      fg = colors.textMuted;
      bg = colors.surfaceAlt;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            done
                ? Icons.check_circle_rounded
                : (isWarning
                    ? Icons.schedule_rounded
                    : Icons.radio_button_unchecked_rounded),
            size: 12,
            color: fg,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
