import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/feature_unavailable_dialog.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../theme/app_theme.dart';
import '../../data/my_unpam_session.dart';
import '../../domain/models/krs_model.dart';
import '../../domain/models/lecture_schedule_model.dart';
import '../providers/academic_portal_provider.dart';
import '../providers/finance_provider.dart';
import '../widgets/portal_state_views.dart';
import 'academic_documents_screen.dart';

class ExamCardScreen extends StatefulWidget {
  const ExamCardScreen({super.key});

  @override
  State<ExamCardScreen> createState() => _ExamCardScreenState();
}

class _ExamCardScreenState extends State<ExamCardScreen> {
  String _examType = 'UTS'; // 'UTS' atau 'UAS'

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final portal = context.read<AcademicPortalProvider>();
      if (!portal.biodata.hasData && !portal.biodata.isLoading) {
        portal.fetchBiodata();
      }
      if (!portal.krs.hasData && !portal.krs.isLoading) {
        portal.fetchKrs();
      }
      if (!portal.schedule.hasData && !portal.schedule.isLoading) {
        portal.fetchSchedule();
      }
      final finance = context.read<FinanceProvider>();
      if (finance.financeData == null && !finance.isLoading) {
        finance.fetchFinanceData();
      }
    });
  }

  Future<void> _refresh() {
    final portal = context.read<AcademicPortalProvider>();
    final finance = context.read<FinanceProvider>();
    return Future.wait([
      portal.fetchBiodata(forceRefresh: true),
      portal.fetchKrs(forceRefresh: true),
      portal.fetchSchedule(forceRefresh: true),
      finance.refresh(),
    ]);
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

  void _openOfficialPortalPrint() {
    FeatureUnavailableDialog.show(
      context,
      featureName: 'Cetak Kartu Ujian',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final portal = context.watch<AcademicPortalProvider>();
    final finance = context.watch<FinanceProvider>();
    final session = context.watch<MyUnpamSession>();

    final biodata =
        portal.biodata.data ?? session.buildFallbackBiodataFromJwt();
    final krsResource = portal.krs;
    final krs = krsResource.data;
    final scheduleList =
        portal.schedule.data?.jadwal ?? const <LectureScheduleItem>[];

    final studentName = biodata?.namaMahasiswa.trim().isNotEmpty == true
        ? biodata!.namaMahasiswa.trim().toUpperCase()
        : 'MAHASISWA UNPAM';
    final nim = biodata?.nim ?? '-';
    final prodi = biodata?.programStudi?.namaProdi ?? 'Program Studi';
    final fakultas =
        biodata?.programStudi?.fakultas?.namaFakultas ?? 'Universitas Pamulang';
    final kelas = (biodata?.idKelas?.trim().isNotEmpty == true)
        ? biodata!.idKelas!.trim()
        : (krs?.primaryClass ?? '-');
    final semesterName =
        krs?.semester?.namaSemesterRegistrasi ?? 'Semester Aktif';

    final financeData = finance.financeData;
    final totalBill = financeData?.totalUnpaidAmount ?? 0;
    final isFinanceClear = financeData != null && totalBill <= 0;

    return PortalPageScaffold(
      title: 'Kartu Ujian',
      subtitle: '$semesterName • Peserta $_examType',
      isLoading: krsResource.isLoading && !krsResource.hasData,
      onRefresh: _refresh,
      body: Builder(
        builder: (context) {
          if (krs == null && krsResource.isLoading) {
            return const PortalLoadingView(
              message: 'Memuat data Kartu Ujian...',
            );
          }

          if (krs == null && krsResource.error != null) {
            return PortalErrorView(
              icon: Icons.badge_rounded,
              title: 'Gagal Memuat Kartu Ujian',
              message: krsResource.error,
              onRetry: _refresh,
            );
          }

          final courses = krs?.courses ?? const <KrsCourseItem>[];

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
                    _buildExamTypeSelector(colors),
                    const SizedBox(height: 14),
                    _buildExamCardHero(
                      examType: _examType,
                      studentName: studentName,
                      nim: nim,
                      prodi: prodi,
                      fakultas: fakultas,
                      kelas: kelas,
                      semesterName: semesterName,
                      courseCount: courses.length,
                      totalSks: krs?.totalSks ?? 0,
                      hasFinanceData: financeData != null,
                      isFinanceClear: isFinanceClear,
                      photoBytes: portal.studentPhotoBytes,
                    ),
                    const SizedBox(height: 14),
                    _buildActionButtons(colors),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Mata Kuliah Peserta $_examType',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          '${courses.length} Mata Kuliah',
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
              if (courses.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.badge_outlined,
                            size: 48,
                            color: colors.textMuted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Belum Ada Mata Kuliah Ujian',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Daftar mata kuliah ujian akan muncul otomatis setelah KRS semester aktif terdaftar.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.builder(
                    itemCount: courses.length,
                    itemBuilder: (context, index) {
                      final course = courses[index];
                      final sched = _findScheduleMatch(course, scheduleList);
                      return _buildExamCourseCard(
                        index: index + 1,
                        course: course,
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

  Widget _buildExamTypeSelector(AppColorTokens colors) {
    return Row(
      children: [
        Expanded(
          child: _ExamTypeButton(
            label: 'Kartu UTS',
            subtitle: 'Ujian Tengah Semester',
            selected: _examType == 'UTS',
            colors: colors,
            onTap: () => setState(() => _examType = 'UTS'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ExamTypeButton(
            label: 'Kartu UAS',
            subtitle: 'Ujian Akhir Semester',
            selected: _examType == 'UAS',
            colors: colors,
            onTap: () => setState(() => _examType = 'UAS'),
          ),
        ),
      ],
    );
  }

  Widget _buildExamCardHero({
    required String examType,
    required String studentName,
    required String nim,
    required String prodi,
    required String fakultas,
    required String kelas,
    required String semesterName,
    required int courseCount,
    required int totalSks,
    required bool hasFinanceData,
    required bool isFinanceClear,
    Uint8List? photoBytes,
  }) {
    final badgeColor = hasFinanceData
        ? (isFinanceClear ? AppTheme.successGreen : AppTheme.accentGold)
        : Colors.white;
    final badgeText = !hasFinanceData
        ? 'Peserta Aktif'
        : (isFinanceClear ? 'Keuangan Lunas' : 'Cek Tagihan SPP');

    final isDark = context.isDarkMode;
    final heroGradient = isDark
        ? (examType == 'UTS'
            ? const [Color(0xFF1A2D6B), Color(0xFF2845C7)]
            : const [Color(0xFF1E296B), Color(0xFF3730A3)])
        : (examType == 'UTS'
            ? const [Color(0xFF355CEB), Color(0xFF2845C7)]
            : const [Color(0xFF4338CA), Color(0xFF355CEB)]);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: heroGradient,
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
                  Icons.badge_rounded,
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
                      'Kartu Peserta $examType',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.82),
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
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.6)),
                ),
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (photoBytes != null && photoBytes.isNotEmpty) ...[
                Container(
                  width: 50,
                  height: 64,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.7),
                      width: 1.5,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.memory(
                    photoBytes,
                    fit: BoxFit.cover,
                    alignment: Alignment.topCenter,
                    gaplessPlayback: true,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      studentName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'NIM $nim • Kelas $kelas',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$prodi — $fakultas',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildHeroStat('Ujian', examType),
                Container(
                  width: 1,
                  height: 24,
                  color: Colors.white.withValues(alpha: 0.2),
                ),
                _buildHeroStat('Mata Kuliah', '$courseCount MK'),
                Container(
                  width: 1,
                  height: 24,
                  color: Colors.white.withValues(alpha: 0.2),
                ),
                _buildHeroStat('Total SKS', '$totalSks SKS'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroStat(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.8),
            fontSize: 10.5,
          ),
        ),
      ],
    );
  }

  Widget _buildActionButtons(AppColorTokens colors) {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.accent,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _openOfficialPortalPrint,
            icon: const Icon(Icons.print_rounded, size: 18),
            label: const Text(
              'Cetak di My UNPAM',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.textPrimary,
              side: BorderSide(color: colors.border),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const AcademicDocumentsScreen(),
                ),
              );
            },
            icon: const Icon(Icons.folder_shared_rounded, size: 18),
            label: const Text(
              'Surat & Dokumen',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildExamCourseCard({
    required int index,
    required KrsCourseItem course,
    required LectureScheduleItem? schedule,
    required AppColorTokens colors,
  }) {
    final lecturer = (course.namaDosenPengampu?.trim().isNotEmpty == true)
        ? course.namaDosenPengampu!.trim()
        : (schedule != null && schedule.lecturerDisplayName.trim().isNotEmpty
            ? schedule.lecturerDisplayName.trim()
            : null);

    return LiquidGlassSurface(
      borderRadius: 16,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.accentMuted,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$index',
              style: TextStyle(
                fontSize: 13.5,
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
                  course.namaMataKuliah,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${course.idMataKuliah} • ${course.sks} SKS • Kelas ${course.idKelas}',
                  style: TextStyle(fontSize: 11.5, color: colors.textMuted),
                ),
                if (lecturer != null) ...[
                  const SizedBox(height: 5),
                  Text(
                    lecturer,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: colors.textMuted),
                  ),
                ],
                if (schedule != null) ...[
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(
                        schedule.isOnline
                            ? Icons.laptop_mac_rounded
                            : Icons.location_on_outlined,
                        size: 13,
                        color: colors.accent,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          schedule.isOnline
                              ? 'Daring (Online) • ${schedule.dayName}, ${schedule.timeRange}'
                              : '${schedule.locationRoom} • ${schedule.dayName}, ${schedule.timeRange}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: colors.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExamTypeButton extends StatelessWidget {
  final String label;
  final String subtitle;
  final bool selected;
  final AppColorTokens colors;
  final VoidCallback onTap;

  const _ExamTypeButton({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? colors.accent : colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? colors.accent : colors.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : colors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: selected
                    ? Colors.white.withValues(alpha: 0.85)
                    : colors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
