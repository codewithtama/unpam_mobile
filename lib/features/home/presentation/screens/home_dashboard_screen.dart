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
import '../../../mentari/domain/models/mentari_module_model.dart';
import '../../../mentari/presentation/providers/mentari_provider.dart';
import '../../../mentari/presentation/screens/mentari_native_forum_screen.dart';
import '../../../schedule/presentation/providers/schedule_provider.dart';
import '../widgets/home_ai_widgets.dart';
import '../widgets/home_courses_section.dart';
import '../widgets/home_forum_replies_section.dart';
import '../widgets/home_header.dart';

export '../widgets/home_ai_widgets.dart';
export '../widgets/home_loading_skeletons.dart';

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
                                  color: Color.lerp(
                                    colors.surface,
                                    AppTheme.successGreen,
                                    0.85,
                                  )!,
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
                        return HomeHeader(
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
                          child: HomeForumRepliesSection(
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
                    const AiQuickBar(),
                    const SizedBox(height: 14),
                    HomeGlobalSearchBar(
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
                          VerticalMentariCoursesSection(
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

