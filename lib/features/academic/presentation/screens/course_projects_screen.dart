import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../theme/app_theme.dart';
import '../../data/portal_ai_text.dart';
import '../../domain/models/absence_permit_model.dart';
import '../../domain/models/course_project_model.dart';
import '../providers/academic_portal_provider.dart';
import '../widgets/portal_ai_assist.dart';
import '../widgets/portal_state_views.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
class CourseProjectsScreen extends StatefulWidget {
  final int initialTabIndex;

  const CourseProjectsScreen({super.key, this.initialTabIndex = 0});

  @override
  State<CourseProjectsScreen> createState() => _CourseProjectsScreenState();
}

class _CourseProjectsScreenState extends State<CourseProjectsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = context.read<AcademicPortalProvider>();
      if (!p.courseProjects.hasData) p.fetchCourseProjects();
      if (!p.absencePermits.hasData) p.fetchAbsencePermits();
      if (!p.krs.hasData && !p.krs.isLoading) p.fetchKrs();
      if (!p.schedule.hasData && !p.schedule.isLoading) p.fetchSchedule();
    });
  }

  Future<void> _refresh() {
    final p = context.read<AcademicPortalProvider>();
    return Future.wait([
      p.fetchCourseProjects(forceRefresh: true),
      p.fetchAbsencePermits(forceRefresh: true),
    ]);
  }

  Future<void> _openAttachment(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _showSubmitProjectSheet() async {
    final provider = context.read<AcademicPortalProvider>();
    final attachmentTypes = await provider.fetchAttachmentTypes();
    if (!mounted) return;

    final courseMap = <String, String>{};
    for (final c in provider.krs.data?.courses ?? const []) {
      if (c.idMataKuliah.trim().isNotEmpty) {
        courseMap[c.idMataKuliah.trim()] =
            '${c.idMataKuliah.trim()} — ${c.namaMataKuliah.trim()}';
      }
    }
    for (final j in provider.schedule.data?.jadwal ?? const []) {
      if (j.idMataKuliah.trim().isNotEmpty) {
        courseMap.putIfAbsent(
          j.idMataKuliah.trim(),
          () => '${j.idMataKuliah.trim()} — ${j.namaMataKuliah.trim()}',
        );
      }
    }
    final courses = courseMap.entries.toList();

    final noteController = TextEditingController();
    String? selectedCourseId = courses.isNotEmpty ? courses.first.key : null;
    String selectedTypeId =
        attachmentTypes.isNotEmpty ? (attachmentTypes.first['id'] ?? '1') : '1';
    String? pickedFilePath;
    String? pickedFileName;
    bool isSubmitting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final colors = ctx.appColors;
          return AdaptiveContentFrame(
            maxWidth: 640,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                  border: Border.all(color: colors.border),
                ),
                padding: EdgeInsets.fromLTRB(
                  20,
                  14,
                  20,
                  MediaQuery.of(ctx).padding.bottom + 20,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: colors.border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Ajukan Izin / Penugasan Proyek',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Dikirim langsung ke My UNPAM (/api/penugasan-proyek).',
                        style: TextStyle(fontSize: 12, color: colors.textMuted),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Mata Kuliah',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (courses.isNotEmpty)
                        DropdownButtonFormField<String>(
                          initialValue: selectedCourseId,
                          isExpanded: true,
                          dropdownColor: colors.surface,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.textPrimary,
                          ),
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          items: courses
                              .map(
                                (e) => DropdownMenuItem<String>(
                                  value: e.key,
                                  child: Text(
                                    e.value,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: isSubmitting
                              ? null
                              : (val) =>
                                  setSheetState(() => selectedCourseId = val),
                        )
                      else
                        TextFormField(
                          enabled: !isSubmitting,
                          style: TextStyle(color: colors.textPrimary),
                          decoration: InputDecoration(
                            hintText: 'Masukkan Kode MK (mis. 22SIF0193)',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onChanged: (val) => selectedCourseId = val.trim(),
                        ),
                      const SizedBox(height: 14),
                      Text(
                        'Jenis Lampiran',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        initialValue: selectedTypeId,
                        isExpanded: true,
                        dropdownColor: colors.surface,
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        items: attachmentTypes
                            .map(
                              (e) => DropdownMenuItem<String>(
                                value: e['id'] ?? '1',
                                child: Text(e['nama'] ?? 'Izin'),
                              ),
                            )
                            .toList(),
                        onChanged: isSubmitting
                            ? null
                            : (val) {
                                if (val != null) {
                                  setSheetState(() => selectedTypeId = val);
                                }
                              },
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'File Lampiran (Surat / Bukti)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(double.infinity, 48),
                          foregroundColor: colors.accent,
                          side: BorderSide(color: colors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: isSubmitting
                            ? null
                            : () async {
                                final picked = await FilePicker.pickFiles(
                                  type: FileType.custom,
                                  allowedExtensions: const [
                                    'jpg',
                                    'jpeg',
                                    'png',
                                    'pdf',
                                    'doc',
                                    'docx',
                                  ],
                                );
                                final file = picked.firstOrNull;
                                if (file != null && file.path != null) {
                                  setSheetState(() {
                                    pickedFilePath = file.path;
                                    pickedFileName = file.name;
                                  });
                                }
                              },
                        icon: const Icon(Icons.attach_file_rounded, size: 18),
                        label: Text(
                          pickedFileName ?? 'Pilih Gambar atau PDF Lampiran',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Catatan / Alasan',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: noteController,
                        enabled: !isSubmitting,
                        maxLines: 3,
                        style: TextStyle(color: colors.textPrimary),
                        decoration: InputDecoration(
                          hintText: 'Tulis keterangan pengajuan izin/proyek...',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.accent,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: isSubmitting
                              ? null
                              : () async {
                                  final courseId =
                                      selectedCourseId?.trim() ?? '';
                                  final note = noteController.text.trim();
                                  if (courseId.isEmpty) {
                                    ThePamsToast.info(context, 'Pilih mata kuliah terlebih dahulu.');
                                    return;
                                  }
                                  if (note.isEmpty) {
                                    ThePamsToast.info(context, 'Isi catatan/alasan pengajuan terlebih dahulu.');
                                    return;
                                  }
                                  setSheetState(() => isSubmitting = true);
                                  try {
                                    final msg =
                                        await provider.submitCourseProject(
                                      idMataKuliah: courseId,
                                      idJenisLampiran: selectedTypeId,
                                      catatanLampiran: note,
                                      filePath: pickedFilePath,
                                      fileName: pickedFileName,
                                    );
                                    if (!ctx.mounted) return;
                                    Navigator.of(ctx).pop();
                                    if (!mounted) return;
                                    ThePamsToast.success(context, msg);
                                  } catch (e) {
                                    setSheetState(() => isSubmitting = false);
                                    if (!mounted) return;
                                    ThePamsToast.error(context, e.toString().replaceFirst(
                                                'Exception: ',
                                                '',
                                              ));
                                  }
                                },
                          icon: isSubmitting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.submit),
                                )
                              : const Icon(Icons.send_rounded, size: 18),
                          label: Text(
                            isSubmitting ? 'Mengirim...' : 'Kirim Pengajuan',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    noteController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final provider = context.watch<AcademicPortalProvider>();
    final projectsResource = provider.courseProjects;
    final permitsResource = provider.absencePermits;
    final projectsCount = projectsResource.data?.projects.length ?? 0;
    final permitsCount = permitsResource.data?.permits.length ?? 0;

    return DefaultTabController(
      length: 2,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
      child: PortalPageScaffold(
        title: 'Pengajuan Izin & Proyek',
        subtitle: 'Izin kuliah, penugasan proyek, & absen jalan',
        isLoading: (projectsResource.isLoading && !projectsResource.hasData) &&
            (permitsResource.isLoading && !permitsResource.hasData),
        onRefresh: _refresh,
        extraActions: [
          IconButton(
            tooltip: 'Ajukan Izin Baru',
            onPressed: _showSubmitProjectSheet,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
        aiContext: PortalAiContext(
          pageTitle: 'Pengajuan Izin & Proyek',
          label: 'Izin & Proyek',
          buildPageText: () =>
              '${PortalAiText.courseProjects(projectsResource.data)}\n\n${PortalAiText.absencePermits(permitsResource.data)}',
        ),
        body: Column(
          children: [
            LiquidGlassSurface(
              borderRadius: 14,
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              padding: const EdgeInsets.all(4),
              child: TabBar(
                indicator: BoxDecoration(
                  color: colors.accent,
                  borderRadius: BorderRadius.circular(11),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: Colors.white,
                unselectedLabelColor: colors.textMuted,
                labelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
                tabs: [
                  Tab(text: 'Izin & Proyek ($projectsCount)'),
                  Tab(text: 'Absen Jalan ($permitsCount)'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildProjectsTab(context, projectsResource),
                  _buildPermitsTab(context, permitsResource),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProjectsTab(
    BuildContext context,
    PortalResource<CourseProjectResponse> resource,
  ) {
    final colors = context.appColors;
    final isDark = context.isDarkMode;
    final projects = resource.data?.projects;
    if (projects == null) {
      if (resource.isLoading) {
        return const PortalLoadingView(
          message: 'Memuat daftar pengajuan izin & proyek...',
        );
      }
      return PortalErrorView(
        icon: Icons.assignment_turned_in_rounded,
        title: 'Gagal Memuat Data',
        message: resource.error,
        onRetry: _refresh,
      );
    }

    if (projects.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: LiquidGlassSurface(
            borderRadius: 20,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.accentMuted,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.assignment_turned_in_rounded,
                    size: 42,
                    color: colors.accent,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Belum Ada Pengajuan Izin / Proyek',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Ajukan izin atau sakit beserta lampiran surat langsung ke My UNPAM.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: colors.textMuted),
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _showSubmitProjectSheet,
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: const Text(
                    'Ajukan Izin Baru',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        if (resource.error != null)
          PortalSyncBanner(message: resource.error!, onRetry: _refresh),
        Container(
          padding: const EdgeInsets.all(16),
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
                color:
                    AppTheme.primaryBlue.withValues(alpha: isDark ? 0.28 : 0.22),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.assignment_turned_in_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Izin & Penugasan Proyek',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${projects.length} Pengajuan Terdaftar',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppTheme.primaryBlue,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _showSubmitProjectSheet,
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text(
                  'Ajukan',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ...projects.map((item) => _buildProjectCard(item, colors)),
      ],
    );
  }

  Widget _buildPermitsTab(
    BuildContext context,
    PortalResource<AbsencePermitResponse> resource,
  ) {
    final colors = context.appColors;
    final permits = resource.data?.permits;
    if (permits == null) {
      if (resource.isLoading) {
        return const PortalLoadingView(
          message: 'Memuat pengajuan absen jalan...',
        );
      }
      return PortalErrorView(
        icon: Icons.event_busy_rounded,
        title: 'Gagal Memuat Absen Jalan',
        message: resource.error,
        onRetry: _refresh,
      );
    }

    if (permits.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: LiquidGlassSurface(
            borderRadius: 20,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.accentMuted,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.event_busy_rounded,
                    size: 42,
                    color: colors.accent,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Belum Ada Pengajuan Absen Jalan',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tidak ada riwayat pengajuan absen jalan pada semester ini.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: colors.textMuted),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        if (resource.error != null)
          PortalSyncBanner(message: resource.error!, onRetry: _refresh),
        ...permits.map((item) => _buildPermitCard(item, colors)),
      ],
    );
  }

  Widget _buildProjectCard(CourseProjectItem item, AppColorTokens colors) {
    final (Color statusColor, String statusText) = item.isApproved
        ? (AppTheme.successGreen, 'Disetujui')
        : item.pengajuanExpired
            ? (AppTheme.dangerRed, 'Kedaluwarsa')
            : (AppTheme.accentGold, 'Menunggu Validasi');

    return LiquidGlassSurface(
      borderRadius: 16,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.namaMataKuliah,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.accentMuted,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Pertemuan ${item.pertemuanKe}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: colors.accent,
                  ),
                ),
              ),
              Text(
                '${item.sks} SKS',
                style: TextStyle(fontSize: 11.5, color: colors.textMuted),
              ),
              if (item.nilai != null && item.nilai!.isNotEmpty)
                Text(
                  'Nilai: ${item.nilai}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.person_outline_rounded,
                size: 14,
                color: colors.textMuted,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  item.namaDosenPengampu,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
              ),
              if (item.fileLampiran != null && item.fileLampiran!.isNotEmpty)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: colors.accent,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.attachment_rounded, size: 16),
                  label: const Text(
                    'Lampiran',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  onPressed: () => _openAttachment(item.fileLampiran!),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPermitCard(AbsencePermitItem item, AppColorTokens colors) {
    final (Color statusColor, String statusText) = item.isApproved
        ? (AppTheme.successGreen, 'Disetujui')
        : item.status?.toLowerCase() == 'ditolak'
            ? (AppTheme.dangerRed, 'Ditolak')
            : (AppTheme.accentGold, item.status ?? 'Menunggu Persetujuan');

    return LiquidGlassSurface(
      borderRadius: 16,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.namaMataKuliah ?? 'Perkuliahan',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (item.pertemuanKe != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.accentMuted,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Pertemuan ${item.pertemuanKe}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colors.accent,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (item.jenisIzin != null)
                Text(
                  item.jenisIzin!,
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
              if (item.tanggal != null) ...[
                const Spacer(),
                Text(
                  item.tanggal!,
                  style: TextStyle(fontSize: 11.5, color: colors.textMuted),
                ),
              ],
            ],
          ),
          if (item.alasan != null && item.alasan!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surfaceAlt,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.border),
              ),
              child: Text(
                item.alasan!,
                style: TextStyle(fontSize: 12, color: colors.textPrimary),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
