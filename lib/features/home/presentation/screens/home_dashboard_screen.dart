import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/providers/theme_provider.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/portal_token_utils.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';
import '../../../academic/data/my_unpam_session.dart';
import '../../../academic/presentation/providers/academic_portal_provider.dart';
import '../../../academic/presentation/screens/academic_grades_screen.dart';
import '../../../academic/presentation/screens/student_profile_screen.dart';
import '../../../academic/presentation/widgets/sso_auth_modal.dart';
import '../../../ai_assistant/presentation/providers/ai_provider.dart';
import '../../../ai_assistant/presentation/screens/ai_assistant_screen.dart';
import '../../../ai_assistant/presentation/screens/ai_paraphrase_screen.dart';
import '../../../mentari/domain/models/mentari_course_model.dart';
import '../../../mentari/domain/models/mentari_interactive_models.dart';
import '../../../mentari/domain/models/mentari_module_model.dart';
import '../../../mentari/presentation/providers/mentari_provider.dart';
import '../../../mentari/presentation/screens/mentari_course_detail_screen.dart';
import '../../../mentari/presentation/screens/mentari_native_forum_screen.dart';
import '../../../schedule/domain/models/schedule_model.dart';
import '../../../schedule/presentation/providers/schedule_provider.dart';

/// Unified Super-App Home Dashboard bergaya Clean Soft-Elevated Academic.
class HomeDashboardScreen extends StatefulWidget {
  final ValueChanged<int> onSwitchTab;
  final VoidCallback onCheckUpdate;
  final VoidCallback onOpenAiTools;

  const HomeDashboardScreen({
    super.key,
    required this.onSwitchTab,
    required this.onCheckUpdate,
    required this.onOpenAiTools,
  });

  /// Ucapan waktu Indonesia yang akurat (04:00–10:59 pagi, 11:00–14:59 siang, 15:00–17:59 sore, 18:00–03:59 malam).
  static String greetingForHour(int hour) {
    final h = hour % 24;
    if (h >= 4 && h < 11) return 'Selamat pagi,';
    if (h >= 11 && h < 15) return 'Selamat siang,';
    if (h >= 15 && h < 18) return 'Selamat sore,';
    return 'Selamat malam,';
  }

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen>
    with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  Timer? _greetingTimer;
  int _lastGreetingHour = DateTime.now().toLocal().hour;

  String _searchQuery = '';
  bool _dismissedAiKeyBanner = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _greetingTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      final currentHour = DateTime.now().toLocal().hour;
      if (currentHour != _lastGreetingHour && mounted) {
        setState(() => _lastGreetingHour = currentHour);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 650), () {
        if (!mounted) return;
        _bootstrapData();
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final currentHour = DateTime.now().toLocal().hour;
      if (currentHour != _lastGreetingHour) {
        setState(() => _lastGreetingHour = currentHour);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _greetingTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _bootstrapData() async {
    final session = context.read<MyUnpamSession>();
    final storage = context.read<StorageService>();
    final portal = context.read<AcademicPortalProvider>();
    final mentari = context.read<MentariProvider>();
    final schedule = context.read<ScheduleProvider>();

    final hasSatuContext = storage.getSatuUnpamToken() != null ||
        storage.getSatuUnpamSsoTicket() != null ||
        storage.getSatuUnpamCookies() != null;
    final myTokenExpired = session.myUnpamAuthToken == null ||
        !PortalTokenUtils.isTokenFresh(
          session.myUnpamAuthToken,
          leeway: const Duration(minutes: 2),
        );
    final shouldRefreshPortal = hasSatuContext && myTokenExpired;

    if ((!portal.biodata.hasData || shouldRefreshPortal) &&
        !portal.biodata.isLoading) {
      unawaited(portal.fetchBiodata(forceRefresh: shouldRefreshPortal));
    }
    if (portal.studentPhotoBytes == null && !portal.isLoadingStudentPhoto) {
      unawaited(portal.fetchStudentPhoto());
    }
    final mentariNeedsSync =
        mentari.hasActiveSession ||
        !mentari.hasCourses ||
        (hasSatuContext && !storage.hasMentariToken);
    if (mentariNeedsSync && !mentari.isLoading) {
      unawaited(
        mentari.fetchCourses(forceRefresh: true),
      );
    }
    if (!schedule.hasSchedules && !schedule.isScheduleLoading) {
      unawaited(schedule.syncScheduleWithPortal());
    }
  }

  Future<void> _refreshAll() async {
    final portal = context.read<AcademicPortalProvider>();
    final mentari = context.read<MentariProvider>();
    final schedule = context.read<ScheduleProvider>();

    await Future.wait([
      portal.refreshAll(),
      mentari.fetchCourses(forceRefresh: true),
      schedule.syncScheduleWithPortal(forceRefresh: true),
    ]);

    if (!mounted) return;
    if (mentari.needsCloudflareVerify) {
      ThePamsToast.error(
        context,
        'Sesi Mentari butuh verifikasi Cloudflare / login ulang.',
      );
    } else if (mentari.error != null || portal.biodata.error != null) {
      ThePamsToast.info(
        context,
        'Sebagian data gagal dimuat. Periksa koneksi atau sesi portal.',
      );
    } else {
      ThePamsToast.success(context, 'Data Beranda berhasil diperbarui.');
    }
  }

  Widget _buildForumNotifStatusBar(
    BuildContext context,
    MentariProvider mentari,
    AppColorTokens colors,
  ) {
    final checkedAt = mentari.lastForumScanCompletedAt;
    final timeStr = checkedAt != null
        ? '${checkedAt.hour.toString().padLeft(2, '0')}:${checkedAt.minute.toString().padLeft(2, '0')}'
        : null;
    final statusText = mentari.isSyncingTopicsAndNotifs
        ? 'Sedang memindai forum diskusi semua MK...'
        : timeStr != null
            ? 'Cek $timeStr • ${mentari.lastScannedCourseCount} MK • ${mentari.lastScannedForumCount} forum • ${mentari.lastScannedTopicCount} topik • ${mentari.lastScannedReplyCount} balasan'
            : 'Belum memindai balasan forum';
    final scanNote = mentari.lastForumScanNote;

    final statusTone = PastelCardTone.of(context, 2);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: statusTone.background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (mentari.isSyncingTopicsAndNotifs)
                const ThePamsMiniLoader(
                  size: 18,
                  assetPath: ThePamsLottieAssets.refresh,
                )
              else
                Icon(
                  Icons.forum_outlined,
                  size: 16,
                  color: colors.accent,
                ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: colors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          if (scanNote != null && scanNote.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              scanNote,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppTheme.dangerRed,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (scanNote != null &&
                  scanNote.toLowerCase().contains('cloudflare'))
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    side: const BorderSide(color: AppTheme.dangerRed),
                    foregroundColor: AppTheme.dangerRed,
                  ),
                  onPressed: mentari.isSyncingTopicsAndNotifs
                      ? null
                      : () async {
                          final cleared = await CloudflareClearanceModal.show(
                            context,
                            targetUrl: ApiConstants.mentariBaseUrl,
                            portalTitle: 'Mentari LMS',
                          );
                          if (cleared == true && context.mounted) {
                            mentari.clearCloudflareFlag();
                            await mentari.syncForumTopicsAndNotifications(
                              forceRefresh: true,
                            );
                          }
                        },
                  icon: const Icon(Icons.verified_user_outlined, size: 15),
                  label: const Text(
                    'Verifikasi Mentari',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  side: BorderSide(color: colors.border),
                  foregroundColor: colors.textPrimary,
                ),
                onPressed: () async {
                  final notif = NotificationService();
                  final sent = await notif.showTestPopupNotification();
                  final channelEligible = sent
                      ? await notif.isChannelHeadsUpEligible(
                          NotificationService.forumReplyChannelId,
                        )
                      : false;
                  if (!context.mounted) return;
                  if (sent && channelEligible) {
                    ThePamsToast.info(
                      context,
                      'Pop-up tes dikirim. Jika hanya masuk laci, ketuk tombol Atur Pop-Up di sebelah.',
                    );
                  } else {
                    await _showHeadsUpSettingsDialog(
                      context,
                      permissionGranted: sent,
                      channelEligible: channelEligible,
                    );
                  }
                },
                icon: const Icon(Icons.notifications_active_outlined, size: 15),
                label: const Text(
                  'Tes Pop-Up',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  side: BorderSide(color: colors.border),
                  foregroundColor: colors.textPrimary,
                ),
                onPressed: () async {
                  final notif = NotificationService();
                  final permitted = await notif.areNotificationsEnabled();
                  final channelEligible = await notif.isChannelHeadsUpEligible(
                    NotificationService.forumReplyChannelId,
                  );
                  if (!context.mounted) return;
                  await _showHeadsUpSettingsDialog(
                    context,
                    permissionGranted: permitted,
                    channelEligible: channelEligible,
                  );
                },
                icon: const Icon(Icons.tune_rounded, size: 15),
                label: const Text(
                  'Atur Pop-Up',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showHeadsUpSettingsDialog(
    BuildContext context, {
    required bool permissionGranted,
    required bool channelEligible,
  }) async {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final statusTitle = !permissionGranted
        ? 'Izin Notifikasi Belum Aktif'
        : !channelEligible
            ? 'Prioritas Kanal Notifikasi Terbatas'
            : 'Aktifkan Pop-Up & Layar Kunci HP';
    final statusBody = !permissionGranted
        ? 'Izin notifikasi The PAMs belum aktif di Android. Aktifkan izin notifikasi terlebih dahulu.'
        : !channelEligible
            ? 'Kanal "Balasan Forum Diskusi" saat ini tidak berprioritas Tinggi/Mendesak di sistem HP sehingga hanya masuk ke laci.'
            : 'Pada beberapa HP (Xiaomi/HyperOS, OPPO, vivo, Realme, Samsung), notifikasi mengambang di layar dan layar kunci perlu diaktifkan manual di Pengaturan Sistem:\n\n'
                '1. Ketuk "Pengaturan Kanal" di bawah.\n'
                '2. Aktifkan Notifikasi Mengambang / Pop on screen.\n'
                '3. Aktifkan Tampilkan di Layar Kunci (Lock screen).';

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(statusTitle),
        content: Text(
          statusBody,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.textMuted,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Tutup'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await NotificationService().openAppNotificationSettings();
            },
            child: const Text('Pengaturan App'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await NotificationService().openChannelNotificationSettings(
                NotificationService.forumReplyChannelId,
              );
            },
            child: const Text('Pengaturan Kanal'),
          ),
        ],
      ),
    );
  }

  String _greetingText() {
    return HomeDashboardScreen.greetingForHour(DateTime.now().toLocal().hour);
  }

  String _formatStudentName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Mahasiswa UNPAM';
    return trimmed
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty
            ? w
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  String _initialsFromName(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'TP';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  void _showNotificationsSheet() {
    final colors = context.appColors;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Consumer<MentariProvider>(
        builder: (_, mentari, __) {
          final activeDeadlines = mentari.extractPendingDeadlines();
          final summary = mentari.getPendingSummaryCounts();
          final forumReplies = mentari.forumReplyNotifications;
          final hasNothing = activeDeadlines.isEmpty && forumReplies.isEmpty;

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.68,
            minChildSize: 0.42,
            maxChildSize: 0.9,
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
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const ThePamsLottie(
                        assetPath: ThePamsLottieAssets.notification,
                        size: 46,
                        repeat: true,
                        fallbackIcon: Icons.notifications_active_rounded,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Jadwal Tugas Aktif & Forum',
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                            Text(
                              hasNothing
                                  ? 'Belum ada tugas aktif atau balasan baru'
                                  : '${summary.total} Jadwal Tugas Aktif • ${forumReplies.length} Balasan Forum',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: hasNothing
                                    ? colors.textMuted
                                    : colors.accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          widget.onCheckUpdate();
                        },
                        icon: const Icon(Icons.system_update_rounded, size: 16),
                        label: const Text('Update'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildForumNotifStatusBar(ctx, mentari, colors),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ThePamsRefreshIndicator(
                      onRefresh: () => mentari.syncForumTopicsAndNotifications(
                        forceRefresh: true,
                      ),
                      child: hasNothing
                          ? ListView(
                              controller: scrollCtrl,
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                const SizedBox(height: 56),
                                Icon(
                                  Icons.task_alt_rounded,
                                  size: 44,
                                  color: AppTheme.successGreen
                                      .withValues(alpha: 0.85),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Belum Ada Tugas Aktif',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Forum diskusi pertemuan yang belum dibuka dosen tidak dihitung sebagai tugas.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                            )
                          : ListView(
                              controller: scrollCtrl,
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                              if (forumReplies.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    'Balasan Forum Diskusi (${forumReplies.length})',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                ),
                                for (final r in forumReplies) ...[
                                  InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              MentariNativeForumScreen(
                                            module: MentariModuleModel(
                                              id: int.tryParse(r.subSectionId) ??
                                                  0,
                                              name: r.topicTitle.isNotEmpty
                                                  ? r.topicTitle
                                                  : 'Forum Diskusi',
                                              rawId: r.subSectionId,
                                              type: MentariModuleType.forum,
                                              kodeTemplate: 'FORUM_DISKUSI',
                                            ),
                                            courseTitle: r.courseName,
                                            sectionTitle: r.sectionTitle,
                                            courseCode: r.courseCode,
                                            initialTopicId: r.topicId,
                                            highlightReplyId: r.id,
                                          ),
                                        ),
                                      );
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: PastelCardTone.of(
                                          ctx,
                                          r.id.hashCode.abs(),
                                        ).background,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Icon(
                                            Icons.forum_rounded,
                                            color: colors.accent,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${r.authorName} (${r.roleLabel})',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w800,
                                                    color: colors.textPrimary,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${r.courseName} • ${r.sectionTitle}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: colors.accent,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  r.contentPreview,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: colors.textMuted,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Icon(
                                            Icons.chevron_right_rounded,
                                            color: colors.textMuted,
                                            size: 18,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                const SizedBox(height: 8),
                              ],
                              if (activeDeadlines.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Text(
                                    'Jadwal Tugas Aktif (${activeDeadlines.length})',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                ),
                                for (final d in activeDeadlines) ...[
                                  InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      widget.onSwitchTab(3);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: PastelCardTone.of(
                                          ctx,
                                          d.id.hashCode.abs(),
                                        ).background,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.assignment_late_rounded,
                                            color: AppTheme.accentGold,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  d.namaTugas,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: colors.textPrimary,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  d.namaMataKuliah,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    color: colors.textMuted,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                              ],
                            ],
                          ),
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
    final searchTrimmed = _searchQuery.trim().toLowerCase();
    final width = MediaQuery.sizeOf(context).width;
    final hPad = AppBreakpoints.horizontalPaddingFor(width);

    return SafeArea(
      bottom: false,
      child: ThePamsRefreshIndicator(
        color: context.appColors.accent,
        onRefresh: _refreshAll,
        child: AdaptiveContentFrame(
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 28),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    Consumer3<ThemeProvider, AcademicPortalProvider,
                        MentariProvider>(
                      builder: (ctx, themeProv, portal, mentari, _) {
                        final biodata =
                            mentari.enrichBiodataFromCourses(
                                  portal.biodata.data,
                                ) ??
                                portal.biodata.data;
                        final rawName = biodata?.namaMahasiswa.trim() ?? '';
                        final studentName = rawName.isNotEmpty
                            ? _formatStudentName(rawName)
                            : 'Mahasiswa UNPAM';
                        return _HomeHeader(
                          greeting: _greetingText(),
                          studentName: studentName,
                          initials: _initialsFromName(studentName),
                          photoBytes: portal.studentPhotoBytes,
                          isLoadingBiodata:
                              portal.biodata.isLoading && rawName.isEmpty,
                          isDarkMode: themeProv.isDarkMode,
                          hasNotif:
                              mentari.getPendingSummaryCounts().total > 0 ||
                                  mentari.forumReplyNotifications.isNotEmpty,
                          onTapProfile: () {
                            Navigator.of(ctx).push(
                              MaterialPageRoute(
                                builder: (_) => const StudentProfileScreen(),
                              ),
                            );
                          },
                          onToggleTheme: () {
                            HapticFeedback.selectionClick();
                            themeProv.toggleTheme();
                          },
                          onTapNotif: _showNotificationsSheet,
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    Consumer2<MyUnpamSession, MentariProvider>(
                      builder: (ctx, session, mentari, _) {
                        if (session.needsLogin && mentari.hasCourses) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Container(
                              decoration: BoxDecoration(
                                color: ctx.appColors.surfaceAlt,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.sync_lock_rounded,
                                    color: AppTheme.accentGold,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Sesi My UNPAM perlu dihubungkan ulang.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: ctx.appColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () async {
                                      final ok =
                                          await SsoAuthModal.show(context);
                                      if (ok == true && mounted) {
                                        unawaited(_refreshAll());
                                      }
                                    },
                                    child: const Text(
                                      'Hubungkan',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                    Consumer<AiProvider?>(
                      builder: (ctx, ai, _) {
                        if (ai == null ||
                            ai.hasAnyCustomApiKey ||
                            _dismissedAiKeyBanner) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: AiApiKeyReminderBanner(
                            onConfigureTap: () {
                              Navigator.of(ctx).push(
                                MaterialPageRoute(
                                  builder: (_) => const AiAssistantScreen(
                                    openModelSelectorOnStart: true,
                                  ),
                                ),
                              );
                            },
                            onDismissTap: () =>
                                setState(() => _dismissedAiKeyBanner = true),
                          ),
                        );
                      },
                    ),
                    Consumer<MentariProvider>(
                      builder: (_, mentari, __) => _MentariOverviewBanner(
                        courses: mentari.courses,
                        pendingTotal: mentari.getPendingSummaryCounts().total,
                        syncStatusLabel: mentari.syncStatusLabel,
                        isLoading: mentari.isLoadingCourses,
                        isSyncingForum: mentari.isSyncingTopicsAndNotifs,
                        onRefresh: () {
                          HapticFeedback.lightImpact();
                          mentari.fetchCourses(forceRefresh: true);
                        },
                        onOpenMentari: () => widget.onSwitchTab(3),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Consumer<AcademicPortalProvider>(
                      builder: (ctx, portal, __) {
                        final history = portal.academicHistory.data;
                        final subtitleText =
                            history != null && history.semesters.isNotEmpty
                                ? 'IPK, IPS & KHS • ${history.semesters.length} Semester'
                                : 'Ketuk untuk melihat IPK, IPS & KHS';
                        final tone = PastelCardTone.of(ctx, 1);
                        final colors = ctx.appColors;
                        return InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () {
                            Navigator.of(ctx).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const AcademicGradesScreen(),
                              ),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: tone.background,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Rangkuman Nilai',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: colors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        subtitleText,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          color: colors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tone.accent,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Text(
                                    'Lihat Nilai',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    Consumer<MentariProvider>(
                      builder: (ctx, mentari, __) {
                        final replies =
                            mentari.undismissedForumReplyNotifications;
                        if (replies.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: _ForumRepliesHomeSection(
                            replies: replies,
                            onOpenReply: (r) {
                              Navigator.of(ctx).push(
                                MaterialPageRoute(
                                  builder: (_) => MentariNativeForumScreen(
                                    module: MentariModuleModel(
                                      id: int.tryParse(r.subSectionId) ??
                                          r.subSectionId.hashCode,
                                      name: r.topicTitle.isNotEmpty
                                          ? r.topicTitle
                                          : 'Forum Diskusi',
                                      rawId: r.subSectionId,
                                      type: MentariModuleType.forum,
                                      kodeTemplate: 'FORUM_DISKUSI',
                                    ),
                                    courseTitle: r.courseName,
                                    sectionTitle: r.sectionTitle,
                                    courseCode: r.courseCode,
                                    initialTopicId: r.topicId,
                                    highlightReplyId: r.id,
                                  ),
                                ),
                              );
                            },
                            onDismiss: (r) =>
                                mentari.dismissForumReplyNotification(r.id),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    const _AiQuickBar(),
                    const SizedBox(height: 14),
                    _GlobalSearchBar(
                      controller: _searchController,
                      query: _searchQuery,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      onClear: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),
                    const SizedBox(height: 16),
                    Consumer2<MentariProvider, ScheduleProvider>(
                      builder: (_, mentari, schedule, __) =>
                          _VerticalMentariCoursesSection(
                        courses: mentari.courses,
                        mentari: mentari,
                        schedules: schedule.schedules,
                        searchQuery: searchTrimmed,
                        isLoading: mentari.isLoadingCourses,
                        onRefresh: () =>
                            mentari.fetchCourses(forceRefresh: true),
                        onOpenAllCourses: () => widget.onSwitchTab(3),
                      ),
                    ),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  final String greeting;
  final String studentName;
  final String initials;
  final Uint8List? photoBytes;
  final bool isLoadingBiodata;
  final bool isDarkMode;
  final bool hasNotif;
  final VoidCallback onTapProfile;
  final VoidCallback onToggleTheme;
  final VoidCallback onTapNotif;

  const _HomeHeader({
    required this.greeting,
    required this.studentName,
    required this.initials,
    this.photoBytes,
    this.isLoadingBiodata = false,
    required this.isDarkMode,
    required this.hasNotif,
    required this.onTapProfile,
    required this.onToggleTheme,
    required this.onTapNotif,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final hasPhoto = photoBytes != null && photoBytes!.isNotEmpty;
    final avatarCircle = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: colors.accentMuted,
        shape: BoxShape.circle,
        border: Border.all(
          color: colors.accent.withValues(alpha: 0.28),
          width: 1.5,
        ),
      ),
      alignment: Alignment.center,
      child: hasPhoto
          ? ClipOval(
              child: Image.memory(
                photoBytes!,
                width: 42,
                height: 42,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => Text(
                  initials,
                  style: TextStyle(
                    color: colors.accent,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
            )
          : Text(
              initials,
              style: TextStyle(
                color: colors.accent,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
    );

    return Row(
      children: [
        InkWell(
          onTap: onTapProfile,
          borderRadius: BorderRadius.circular(26),
          child: !hasPhoto && isLoadingBiodata
              ? ThePamsShimmer(child: avatarCircle)
              : avatarCircle,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: InkWell(
            onTap: onTapProfile,
            borderRadius: BorderRadius.circular(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  greeting,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: isLoadingBiodata
                      ? const ThePamsShimmer(
                          key: ValueKey('header-name-shimmer'),
                          child: Padding(
                            padding: EdgeInsets.only(top: 4),
                            child: ShimmerSkeletonBox(
                              width: 148,
                              height: 16,
                              borderRadius: 6,
                            ),
                          ),
                        )
                      : Text(
                          studentName,
                          key: const ValueKey('header-name-text'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                            letterSpacing: -0.25,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: isDarkMode ? 'Mode Terang' : 'Mode Gelap',
          onPressed: onToggleTheme,
          icon: Icon(
            isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_outlined,
            color: colors.textPrimary,
            size: 22,
          ),
        ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              tooltip: 'Notifikasi',
              onPressed: onTapNotif,
              icon: Icon(
                Icons.notifications_none_rounded,
                color: colors.textPrimary,
                size: 23,
              ),
            ),
            if (hasNotif)
              Positioned(
                right: 11,
                top: 11,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppTheme.dangerRed,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _GlobalSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final String query;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const _GlobalSearchBar({
    required this.controller,
    required this.query,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: TextStyle(color: colors.textPrimary, fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Cari mata kuliah Mentari...',
          hintStyle: TextStyle(color: colors.textMuted, fontSize: 14),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: colors.textMuted,
            size: 20,
          ),
          suffixIcon: query.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.close_rounded, color: colors.textMuted),
                  onPressed: onClear,
                )
              : null,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        ),
      ),
    );
  }
}

class _ForumRepliesHomeSection extends StatelessWidget {
  final List<MentariForumReplyNotificationModel> replies;
  final void Function(MentariForumReplyNotificationModel reply) onOpenReply;
  final void Function(MentariForumReplyNotificationModel reply) onDismiss;

  const _ForumRepliesHomeSection({
    required this.replies,
    required this.onOpenReply,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final visible = replies.take(10).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.mark_chat_unread_rounded, size: 16, color: colors.accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Balasan Forum (${replies.length})',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < visible.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _ForumReplyHomeCard(
            reply: visible[i],
            onOpen: () => onOpenReply(visible[i]),
            onDismiss: () => onDismiss(visible[i]),
          ),
        ],
      ],
    );
  }
}

class _ForumReplyHomeCard extends StatelessWidget {
  final MentariForumReplyNotificationModel reply;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  const _ForumReplyHomeCard({
    required this.reply,
    required this.onOpen,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, reply.id.hashCode.abs());
    final isLecturer = reply.roleLabel == 'Dosen';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        reply.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: colors.accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: (isLecturer
                                ? AppTheme.accentGold
                                : colors.accent)
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        reply.roleLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: isLecturer
                              ? AppTheme.accentGold
                              : colors.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                tooltip: 'Tandai dibaca',
                onPressed: onDismiss,
                icon: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
          Text(
            '${reply.courseName} • ${reply.sectionTitle}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            reply.contentPreview,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: colors.textPrimary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              ),
              onPressed: onOpen,
              icon: const Icon(Icons.visibility_outlined, size: 15),
              label: const Text(
                'Lihat Diskusi',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class HomeHeroLoadingSkeleton extends StatelessWidget {
  const HomeHeroLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const ThePamsMiniLoader(
                size: 22,
                assetPath: ThePamsLottieAssets.runRex,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Menghubungkan & memuat ringkasan Mentari...',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colors.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const ThePamsShimmer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShimmerSkeletonBox(width: 140, height: 22, borderRadius: 999),
                SizedBox(height: 12),
                ShimmerSkeletonBox(width: 210, height: 20, borderRadius: 8),
                SizedBox(height: 8),
                ShimmerSkeletonBox(
                  width: double.infinity,
                  height: 14,
                  borderRadius: 8,
                ),
                SizedBox(height: 16),
                ShimmerSkeletonBox(width: 132, height: 36, borderRadius: 11),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MentariOverviewBanner extends StatelessWidget {
  final List<MentariCourseModel> courses;
  final int pendingTotal;
  final String syncStatusLabel;
  final bool isLoading;
  final bool isSyncingForum;
  final VoidCallback onRefresh;
  final VoidCallback onOpenMentari;

  const _MentariOverviewBanner({
    required this.courses,
    required this.pendingTotal,
    required this.syncStatusLabel,
    required this.isLoading,
    this.isSyncingForum = false,
    required this.onRefresh,
    required this.onOpenMentari,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, 2);
    final Widget child;
    if (isLoading && courses.isEmpty) {
      child = const HomeHeroLoadingSkeleton(key: ValueKey('hero-skeleton'));
    } else if (courses.isEmpty) {
      child = Container(
        key: const ValueKey('hero-empty'),
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: tone.background,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Mentari E-Learning',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Hubungkan akun Satu UNPAM (SSO) untuk membuka Mentari LMS, Jadwal, Presensi, dan Asisten AI.',
              style: TextStyle(color: colors.textMuted, fontSize: 12.5),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: tone.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () async {
                final ok = await SsoAuthModal.show(context);
                if (ok == true && context.mounted) {
                  onRefresh();
                }
              },
              icon: const Icon(Icons.login_rounded, size: 18),
              label: const Text(
                'Masuk Satu UNPAM (SSO)',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
    } else {
      final hasPending = pendingTotal > 0;
      child = Container(
        key: const ValueKey('hero-loaded'),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
        decoration: BoxDecoration(
          color: tone.background,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: tone.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        hasPending
                            ? Icons.pending_actions_rounded
                            : Icons.verified_rounded,
                        color: tone.accent,
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        hasPending
                            ? '$pendingTotal Jadwal Tugas Aktif'
                            : 'Belum ada tugas aktif',
                        style: TextStyle(
                          color: tone.accent,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (isLoading || isSyncingForum)
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
                      decoration: BoxDecoration(
                        color: tone.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const ThePamsMiniLoader(
                            size: 16,
                            assetPath: ThePamsLottieAssets.refresh,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              isLoading ? 'Memuat MK...' : 'Cek forum...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: tone.accent,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '${courses.length} Mata Kuliah Aktif',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              hasPending
                  ? 'Selesaikan pretest, forum, posttest, dan kuesioner langsung dari daftar di bawah.'
                  : 'Tidak ada tugas pertemuan yang tertunda saat ini.',
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: tone.accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    minimumSize: const Size(0, 36),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  onPressed: onOpenMentari,
                  icon: const Icon(Icons.wb_sunny_rounded, size: 16),
                  label: const Text(
                    'Buka Mentari',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    syncStatusLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: child,
    );
  }
}

class HomeCourseListSkeleton extends StatelessWidget {
  final String statusMessage;
  final int itemCount;

  const HomeCourseListSkeleton({
    super.key,
    required this.statusMessage,
    this.itemCount = 3,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: colors.accentMuted.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colors.accent.withValues(alpha: 0.2),
            ),
          ),
          child: Row(
            children: [
              const ThePamsMiniLoader(
                size: 22,
                assetPath: ThePamsLottieAssets.runRex,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  statusMessage,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ThePamsShimmer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < itemCount; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: colors.border),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerSkeletonBox(width: 4, height: 54, borderRadius: 4),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: ShimmerSkeletonBox(
                                    height: 14,
                                    borderRadius: 6,
                                  ),
                                ),
                                SizedBox(width: 12),
                                ShimmerSkeletonBox(
                                  width: 78,
                                  height: 20,
                                  borderRadius: 8,
                                ),
                              ],
                            ),
                            SizedBox(height: 8),
                            ShimmerSkeletonBox(
                              width: 120,
                              height: 11,
                              borderRadius: 6,
                            ),
                            SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: ShimmerSkeletonBox(
                                    height: 24,
                                    borderRadius: 8,
                                  ),
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: ShimmerSkeletonBox(
                                    height: 24,
                                    borderRadius: 8,
                                  ),
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: ShimmerSkeletonBox(
                                    height: 24,
                                    borderRadius: 8,
                                  ),
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: ShimmerSkeletonBox(
                                    height: 24,
                                    borderRadius: 8,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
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

class _HomeCourseEntryTransition extends StatefulWidget {
  final int index;
  final Widget child;

  const _HomeCourseEntryTransition({
    super.key,
    required this.index,
    required this.child,
  });

  @override
  State<_HomeCourseEntryTransition> createState() =>
      _HomeCourseEntryTransitionState();
}

class _HomeCourseEntryTransitionState extends State<_HomeCourseEntryTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    final start = (widget.index.clamp(0, 5) * 0.08).toDouble();
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, 1.0, curve: Curves.easeOutCubic),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.045),
          end: Offset.zero,
        ).animate(_curved),
        child: widget.child,
      ),
    );
  }
}

class _VerticalMentariCoursesSection extends StatelessWidget {
  final List<MentariCourseModel> courses;
  final MentariProvider mentari;
  final List<CourseSchedule> schedules;
  final String searchQuery;
  final bool isLoading;
  final VoidCallback onRefresh;
  final VoidCallback onOpenAllCourses;

  const _VerticalMentariCoursesSection({
    required this.courses,
    required this.mentari,
    required this.schedules,
    required this.searchQuery,
    required this.isLoading,
    required this.onRefresh,
    required this.onOpenAllCourses,
  });

  String? _findCourseTime(MentariCourseModel course) {
    final code = (course.kodeMataKuliah ?? '').trim().toLowerCase();
    final title = course.cleanTitle.trim().toLowerCase();
    for (final s in schedules) {
      if ((code.isNotEmpty && s.kode.toLowerCase() == code) ||
          s.namaMataKuliah.trim().toLowerCase() == title) {
        if (s.jamMulai.isNotEmpty && s.jamSelesai.isNotEmpty) {
          return '${s.jamMulai} - ${s.jamSelesai}'.replaceAll(':', '.');
        }
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    if (courses.isEmpty && !isLoading) {
      return const SizedBox.shrink();
    }
    const dayOrder = [
      'Minggu',
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
    ];
    final sortedCourses = List<MentariCourseModel>.from(courses)
      ..sort((a, b) {
        final idxA = dayOrder.indexOf(a.detectedDayName);
        final idxB = dayOrder.indexOf(b.detectedDayName);
        final normA = idxA == -1 ? 7 : idxA;
        final normB = idxB == -1 ? 7 : idxB;
        return normA.compareTo(normB);
      });

    final openForumCourses =
        sortedCourses.where(mentari.hasOpenForum).toList();

    final filtered = searchQuery.isEmpty
        ? openForumCourses
        : openForumCourses
            .where(
              (c) =>
                  c.cleanTitle.toLowerCase().contains(searchQuery) ||
                  c.cleanCode.toLowerCase().contains(searchQuery),
            )
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                searchQuery.isEmpty ? 'Mata Kuliah Mentari' : 'Hasil Pencarian',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            TextButton(
              onPressed: onOpenAllCourses,
              child: const Text(
                'Lihat Semua',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 240),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: (courses.isEmpty && isLoading) ||
                  (filtered.isEmpty &&
                      searchQuery.isEmpty &&
                      (isLoading || mentari.isSyncingTopicsAndNotifs))
              ? HomeCourseListSkeleton(
                  key: ValueKey('courses-skeleton-${isLoading ? 'mk' : 'forum'}'),
                  statusMessage: isLoading
                      ? 'Memuat daftar mata kuliah Mentari...'
                      : 'Memeriksa forum diskusi yang sedang dibuka...',
                )
              : filtered.isEmpty
                  ? Container(
                      key: const ValueKey('courses-empty'),
                      decoration: BoxDecoration(
                        color: colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        children: [
                          Icon(
                            searchQuery.isEmpty
                                ? Icons.forum_outlined
                                : Icons.search_off_rounded,
                            color: colors.textMuted,
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              searchQuery.isEmpty
                                  ? 'Belum ada mata kuliah dengan forum diskusi terbuka saat ini.'
                                  : 'Tidak ada mata kuliah dengan forum terbuka yang cocok dengan "$searchQuery".',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colors.textMuted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      key: const ValueKey('courses-loaded'),
                      children: [
                        for (var idx = 0; idx < filtered.length; idx++) ...[
                          if (idx > 0) const SizedBox(height: 10),
                          Builder(
                            builder: (ctx) {
                              final course = filtered[idx];
                              final stepStatus =
                                  mentari.getCourseStepStatus(course);
                              return _HomeCourseEntryTransition(
                                key: ValueKey('course-entry-${course.id}'),
                                index: idx,
                                child: RepaintBoundary(
                                  child: _VerticalCourseCard(
                                    course: course,
                                    toneIndex: idx,
                                    hasLoadedSections:
                                        stepStatus.hasLoadedSections,
                                    pretestDone: stepStatus.pretestDone,
                                    forumDone: stepStatus.forumDone,
                                    forumNotOpenedByLecturer:
                                        stepStatus.forumNotOpenedByLecturer,
                                    posttestDone: stepStatus.posttestDone,
                                    questionnaireDone:
                                        stepStatus.questionnaireDone,
                                    activeMeetingNumber:
                                        stepStatus.activeMeetingNumber,
                                    totalMeetingsCount:
                                        stepStatus.totalMeetingsCount,
                                    courseTime: _findCourseTime(course),
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      Navigator.of(ctx).push(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              MentariCourseDetailScreen(
                                            course: course,
                                            initialMeetingNumber: stepStatus
                                                        .hasLoadedSections &&
                                                    stepStatus
                                                            .activeMeetingNumber >
                                                        0
                                                ? stepStatus.activeMeetingNumber
                                                : null,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
        ),
      ],
    );
  }
}

class _VerticalCourseCard extends StatelessWidget {
  final MentariCourseModel course;
  final int toneIndex;
  final bool hasLoadedSections;
  final bool pretestDone;
  final bool forumDone;
  final bool forumNotOpenedByLecturer;
  final bool posttestDone;
  final bool questionnaireDone;
  final int activeMeetingNumber;
  final int totalMeetingsCount;
  final String? courseTime;
  final VoidCallback onTap;

  const _VerticalCourseCard({
    required this.course,
    this.toneIndex = 0,
    required this.hasLoadedSections,
    required this.pretestDone,
    required this.forumDone,
    required this.forumNotOpenedByLecturer,
    required this.posttestDone,
    required this.questionnaireDone,
    required this.activeMeetingNumber,
    required this.totalMeetingsCount,
    this.courseTime,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, toneIndex);
    final allStepsDone = hasLoadedSections &&
        pretestDone &&
        forumDone &&
        posttestDone &&
        questionnaireDone;
    final isAmber = forumNotOpenedByLecturer && !forumDone;

    final Color accentColor;
    if (allStepsDone) {
      accentColor = AppTheme.successGreen;
    } else if (isAmber) {
      accentColor = AppTheme.accentGold;
    } else {
      accentColor = tone.accent;
    }

    final timeOrDay = courseTime ?? course.namaHari ?? course.cleanCode;
    final meetingLabel = hasLoadedSections && activeMeetingNumber > 0
        ? 'Pertemuan $activeMeetingNumber/$totalMeetingsCount'
        : null;

    return Material(
      color: tone.background,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 4,
                height: 54,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            course.cleanTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: colors.textPrimary,
                              height: 1.25,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (meetingLabel != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              meetingLabel,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: accentColor,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      timeOrDay,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: colors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _MiniStepChip(
                          label: 'Pretest',
                          done: pretestDone,
                        ),
                        _MiniStepChip(
                          label: isAmber ? 'Forum (Belum)' : 'Forum',
                          done: forumDone,
                          isWarning: isAmber,
                        ),
                        _MiniStepChip(
                          label: 'Posttest',
                          done: posttestDone,
                        ),
                        _MiniStepChip(
                          label: 'Kuesioner',
                          done: questionnaireDone,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStepChip extends StatelessWidget {
  final String label;
  final bool done;
  final bool isWarning;

  const _MiniStepChip({
    required this.label,
    required this.done,
    this.isWarning = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final Color fg;
    final Color bg;
    if (done) {
      fg = AppTheme.successGreen;
      bg = AppTheme.successGreen.withValues(alpha: 0.12);
    } else if (isWarning) {
      fg = AppTheme.accentGold;
      bg = AppTheme.accentGold.withValues(alpha: 0.14);
    } else {
      fg = colors.textMuted;
      bg = colors.surfaceAlt;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            done
                ? Icons.check_circle_rounded
                : (isWarning
                    ? Icons.schedule_rounded
                    : Icons.radio_button_unchecked_rounded),
            size: 12,
            color: fg,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _AiQuickBar extends StatelessWidget {
  const _AiQuickBar();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      children: [
        Expanded(
          child: _AiQuickChip(
            icon: Icons.auto_awesome_rounded,
            label: 'AI Assistant',
            accentColor: colors.accent,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AiAssistantScreen()),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _AiQuickChip(
            icon: Icons.edit_note_rounded,
            label: 'AI Parafrase',
            accentColor: AppTheme.accentGold,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AiParaphraseScreen()),
            ),
          ),
        ),
      ],
    );
  }
}

class _AiQuickChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accentColor;
  final VoidCallback onTap;

  const _AiQuickChip({
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: accentColor),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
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

/// Banner pengingat di Beranda ketika pengguna belum memasang API key AI.
class AiApiKeyReminderBanner extends StatelessWidget {
  final VoidCallback onConfigureTap;
  final VoidCallback onDismissTap;

  const AiApiKeyReminderBanner({
    super.key,
    required this.onConfigureTap,
    required this.onDismissTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: colors.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.key_rounded,
              color: colors.accent,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pasang API Key AI',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Masukkan API key Gemini / Groq / OpenRouter agar semua fitur AI berjalan maksimal.',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.3,
                    color: colors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          FilledButton(
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            onPressed: onConfigureTap,
            child: const Text(
              'Atur Key',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
            tooltip: 'Tutup sementara',
            icon: Icon(Icons.close_rounded, size: 16, color: colors.textMuted),
            onPressed: onDismissTap,
          ),
        ],
      ),
    );
  }
}

