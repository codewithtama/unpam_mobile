import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/services/file_download_service.dart';
import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/mentari_course_model.dart';
import '../../domain/models/mentari_interactive_models.dart';
import '../../domain/models/mentari_module_model.dart';
import '../../domain/models/mentari_section_model.dart';
import '../providers/mentari_provider.dart';
import '../widgets/mentari_activity_tile.dart';
import 'mentari_native_assignment_screen.dart';
import 'mentari_native_forum_screen.dart';
import 'mentari_native_questionnaire_screen.dart';
import 'mentari_native_quiz_screen.dart';
import 'mentari_quiz_recap_screen.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
class MentariCourseDetailScreen extends StatefulWidget {
  final MentariCourseModel course;
  final int? initialMeetingNumber;
  final bool autoOpenNextPendingActivity;

  const MentariCourseDetailScreen({
    super.key,
    required this.course,
    this.initialMeetingNumber,
    this.autoOpenNextPendingActivity = false,
  });

  @override
  State<MentariCourseDetailScreen> createState() =>
      _MentariCourseDetailScreenState();
}

class _MentariCourseDetailScreenState extends State<MentariCourseDetailScreen> {
  final Set<int> _expandedSectionIds = {};
  bool _didHandleInitialAction = false;

  String? get _resolvedCourseCode =>
      widget.course.courseCode ??
      (widget.course.idNumber.isNotEmpty ? widget.course.idNumber : null);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final provider = context.read<MentariProvider>();
      await provider.fetchCourseSections(
        widget.course.id,
        courseCode: _resolvedCourseCode,
      );
      if (!mounted) return;
      _tryExpandAndOpenInitialActivity();
    });
  }

  void _tryExpandAndOpenInitialActivity() {
    if (_didHandleInitialAction) return;
    final provider = context.read<MentariProvider>();
    final sections = provider.getSectionsForCourse(widget.course.id);
    if (sections.isEmpty) return;

    _didHandleInitialAction = true;
    MentariSectionModel? targetSection;
    if (widget.initialMeetingNumber != null) {
      for (final s in sections) {
        if (s.sectionNumber == widget.initialMeetingNumber) {
          targetSection = s;
          break;
        }
      }
    }
    targetSection ??= sections.firstWhere(
      (s) => !s.isElearningCompleted && s.modules.isNotEmpty,
      orElse: () => sections.first,
    );

    setState(() {
      _expandedSectionIds.add(targetSection!.id);
    });
  }

  Future<void> _autoCompleteSectionWithAi(MentariSectionModel section) async {
    final provider = context.read<MentariProvider>();
    final pendingModules = section.modules.where((m) {
      final isInteractive = m.type == MentariModuleType.quiz ||
          m.type == MentariModuleType.forum ||
          m.type == MentariModuleType.questionnaire ||
          m.type == MentariModuleType.assign;
      return isInteractive && !provider.isModuleCompleted(m);
    }).toList();

    if (pendingModules.isEmpty) {
      ThePamsToast.success(context, 'Seluruh aktivitas pada ${section.name} sudah selesai!');
      return;
    }

    for (final mod in pendingModules) {
      if (!mounted) return;
      await _handleActivityTap(
        mod,
        section: section,
        autoStartAiSolve: true,
      );
    }
  }

  Future<void> _handleActivityTap(
    MentariModuleModel module, {
    MentariSectionModel? section,
    bool autoStartAiSolve = false,
  }) async {
    if (!autoStartAiSolve &&
        module.warningAlert != null &&
        module.warningAlert!.isNotEmpty) {
      final proceed = await ThePamsConfirmDialog.show(
        context,
        assetPath: ThePamsLottieAssets.warning,
        title: 'Informasi Aktivitas',
        message: module.warningAlert!,
        confirmLabel: 'Buka Sekarang',
        cancelLabel: 'Tutup',
        confirmColor: context.appColors.accent,
        fallbackIcon: Icons.info_outline_rounded,
      );
      if (proceed != true || !mounted) return;
    }

    if (!mounted) return;
    final sectionTitle = section?.name ?? 'Pertemuan';

    switch (module.type) {
      case MentariModuleType.quiz:
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MentariNativeQuizScreen(
              module: module,
              courseTitle: widget.course.cleanTitle,
              sectionTitle: sectionTitle,
              autoStartAiSolve: autoStartAiSolve,
            ),
          ),
        );
        if (mounted) {
          context.read<MentariProvider>().fetchCourseSections(
                widget.course.id,
                courseCode: _resolvedCourseCode,
                forceRefresh: true,
              );
        }
      case MentariModuleType.forum:
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MentariNativeForumScreen(
              module: module,
              courseTitle: widget.course.cleanTitle,
              sectionTitle: sectionTitle,
              courseCode: _resolvedCourseCode,
              autoStartAiSolve: autoStartAiSolve,
            ),
          ),
        );
        if (mounted) {
          context.read<MentariProvider>().fetchCourseSections(
                widget.course.id,
                courseCode: _resolvedCourseCode,
                forceRefresh: true,
              );
        }
      case MentariModuleType.questionnaire:
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MentariNativeQuestionnaireScreen(
              module: module,
              courseTitle: widget.course.cleanTitle,
              sectionTitle: sectionTitle,
              courseCode: _resolvedCourseCode,
              kodeSection: section?.kodeSection,
              autoStartAiSolve: autoStartAiSolve,
            ),
          ),
        );
        if (mounted) {
          context.read<MentariProvider>().fetchCourseSections(
                widget.course.id,
                courseCode: _resolvedCourseCode,
                forceRefresh: true,
              );
        }
      case MentariModuleType.assign:
      case MentariModuleType.attendance:
        String? sectionModulePdfUrl;
        if (section != null) {
          for (final m in section.modules) {
            final isModul = m.type == MentariModuleType.resource ||
                m.kodeTemplate.toUpperCase() == 'MODUL' ||
                m.name.toLowerCase().contains('modul');
            final candidate = (m.fileUrl ?? m.url).trim();
            if (isModul &&
                candidate.isNotEmpty &&
                (candidate.toLowerCase().contains('.pdf') ||
                    m.kodeTemplate.toUpperCase() == 'MODUL')) {
              sectionModulePdfUrl = candidate;
              break;
            }
          }
        }
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MentariNativeAssignmentScreen(
              module: module,
              courseTitle: widget.course.cleanTitle,
              sectionTitle: sectionTitle,
              modulePdfUrl: sectionModulePdfUrl,
              sectionDescription: section?.summary,
              autoStartAiSolve: autoStartAiSolve,
            ),
          ),
        );
        if (mounted) {
          context.read<MentariProvider>().fetchCourseSections(
                widget.course.id,
                courseCode: _resolvedCourseCode,
                forceRefresh: true,
              );
        }
      case MentariModuleType.resource:
        final target = module.fileUrl ?? module.url;
        if (target.isNotEmpty) {
          await FileDownloadService().downloadAndOpenFile(
            url: target,
            customFileName: module.fileName ?? '${module.name}.pdf',
          );
        }
      case MentariModuleType.url:
      case MentariModuleType.page:
      case MentariModuleType.other:
        if (module.url.isNotEmpty) {
          final uri = Uri.tryParse(module.url);
          if (uri != null && await canLaunchUrl(uri)) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        }
    }
  }

  void _showParticipantsSheet(List<MentariParticipantModel> participants) {
    final colors = context.appColors;
    final provider = context.read<MentariProvider>();
    final allClassmates = provider.allUniqueClassmates;
    var showAllCourses = participants.isEmpty && allClassmates.isNotEmpty;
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
          final activeList = showAllCourses ? allClassmates : participants;
          final q = query.trim().toLowerCase();
          final filtered = q.isEmpty
              ? activeList
              : activeList
                  .where((p) =>
                      p.namaMahasiswa.toLowerCase().contains(q) ||
                      p.nim.toLowerCase().contains(q))
                  .toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.76,
            minChildSize: 0.45,
            maxChildSize: 0.92,
            builder: (_, scrollController) => Padding(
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
                            final copyText = filtered
                                .asMap()
                                .entries
                                .map((e) =>
                                    '${e.key + 1}. ${MentariProvider.formatStudentName(e.value.namaMahasiswa)} (${e.value.nim})')
                                .join('\n');
                            Clipboard.setData(ClipboardData(text: copyText));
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
                  const SizedBox(height: 8),
                  if (allClassmates.length > participants.length &&
                      participants.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: Text('Kelas Ini (${participants.length})'),
                            selected: !showAllCourses,
                            onSelected: (_) =>
                                setSheetState(() => showAllCourses = false),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: Text(
                                'Semua Matkul (${allClassmates.length})'),
                            selected: showAllCourses,
                            onSelected: (_) =>
                                setSheetState(() => showAllCourses = true),
                          ),
                        ],
                      ),
                    ),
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
                            controller: scrollController,
                            itemCount: filtered.length,
                            itemBuilder: (_, idx) {
                              final p = filtered[idx];
                              final absenNum = idx + 1;
                              final formattedName =
                                  MentariProvider.formatStudentName(
                                p.namaMahasiswa,
                              );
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
                                        '$absenNum',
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
                                        formattedName,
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
    final sections = provider.getSectionsForCourse(widget.course.id);
    final participants = provider.getParticipantsForCourse(widget.course.id);
    final stepStatus = provider.getCourseStepStatus(widget.course);
    final isLoading = provider.isLoadingSections && sections.isEmpty;

    final doneCount = stepStatus.completedActivitiesCount;
    final totalCount = stepStatus.totalActivitiesCount;
    final progressRatio =
        totalCount == 0 ? 0.0 : (doneCount / totalCount).clamp(0.0, 1.0);

    return LiquidGlassScaffold(
      body: Column(
        children: [
          CampusCurvedHeader(
            title: 'Detail Mata Kuliah',
            subtitle: 'Kode: ${_resolvedCourseCode ?? widget.course.cleanCode}',
            showBackButton: true,
          ),
          Expanded(
            child: AdaptiveContentFrame(
              child: isLoading
                  ? const ShimmerSkeletonList(
                      message: 'Memuat pertemuan perkuliahan...',
                      itemCount: 5,
                      showHeaderCard: false,
                    )
                  : ThePamsRefreshIndicator(
                      color: colors.accent,
                      onRefresh: () => provider.fetchCourseSections(
                        widget.course.id,
                        courseCode: _resolvedCourseCode,
                        forceRefresh: true,
                      ),
                      child: CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 0),
                          sliver: SliverList(
                            delegate: SliverChildListDelegate.fixed([
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: colors.surface,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: colors.border),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.course.cleanTitle.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: InkWell(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            onTap: () =>
                                                _showParticipantsSheet(participants),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 11,
                                              ),
                                              decoration: BoxDecoration(
                                                color: colors.surfaceAlt,
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                              ),
                                              child: Row(
                                                children: [
                                                  Icon(
                                                    Icons.group_outlined,
                                                    color: colors.accent,
                                                    size: 20,
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        'Peserta',
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          color: colors.textMuted,
                                                        ),
                                                      ),
                                                      Text(
                                                        '${participants.length} Mhs',
                                                        style: TextStyle(
                                                          fontSize: 14,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color:
                                                              colors.textPrimary,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 11,
                                            ),
                                            decoration: BoxDecoration(
                                              color: colors.surfaceAlt,
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons.menu_book_outlined,
                                                  color: colors.accent,
                                                  size: 20,
                                                ),
                                                const SizedBox(width: 10),
                                                Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'Sesi',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        color: colors.textMuted,
                                                      ),
                                                    ),
                                                    Text(
                                                      '${sections.length} sesi',
                                                      style: TextStyle(
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color:
                                                            colors.textPrimary,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Progres belajar',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: colors.textMuted,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        Text(
                                          '$doneCount/$totalCount selesai',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: colors.accent,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 7),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: LinearProgressIndicator(
                                        value: progressRatio,
                                        minHeight: 6,
                                        backgroundColor: colors.surfaceAlt,
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                          colors.accent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Builder(
                                builder: (context) {
                                  MentariSectionModel? nextSec;
                                  MentariModuleModel? nextMod;
                                  for (final s in sections) {
                                    if (s.sectionNumber <= 0 && !s.isExamSection) {
                                      continue;
                                    }
                                    if (s.isElearningCompleted) continue;
                                    for (final m in s.modules) {
                                      if (m.rawId.isEmpty ||
                                          provider.isModuleCompleted(m) ||
                                          m.isLockedByWarning) {
                                        continue;
                                      }
                                      if (m.type == MentariModuleType.quiz ||
                                          m.type == MentariModuleType.forum ||
                                          m.type ==
                                              MentariModuleType.questionnaire ||
                                          m.type == MentariModuleType.assign) {
                                        nextSec = s;
                                        nextMod = m;
                                        break;
                                      }
                                    }
                                    if (nextMod != null) break;
                                  }
                                  if (nextMod == null || nextSec == null) {
                                    return const SizedBox.shrink();
                                  }
                                  final targetMod = nextMod;
                                  final targetSec = nextSec;
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 14),
                                    child: LiquidGlassSurface(
                                      borderRadius: 18,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(18),
                                        onTap: () => _handleActivityTap(
                                          targetMod,
                                          section: targetSec,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(14),
                                          child: Row(
                                            children: [
                                              GlassAppIconBadge(
                                                icon: targetMod.icon,
                                                color: targetMod.color,
                                                size: 42,
                                                iconSize: 20,
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'Lanjutkan Aktivitas Berikutnya',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: colors.accent,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      '${targetMod.name} • ${targetSec.name}',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 13.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color:
                                                            colors.textPrimary,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Icon(
                                                Icons.arrow_forward_ios_rounded,
                                                size: 15,
                                                color: colors.accent,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 18),
                              Text(
                                'Materi Pembelajaran',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: colors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (sections.isEmpty)
                                Container(
                                  padding: const EdgeInsets.all(24),
                                  decoration: BoxDecoration(
                                    color: colors.surface,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: colors.border),
                                  ),
                                  child: Column(
                                    children: [
                                      Icon(
                                        Icons.auto_stories_rounded,
                                        size: 48,
                                        color: colors.textMuted,
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Belum Ada Materi Tersedia',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: colors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Modul pertemuan belum dipublikasikan atau sesi Cloudflare Anda perlu diverifikasi.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colors.textMuted,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Wrap(
                                        spacing: 10,
                                        children: [
                                          ElevatedButton.icon(
                                            onPressed: () =>
                                                provider.fetchCourseSections(
                                              widget.course.id,
                                              courseCode: _resolvedCourseCode,
                                              forceRefresh: true,
                                            ),
                                            icon: const Icon(
                                              Icons.refresh_rounded,
                                              size: 18,
                                            ),
                                            label: const Text('Muat Ulang'),
                                          ),
                                          OutlinedButton.icon(
                                            onPressed: () async {
                                              final cleared =
                                                  await CloudflareClearanceModal
                                                      .show(
                                                context,
                                                targetUrl:
                                                    ApiConstants.mentariBaseUrl,
                                                portalTitle: 'Mentari LMS',
                                              );
                                              if (cleared == true && mounted) {
                                                provider.clearCloudflareFlag();
                                                provider.fetchCourseSections(
                                                  widget.course.id,
                                                  courseCode:
                                                      _resolvedCourseCode,
                                                  forceRefresh: true,
                                                );
                                              }
                                            },
                                            icon: const Icon(
                                              Icons.verified_user_rounded,
                                              size: 18,
                                            ),
                                            label: const Text(
                                                'Verifikasi Cloudflare'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                            ]),
                          ),
                        ),
                        if (sections.isNotEmpty)
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 36),
                            sliver: SliverList.builder(
                              itemCount: sections.length,
                              itemBuilder: (ctx, idx) =>
                                  _buildSectionAccordion(sections[idx]),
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

  Widget _buildSectionAccordion(MentariSectionModel section) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, section.sectionNumber.abs());
    final isExpanded = _expandedSectionIds.contains(section.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              setState(() {
                if (_expandedSectionIds.contains(section.id)) {
                  _expandedSectionIds.remove(section.id);
                } else {
                  _expandedSectionIds.add(section.id);
                }
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          section.name,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        if (section.topicTitle != null &&
                            section.topicTitle!.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            section.topicTitle!.toUpperCase(),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: colors.accent,
                            ),
                          ),
                        ],
                        if (section.isElearningCompleted) ...[
                          const SizedBox(height: 7),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  AppTheme.successGreen.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 13,
                                  color: AppTheme.successGreen,
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'E-Learning - Selesai',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.successGreen,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: colors.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            Divider(height: 1, color: colors.border),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (section.summary.isNotEmpty) ...[
                    Text(
                      section.summary,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.textMuted,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (section.modules.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Belum ada berkas atau penugasan di pertemuan ini.',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textMuted,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    )
                  else ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: context.appColors.accent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () =>
                              _autoCompleteSectionWithAi(section),
                          icon: const Icon(
                            Icons.bolt_rounded,
                            size: 18,
                            color: AppTheme.accentGold,
                          ),
                          label: const Text(
                            'Auto-Selesaikan Pertemuan Ini dengan AI',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                    ...section.modules.map(
                      (m) {
                        final isDone =
                            context.read<MentariProvider>().isModuleCompleted(m);
                        final effectiveMod =
                            isDone != m.isCompleted ? m.copyWith(isCompleted: isDone) : m;
                        return MentariActivityTile(
                          module: effectiveMod,
                          onTap: (mod) =>
                              _handleActivityTap(mod, section: section),
                          onOpenQuizRecap: (mod) {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => MentariQuizRecapScreen(
                                  module: mod,
                                  courseTitle: widget.course.cleanTitle,
                                  sectionTitle: section.name,
                                  kodeSection: section.kodeSection,
                                ),
                              ),
                            );
                          },
                          onOpenInAppBrowser: (_) =>
                              _handleActivityTap(effectiveMod, section: section),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
