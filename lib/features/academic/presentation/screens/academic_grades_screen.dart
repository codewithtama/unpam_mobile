import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../theme/app_theme.dart';
import '../../data/portal_ai_text.dart';
import '../../domain/models/academic_grades_model.dart';
import '../providers/academic_portal_provider.dart';
import '../widgets/gpa_chart_card.dart';
import '../widgets/portal_ai_assist.dart';
import '../widgets/portal_state_views.dart';

class AcademicGradesScreen extends StatefulWidget {
  const AcademicGradesScreen({super.key});

  @override
  State<AcademicGradesScreen> createState() => _AcademicGradesScreenState();
}

class _AcademicGradesScreenState extends State<AcademicGradesScreen> {
  int _selectedSemesterFilter = 0;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<AcademicPortalProvider>();
      if (!provider.grades.hasData) {
        provider.fetchGrades();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Color _getGradeColor(String grade, AppColorTokens colors) {
    final g = grade.toUpperCase().trim();
    if (g.startsWith('A')) return AppTheme.successGreen;
    if (g.startsWith('B')) return colors.accent;
    if (g.startsWith('C')) return AppTheme.accentGold;
    if (g.startsWith('D') || g.startsWith('E')) return AppTheme.dangerRed;
    return colors.textMuted;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AcademicPortalProvider>();
    final resource = provider.grades;

    return PortalPageScaffold(
      title: 'Rangkuman Nilai',
      subtitle: 'Transkrip akademik & perkembangan IPK',
      isLoading: resource.isLoading,
      onRefresh: () => provider.fetchGrades(forceRefresh: true),
      extraActions: [
        IconButton(
          tooltip: 'Unduh PDF Rangkuman Nilai',
          onPressed: () => downloadAndOpenPortalPdf(
            context,
            download: provider.downloadTranscriptPdf,
            label: 'Rangkuman Nilai',
          ),
          icon: const Icon(Icons.picture_as_pdf_rounded),
        ),
      ],
      body: _buildBody(context, provider, resource),
      aiContext: PortalAiContext(
        pageTitle: 'Rangkuman Nilai',
        label: 'Nilai',
        buildPageText: () => PortalAiText.grades(provider.grades.data),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AcademicPortalProvider provider,
    PortalResource<AcademicGradesResponse> resource,
  ) {
    final colors = context.appColors;
    final data = resource.data;
    Future<void> retry() => provider.fetchGrades(forceRefresh: true);

    if (data == null) {
      if (resource.isLoading) {
        return const PortalLoadingView(message: 'Memuat transkrip nilai...');
      }
      return PortalErrorView(
        icon: Icons.assignment_late_rounded,
        title: 'Gagal Memuat Nilai',
        message: resource.error,
        onRetry: retry,
      );
    }

    final grouped = data.groupedBySemester;
    final availableSemesters = grouped.keys.toList()..sort();

    List<CourseGradeItem> displayCourses = [];
    if (_selectedSemesterFilter == 0) {
      displayCourses = data.rangkuman;
    } else {
      displayCourses = grouped[_selectedSemesterFilter] ?? [];
    }

    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase().trim();
      displayCourses = displayCourses.where((c) {
        return c.snama.toLowerCase().contains(q) ||
            c.idmtk.toLowerCase().contains(q) ||
            c.fgrade.toLowerCase().contains(q);
      }).toList();
    }

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverList(
            delegate: SliverChildListDelegate.fixed([
              if (resource.error != null)
                PortalSyncBanner(message: resource.error!, onRetry: retry),
              _buildHeroGpaCard(context, data),
              const SizedBox(height: 14),
              GpaChartCard(
                grades: data,
                isLoading: resource.isLoading,
                errorMessage: resource.error,
                onRefresh: retry,
              ),
              const SizedBox(height: 16),
              _buildSearchField(colors),
              const SizedBox(height: 12),
              _buildSemesterFilterChips(availableSemesters, colors),
              const SizedBox(height: 16),
              if (_selectedSemesterFilter > 0)
                _buildSemesterPerformanceCard(
                  data,
                  _selectedSemesterFilter,
                  colors,
                ),
              _buildCourseListHeader(displayCourses.length, colors),
              const SizedBox(height: 10),
              if (displayCourses.isEmpty) _buildEmptyResults(colors),
            ]),
          ),
        ),
        if (displayCourses.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.builder(
              itemCount: displayCourses.length,
              itemBuilder: (context, index) =>
                  _buildCourseCard(displayCourses[index], colors),
            ),
          ),
        const SliverToBoxAdapter(
          child: SizedBox(height: 28),
        ),
      ],
    );
  }

  Widget _buildHeroGpaCard(BuildContext context, AcademicGradesResponse data) {
    final isDark = context.isDarkMode;
    final sksLulus = data.mutu?.totalSksPassed ?? 0;
    final sksAmbil = data.mutu?.totalSksTaken ?? 0;
    final totalMutu = data.mutu?.totalMutuPassed ?? 0.0;

    return Container(
      padding: const EdgeInsets.all(20),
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
            color: AppTheme.primaryBlue.withValues(alpha: isDark ? 0.28 : 0.24),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Indeks Prestasi Kumulatif',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        data.ipk,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '/ 4.00',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.stars_rounded,
                  size: 34,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildGpaMetric('SKS Lulus', '$sksLulus SKS'),
                Container(
                  height: 22,
                  width: 1,
                  color: Colors.white.withValues(alpha: 0.2),
                ),
                _buildGpaMetric('SKS Diambil', '$sksAmbil SKS'),
                Container(
                  height: 22,
                  width: 1,
                  color: Colors.white.withValues(alpha: 0.2),
                ),
                _buildGpaMetric('Total Mutu', totalMutu.toStringAsFixed(2)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.16),
                foregroundColor: Colors.white,
              ),
              onPressed: () => downloadAndOpenPortalPdf(
                context,
                download: context
                    .read<AcademicPortalProvider>()
                    .downloadTranscriptPdf,
                label: 'PDF Rangkuman Nilai',
              ),
              icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
              label: const Text(
                'Unduh PDF Rangkuman Nilai',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGpaMetric(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.78),
            fontSize: 10.5,
          ),
        ),
      ],
    );
  }

  Widget _buildSearchField(AppColorTokens colors) {
    return LiquidGlassSurface(
      borderRadius: 16,
      child: TextField(
        controller: _searchController,
        style: TextStyle(color: colors.textPrimary, fontSize: 13.5),
        onChanged: (val) => setState(() => _searchQuery = val),
        decoration: InputDecoration(
          hintText: 'Cari mata kuliah atau kode...',
          hintStyle: TextStyle(fontSize: 13, color: colors.textMuted),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 20,
            color: colors.textMuted,
          ),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: Icon(
                    Icons.clear_rounded,
                    size: 18,
                    color: colors.textMuted,
                  ),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildSemesterFilterChips(
    List<int> semesters,
    AppColorTokens colors,
  ) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('Semua Semester'),
            selected: _selectedSemesterFilter == 0,
            onSelected: (selected) {
              if (selected) setState(() => _selectedSemesterFilter = 0);
            },
            selectedColor: colors.accent,
            backgroundColor: colors.surface,
            side: BorderSide(
              color: _selectedSemesterFilter == 0
                  ? colors.accent
                  : colors.border,
            ),
            labelStyle: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _selectedSemesterFilter == 0
                  ? Colors.white
                  : colors.textPrimary,
            ),
          ),
          const SizedBox(width: 8),
          ...semesters.map((s) {
            final isSelected = _selectedSemesterFilter == s;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text('Semester $s'),
                selected: isSelected,
                onSelected: (selected) {
                  if (selected) setState(() => _selectedSemesterFilter = s);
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
          }),
        ],
      ),
    );
  }

  Widget _buildSemesterPerformanceCard(
    AcademicGradesResponse data,
    int semesterNum,
    AppColorTokens colors,
  ) {
    final ips = data.calculateSemesterGpa(semesterNum);
    final sks = data.calculateSemesterSks(semesterNum);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.accentMuted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                Icon(Icons.analytics_rounded, size: 20, color: colors.accent),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'IPS Semester $semesterNum',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              Text(
                ips.toStringAsFixed(2),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: colors.accent,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$sks SKS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: colors.accent,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCourseListHeader(int count, AppColorTokens colors) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Daftar Nilai ($count Mata Kuliah)',
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            color: colors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildCourseCard(CourseGradeItem course, AppColorTokens colors) {
    final gradeColor = _getGradeColor(course.fgrade, colors);
    final tone = PastelCardTone.of(context, course.hashCode.abs());

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: gradeColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: gradeColor.withValues(alpha: 0.3)),
            ),
            child: Center(
              child: Text(
                course.fgrade,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: gradeColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.snama,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      course.idmtk,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontFamily: 'monospace',
                        color: colors.textMuted,
                      ),
                    ),
                    Text(
                      'Sem ${course.isemester}',
                      style: TextStyle(fontSize: 11.5, color: colors.textMuted),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.accentMuted,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${course.sks} SKS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colors.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Mutu: ${course.ambilMutu}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Bobot: ${course.imutu}',
                style: TextStyle(
                  fontSize: 11,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyResults(AppColorTokens colors) {
    return LiquidGlassSurface(
      borderRadius: 18,
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, size: 44, color: colors.textMuted),
          const SizedBox(height: 12),
          Text(
            'Tidak ada mata kuliah yang cocok',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Coba ubah kata kunci pencarian atau filter semester',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: colors.textMuted),
          ),
        ],
      ),
    );
  }
}
