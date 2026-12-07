import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/mentari_interactive_models.dart';
import '../../domain/models/mentari_module_model.dart';
import '../providers/mentari_provider.dart';

import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
/// Layar Rekapitulasi Kuis (Pretest / Posttest) menampilkan ringkasan progres kelas
/// serta tab peserta yang Sudah mengerjakan (lengkap dengan nilai & durasi) dan Belum.
class MentariQuizRecapScreen extends StatefulWidget {
  final MentariModuleModel module;
  final String courseTitle;
  final String sectionTitle;
  final String? kodeSection;
  final MentariQuizRecapModel? initialRecap;

  const MentariQuizRecapScreen({
    super.key,
    required this.module,
    required this.courseTitle,
    required this.sectionTitle,
    this.kodeSection,
    this.initialRecap,
  });

  @override
  State<MentariQuizRecapScreen> createState() => _MentariQuizRecapScreenState();
}

class _MentariQuizRecapScreenState extends State<MentariQuizRecapScreen> {
  MentariQuizRecapModel? _recap;
  bool _isLoading = false;
  String? _error;
  int _selectedTab = 0; // 0 = Sudah, 1 = Belum

  @override
  void initState() {
    super.initState();
    _recap = widget.initialRecap;
    if (_recap == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadRecap();
      });
    }
  }

  Future<void> _loadRecap() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final provider = context.read<MentariProvider>();
      final data = await provider.fetchQuizRecap(
        widget.module,
        fallbackSection: widget.kodeSection ?? widget.sectionTitle,
      );
      if (!mounted) return;
      setState(() {
        _recap = data;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final width = MediaQuery.sizeOf(context).width;
    final hPad = AppBreakpoints.horizontalPaddingFor(width);

    final recap = _recap;
    final completed = recap?.completedStudents ?? const <MentariQuizStudentAttempt>[];
    final pending = recap?.pendingStudents ?? const <MentariQuizStudentAttempt>[];
    final total = recap?.students.length ?? 0;
    final pct = recap?.completionPercent ?? 0;
    final headerSub = (recap?.formattedSectionLabel.isNotEmpty == true)
        ? recap!.formattedSectionLabel
        : widget.sectionTitle;

    final activeList = _selectedTab == 0 ? completed : pending;

    return LiquidGlassScaffold(
      body: Column(
        children: [
          CampusCurvedHeader(
            title: 'Rekapitulasi Kuis',
            subtitle: '$headerSub • ${widget.courseTitle}',
            showBackButton: true,
          ),
          Expanded(
            child: AdaptiveContentFrame(
              child: _isLoading && recap == null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.aiThinking),
                          const SizedBox(height: 12),
                          Text(
                            'Memuat rekapitulasi kuis...',
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    )
                  : (_error != null && recap == null)
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.error_outline_rounded,
                                  size: 46,
                                  color: colors.textMuted,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Gagal Memuat Rekapitulasi',
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: colors.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                ElevatedButton.icon(
                                  onPressed: _loadRecap,
                                  icon: const Icon(Icons.refresh_rounded, size: 18),
                                  label: const Text('Coba Lagi'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ThePamsRefreshIndicator(
                          color: colors.accent,
                          onRefresh: _loadRecap,
                          child: CustomScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              SliverPadding(
                                padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 12),
                                sliver: SliverList(
                                  delegate: SliverChildListDelegate.fixed([
                                    Container(
                                      decoration: BoxDecoration(
                                        color: Theme.of(context).brightness ==
                                                Brightness.dark
                                            ? colors.surfaceAlt
                                            : const Color(0xFFEEF5FF),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 11,
                                            ),
                                            color: Theme.of(context)
                                                        .brightness ==
                                                    Brightness.dark
                                                ? colors.accent
                                                    .withValues(alpha: 0.14)
                                                : const Color(0xFFE2EEFF),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons.quiz_outlined,
                                                  size: 16,
                                                  color: colors.accent,
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    recap?.judul ??
                                                        widget.module.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: colors.textPrimary,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 9,
                                                    vertical: 3,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: colors.accent
                                                        .withValues(alpha: 0.12),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      99,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    '$pct% selesai',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: colors.accent,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.all(16),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        '${completed.length} dari $total mahasiswa telah menyelesaikan',
                                                        style: TextStyle(
                                                          fontSize: 12.5,
                                                          color:
                                                              colors.textMuted,
                                                        ),
                                                      ),
                                                    ),
                                                    if (recap?.myCompleted ==
                                                            true &&
                                                        recap?.myGrade != null)
                                                      Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 9,
                                                          vertical: 4,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: AppTheme
                                                              .successGreen
                                                              .withValues(
                                                            alpha: 0.14,
                                                          ),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(99),
                                                        ),
                                                        child: Text(
                                                          'Nilai Anda: ${recap!.myGrade == recap.myGrade!.roundToDouble() ? recap.myGrade!.round() : recap.myGrade!.toStringAsFixed(1)}',
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: AppTheme
                                                                .successGreen,
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                const SizedBox(height: 12),
                                                ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(99),
                                                  child:
                                                      LinearProgressIndicator(
                                                    value: total == 0
                                                        ? 0.0
                                                        : (completed.length /
                                                                total)
                                                            .clamp(0.0, 1.0),
                                                    minHeight: 7,
                                                    backgroundColor:
                                                        Theme.of(context)
                                                                    .brightness ==
                                                                Brightness.dark
                                                            ? colors.surface
                                                            : Colors.white
                                                                .withValues(
                                                                alpha: 0.85,
                                                              ),
                                                    valueColor:
                                                        AlwaysStoppedAnimation<
                                                            Color>(
                                                      colors.accent,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: colors.surfaceAlt,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: _RecapSegmentTab(
                                              icon: Icons.check_circle_outline_rounded,
                                              label: 'Sudah (${completed.length})',
                                              selected: _selectedTab == 0,
                                              activeColor: AppTheme.successGreen,
                                              onTap: () => setState(
                                                () => _selectedTab = 0,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: _RecapSegmentTab(
                                              icon: Icons.schedule_rounded,
                                              label: 'Belum (${pending.length})',
                                              selected: _selectedTab == 1,
                                              activeColor: AppTheme.accentGold,
                                              onTap: () => setState(
                                                () => _selectedTab = 1,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ]),
                                ),
                              ),
                              if (activeList.isEmpty)
                                SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Text(
                                        _selectedTab == 0
                                            ? 'Belum ada mahasiswa yang menyelesaikan kuis ini.'
                                            : 'Semua mahasiswa sudah menyelesaikan kuis ini!',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: colors.textMuted,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              else
                                SliverPadding(
                                  padding:
                                      EdgeInsets.fromLTRB(hPad, 0, hPad, 28),
                                  sliver: SliverList.builder(
                                    itemCount: activeList.length,
                                    itemBuilder: (_, idx) => Padding(
                                      padding: const EdgeInsets.only(bottom: 10),
                                      child: _QuizRecapStudentCard(
                                        attempt: activeList[idx],
                                        showResult: _selectedTab == 0,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecapSegmentTab extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  const _RecapSegmentTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: selected ? colors.surface : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          height: 40,
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? activeColor : colors.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? colors.textPrimary : colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuizRecapStudentCard extends StatelessWidget {
  final MentariQuizStudentAttempt attempt;
  final bool showResult;

  const _QuizRecapStudentCard({
    required this.attempt,
    required this.showResult,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.accentMuted,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              attempt.initials,
              style: TextStyle(
                fontSize: 13,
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
                  attempt.namaMahasiswa.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  attempt.nim,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (showResult)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  attempt.formattedGrade,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: colors.accent,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  attempt.formattedDuration,
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.accentGold.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(99),
              ),
              child: const Text(
                'Belum',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.accentGold,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
