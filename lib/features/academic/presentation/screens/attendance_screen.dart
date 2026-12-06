import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../theme/app_theme.dart';
import '../../../mentari/presentation/providers/mentari_provider.dart';
import '../../domain/models/attendance_model.dart';
import '../providers/academic_portal_provider.dart';
import '../widgets/portal_state_views.dart';

import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  final Set<String> _expandedCourseIds = {};
  bool _isPrefetchingMeetings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _bootstrapAttendance();
    });
  }

  Future<void> _bootstrapAttendance({bool forceRefresh = false}) async {
    final provider = context.read<AcademicPortalProvider>();
    final futures = <Future<void>>[];
    if (forceRefresh || !provider.attendance.hasData) {
      futures.add(provider.fetchAttendanceCourses(forceRefresh: forceRefresh));
    }
    if (forceRefresh || !provider.attendanceActiveSemester.hasData) {
      futures.add(provider.fetchAttendanceActiveSemester());
    }
    if (futures.isNotEmpty) {
      await Future.wait(futures);
    }
    if (!mounted) return;
    final courses = provider.attendance.data ?? const <AttendanceCourseItem>[];
    await _prefetchAllMeetings(provider, courses, forceRefresh: forceRefresh);
  }

  Future<void> _prefetchAllMeetings(
    AcademicPortalProvider provider,
    List<AttendanceCourseItem> courses, {
    bool forceRefresh = false,
  }) async {
    if (_isPrefetchingMeetings || courses.isEmpty) return;
    if (mounted) {
      setState(() => _isPrefetchingMeetings = true);
    } else {
      _isPrefetchingMeetings = true;
    }
    try {
      final targets = courses.where((c) {
        final res = provider.meetings(c.idKelas, c.idMataKuliah);
        return forceRefresh || !res.hasData;
      }).toList();

      // Jalankan paralel berkelompok (4 mata kuliah bersamaan) agar ringkasan presensi muncul instan
      const batchSize = 4;
      for (var i = 0; i < targets.length; i += batchSize) {
        if (!mounted) break;
        final batch = targets.skip(i).take(batchSize).toList();
        await Future.wait(
          batch.map(
            (c) => provider.fetchAttendanceMeetings(
              idKelas: c.idKelas,
              idMatakuliah: c.idMataKuliah,
              forceRefresh: forceRefresh,
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPrefetchingMeetings = false);
      } else {
        _isPrefetchingMeetings = false;
      }
    }
  }

  void _toggleCourseDetail(AttendanceCourseItem course) {
    final key = '${course.idKelas}_${course.idMataKuliah}';
    setState(() {
      if (_expandedCourseIds.contains(key)) {
        _expandedCourseIds.remove(key);
      } else {
        _expandedCourseIds.add(key);
      }
    });

    if (_expandedCourseIds.contains(key)) {
      context.read<AcademicPortalProvider>().fetchAttendanceMeetings(
            idKelas: course.idKelas,
            idMatakuliah: course.idMataKuliah,
          );
    }
  }

  String _shortDateRange(AttendanceMeetingItem m) {
    if (m.tanggalMulai == null) return '-';
    try {
      final start = DateTime.parse(m.tanggalMulai!);
      final startStr = DateFormat('dd MMM', 'id_ID').format(start);
      if (m.tanggalAkhir != null) {
        final end = DateTime.parse(m.tanggalAkhir!);
        final endStr = DateFormat('dd MMM', 'id_ID').format(end);
        return '$startStr - $endStr';
      }
      return startStr;
    } catch (_) {
      return m.formattedDateRange;
    }
  }

  String _formatJam(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '-';
    return raw.trim().replaceAll(':', '.');
  }

  ({List<AttendanceMeetingItem>? meetings, String? error})
      _resolveMeetingsForCourse({
    required AttendanceCourseItem course,
    required AcademicPortalProvider provider,
    required MentariProvider mentari,
    required bool usingMentariFallback,
    required Map<String, List<AttendanceMeetingItem>> fallbackMeetingsMap,
  }) {
    final key = '${course.idKelas}_${course.idMataKuliah}';
    if (usingMentariFallback) {
      return (meetings: fallbackMeetingsMap[key], error: null);
    }

    final mRes = provider.meetings(course.idKelas, course.idMataKuliah);
    if (mRes.data != null && mRes.data!.isNotEmpty) {
      return (meetings: mRes.data, error: null);
    }

    // Jika API jadwal-pertemuan MyUNPAM kosong/gagal, padankan otomatis dengan progres Mentari
    if (mentari.hasCourses) {
      for (final mc in mentari.courses) {
        final sameCode = mc.kodeMataKuliah != null &&
            mc.kodeMataKuliah!.toLowerCase() ==
                course.idMataKuliah.toLowerCase();
        final sameName = mc.cleanTitle.toLowerCase() ==
            course.namaMataKuliah.toLowerCase();
        if (sameCode || sameName) {
          final secs = mentari
              .getSectionsForCourse(mc.id)
              .where((s) => s.sectionNumber > 0)
              .toList();
          if (secs.isNotEmpty) {
            final derived = secs.map((sec) {
              final published =
                  sec.modules.where((m) => m.rawId.isNotEmpty).toList();
              final isDone = sec.isElearningCompleted ||
                  (published.isNotEmpty &&
                      published.every(mentari.isModuleCompleted));
              return AttendanceMeetingItem(
                jenisPerkuliahan: 'E-LEARNING',
                idSemesterRegistrasi: course.idSemesterRegistrasi,
                idMataKuliah: course.idMataKuliah,
                idKelas: course.idKelas,
                ketJam: mc.namaHari ?? 'Online',
                presensiStatus: isDone ? 'hadir' : null,
                dateStatus: isDone ? 'lessthan' : 'greaterthan',
              );
            }).toList();
            return (meetings: derived, error: null);
          }
          break;
        }
      }
    }

    return (meetings: mRes.data, error: mRes.error);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final provider = context.watch<AcademicPortalProvider>();
    final mentari = context.watch<MentariProvider>();
    final resource = provider.attendance;
    var courses = resource.data ?? const <AttendanceCourseItem>[];
    var usingMentariFallback = false;

    final Map<String, List<AttendanceMeetingItem>> fallbackMeetingsMap = {};
    if (courses.isEmpty && mentari.hasCourses) {
      usingMentariFallback = true;
      final derivedCourses = <AttendanceCourseItem>[];
      for (final mc in mentari.courses) {
        final idKelas = mc.idKelas ?? mc.cleanCode;
        final idMk = mc.kodeMataKuliah ?? '${mc.id}';
        final key = '${idKelas}_$idMk';
        derivedCourses.add(
          AttendanceCourseItem(
            nim: '',
            namaMahasiswa: '',
            idSemesterRegistrasi: mc.idSemesterRegistrasi ?? '20261',
            namaSemesterRegistrasi: 'Semester Aktif',
            idKelas: idKelas,
            idMataKuliah: idMk,
            namaMataKuliah: mc.cleanTitle,
            sks: '${mc.sks ?? 2}',
          ),
        );
        final sections =
            mentari.getSectionsForCourse(mc.id).where((s) => s.sectionNumber > 0).toList();
        fallbackMeetingsMap[key] = sections.map((sec) {
          final isDone = sec.isElearningCompleted ||
              (sec.modules.isNotEmpty &&
                  sec.modules
                      .where((m) => m.rawId.isNotEmpty)
                      .isNotEmpty &&
                  sec.modules
                      .where((m) => m.rawId.isNotEmpty)
                      .every(mentari.isModuleCompleted));
          return AttendanceMeetingItem(
            jenisPerkuliahan: 'E-LEARNING',
            idSemesterRegistrasi: mc.idSemesterRegistrasi ?? '20261',
            idMataKuliah: idMk,
            idKelas: idKelas,
            ketJam: mc.namaHari ?? 'Online',
            presensiStatus: isDone ? 'hadir' : null,
            dateStatus: isDone ? 'lessthan' : 'greaterthan',
          );
        }).toList();
      }
      courses = derivedCourses;
    }

    if (!usingMentariFallback && courses.isNotEmpty && !_isPrefetchingMeetings) {
      final anyMissing = courses.any(
        (c) =>
            !provider.meetings(c.idKelas, c.idMataKuliah).hasData &&
            !provider.meetings(c.idKelas, c.idMataKuliah).isLoading &&
            provider.meetings(c.idKelas, c.idMataKuliah).error == null,
      );
      if (anyMissing) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _prefetchAllMeetings(provider, courses);
        });
      }
    }

    var totalHadir = 0;
    var totalAbsen = 0;
    var totalBelum = 0;
    var totalPertemuan = 0;

    for (final c in courses) {
      final resolved = _resolveMeetingsForCourse(
        course: c,
        provider: provider,
        mentari: mentari,
        usingMentariFallback: usingMentariFallback,
        fallbackMeetingsMap: fallbackMeetingsMap,
      );
      final mList = resolved.meetings;
      if (mList != null) {
        totalPertemuan += mList.length;
        for (final m in mList) {
          if (m.isAttended) {
            totalHadir++;
          } else if (m.isAbsent) {
            totalAbsen++;
          } else {
            totalBelum++;
          }
        }
      }
    }

    final overallPct = totalPertemuan == 0
        ? 0
        : ((totalHadir / totalPertemuan) * 100).round().clamp(0, 100);
    final width = MediaQuery.sizeOf(context).width;
    final hPad = AppBreakpoints.horizontalPaddingFor(width);
    final isStandalone = Scaffold.maybeOf(context) == null;

    final summaryCard = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: context.isDarkMode
              ? const [Color(0xFF1A2D6B), Color(0xFF2845C7)]
              : const [Color(0xFF355CEB), Color(0xFF2845C7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: colors.accent.withValues(alpha: 0.22),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Ringkasan Kehadiran',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (resource.isLoading || _isPrefetchingMeetings)
                const Flexible(
                  child: Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: ThePamsStatusPill(
                      message: 'Menyegarkan...',
                      assetPath: ThePamsLottieAssets.refresh,
                      onDarkHeader: true,
                    ),
                  ),
                ),
              Text(
                '$overallPct%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            totalPertemuan == 0
                ? 'Menghitung total pertemuan semester ini...'
                : '$totalHadir dari $totalPertemuan pertemuan tercatat hadir',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.82),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: totalPertemuan == 0 ? 0.0 : overallPct / 100.0,
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.22),
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _SummaryDotStat(
                  color: const Color(0xFF4ADE80),
                  label: 'Hadir $totalHadir',
                ),
                _SummaryDotStat(
                  color: const Color(0xFFF87171),
                  label: 'Absen $totalAbsen',
                ),
                _SummaryDotStat(
                  color: const Color(0xFFFBBF24),
                  label: 'Belum $totalBelum',
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final activeSemesterName =
        provider.attendanceActiveSemester.data?.semesterName ?? '';

    final content = Column(
      children: [
        CampusCurvedHeader(
          title: 'Presensi dan Jadwal',
          subtitle: activeSemesterName.isNotEmpty
              ? 'Semester $activeSemesterName'
              : 'Presensi kehadiran kamu di semester saat ini',
          showBackButton: isStandalone,
        ),
        Expanded(
          child: AdaptiveContentFrame(
            child: ThePamsRefreshIndicator(
              color: colors.accent,
              onRefresh: () => _bootstrapAttendance(forceRefresh: true),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: resource.isLoading && courses.isEmpty
                    ? AttendanceLoadingSkeleton(
                        key: const ValueKey('attendance-skeleton'),
                        horizontalPadding: hPad,
                      )
                    : courses.isEmpty
                        ? ListView(
                            key: const ValueKey('attendance-empty'),
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 28),
                          children: [
                            summaryCard,
                            const SizedBox(height: 44),
                            Icon(
                              Icons.fact_check_outlined,
                              size: 52,
                              color: colors.textMuted,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              resource.error ??
                                  'Belum ada daftar presensi semester ini',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                ElevatedButton.icon(
                                  onPressed: () => reconnectPortal(
                                    context,
                                    () => _bootstrapAttendance(
                                      forceRefresh: true,
                                    ),
                                  ),
                                  icon: const Icon(Icons.login_rounded, size: 18),
                                  label: const Text('Login Satu UNPAM'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      _bootstrapAttendance(forceRefresh: true),
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Muat Ulang Presensi'),
                                ),
                              ],
                            ),
                          ],
                        )
                      : ListView(
                          key: const ValueKey('attendance-loaded'),
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 28),
                          children: [
                            summaryCard,
                            const SizedBox(height: 14),
                            AdaptiveResponsiveRows(
                              runSpacing: 12,
                              children: [
                                for (var idx = 0; idx < courses.length; idx++)
                                  Builder(
                                    builder: (_) {
                                      final course = courses[idx];
                                      final key =
                                          '${course.idKelas}_${course.idMataKuliah}';
                                      final isExpanded =
                                          _expandedCourseIds.contains(key);
                                      final mRes = provider.meetings(
                                        course.idKelas,
                                        course.idMataKuliah,
                                      );
                                      final resolved = _resolveMeetingsForCourse(
                                        course: course,
                                        provider: provider,
                                        mentari: mentari,
                                        usingMentariFallback:
                                            usingMentariFallback,
                                        fallbackMeetingsMap: fallbackMeetingsMap,
                                      );
                                      return ThePamsStaggeredEntry(
                                        key: ValueKey('att-course-$key'),
                                        index: idx,
                                        child: _AttendanceCourseAccordion(
                                          course: course,
                                          toneIndex: idx,
                                          isExpanded: isExpanded,
                                          meetings: resolved.meetings,
                                          isLoadingMeetings:
                                              usingMentariFallback
                                                  ? mentari.isLoadingSections
                                                  : mRes.isLoading,
                                          errorMeetings: resolved.error,
                                          onToggle: () =>
                                              _toggleCourseDetail(course),
                                          shortDateRange: _shortDateRange,
                                          formatJam: _formatJam,
                                        ),
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
              ),
            ),
          ),
        ),
      ],
    );

    if (isStandalone) {
      return LiquidGlassScaffold(body: content);
    }
    return content;
  }
}

class _SummaryDotStat extends StatelessWidget {
  final Color color;
  final String label;

  const _SummaryDotStat({required this.color, required this.label});


  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _AttendanceCourseAccordion extends StatelessWidget {
  final AttendanceCourseItem course;
  final int toneIndex;
  final bool isExpanded;
  final List<AttendanceMeetingItem>? meetings;
  final bool isLoadingMeetings;
  final String? errorMeetings;
  final VoidCallback onToggle;
  final String Function(AttendanceMeetingItem) shortDateRange;
  final String Function(String?) formatJam;

  const _AttendanceCourseAccordion({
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
    final Color barColor;
    if (total == 0) {
      barColor = colors.accent;
    } else if (ratio >= 0.75) {
      barColor = AppTheme.successGreen;
    } else if (ratio >= 0.50) {
      barColor = const Color(0xFFF59E0B);
    } else {
      barColor = AppTheme.dangerRed;
    }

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
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: tone.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.menu_book_rounded,
                          color: tone.accent,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              course.namaMataKuliah.toUpperCase(),
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tone.accent.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    course.idKelas,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: tone.accent,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.surfaceAlt,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${course.sks} SKS',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: colors.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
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
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: total == 0 ? 0.0 : ratio,
                            minHeight: 6,
                            backgroundColor: colors.surfaceAlt,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              barColor,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        total == 0
                            ? (isLoadingMeetings ? '...' : '0/0')
                            : '$attended/$total',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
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
      badgeBg = AppTheme.successGreen.withValues(alpha: 0.14);
      badgeFg = AppTheme.successGreen;
      badgeIcon = Icons.check_rounded;
      badgeText = 'HADIR';
    } else if (meeting.isAbsent) {
      badgeBg = AppTheme.dangerRed.withValues(alpha: 0.14);
      badgeFg = AppTheme.dangerRed;
      badgeIcon = Icons.cancel_outlined;
      badgeText = 'ALPA';
    } else {
      badgeBg = AppTheme.accentGold.withValues(alpha: 0.15);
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
