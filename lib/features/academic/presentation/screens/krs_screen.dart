import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../theme/app_theme.dart';
import '../../data/portal_ai_text.dart';
import '../../domain/models/finance_model.dart';
import '../../domain/models/krs_model.dart';
import '../../domain/models/lecture_schedule_model.dart';
import '../providers/academic_portal_provider.dart';
import '../widgets/portal_ai_assist.dart';
import '../widgets/portal_state_views.dart';

class KrsScreen extends StatefulWidget {
  const KrsScreen({super.key});

  @override
  State<KrsScreen> createState() => _KrsScreenState();
}

class _KrsScreenState extends State<KrsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = context.read<AcademicPortalProvider>();
      if (!p.krs.hasData) p.fetchKrs();
      if (!p.schedule.hasData && !p.schedule.isLoading) p.fetchSchedule();
      if ((p.semesters.data ?? const []).isEmpty && !p.semesters.isLoading) {
        p.fetchSemesters();
      }
      if (!p.grades.hasData && !p.grades.isLoading) p.fetchGrades();
    });
  }

  Future<void> _refresh() {
    final p = context.read<AcademicPortalProvider>();
    return Future.wait([
      p.fetchKrs(semesterId: p.selectedKrsSemesterId, forceRefresh: true),
      p.fetchSchedule(forceRefresh: true),
      p.fetchSemesters(forceRefresh: true),
    ]);
  }

  String _activeSemesterId(
    AcademicPortalProvider provider,
    KrsResponse? krs,
    List<SemesterItem> options,
  ) {
    final selected = provider.selectedKrsSemesterId?.trim();
    if (selected != null && selected.isNotEmpty) return selected;
    final krsSem = krs?.semester?.idSemesterRegistrasi.trim();
    if (krsSem != null && krsSem.isNotEmpty) return krsSem;
    if (options.isNotEmpty) return options.first.idSemesterRegistrasi;
    return '';
  }

  LectureScheduleItem? _findScheduleMatch(
    KrsCourseItem course,
    List<LectureScheduleItem> jadwal,
  ) {
    final code = course.idMataKuliah.trim().toUpperCase();
    if (code.isEmpty) return null;
    for (final j in jadwal) {
      if (j.idMataKuliah.trim().toUpperCase() == code) return j;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final provider = context.watch<AcademicPortalProvider>();
    final krsResource = provider.krs;
    final krs = krsResource.data;
    final semesterOptions = provider.availableKhsSemesters;
    final activeSemId = _activeSemesterId(provider, krs, semesterOptions);
    final scheduleList = provider.schedule.data?.jadwal ?? const <LectureScheduleItem>[];
    final isShowingActiveSemester = provider.selectedKrsSemesterId == null;

    return PortalPageScaffold(
      title: 'Rencana Studi',
      subtitle: krs?.semester?.namaSemesterRegistrasi ??
          'Kartu Rencana Studi Semester Aktif',
      isLoading: krsResource.isLoading && !krsResource.hasData,
      onRefresh: _refresh,
      extraActions: [
        IconButton(
          tooltip: 'Unduh PDF KRS',
          onPressed: () => downloadAndOpenPortalPdf(
            context,
            download: () => provider.downloadKrsPdf(
              semesterId: activeSemId.isNotEmpty ? activeSemId : null,
            ),
            label: 'KRS',
          ),
          icon: const Icon(
            Icons.picture_as_pdf_rounded,
            color: Colors.white,
            size: 21,
          ),
        ),
      ],
      aiContext: PortalAiContext(
        pageTitle: 'KRS',
        label: 'Kartu Rencana Studi',
        buildPageText: () => PortalAiText.krs(krs),
      ),
      body: Builder(
        builder: (context) {
          if (krs == null) {
            if (krsResource.isLoading) {
              return const PortalLoadingView(
                message: 'Memuat Kartu Rencana Studi...',
              );
            }
            return PortalErrorView(
              icon: Icons.receipt_long_rounded,
              title: 'Gagal Memuat KRS',
              message: krsResource.error,
              onRetry: _refresh,
            );
          }

          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                sliver: SliverList(
                  delegate: SliverChildListDelegate.fixed([
                    if (krsResource.error != null)
                      PortalSyncBanner(
                        message: krsResource.error!,
                        onRetry: _refresh,
                      ),
                    if (semesterOptions.length > 1) ...[
                      _buildSemesterSelector(
                        colors: colors,
                        options: semesterOptions,
                        selectedId: activeSemId,
                        isLoading: krsResource.isLoading,
                        onSelect: (id) => provider.selectKrsSemester(id),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (krsResource.isLoading) ...[
                      const LinearProgressIndicator(minHeight: 2.5),
                      const SizedBox(height: 12),
                    ],
                    _buildHeaderCard(krs),
                    if (krs.isFromTranscriptFallback) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: colors.accentMuted,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.history_rounded,
                              size: 16,
                              color: colors.accent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Menampilkan riwayat mata kuliah yang dikontrak pada semester ini dari arsip akademik My UNPAM.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: colors.accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Mata Kuliah Dikontrak',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          '${krs.courses.length} Mata Kuliah',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colors.textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ]),
                ),
              ),
              if (krs.courses.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildEmptyCourses(colors),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.builder(
                    itemCount: krs.courses.length,
                    itemBuilder: (context, index) {
                      final course = krs.courses[index];
                      final sched = isShowingActiveSemester
                          ? _findScheduleMatch(course, scheduleList)
                          : null;
                      return _buildCourseCard(
                        course,
                        schedule: sched,
                        colors: colors,
                      );
                    },
                  ),
                ),
              const SliverToBoxAdapter(
                child: SizedBox(height: 32),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSemesterSelector({
    required AppColorTokens colors,
    required List<SemesterItem> options,
    required String selectedId,
    required bool isLoading,
    required ValueChanged<String> onSelect,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pilih Semester',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: colors.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: options.map((sem) {
              final isSelected = sem.idSemesterRegistrasi == selectedId;
              final label = sem.isActive
                  ? '${sem.displayName} (Aktif)'
                  : sem.displayName;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(label),
                  selected: isSelected,
                  onSelected: isLoading
                      ? null
                      : (selected) {
                          if (selected && !isSelected) {
                            onSelect(sem.idSemesterRegistrasi);
                          }
                        },
                  selectedColor: colors.accent,
                  backgroundColor: colors.surface,
                  side: BorderSide(
                    color: isSelected ? colors.accent : colors.border,
                  ),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? Colors.white : colors.textPrimary,
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyCourses(AppColorTokens colors) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppTheme.accentGold.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.receipt_long_rounded,
                size: 48,
                color: AppTheme.accentGold,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Belum Ada KRS',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Data rencana studi untuk semester ini belum tersedia.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCard(KrsResponse krs) {
    final isDark = context.isDarkMode;
    final semesterName = krs.semester?.namaSemesterRegistrasi ?? 'Semester Aktif';
    final totalSks = krs.totalSks;
    final courseCount = krs.courses.length;
    final primaryClass = krs.primaryClass;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF1A2D6B), Color(0xFF2845C7)]
              : const [Color(0xFF355CEB), Color(0xFF2845C7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF355CEB).withValues(alpha: 0.22),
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
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.receipt_long_rounded,
                  color: Colors.white,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ringkasan Rencana Studi',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.80),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      semesterName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatColumn('SKS Dikontrak', '$totalSks SKS'),
                Container(
                  width: 1,
                  height: 28,
                  color: Colors.white.withValues(alpha: 0.2),
                ),
                _buildStatColumn('Mata Kuliah', '$courseCount MK'),
                Container(
                  width: 1,
                  height: 28,
                  color: Colors.white.withValues(alpha: 0.2),
                ),
                _buildStatColumn('Kelas', primaryClass),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatColumn(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _buildCourseCard(
    KrsCourseItem course, {
    required LectureScheduleItem? schedule,
    required AppColorTokens colors,
  }) {
    final lecturer = (course.namaDosenPengampu?.trim().isNotEmpty == true)
        ? course.namaDosenPengampu!.trim()
        : (schedule != null && schedule.lecturerDisplayName.trim().isNotEmpty
            ? schedule.lecturerDisplayName.trim()
            : null);

    return LiquidGlassSurface(
      borderRadius: 18,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  course.namaMataKuliah,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.accentMuted,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${course.sks} SKS',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colors.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (course.idKelas.isNotEmpty)
                _buildTag(
                  Icons.meeting_room_outlined,
                  'Kelas ${course.idKelas}',
                  colors,
                ),
              if (course.idMataKuliah.isNotEmpty)
                _buildTag(Icons.code_rounded, course.idMataKuliah, colors),
              if (schedule != null)
                _buildTag(
                  schedule.isOnline
                      ? Icons.laptop_mac_rounded
                      : Icons.location_on_outlined,
                  schedule.isOnline
                      ? 'Daring (Online)'
                      : schedule.locationRoom,
                  colors,
                ),
              if (course.namaKurikulum != null &&
                  course.namaKurikulum!.isNotEmpty)
                _buildTag(
                  Icons.bookmark_border_rounded,
                  course.namaKurikulum!,
                  colors,
                ),
            ],
          ),
          if (lecturer != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  Icons.person_outline_rounded,
                  size: 15,
                  color: colors.textMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    lecturer,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (schedule != null &&
              (schedule.dayName.isNotEmpty ||
                  schedule.timeRange.isNotEmpty)) ...[
            const SizedBox(height: 5),
            Row(
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 14,
                  color: colors.textMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${schedule.dayName}, ${schedule.timeRange}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: colors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTag(IconData icon, String text, AppColorTokens colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: colors.textMuted),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(fontSize: 11, color: colors.textMuted),
          ),
        ],
      ),
    );
  }
}
