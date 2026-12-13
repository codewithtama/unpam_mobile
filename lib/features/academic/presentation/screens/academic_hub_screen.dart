import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../../mentari/data/mentari_web_fetcher.dart';
import '../../../updater/data/update_checker_service.dart';
import '../../../updater/presentation/dialogs/update_dialog.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/services/app_cache_cleanup_service.dart';
import '../../../../core/services/background_watcher_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../theme/app_theme.dart';
import '../../../mentari/presentation/providers/mentari_provider.dart';
import '../../../schedule/presentation/providers/schedule_provider.dart';
import '../../data/my_unpam_session.dart';
import '../../domain/models/student_biodata_model.dart';
import '../providers/academic_portal_provider.dart';
import '../../../auth/presentation/widgets/biometric_vault_sheet.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../chat/presentation/screens/admin_dashboard_screen.dart';
import '../widgets/gpa_chart_card.dart';
import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../ai_assistant/presentation/screens/ai_assistant_screen.dart';
import '../widgets/portal_state_views.dart';
import '../widgets/student_id_card_sheet.dart';
import 'academic_grades_screen.dart';
import 'student_finance_screen.dart';
import 'student_profile_screen.dart';

class AcademicHubScreen extends StatefulWidget {
  final void Function(String url)? onOpenDeadlineUrl;
  final bool isEmbedded;

  const AcademicHubScreen({
    super.key,
    this.onOpenDeadlineUrl,
    this.isEmbedded = false,
  });

  @override
  State<AcademicHubScreen> createState() => _AcademicHubScreenState();
}

class _AcademicHubScreenState extends State<AcademicHubScreen> {
  final UpdateCheckerService _updateChecker = UpdateCheckerService();
  bool _isCheckingUpdate = false;
  bool _isBackgroundWatcherEnabled = true;
  String? _patchLabel;

  @override
  void initState() {
    super.initState();
    _loadPatchLabel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final prefs = context.read<StorageService>().rawPreferences;
      setState(() {
        _isBackgroundWatcherEnabled =
            BackgroundWatcherService.isEnabledFromPrefs(prefs);
      });
      final portal = context.read<AcademicPortalProvider>();
      if (!portal.biodata.hasData && !portal.biodata.isLoading) {
        portal.fetchBiodata();
      }
      if (portal.studentPhotoBytes == null && !portal.isLoadingStudentPhoto) {
        portal.fetchStudentPhoto();
      }
      if (!portal.grades.hasData && !portal.grades.isLoading) {
        portal.fetchGrades();
      }
      if (!portal.academicHistory.hasData && !portal.academicHistory.isLoading) {
        portal.fetchAcademicHistory();
      }
    });
  }

  Future<void> _refresh() async {
    final portal = context.read<AcademicPortalProvider>();
    final schedule = context.read<ScheduleProvider>();
    final mentari = context.read<MentariProvider>();
    await Future.wait([
      portal.refreshAll(),
      schedule.syncScheduleWithPortal(forceRefresh: true),
      mentari.fetchCourses(forceRefresh: true),
    ]);
  }

  Future<void> _reloadStudentPhoto(AcademicPortalProvider portal) async {
    if (portal.isLoadingStudentPhoto) return;
    await portal.fetchStudentPhoto(forceRefresh: true);
    if (!mounted) return;
    if (portal.studentPhotoBytes != null) {
      ThePamsToast.success(context, 'Foto profil berhasil diperbarui');
      return;
    }
    if (portal.photoNeedsCloudflareVerify) {
      final cleared = await CloudflareClearanceModal.show(
        context,
        targetUrl: 'https://my.unpam.ac.id/',
        portalTitle: 'My UNPAM',
      );
      if (cleared == true && mounted) {
        await portal.retryStudentPhotoAfterClearance();
        if (!mounted) return;
        if (portal.studentPhotoBytes != null) {
          ThePamsToast.success(context, 'Foto profil berhasil dimuat');
        }
      }
      return;
    }
    ThePamsToast.info(
      context,
      'Foto profil belum tersedia. Pastikan akun My UNPAM terhubung.',
    );
  }

  String _computeSsoRemainingText(StorageService storage) {
    final token = storage.getSatuUnpamToken() ??
        storage.getMyUnpamToken() ??
        storage.getMentariToken();
    if (token == null || token.isEmpty) {
      return 'Belum terhubung';
    }
    final parts = token.split('.');
    if (parts.length != 3) return 'Sesi aktif';
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final exp = payload is Map ? payload['exp'] : null;
      if (exp is! num) return 'Sesi aktif';
      final expiry = DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000);
      final diff = expiry.difference(DateTime.now());
      if (diff.isNegative) return 'Sesi kedaluwarsa';
      final days = diff.inDays;
      final hours = diff.inHours % 24;
      if (days > 0) return 'Sisa $days hari $hours jam lagi';
      if (hours > 0) return 'Sisa $hours jam lagi';
      final mins = diff.inMinutes % 60;
      return 'Sisa $mins menit lagi';
    } catch (_) {
      return 'Sesi aktif';
    }
  }

  Future<void> _confirmResetPortalSessionKeepAiKeys() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.appColors;
        return AlertDialog(
          backgroundColor: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            'Reset Sesi Portal?',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
          ),
          content: Text(
            'Tindakan ini menghapus seluruh sesi login, cookie Cloudflare, dan cache portal (setara Hapus Data khusus portal) agar login OTP & verifikasi kembali lancar.\n\nSemua API Key AI dan pengaturan AI Anda tetap aman dan tidak terhapus.',
            style: TextStyle(
              fontSize: 13.5,
              color: colors.textMuted,
              height: 1.45,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Reset & Login Ulang'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    final storage = context.read<StorageService>();
    final portal = context.read<AcademicPortalProvider>();
    await storage.clearPortalDataKeepAiKeys();
    await WebViewCookieManager().clearCookies();
    portal.clear();
    if (!mounted) return;
    Provider.of<MentariWebFetcher?>(context, listen: false)?.resetSession();
    ThePamsToast.success(
      context,
      'Sesi portal dibersihkan (API Key AI tetap aman). Silakan login ulang.',
    );
    await reconnectPortal(context, _refresh);
  }

  Future<void> _loadPatchLabel() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final patch = await _updateChecker.readCurrentPatchNumber();
      if (!mounted) return;
      setState(() {
        _patchLabel = patch == null
            ? 'v${info.version} • Base Build'
            : 'v${info.version} • Patch #$patch';
      });
    } catch (_) {
      // Abaikan jika info versi belum tersedia.
    }
  }

  Future<void> _checkForUpdatesManually() async {
    if (_isCheckingUpdate) return;
    setState(() => _isCheckingUpdate = true);
    try {
      final patchResult = await _updateChecker.checkAndApplyCodePushPatch();
      if (!mounted) return;
      switch (patchResult) {
        case CodePushResult.patchDownloadedRestartRequired:
        case CodePushResult.restartRequired:
          ThePamsToast.info(
            context,
            'Patch siap! Tutup aplikasi sepenuhnya (swipe dari Recents) lalu buka lagi.',
          );
          return;
        case CodePushResult.unavailable:
          ThePamsToast.info(
            context,
            'APK ini bukan build Shorebird. Pasang APK terbaru dari GitHub Releases.',
          );
        case CodePushResult.upToDate:
        case CodePushResult.failed:
          break;
      }
      final info = await _updateChecker.checkForUpdate();
      if (!mounted) return;
      if (info != null && info.hasUpdate) {
        await UpdateDialog.show(
          context: context,
          updateInfo: info,
          updateService: _updateChecker,
        );
      } else {
        ThePamsToast.info(
          context,
          'The PAMs sudah dalam versi terbaru.',
        );
      }
    } catch (_) {
      if (mounted) {
        ThePamsToast.error(
          context,
          'Gagal memeriksa pembaruan. Coba lagi nanti.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isCheckingUpdate = false);
      }
    }
  }

  void _showAboutDialog() {
    showDialog<void>(
      context: context,
      builder: (_) => const AboutDeveloperDialog(),
    );
  }

  String _backgroundWatcherSubtitle(StorageService storage) {
    if (!_isBackgroundWatcherEnabled) {
      return 'Nonaktif • Hanya cek forum saat aplikasi dibuka';
    }
    final lastRun = BackgroundWatcherService.lastRunAtFromPrefs(
      storage.rawPreferences,
    );
    if (lastRun == null) {
      return 'Aktif • Cek otomatis ±15 menit saat ada internet';
    }
    final hh = lastRun.hour.toString().padLeft(2, '0');
    final mm = lastRun.minute.toString().padLeft(2, '0');
    return 'Aktif • Terakhir cek latar pukul $hh:$mm';
  }

  Future<void> _confirmClearCache() async {
    final confirmed = await ThePamsConfirmDialog.show(
      context,
      assetPath: ThePamsLottieAssets.delete,
      title: 'Hapus Cache Aplikasi?',
      message:
          'Cache data portal, cache browser WebView, dan file sementara akan dibersihkan. Akun, API key AI, dan kode tersimpan tetap aman.',
      confirmLabel: 'Hapus Cache',
      cancelLabel: 'Batal',
      confirmColor: AppTheme.accentGold,
      fallbackIcon: Icons.cleaning_services_rounded,
    );

    if (confirmed != true || !mounted) return;
    final storage = context.read<StorageService>();
    final result = await AppCacheCleanupService.clearCache(storage: storage);
    if (!mounted) return;
    ThePamsToast.success(
      context,
      result.deletedFiles > 0
          ? 'Cache dibersihkan (${result.deletedFiles} file, ${result.formattedFreedSize})'
          : 'Cache portal & WebView berhasil dibersihkan.',
    );
  }

  Future<void> _confirmLogout() async {
    final confirmed = await ThePamsConfirmDialog.show(
      context,
      assetPath: ThePamsLottieAssets.delete,
      title: 'Keluar dari Akun?',
      message:
          'Akun Satu UNPAM, My UNPAM, Mentari, serta cache sesi dan WebView akan dibersihkan dari perangkat ini.',
      confirmLabel: 'Keluar',
      cancelLabel: 'Batal',
      confirmColor: AppTheme.dangerRed,
      fallbackIcon: Icons.logout_rounded,
    );

    if (confirmed != true || !mounted) return;
    final session = context.read<MyUnpamSession>();
    final mentari = context.read<MentariProvider>();
    final portal = context.read<AcademicPortalProvider>();
    final storage = context.read<StorageService>();

    await session.signOut();
    await mentari.disconnectSession();
    portal.clear();
    await AppCacheCleanupService.clearCache(storage: storage);

    if (!mounted) return;
    ThePamsToast.success(
      context,
      'Berhasil keluar & membersihkan cache sesi UNPAM.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final portal = context.watch<AcademicPortalProvider>();
    final mentari = context.watch<MentariProvider>();
    final storage = context.read<StorageService>();
    final session = context.watch<MyUnpamSession>();

    final biodata = mentari.enrichBiodataFromCourses(portal.biodata.data) ??
        portal.biodata.data ??
        session.buildFallbackBiodataFromJwt();
    final grades = portal.grades.data;

    final name = biodata?.namaMahasiswa.trim().isNotEmpty == true
        ? biodata!.namaMahasiswa.trim().toUpperCase()
        : 'MAHASISWA UNPAM';
    final nim = biodata?.nim ?? '-';
    final idKelas = biodata?.idKelas ?? '-';
    final prodiName = biodata?.programStudi?.namaProdi ?? 'Program Studi';
    final jenjang =
        biodata?.programStudi?.jenjangPendidikan?.singkatanJenjangPendidikan ??
            'S1';
    final prodiBadge = prodiName.toLowerCase().contains(jenjang.toLowerCase())
        ? prodiName.toUpperCase()
        : '$prodiName $jenjang'.toUpperCase();

    final ipkText = biodata?.ipkSemesterBerjalan?.isNotEmpty == true
        ? biodata!.ipkSemesterBerjalan!
        : (grades?.ipk ?? '0.00');
    final sksText = biodata?.sksSemesterBerjalan?.isNotEmpty == true
        ? biodata!.sksSemesterBerjalan!
        : '${grades?.mutu?.totalSksPassed ?? 0}';
    final semesterRaw = biodata?.semester?.trim() ?? '1';
    final semesterPadded = semesterRaw.padLeft(2, '0');
    final statusText =
        (biodata?.statusMahasiswa?.namaStatusMahasiswa ?? 'AKTIF')
            .toUpperCase();

    final initials = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0])
        .join()
        .toUpperCase();

    final effectiveBiodata = biodata ??
        StudentBiodata(
          nim: nim,
          namaMahasiswa: name,
          idKelas: idKelas,
          semester: semesterRaw,
          ipkSemesterBerjalan: ipkText,
          sksSemesterBerjalan: sksText,
        );

    final ssoRemaining = _computeSsoRemainingText(storage);
    final isInitialBiodataLoading = portal.biodata.isLoading && biodata == null;
    final isMetricsLoading = isInitialBiodataLoading ||
        (portal.grades.isLoading && biodata == null && grades == null);
    final isAnyPortalSyncing = portal.biodata.isLoading ||
        portal.grades.isLoading ||
        portal.academicHistory.isLoading;

    return Container(
      color: colors.canvas,
      child: ThePamsRefreshIndicator(
        color: colors.accent,
        onRefresh: _refresh,
        child: AdaptiveContentFrame(
          maxWidth: AppBreakpoints.mediumContentMaxWidth,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              CampusCurvedHeader(
                title: 'Profil Mahasiswa',
                subtitle: effectiveBiodata.nim.isNotEmpty
                    ? 'NIM ${effectiveBiodata.nim}'
                    : 'Portal Akademik UNPAM',
              ),
              const SizedBox(height: 18),
              Center(
                child: GestureDetector(
                      onTap: () => _reloadStudentPhoto(portal),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 94,
                            height: 94,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: colors.surface,
                              border:
                                  Border.all(color: colors.border, width: 3),
                            ),
                            child: CircleAvatar(
                              backgroundColor: colors.accentMuted,
                              backgroundImage: portal.studentPhotoBytes != null
                                  ? MemoryImage(portal.studentPhotoBytes!)
                                  : null,
                              child: portal.studentPhotoBytes != null
                                  ? null
                                  : portal.isLoadingStudentPhoto
                                      ? const ThePamsMiniLoader(size: 32)
                                      : Text(
                                          initials.isEmpty ? 'UN' : initials,
                                          style: TextStyle(
                                            fontSize: 28,
                                            fontWeight: FontWeight.w800,
                                            color: colors.accent,
                                          ),
                                        ),
                            ),
                          ),
                          Positioned(
                            right: 2,
                            bottom: 4,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryLight,
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: colors.surface, width: 2),
                              ),
                              child: Icon(
                                portal.studentPhotoBytes != null
                                    ? Icons.check_rounded
                                    : Icons.person_rounded,
                                color: Colors.white,
                                size: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: isInitialBiodataLoading
                      ? const ProfileIdentitySkeleton(
                          key: ValueKey('profile-id-skeleton'),
                        )
                      : Column(
                          key: const ValueKey('profile-id-loaded'),
                          children: [
                            Text(
                              name,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '$nim • $idKelas',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colors.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: colors.accentMuted,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                prodiBadge,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: colors.accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 18),
              if (isAnyPortalSyncing)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: ThePamsStatusPill(
                    message: 'Memuat profil & rekap akademik...',
                    assetPath: ThePamsLottieAssets.refresh,
                  ),
                ),

              // Kartu ID Card Mahasiswa
              ThePamsStaggeredEntry(
                index: 0,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.surfaceAlt,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 68,
                            child: StudentKtmCard(
                              biodata: effectiveBiodata,
                              photoBytes: portal.studentPhotoBytes,
                              compact: true,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'ID Card Mahasiswa',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Ketuk untuk melihat dan mengunduh',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: colors.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: colors.textPrimary,
                                          side:
                                              BorderSide(color: colors.border),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          minimumSize: const Size(0, 34),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                        ),
                                        onPressed: () =>
                                            StudentIdCardSheet.show(
                                          context,
                                          biodata: effectiveBiodata,
                                          photoBytes: portal.studentPhotoBytes,
                                        ),
                                        icon: const Icon(
                                          Icons.visibility_outlined,
                                          size: 15,
                                        ),
                                        label: const Text(
                                          'Lihat',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: colors.accentMuted,
                                          foregroundColor: colors.accent,
                                          elevation: 0,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          minimumSize: const Size(0, 34),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                        ),
                                        onPressed: () =>
                                            StudentIdCardSheet.show(
                                          context,
                                          biodata: effectiveBiodata,
                                          photoBytes: portal.studentPhotoBytes,
                                          autoDownload: true,
                                        ),
                                        icon: const Icon(
                                          Icons.download_rounded,
                                          size: 15,
                                        ),
                                        label: const Text(
                                          'Download',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              ),
              const SizedBox(height: 14),

              // 3 Kartu Metrik IPK, SKS, Semester
              ThePamsStaggeredEntry(
                index: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ProfileMetricCard(
                          icon: Icons.workspace_premium_outlined,
                          iconColor: const Color(0xFFD97706),
                          value: ipkText,
                          label: 'IPK',
                          toneIndex: 3,
                          isLoading: isMetricsLoading,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AcademicGradesScreen(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ProfileMetricCard(
                          icon: Icons.credit_card_rounded,
                          iconColor: AppTheme.primaryLight,
                          value: sksText,
                          label: 'SKS',
                          toneIndex: 2,
                          isLoading: isMetricsLoading,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AcademicGradesScreen(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ProfileMetricCard(
                          icon: Icons.calendar_month_outlined,
                          iconColor: AppTheme.successGreen,
                          value: semesterPadded,
                          label: 'Semester',
                          toneIndex: 1,
                          isLoading: isInitialBiodataLoading,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const StudentProfileScreen(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Grafik IPK & IPS
              ThePamsStaggeredEntry(
                index: 2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: GpaChartCard(
                    grades: grades,
                    academicHistory: portal.academicHistory.data,
                    fallbackIpk: double.tryParse(
                      (effectiveBiodata.ipkSemesterBerjalan ?? '')
                          .replaceAll(',', '.')
                          .trim(),
                    ),
                    isLoading: portal.grades.isLoading ||
                        portal.academicHistory.isLoading,
                    errorMessage:
                        portal.grades.error ?? portal.academicHistory.error,
                    onRefresh: () {
                      portal.fetchGrades(forceRefresh: true);
                      portal.fetchAcademicHistory();
                    },
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Kartu Data Akademik
              ThePamsStaggeredEntry(
                index: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.surfaceAlt,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color: colors.accent,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Data Akademik',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _AcademicDataRow(
                          icon: Icons.school_outlined,
                          label: 'Program Studi',
                          value: prodiName.toUpperCase(),
                          isLoading: isInitialBiodataLoading,
                        ),
                        _AcademicDataRow(
                          icon: Icons.badge_outlined,
                          label: 'ID Kelas',
                          value: idKelas,
                          isLoading: isInitialBiodataLoading,
                        ),
                        _AcademicDataRow(
                          icon: Icons.calendar_today_outlined,
                          label: 'Semester Terakhir',
                          value: semesterPadded,
                          isLoading: isInitialBiodataLoading,
                        ),
                        _AcademicDataRow(
                          icon: Icons.verified_user_outlined,
                          label: 'Status',
                          value: statusText,
                          valueColor: AppTheme.successGreen,
                          showDivider: false,
                          isLoading: isInitialBiodataLoading,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Kartu Biodata & Profil Mahasiswa
              ThePamsStaggeredEntry(
                index: 4,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const StudentProfileScreen(),
                      ),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: colors.accentMuted,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.badge_outlined,
                              color: colors.accent,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Biodata & Profil Mahasiswa',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Data pribadi, orang tua/wali, NIK, & pendidikan asal',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: colors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Kartu Ringkasan Keuangan & Tagihan
              ThePamsStaggeredEntry(
                index: 4,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const StudentFinanceScreen(),
                      ),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: colors.accentMuted,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.account_balance_wallet_rounded,
                              color: colors.accent,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Keuangan & Tagihan',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  portal.finance.hasData
                                      ? (portal.finance.data!.isAllPaid
                                          ? 'Semua tagihan semester lunas'
                                          : 'Sisa ${portal.finance.data!.unpaidCount} tagihan belum lunas')
                                      : 'Cek tagihan SPP, angsuran, & nomor VA',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: colors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Kartu Reset Sesi Portal (API Key Aman)
              ThePamsStaggeredEntry(
                index: 5,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: _confirmResetPortalSessionKeepAiKeys,
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: colors.warningMuted,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.restart_alt_rounded,
                              color: AppTheme.accentGold,
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Reset Sesi Portal (API Key Aman)',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Bersihkan cookie Cloudflare & login ulang OTP tanpa hapus API Key AI',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: colors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Kartu Status Akun Kampus
              ThePamsStaggeredEntry(
                index: 4,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: session.isRefreshing
                        ? null
                        : () => reconnectPortal(context, _refresh),
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: colors.successMuted,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.vpn_key_outlined,
                              color: AppTheme.successGreen,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Status Akun Kampus',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Akun Satu UNPAM & Mentari',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: colors.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  ssoRemaining,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: ssoRemaining.contains('kedaluwarsa') ||
                                            ssoRemaining.contains('Belum')
                                        ? AppTheme.accentGold
                                        : AppTheme.successGreen,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: colors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Menu Aksi Bawah
              ThePamsStaggeredEntry(
                index: 5,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.surfaceAlt,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        Builder(
                          builder: (ctx) {
                            var isAdmin = false;
                            try {
                              isAdmin =
                                  ctx.watch<ChatProvider>().session?.isAdmin ??
                                      false;
                            } on ProviderNotFoundException {
                              isAdmin = false;
                            }
                            if (!isAdmin) return const SizedBox.shrink();
                            return Column(
                              children: [
                                _ProfileActionTile(
                                  icon: Icons.dashboard_rounded,
                                  title: 'Dashboard Admin',
                                  onTap: () => Navigator.of(ctx).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          const AdminDashboardScreen(),
                                    ),
                                  ),
                                ),
                                Divider(height: 1, color: colors.border),
                              ],
                            );
                          },
                        ),
                        _ProfileActionTile(
                          icon: Icons.fingerprint_rounded,
                          title: 'Biometric Vault',
                          onTap: () => BiometricVaultSheet.show(context),
                        ),
                        Divider(height: 1, color: colors.border),
                        _ProfileActionTile(
                          icon: Icons.auto_awesome_rounded,
                          title: 'Pengaturan AI (Gemini, Groq, OpenRouter)',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const AiAssistantScreen(
                                openModelSelectorOnStart: true,
                              ),
                            ),
                          ),
                        ),
                        Divider(height: 1, color: colors.border),
                        SwitchListTile.adaptive(
                          secondary: Icon(
                            Icons.notifications_active_outlined,
                            color: colors.textMuted,
                            size: 20,
                          ),
                          title: Text(
                            'Pantau Forum di Latar Belakang',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            _backgroundWatcherSubtitle(storage),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: colors.textMuted,
                            ),
                          ),
                          value: _isBackgroundWatcherEnabled,
                          onChanged: (val) async {
                            setState(() => _isBackgroundWatcherEnabled = val);
                            await BackgroundWatcherService().setEnabled(
                              val,
                              prefs: storage.rawPreferences,
                            );
                            if (!context.mounted) return;
                            ThePamsToast.info(
                              context,
                              val
                                  ? 'Pemantau forum latar belakang diaktifkan (cek berkala ±15 menit).'
                                  : 'Pemantau forum latar belakang dimatikan.',
                            );
                          },
                        ),
                        Divider(height: 1, color: colors.border),
                        _ProfileActionTile(
                          icon: Icons.system_update_rounded,
                          title: _isCheckingUpdate
                              ? 'Memeriksa Pembaruan...'
                              : 'Cek Pembaruan Aplikasi',
                          isLoading: _isCheckingUpdate,
                          subtitle: _patchLabel,
                          onTap: _isCheckingUpdate
                              ? () {}
                              : _checkForUpdatesManually,
                        ),
                        Divider(height: 1, color: colors.border),
                        _ProfileActionTile(
                          icon: Icons.info_outline_rounded,
                          title: 'Tentang Pengembang',
                          onTap: _showAboutDialog,
                        ),
                        Divider(height: 1, color: colors.border),
                        _ProfileActionTile(
                          icon: Icons.cleaning_services_rounded,
                          title: 'Hapus Cache Aplikasi',
                          onTap: _confirmClearCache,
                        ),
                        Divider(height: 1, color: colors.border),
                        _ProfileActionTile(
                          icon: Icons.logout_rounded,
                          title: 'Keluar Akun',
                          isDanger: true,
                          showChevron: false,
                          onTap: _confirmLogout,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileIdentitySkeleton extends StatelessWidget {
  const ProfileIdentitySkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const ThePamsShimmer(
      child: Column(
        children: [
          ShimmerSkeletonBox(width: 184, height: 18, borderRadius: 6),
          SizedBox(height: 6),
          ShimmerSkeletonBox(width: 132, height: 12, borderRadius: 6),
          SizedBox(height: 10),
          ShimmerSkeletonBox(width: 152, height: 24, borderRadius: 10),
        ],
      ),
    );
  }
}

class _ProfileMetricCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;
  final int toneIndex;
  final bool isLoading;
  final VoidCallback onTap;

  const _ProfileMetricCard({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
    this.toneIndex = 0,
    this.isLoading = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, toneIndex);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: tone.background,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Color.lerp(tone.background, tone.accent, 0.14)!,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: tone.accent, size: 18),
            ),
            const SizedBox(height: 8),
            isLoading
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 3),
                    child: ThePamsShimmer(
                      child: ShimmerSkeletonBox(
                        width: 44,
                        height: 18,
                        borderRadius: 6,
                      ),
                    ),
                  )
                : Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                    ),
                  ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 11.5, color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _AcademicDataRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final bool showDivider;
  final bool isLoading;

  const _AcademicDataRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
    this.showDivider = true,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colors.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 17, color: colors.textMuted),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(fontSize: 11, color: colors.textMuted),
                    ),
                    const SizedBox(height: 1),
                    isLoading
                        ? const Padding(
                            padding: EdgeInsets.only(top: 3),
                            child: ThePamsShimmer(
                              child: ShimmerSkeletonBox(
                                width: 132,
                                height: 14,
                                borderRadius: 6,
                              ),
                            ),
                          )
                        : Text(
                            value,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: valueColor ?? colors.textPrimary,
                            ),
                          ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (showDivider) Divider(height: 1, color: colors.border),
      ],
    );
  }
}

class _ProfileActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool isDanger;
  final bool showChevron;
  final bool isLoading;
  final String? subtitle;
  final VoidCallback onTap;

  const _ProfileActionTile({
    required this.icon,
    required this.title,
    this.isDanger = false,
    this.showChevron = true,
    this.isLoading = false,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final fg = isDanger ? AppTheme.dangerRed : colors.textPrimary;
    return ListTile(
      leading: Icon(icon,
          color: isDanger ? AppTheme.dangerRed : colors.textMuted, size: 20),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: TextStyle(fontSize: 12, color: colors.textMuted),
            ),
      trailing: isLoading
          ? const ThePamsMiniLoader(
              size: 18,
              assetPath: ThePamsLottieAssets.refresh,
            )
          : showChevron
              ? Icon(
                  Icons.chevron_right_rounded,
                  color: colors.textMuted,
                  size: 20,
                )
              : null,
      onTap: onTap,
    );
  }
}

/// Dialog informasi aplikasi, versi terpasang, serta identitas & kontak pengembang.
class AboutDeveloperDialog extends StatefulWidget {
  static const String developerName = 'codewithtama';
  static const String developerEmail = 'tamavons12@gmail.com';

  const AboutDeveloperDialog({super.key});

  @override
  State<AboutDeveloperDialog> createState() => _AboutDeveloperDialogState();
}

class _AboutDeveloperDialogState extends State<AboutDeveloperDialog> {
  String? _versionLabel;

  @override
  void initState() {
    super.initState();
    _loadPackageInfo();
  }

  Future<void> _loadPackageInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      final label = info.buildNumber.isNotEmpty
          ? 'v${info.version} (Build ${info.buildNumber})'
          : 'v${info.version}';
      setState(() => _versionLabel = label);
    } catch (_) {
      // Abaikan jika PackageInfo belum tersedia di lingkungan pengujian.
    }
  }

  Future<void> _copyEmail() async {
    await Clipboard.setData(
      const ClipboardData(text: AboutDeveloperDialog.developerEmail),
    );
    if (mounted) {
      ThePamsToast.success(context, 'Email pengembang disalin.');
    }
  }

  Future<void> _sendFeedbackEmail() async {
    final versionSuffix =
        _versionLabel != null ? ' ($_versionLabel)' : '';
    final uri = Uri(
      scheme: 'mailto',
      path: AboutDeveloperDialog.developerEmail,
      queryParameters: {
        'subject': 'Masukan The PAMs Mobile$versionSuffix',
      },
    );
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        await _copyEmail();
      }
    } catch (_) {
      await _copyEmail();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.accentMuted,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.school_rounded,
              color: context.appColors.accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tentang The PAMs Mobile',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                if (_versionLabel != null)
                  Text(
                    _versionLabel!,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: colors.textMuted,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Aplikasi perkuliahan dan akademik terpadu untuk mahasiswa Universitas Pamulang. Terhubung langsung dengan Satu UNPAM, My UNPAM, dan Mentari.',
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 16,
                      color: context.appColors.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pengembang',
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.textMuted,
                            ),
                          ),
                          Text(
                            AboutDeveloperDialog.developerName,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _copyEmail,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Icon(
                          Icons.email_outlined,
                          size: 16,
                          color: context.appColors.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Email',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colors.textMuted,
                                ),
                              ),
                              Text(
                                AboutDeveloperDialog.developerEmail,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.copy_rounded,
                          size: 15,
                          color: colors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: _sendFeedbackEmail,
          icon: const Icon(Icons.mail_outline_rounded, size: 17),
          label: const Text('Kirim Masukan'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
      ],
    );
  }
}
