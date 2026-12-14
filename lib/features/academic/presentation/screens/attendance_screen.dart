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
import '../widgets/attendance_course_accordion.dart';
import '../widgets/attendance_skeletons.dart';
import '../widgets/portal_state_views.dart';

export '../widgets/attendance_skeletons.dart';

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

    final summaryTone = PastelCardTone.of(context, 2);
    final summaryCard = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: summaryTone.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Ringkasan Kehadiran',
                  style: TextStyle(
                    color: colors.textPrimary,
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
                    ),
                  ),
                ),
              Text(
                '$overallPct%',
                style: TextStyle(
                  color: summaryTone.accent,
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
              color: colors.textMuted,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: totalPertemuan == 0 ? 0.0 : overallPct / 100.0,
              minHeight: 6,
              backgroundColor: Color.lerp(
                summaryTone.background,
                summaryTone.accent,
                0.16,
              )!,
              valueColor: AlwaysStoppedAnimation<Color>(summaryTone.accent),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Hadir $totalHadir • Absen $totalAbsen • Belum $totalBelum',
            style: TextStyle(
              color: colors.textMuted,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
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
          title: 'Presensi Kuliah',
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
                                        child: AttendanceCourseAccordion(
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

