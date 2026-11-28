import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../theme/app_theme.dart';
import '../../data/portal_ai_text.dart';
import '../../domain/models/finance_model.dart';
import '../../domain/models/khs_model.dart';
import '../providers/academic_portal_provider.dart';
import '../widgets/portal_ai_assist.dart';
import '../widgets/portal_state_views.dart';
import 'academic_grades_screen.dart';

class KhsScreen extends StatefulWidget {
  const KhsScreen({super.key});

  @override
  State<KhsScreen> createState() => _KhsScreenState();
}

class _KhsScreenState extends State<KhsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = context.read<AcademicPortalProvider>();
      if (!p.khs.hasData) p.fetchKhs();
      if ((p.semesters.data ?? const []).isEmpty && !p.semesters.isLoading) {
        p.fetchSemesters();
      }
      if (!p.grades.hasData && !p.grades.isLoading) {
        p.fetchGrades();
      }
    });
  }

  Future<void> _refresh() {
    final p = context.read<AcademicPortalProvider>();
    return Future.wait([
      p.fetchKhs(semesterId: p.selectedKhsSemesterId, forceRefresh: true),
      p.fetchSemesters(forceRefresh: true),
    ]);
  }

  Color _getGradeColor(String grade) {
    final g = grade.trim().toUpperCase();
    if (g.startsWith('A')) return AppTheme.successGreen;
    if (g.startsWith('B')) return AppTheme.primaryLight;
    if (g.startsWith('C')) return AppTheme.accentGold;
    if (g.startsWith('D') || g.startsWith('E')) return AppTheme.dangerRed;
    return AppTheme.textMuted;
  }

  String _activeSemesterId(
    AcademicPortalProvider provider,
    KhsResponse? khs,
    List<SemesterItem> options,
  ) {
    final selected = provider.selectedKhsSemesterId?.trim();
    if (selected != null && selected.isNotEmpty) return selected;
    final khsSem = khs?.semester?.idSemesterRegistrasi.trim();
    if (khsSem != null && khsSem.isNotEmpty) return khsSem;
    if (options.isNotEmpty) return options.first.idSemesterRegistrasi;
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final provider = context.watch<AcademicPortalProvider>();
    final khsResource = provider.khs;
    final khs = khsResource.data;
    final semesterOptions = provider.availableKhsSemesters;
    final activeSemId = _activeSemesterId(provider, khs, semesterOptions);

    return PortalPageScaffold(
      title: 'Hasil Studi',
      subtitle: khs?.semester?.namaSemesterRegistrasi ??
          'Kartu Hasil Studi Semester',
      isLoading: khsResource.isLoading && !khsResource.hasData,
      onRefresh: _refresh,
      aiContext: PortalAiContext(
        pageTitle: 'KHS',
        label: 'Kartu Hasil Studi',
        buildPageText: () => PortalAiText.khs(khs),
      ),
      body: Builder(
        builder: (context) {
          if (khs == null) {
            if (khsResource.isLoading) {
              return const PortalLoadingView(
                message: 'Memuat Kartu Hasil Studi...',
              );
            }
            return PortalErrorView(
              icon: Icons.grade_rounded,
              title: 'Gagal Memuat KHS',
              message: khsResource.error,
              onRetry: _refresh,
            );
          }

          final previousSemester = semesterOptions
              .where((s) => s.idSemesterRegistrasi != activeSemId)
              .firstOrNull;

          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                sliver: SliverList(
                  delegate: SliverChildListDelegate.fixed([
                    if (khsResource.error != null)
                      PortalSyncBanner(
                        message: khsResource.error!,
                        onRetry: _refresh,
                      ),
                    if (semesterOptions.length > 1) ...[
                      _buildSemesterSelector(
                        colors: colors,
                        options: semesterOptions,
                        selectedId: activeSemId,
                        isLoading: khsResource.isLoading,
                        onSelect: (id) => provider.selectKhsSemester(id),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (khsResource.isLoading) ...[
                      const LinearProgressIndicator(minHeight: 2.5),
                      const SizedBox(height: 12),
                    ],
                    _buildHeaderCard(khs),
                    if (!khs.hasPublishedGrades && khs.courses.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _buildUnpublishedBanner(
                        colors: colors,
                        semesterName:
                            khs.semester?.namaSemesterRegistrasi ??
                            'Semester Aktif',
                        previousSemester: previousSemester,
                        onSwitchPrevious: previousSemester == null
                            ? null
                            : () => provider.selectKhsSemester(
                                  previousSemester.idSemesterRegistrasi,
                                ),
                      ),
                    ],
                    if (khs.isFromTranscriptFallback) ...[
                      const SizedBox(height: 12),
                      _buildTranscriptSourceNote(colors),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Daftar Hasil Studi',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          '${khs.courses.length} Mata Kuliah',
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
              if (khs.courses.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildEmptyCourses(colors),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.builder(
                    itemCount: khs.courses.length,
                    itemBuilder: (context, index) => _buildKhsCard(
                      khs.courses[index],
                      colors: colors,
                      isFromTranscript: khs.isFromTranscriptFallback,
                    ),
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

  Widget _buildUnpublishedBanner({
    required AppColorTokens colors,
    required String semesterName,
    required SemesterItem? previousSemester,
    required VoidCallback? onSwitchPrevious,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.accentGold.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.accentGold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 20,
                color: AppTheme.accentGold,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Nilai untuk $semesterName belum dipublikasikan oleh dosen di My UNPAM. Anda dapat memilih semester sebelumnya atau melihat seluruh riwayat nilai di Transkrip.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (previousSemester != null && onSwitchPrevious != null)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 36),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: onSwitchPrevious,
                  icon: const Icon(Icons.history_rounded, size: 16),
                  label: Text(
                    'Lihat ${previousSemester.displayName}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.textPrimary,
                  side: BorderSide(color: colors.border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 36),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AcademicGradesScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.assessment_rounded, size: 16),
                label: const Text(
                  'Buka Transkrip Nilai',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTranscriptSourceNote(AppColorTokens colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: colors.accentMuted,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.sync_alt_rounded, size: 16, color: colors.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Menampilkan nilai resmi semester ini dari Transkrip Akademik My UNPAM.',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: colors.accent,
              ),
            ),
          ),
        ],
      ),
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
                Icons.grade_rounded,
                size: 48,
                color: AppTheme.accentGold,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Belum Ada Nilai KHS',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Data Kartu Hasil Studi untuk semester ini belum tersedia.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCard(KhsResponse khs) {
    final isDark = context.isDarkMode;
    final semesterName = khs.semester?.namaSemesterRegistrasi ?? 'Semester Aktif';
    final hasGrades = khs.hasPublishedGrades;
    final effectiveIps = khs.effectiveIps;
    final ipsText =
        (hasGrades && effectiveIps != null) ? effectiveIps.toStringAsFixed(2) : '—';
    final totalSks = khs.totalSks;
    final sksLulusText = hasGrades
        ? '${khs.mutu?.sksLulus ?? totalSks} SKS'
        : 'Belum Terbit';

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
                  Icons.bar_chart_rounded,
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
                      'Ringkasan Hasil Studi',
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    ipsText,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    hasGrades ? 'IPS Semester' : 'Belum Terbit',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.82),
                      fontSize: 11,
                    ),
                  ),
                ],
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
                _buildStatColumn('SKS Diambil', '$totalSks SKS'),
                Container(
                  width: 1,
                  height: 28,
                  color: Colors.white.withValues(alpha: 0.2),
                ),
                _buildStatColumn('Status Nilai', sksLulusText),
                Container(
                  width: 1,
                  height: 28,
                  color: Colors.white.withValues(alpha: 0.2),
                ),
                _buildStatColumn('Total Mutu', khs.displayTotalMutu),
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

  Widget _buildKhsCard(
    KhsCourseItem item, {
    required AppColorTokens colors,
    required bool isFromTranscript,
  }) {
    final gradeColor = _getGradeColor(item.grade);
    final gradeDisplay = item.hasGrade ? item.grade : '—';

    return LiquidGlassSurface(
      borderRadius: 18,
      margin: const EdgeInsets.only(bottom: 12),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: gradeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: gradeColor.withValues(alpha: 0.3)),
            ),
            alignment: Alignment.center,
            child: Text(
              gradeDisplay,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: gradeColor,
              ),
            ),
          ),
          title: Text(
            item.namaMataKuliah,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: colors.textPrimary,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 2,
              children: [
                Text(
                  '${item.sksCount} SKS',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
                if (item.kelas.isNotEmpty)
                  Text(
                    '• Kelas ${item.kelas}',
                    style: TextStyle(fontSize: 12, color: colors.textMuted),
                  ),
                Text(
                  item.hasGrade
                      ? '• Mutu ${item.displayMutu}'
                      : '• Belum dinilai',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight:
                        item.hasGrade ? FontWeight.w600 : FontWeight.w500,
                    color: item.hasGrade ? colors.textPrimary : colors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.border),
                ),
                child: item.hasComponentScores
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Rincian Komponen Nilai',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _buildScoreBadge(
                                'Absen',
                                item.nilaiAbsen ?? '—',
                                colors,
                              ),
                              _buildScoreBadge(
                                'Tugas',
                                item.nilaiTugas ?? '—',
                                colors,
                              ),
                              _buildScoreBadge(
                                'Quiz',
                                item.nilaiQuiz ?? '—',
                                colors,
                              ),
                              _buildScoreBadge(
                                'UTS',
                                item.nilaiUts ?? '—',
                                colors,
                              ),
                              _buildScoreBadge(
                                'UAS',
                                item.nilaiUas ?? '—',
                                colors,
                              ),
                            ],
                          ),
                          if (item.aktifitasPartisipatif != null ||
                              item.hasilProyek != null) ...[
                            const SizedBox(height: 8),
                            Divider(height: 12, color: colors.border),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                if (item.aktifitasPartisipatif != null)
                                  _buildScoreBadge(
                                    'Partisipatif',
                                    item.aktifitasPartisipatif!,
                                    colors,
                                  ),
                                if (item.hasilProyek != null)
                                  _buildScoreBadge(
                                    'Proyek',
                                    item.hasilProyek!,
                                    colors,
                                  ),
                              ],
                            ),
                          ],
                        ],
                      )
                    : Text(
                        isFromTranscript
                            ? 'Nilai akhir berasal dari Transkrip Akademik (bobot ${item.ambilMutu ?? '-'}, total mutu ${item.displayMutu}).'
                            : 'Rincian komponen nilai (Absen, Tugas, Quiz, UTS, UAS) belum diinput dosen.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: colors.textMuted,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScoreBadge(
    String label,
    String value,
    AppColorTokens colors,
  ) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(fontSize: 10.5, color: colors.textMuted),
        ),
      ],
    );
  }
}
