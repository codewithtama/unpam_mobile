import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../theme/app_theme.dart';
import '../../../academic/presentation/widgets/sso_auth_modal.dart';
import '../../domain/models/mentari_course_model.dart';
import '../../domain/models/mentari_interactive_models.dart';
import '../providers/mentari_provider.dart';
import '../widgets/mentari_course_card.dart';
import 'mentari_course_detail_screen.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
class MentariHomeScreen extends StatefulWidget {
  final void Function(String url)? onOpenExternalUrl;

  const MentariHomeScreen({
    super.key,
    this.onOpenExternalUrl,
  });

  @override
  State<MentariHomeScreen> createState() => _MentariHomeScreenState();
}

class _MentariHomeScreenState extends State<MentariHomeScreen> {
  String? _selectedSemesterCode;
  bool _onlyPending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<MentariProvider>();
      if (!provider.hasCourses && !provider.isLoading) {
        provider.fetchCourses();
      }
    });
  }

  Future<void> _handleConnectMentari() async {
    final success = await SsoAuthModal.show(context);
    if (success == true && mounted) {
      ThePamsToast.success(context, 'Akun Satu UNPAM & Mentari berhasil terhubung!');
      context.read<MentariProvider>().fetchCourses(forceRefresh: true);
    }
  }

  Future<void> _handleCloudflareVerify() async {
    final cleared = await CloudflareClearanceModal.show(
      context,
      targetUrl: ApiConstants.mentariBaseUrl,
      portalTitle: 'Mentari LMS',
    );
    if (cleared == true && mounted) {
      final provider = context.read<MentariProvider>();
      provider.clearCloudflareFlag();
      provider.fetchCourses(forceRefresh: true);
    }
  }

  String _formatSemesterTitle(String? code) {
    if (code == null || code.trim().isEmpty) return 'Ganjil 2026/2027';
    final clean = code.trim();
    if (clean.length == 5) {
      final year = int.tryParse(clean.substring(0, 4));
      final term = clean.substring(4);
      if (year != null) {
        final label = term == '1' ? 'Ganjil' : (term == '2' ? 'Genap' : 'Pendek');
        return '$label $year/${year + 1}';
      }
    }
    return 'Semester $clean';
  }

  /// Menampilkan popup "Daftar Mahasiswa" gabungan seluruh mata kuliah (persis tab `Mahasiswa` di `token.js`)
  void _showAllClassmatesSheet(List<MentariParticipantModel> classmates) {
    final colors = context.appColors;
    var query = '';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final q = query.trim().toLowerCase();
          final filtered = q.isEmpty
              ? classmates
              : classmates
                  .where((p) =>
                      p.namaMahasiswa.toLowerCase().contains(q) ||
                      p.nim.toLowerCase().contains(q))
                  .toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.76,
            minChildSize: 0.45,
            maxChildSize: 0.92,
            builder: (_, scrollCtrl) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Daftar Mahasiswa (${filtered.length})',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      if (filtered.isNotEmpty)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryLight,
                            foregroundColor: Colors.white,
                            visualDensity: VisualDensity.compact,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () {
                            final text = filtered
                                .asMap()
                                .entries
                                .map((e) =>
                                    '${e.key + 1}. ${MentariProvider.formatStudentName(e.value.namaMahasiswa)} (${e.value.nim})')
                                .join('\n');
                            Clipboard.setData(ClipboardData(text: text));
                            ThePamsToast.info(context, 'Daftar mahasiswa disalin');
                          },
                          icon: const Icon(Icons.content_copy_rounded, size: 15),
                          label: const Text(
                            'Salin',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    onChanged: (v) => setSheetState(() => query = v),
                    decoration: const InputDecoration(
                      hintText: 'Cari nama atau NIM teman sekelas...',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              'Tidak ada data mahasiswa.',
                              style: TextStyle(color: colors.textMuted),
                            ),
                          )
                        : ListView.builder(
                            controller: scrollCtrl,
                            itemCount: filtered.length,
                            itemBuilder: (_, idx) {
                              final p = filtered[idx];
                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surfaceAlt,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: colors.border),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 28,
                                      height: 28,
                                      decoration: const BoxDecoration(
                                        color: AppTheme.primaryLight,
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        '${idx + 1}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        MentariProvider.formatStudentName(
                                          p.namaMahasiswa,
                                        ),
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: colors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      p.nim,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.w600,
                                        color: colors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final width = MediaQuery.sizeOf(context).width;
    final hPad = AppBreakpoints.horizontalPaddingFor(width);
    final provider = context.watch<MentariProvider>();
    final allCourses = provider.courses;

    final semesterCodes = <String>{};
    for (final c in allCourses) {
      final sem = c.idSemesterRegistrasi?.trim() ?? '';
      if (sem.isNotEmpty) semesterCodes.add(sem);
    }
    final sortedSemesters = semesterCodes.toList()..sort((a, b) => b.compareTo(a));
    final activeSemCode = _selectedSemesterCode != null &&
            sortedSemesters.contains(_selectedSemesterCode)
        ? _selectedSemesterCode
        : (sortedSemesters.isNotEmpty ? sortedSemesters.first : '20261');

    final filtered = sortedSemesters.length <= 1
        ? allCourses
        : allCourses
            .where((c) => (c.idSemesterRegistrasi ?? '') == activeSemCode)
            .toList();

    bool hasCoursePending(MentariCourseModel course) {
      final step = provider.getCourseStepStatus(course);
      if (!step.hasLoadedSections || step.forumNotOpenedByLecturer) {
        return false;
      }
      return !step.pretestDone ||
          !step.forumDone ||
          !step.posttestDone ||
          !step.questionnaireDone;
    }

    final pendingCoursesCount = filtered.where(hasCoursePending).length;
    final visibleCourses = _onlyPending
        ? filtered.where(hasCoursePending).toList()
        : filtered;

    final semesterTitle = _formatSemesterTitle(activeSemCode);

    return Column(
      children: [
        CampusCurvedHeader(
          title: 'Ruang Kelas E-Learning',
          subtitle: '$semesterTitle • ${filtered.length} kelas',
          actions: [
            IconButton(
              tooltip: 'Teman Sekelas (${provider.allUniqueClassmates.length})',
              onPressed: () =>
                  _showAllClassmatesSheet(provider.allUniqueClassmates),
              icon: const Icon(
                Icons.groups_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Opsi Mentari',
              icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
              onSelected: (val) {
                if (val == 'auth') _handleConnectMentari();
                if (val == 'cf') _handleCloudflareVerify();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'auth',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.key_rounded),
                    title: Text('Masuk Akun Mentari'),
                  ),
                ),
                PopupMenuItem(
                  value: 'cf',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.verified_user_rounded),
                    title: Text('Pemeriksaan Keamanan'),
                  ),
                ),
              ],
            ),
          ],
        ),
        Expanded(
          child: AdaptiveContentFrame(
            child: ThePamsRefreshIndicator(
              color: colors.accent,
              onRefresh: () => provider.fetchCourses(forceRefresh: true),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 10),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate.fixed([
                        if (provider.needsCloudflareVerify)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppTheme.accentGold.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.accentGold),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.verified_user_rounded,
                                  color: AppTheme.accentGold,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Mentari meminta pemeriksaan keamanan singkat. Silakan ketuk tombol Lanjutkan.',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.accentGold,
                                    foregroundColor: Colors.white,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: _handleCloudflareVerify,
                                  child: const Text('Lanjutkan'),
                                ),
                              ],
                            ),
                          ),
                        Container(
                          decoration: BoxDecoration(
                            color: colors.surfaceAlt,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: colors.accentMuted,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  Icons.calendar_month_rounded,
                                  size: 22,
                                  color: colors.accent,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: sortedSemesters.length > 1
                                    ? DropdownButtonHideUnderline(
                                        child: DropdownButton<String>(
                                          value: activeSemCode,
                                          isExpanded: true,
                                          dropdownColor: colors.surface,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: colors.textPrimary,
                                          ),
                                          items: sortedSemesters
                                              .map(
                                                (code) => DropdownMenuItem(
                                                  value: code,
                                                  child: Text(
                                                    _formatSemesterTitle(code)
                                                        .toUpperCase(),
                                                  ),
                                                ),
                                              )
                                              .toList(),
                                          onChanged: (val) {
                                            if (val != null) {
                                              setState(() =>
                                                  _selectedSemesterCode = val);
                                            }
                                          },
                                        ),
                                      )
                                    : Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 11),
                                        child: Text(
                                          semesterTitle.toUpperCase(),
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: colors.textPrimary,
                                          ),
                                        ),
                                      ),
                              ),
                              if (sortedSemesters.length <= 1)
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: colors.textMuted,
                                ),
                            ],
                          ),
                        ),
                        if (filtered.isEmpty && provider.isLoading)
                          const Padding(
                            padding: EdgeInsets.only(top: 14),
                            child: MentariClassroomSkeleton(),
                          )
                        else if (filtered.isNotEmpty &&
                            (provider.isLoading ||
                                provider.isSyncingTopicsAndNotifs))
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: ThePamsStatusPill(
                              message: provider.isLoading
                                  ? 'Menyinkronkan kelas E-Learning Mentari...'
                                  : 'Memindai aktivitas & diskusi forum...',
                              assetPath: ThePamsLottieAssets.refresh,
                            ),
                          ),
                        if (filtered.isEmpty && !provider.isLoading) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: colors.border),
                            ),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.school_rounded,
                                  size: 48,
                                  color: AppTheme.accentGold,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  provider.hasActiveSession
                                      ? 'Belum Ada Data Mata Kuliah'
                                      : 'Belum Masuk ke Akun Mentari',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Silakan masuk dengan akun Mentari Anda untuk melihat daftar kelas semester ini.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colors.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppTheme.primaryLight,
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: _handleConnectMentari,
                                      icon: const Icon(Icons.login_rounded, size: 18),
                                      label: const Text('Masuk ke Mentari'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: _handleCloudflareVerify,
                                      icon: const Icon(
                                        Icons.verified_user_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Pemeriksaan Keamanan'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ]),
                    ),
                  ),
                  if (filtered.isNotEmpty)
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 8),
                      sliver: SliverToBoxAdapter(
                        child: Row(
                          children: [
                            ChoiceChip(
                              label: Text('Semua (${filtered.length})'),
                              selected: !_onlyPending,
                              onSelected: (_) {
                                if (_onlyPending) {
                                  setState(() => _onlyPending = false);
                                }
                              },
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: Text(
                                'Jadwal Tugas Aktif ($pendingCoursesCount)',
                              ),
                              selected: _onlyPending,
                              onSelected: (_) {
                                if (!_onlyPending) {
                                  setState(() => _onlyPending = true);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (visibleCourses.isNotEmpty)
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 28),
                      sliver: SliverToBoxAdapter(
                        child: AdaptiveResponsiveRows(
                          runSpacing: 12,
                          children: [
                            for (var idx = 0; idx < visibleCourses.length; idx++)
                              ThePamsStaggeredEntry(
                                key: ValueKey(
                                  'elearning-course-${visibleCourses[idx].id}',
                                ),
                                index: idx,
                                child: MentariCourseCard(
                                  course: visibleCourses[idx],
                                  toneIndex: idx,
                                  progressPercent: provider
                                      .getCourseStepStatus(visibleCourses[idx])
                                      .progressPercent,
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            MentariCourseDetailScreen(
                                          course: visibleCourses[idx],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class MentariClassroomSkeleton extends StatelessWidget {
  const MentariClassroomSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ThePamsStatusPill(
          message: 'Memuat ruang kelas E-Learning Mentari...',
        ),
        const SizedBox(height: 12),
        ThePamsShimmer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  ShimmerSkeletonBox(width: 92, height: 32, borderRadius: 10),
                  SizedBox(width: 8),
                  Flexible(
                    child: ShimmerSkeletonBox(
                      width: 164,
                      height: 32,
                      borderRadius: 10,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ShimmerSkeletonBox(
                            width: 44,
                            height: 44,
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
                                SizedBox(height: 6),
                                ShimmerSkeletonBox(
                                  width: 108,
                                  height: 12,
                                  borderRadius: 6,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 12),
                      ShimmerSkeletonBox(
                        width: 150,
                        height: 11,
                        borderRadius: 6,
                      ),
                      SizedBox(height: 10),
                      ShimmerSkeletonBox(
                        width: double.infinity,
                        height: 7,
                        borderRadius: 99,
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
