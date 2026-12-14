import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../../mentari/data/mentari_web_fetcher.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../theme/app_theme.dart';
import '../../../academic/presentation/providers/academic_portal_provider.dart';
import '../../../chat/domain/models/chat_models.dart';
import '../../../academic/presentation/screens/academic_hub_screen.dart';
import '../../../academic/presentation/screens/attendance_screen.dart';
import '../../../ai_assistant/presentation/providers/ai_provider.dart';
import '../../../ai_assistant/presentation/screens/ai_assistant_screen.dart';
import '../../../ai_assistant/presentation/screens/ai_paraphrase_screen.dart';
import '../../../auth/presentation/widgets/biometric_vault_sheet.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../chat/presentation/screens/chat_hub_screen.dart';
import '../../../home/presentation/screens/home_dashboard_screen.dart';
import '../../../mentari/domain/models/mentari_module_model.dart';
import '../../../mentari/presentation/providers/mentari_provider.dart';
import '../../../mentari/presentation/screens/mentari_native_forum_screen.dart';
import '../../../schedule/data/deadline_reminder_service.dart';
import '../../../schedule/data/schedule_service.dart';
import '../../../schedule/presentation/providers/schedule_provider.dart';
import '../../../academic/presentation/screens/lecture_schedule_screen.dart';
import '../../../updater/data/update_checker_service.dart';
import '../../../updater/presentation/dialogs/update_dialog.dart';
import '../dialogs/ai_tools_menu_sheet.dart';
import '../widgets/portal_bottom_nav.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
/// Halaman navigasi utama The PAMs 100% Native tanpa Floating Button / WebView:
/// - Tab 0: Home Dashboard Native
/// - Tab 1: Jadwal Kuliah Native
/// - Tab 2: Presensi Kehadiran Native
/// - Tab 3: E-Learning Mentari LMS Native
/// - Tab 4: Profile & Layanan Akademik MyUnpam Native
class MainNavigationScreen extends StatefulWidget {
  static const String aiKeyNotifCooldownPrefKey =
      'thepams_ai_key_notif_last_at_v1';

  /// Menentukan apakah notifikasi pengingat pasang API key AI perlu dikirim
  /// (hanya jika belum ada custom API key & melewati jeda 24 jam).
  static bool shouldSendAiKeyReminder({
    required bool hasAnyCustomApiKey,
    required int? lastNotifiedMillis,
    DateTime? now,
  }) {
    if (hasAnyCustomApiKey) return false;
    if (lastNotifiedMillis == null || lastNotifiedMillis <= 0) return true;
    final current = now ?? DateTime.now();
    final elapsed = current.millisecondsSinceEpoch - lastNotifiedMillis;
    return elapsed >= const Duration(hours: 24).inMilliseconds;
  }

  final String initialUrl;

  const MainNavigationScreen({
    super.key,
    this.initialUrl = 'https://mentari.unpam.ac.id/',
  });

  /// Whitelist domain navigasi resmi kampus dan SSO login UNPAM.
  static bool isAllowedInAppNavigation(String url) {
    final lower = url.trim().toLowerCase();
    if (lower.startsWith('blob:') ||
        lower.startsWith('data:') ||
        lower.startsWith('about:') ||
        lower.startsWith('javascript:')) {
      return true;
    }

    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return false;
    final host = uri.host.toLowerCase();

    if (host == 'unpam.ac.id' || host.endsWith('.unpam.ac.id')) {
      return true;
    }

    if (host == 'challenges.cloudflare.com' ||
        host.endsWith('.cloudflare.com') ||
        host == 'accounts.google.com' ||
        host.endsWith('.accounts.google.com') ||
        host == 'login.microsoftonline.com') {
      return true;
    }

    return false;
  }

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver {
  int _currentNavIndex = 0;
  final Set<int> _mountedTabs = {0};
  DateTime? _lastBackPressTime;
  bool _isUpdateDialogShowing = false;
  String? _lastInitializedChatIdentity;
  DateTime? _lastChatInitAttemptAt;
  String? _fallbackNim;
  final UpdateCheckerService _updateChecker = UpdateCheckerService();
  Timer? _forumSyncTimer;

  void _triggerForumNotifSync({bool forceRefresh = false}) {
    if (!mounted) return;
    final mentari = context.read<MentariProvider>();
    if (!mentari.hasActiveSession ||
        !mentari.hasCourses ||
        mentari.isLoading ||
        mentari.isSyncingTopicsAndNotifs) {
      return;
    }
    unawaited(mentari.syncForumTopicsAndNotifications(forceRefresh: forceRefresh));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    try {
      final chat = context.read<ChatProvider>();
      if (state == AppLifecycleState.resumed) {
        chat.setAppForeground(true);
      } else if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.hidden ||
          state == AppLifecycleState.detached) {
        chat.setAppForeground(false);
      }
    } on ProviderNotFoundException {
      // Ignored in isolated widget tests without ChatProvider.
    }
  }

  Future<void> _hydrateFallbackIdentity() async {
    try {
      final storage = await StorageService.getInstance();
      final tokens = [
        storage.getToken(),
        storage.getMentariToken(),
        storage.getMyUnpamToken(),
      ];
      final identity = MentariProvider.extractUserIdentityFromTokens(tokens);
      final nim = identity.primaryNim.trim();
      if (nim.isNotEmpty && mounted && _fallbackNim != nim) {
        setState(() => _fallbackNim = nim);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _forumSyncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _selectTab(int index) {
    final clamped = index.clamp(0, 4);
    if (_currentNavIndex == clamped && _mountedTabs.contains(clamped)) return;
    setState(() {
      _mountedTabs.add(clamped);
      _currentNavIndex = clamped;
    });
    const labels = ['Beranda', 'Jadwal', 'Presensi', 'Profil', 'Chat'];
    try {
      context.read<ChatProvider>().reportActivity(activity: labels[clamped]);
    } on ProviderNotFoundException {
      // Ignored in isolated widget tests without ChatProvider.
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _forumSyncTimer = Timer.periodic(
      const Duration(minutes: 15),
      (_) => _triggerForumNotifSync(),
    );

    ScheduleService.globalDeadlineNavigator = (url) {
      if (!mounted) return;
      _selectTab(3);
    };

    ScheduleService.globalDeadlineSyncer = () async {
      if (!mounted) return;
      final mentari = context.read<MentariProvider>();
      final schedule = context.read<ScheduleProvider>();
      await mentari.fetchCourses(forceRefresh: true);
      if (!mounted) return;
      await schedule.syncFromMentariCourses(mentari.courses);
      final pending = mentari.extractPendingDeadlines();
      await schedule.replaceMentariDeadlines(pending);
    };

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_hydrateFallbackIdentity());
      unawaited(_showStartupDevelopmentDialog());
      final mentari = context.read<MentariProvider>();
      final schedule = context.read<ScheduleProvider>();
      mentari.onCoursesOrSectionsSynced = () {
        if (!mounted) return;
        schedule.syncFromMentariCourses(mentari.courses);
        final pending = mentari.extractPendingDeadlines();
        schedule.replaceMentariDeadlines(pending);
        final counts = mentari.getPendingSummaryCounts();
        if (counts.total > 0) {
          final storage = context.read<StorageService>();
          DeadlineReminderService().showThePamsPendingSummaryNotification(
            counts: counts,
            prefs: storage.rawPreferences,
          );
        }
      };
      if (mentari.hasCourses) {
        mentari.onCoursesOrSectionsSynced?.call();
      }
    });

    NotificationService().initialize(
      onUpdateTap: (info) {
        if (mounted && info.hasUpdate && !_isUpdateDialogShowing) {
          _isUpdateDialogShowing = true;
          UpdateDialog.show(
            context: context,
            updateInfo: info,
            updateService: _updateChecker,
          )?.then((_) {
            _isUpdateDialogShowing = false;
          });
        }
      },
      onDeadlineTap: (payload) {
        if (!mounted) return;
        _selectTab(1);
      },
      onChatTap: (_) {
        if (!mounted) return;
        _selectTab(4);
      },
      onForumReplyTap: (data) {
        if (!mounted) return;
        final subSectionId = (data['subSectionId'] ?? '').toString().trim();
        if (subSectionId.isEmpty) return;
        final courseName = (data['courseName'] ?? 'Forum Diskusi').toString();
        final sectionTitle = (data['sectionTitle'] ?? '').toString();
        final courseCode = (data['courseCode'] ?? '').toString();
        final topicId = (data['topicId'] ?? '').toString().trim();
        final topicTitle = (data['topicTitle'] ?? '').toString().trim();
        final replyId = (data['replyId'] ?? '').toString().trim();
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MentariNativeForumScreen(
              module: MentariModuleModel(
                id: int.tryParse(subSectionId) ?? subSectionId.hashCode,
                name: topicTitle.isNotEmpty ? topicTitle : 'Forum Diskusi',
                rawId: subSectionId,
                type: MentariModuleType.forum,
                kodeTemplate: 'FORUM_DISKUSI',
              ),
              courseTitle: courseName,
              sectionTitle: sectionTitle,
              courseCode: courseCode.isNotEmpty ? courseCode : null,
              initialTopicId: topicId.isNotEmpty ? topicId : null,
              highlightReplyId: replyId.isNotEmpty ? replyId : null,
            ),
          ),
        );
      },
      onAiKeySetupTap: () {
        if (!mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const AiAssistantScreen(
              openModelSelectorOnStart: true,
            ),
          ),
        );
      },
    );
    unawaited(NotificationService().ensurePermissionGranted());

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 600), () {
        if (mounted) {
          _checkAppUpdateSilently();
          unawaited(_maybeNotifyMissingAiKey());
        }
      });
    });
  }

  Future<void> _maybeNotifyMissingAiKey() async {
    try {
      final aiProv = context.read<AiProvider>();
      final prefs = context.read<StorageService>().rawPreferences;
      final lastMillis = prefs.getInt(
        MainNavigationScreen.aiKeyNotifCooldownPrefKey,
      );
      if (!MainNavigationScreen.shouldSendAiKeyReminder(
        hasAnyCustomApiKey: aiProv.hasAnyCustomApiKey,
        lastNotifiedMillis: lastMillis,
      )) {
        return;
      }
      final sent = await NotificationService().showAiKeyReminderNotification();
      if (sent) {
        await prefs.setInt(
          MainNavigationScreen.aiKeyNotifCooldownPrefKey,
          DateTime.now().millisecondsSinceEpoch,
        );
      }
    } catch (e) {
      debugPrint('[MainNavigationScreen] Pengingat API key gagal: $e');
    }
  }

  Future<void> _checkAppUpdateSilently() async {
    try {
      final patchRes = await _updateChecker.checkAndApplyCodePushPatch();
      if (!mounted) return;
      if (patchRes == CodePushResult.patchDownloadedRestartRequired ||
          patchRes == CodePushResult.restartRequired) {
        ThePamsToast.info(
          context,
          'Pembaruan minor selesai diunduh! Tutup & buka ulang aplikasi untuk menerapkan.',
        );
      }

      final info = await _updateChecker.checkForUpdate();
      if (!mounted || info == null) return;
      final shouldPrompt = await _updateChecker.shouldPromptSilently(info);
      if (!mounted) return;
      if (shouldPrompt && !_isUpdateDialogShowing) {
        _isUpdateDialogShowing = true;
        UpdateDialog.show(
          context: context,
          updateInfo: info,
          updateService: _updateChecker,
        )?.then((_) {
          _isUpdateDialogShowing = false;
        });
      }
    } catch (e) {
      debugPrint('[MainNavigationScreen] Cek pembaruan gagal: $e');
    }
  }

  void _openFullScreenAiAssistant({String? initialPrompt}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AiAssistantScreen(initialPrompt: initialPrompt),
      ),
    );
  }

  void _showAiPowerToolsMenu() {
    AiToolsMenuSheet.show(
      context: context,
      isMyUnpam: _currentNavIndex == 1 || _currentNavIndex == 4,
      pageTitle: _currentNavIndex == 1
          ? 'Jadwal Kuliah'
          : (_currentNavIndex == 4 ? 'MyUnpam SIAKAD' : 'Mentari LMS'),
      isSplitAiActive: false,
      onToggleSplitAi: () => _openFullScreenAiAssistant(),
      onOpenForumDraft: () {
        _consultWithAi(
          customPrompt:
              'Bantu buatkan draf jawaban forum diskusi perkuliahan yang komprehensif, akademis, dan beretika ilmiah.',
        );
      },
      onOpenQuizSolver: () {
        _consultWithAi(
          customPrompt:
              'Bantu analisis dan pecahkan soal kuis perkuliahan ini langkah demi langkah beserta dasar teorinya.',
        );
      },
      onOpenQuestionnaire: () {
        _consultWithAi(
          customPrompt:
              'Bantu berikan evaluasi dan masukan kuesioner perkuliahan yang santun, objektif, dan konstruktif.',
        );
      },
      onAskPageAi: () => _consultWithAi(),
      onOpenParaphrase: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AiParaphraseScreen()),
        );
      },
      onOpenBiometricVault: _showBiometricVault,
    );
  }

  Future<void> _consultWithAi({String? customPrompt}) async {
    final isMyUnpam = _currentNavIndex == 1 || _currentNavIndex == 4;
    final prompt = customPrompt ??
        (isMyUnpam
            ? 'Tolong bantu telaah status akademik dan jadwal kuliah aktif saya di MyUnpam secara ringkas.'
            : 'Tolong berikan ringkasan rencana belajar dan tenggat kuis/tugas perkuliahan saya di Mentari LMS.');

    final activeTitle = isMyUnpam ? 'MyUnpam SIAKAD' : 'Mentari LMS';
    context.read<AiProvider>().setSelectedCourse(activeTitle);
    _openFullScreenAiAssistant(initialPrompt: prompt);
  }

  void _showBiometricVault() {
    BiometricVaultSheet.show(context);
  }

  Future<void> _manualCheckUpdate() async {
    final info = await _updateChecker.checkForUpdate();
    if (!mounted) return;
    if (info != null && info.hasUpdate) {
      UpdateDialog.show(
        context: context,
        updateInfo: info,
        updateService: _updateChecker,
      );
    } else {
      ThePamsToast.info(
        context,
        'Aplikasi Anda sudah dalam versi terbaru.',
      );
    }
  }

  bool _isCloudflareDialogOpen = false;

  Future<void> _showCloudflareBlockingDialog() async {
    if (_isCloudflareDialogOpen || !mounted) return;
    _isCloudflareDialogOpen = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          final colors = ctx.appColors;
          return PopScope(
            canPop: false,
            child: AlertDialog(
              backgroundColor: colors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              title: Row(
                children: [
                  Icon(Icons.verified_user_rounded, color: colors.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Verifikasi Cloudflare Diperlukan',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              content: Text(
                'Mentari LMS meminta verifikasi Cloudflare sebelum sinkronisasi dapat dilanjutkan. Tekan tombol di bawah untuk menyelesaikan verifikasi.',
                style: TextStyle(
                  fontSize: 13.5,
                  color: colors.textMuted,
                  height: 1.45,
                ),
              ),
              actions: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        final cleared = await CloudflareClearanceModal.show(
                          context,
                          targetUrl: ApiConstants.mentariBaseUrl,
                          portalTitle: 'Mentari LMS',
                        );
                        if (cleared == true && mounted) {
                          final mentari = context.read<MentariProvider>();
                          mentari.clearCloudflareFlag();
                          mentari.fetchCourses(forceRefresh: true);
                        }
                      },
                      child: const Text(
                        'Verifikasi Cloudflare',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.restart_alt_rounded, size: 17),
                      label: const Text(
                        'Reset Sesi Portal (API Key Aman)',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        final storage = context.read<StorageService>();
                        await storage.clearPortalDataKeepAiKeys();
                        await WebViewCookieManager().clearCookies();
                        if (!mounted) return;
                        Provider.of<MentariWebFetcher?>(context, listen: false)
                            ?.resetSession();
                        final cleared = await CloudflareClearanceModal.show(
                          context,
                          targetUrl: ApiConstants.mentariBaseUrl,
                          portalTitle: 'Mentari LMS (Sesi Baru)',
                        );
                        if (cleared == true && mounted) {
                          final mentari = context.read<MentariProvider>();
                          mentari.clearCloudflareFlag();
                          mentari.fetchCourses(forceRefresh: true);
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    } finally {
      _isCloudflareDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isBlockedFromApp = false;
    String? blockReason;
    int chatUnreadCount = 0;
    try {
      final chat = context.watch<ChatProvider>();
      isBlockedFromApp = chat.isBlockedFromApp;
      blockReason = chat.blockReason;
      chatUnreadCount = chat.unreadRoomCount;
      if (!chat.isInitializing && !chat.isBlockedFromApp) {
        String bioNim = '';
        String bioName = '';
        ChatProfileSyncPayload? bioProfile;
        try {
          final bioIdentity = context.select<AcademicPortalProvider,
              ({String nim, String name, ChatProfileSyncPayload? profile})>(
            (p) => (
              nim: (p.biodata.data?.nim ?? '').trim(),
              name: (p.biodata.data?.namaMahasiswa ?? '').trim(),
              profile: ChatProfileSyncPayload.fromBiodata(p.biodata.data),
            ),
          );
          bioNim = bioIdentity.nim;
          bioName = bioIdentity.name;
          bioProfile = bioIdentity.profile;
        } on ProviderNotFoundException {
          // Ignored in isolated widget tests without AcademicPortalProvider.
        }
        final effectiveNim =
            bioNim.isNotEmpty ? bioNim : (_fallbackNim ?? '');
        final effectiveName =
            bioName.isNotEmpty ? bioName : 'Mahasiswa UNPAM';
        if (effectiveNim.isNotEmpty) {
          final identityKey =
              '$effectiveNim|$effectiveName|${bioProfile?.syncKey ?? ''}';
          final needsInit = chat.session == null;
          final needsNameUpgrade = chat.session != null &&
              chat.session!.nim == effectiveNim &&
              chat.session!.name == 'Mahasiswa UNPAM' &&
              effectiveName != 'Mahasiswa UNPAM';
          final cooldownPassed = _lastChatInitAttemptAt == null ||
              DateTime.now().difference(_lastChatInitAttemptAt!) >=
                  const Duration(seconds: 15);
          if ((needsInit &&
                  (_lastInitializedChatIdentity != identityKey ||
                      cooldownPassed)) ||
              (needsNameUpgrade &&
                  _lastInitializedChatIdentity != identityKey)) {
            _lastInitializedChatIdentity = identityKey;
            _lastChatInitAttemptAt = DateTime.now();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              unawaited(
                context.read<ChatProvider>().initialize(
                      nim: effectiveNim,
                      name: effectiveName,
                      profile: bioProfile,
                    ),
              );
            });
          }
        }
      }
    } on ProviderNotFoundException {
      isBlockedFromApp = false;
    }

    if (isBlockedFromApp) {
      final colors = context.appColors;
      return Scaffold(
        backgroundColor: colors.canvas,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.block_rounded,
                  size: 56,
                  color: AppTheme.dangerRed,
                ),
                const SizedBox(height: 14),
                Text(
                  'Akses Aplikasi Diblokir',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  blockReason ??
                      'Akses Anda ke aplikasi telah diblokir oleh Admin.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.5, color: colors.textMuted),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: () {
                    context.read<ChatProvider>().retryInitialize();
                  },
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Cek Status Lagi'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final needsCloudflare = context.select<MentariProvider, bool>(
      (m) => m.needsCloudflareVerify,
    );
    if (needsCloudflare && !_isCloudflareDialogOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showCloudflareBlockingDialog();
      });
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;

        if (_currentNavIndex != 0) {
          setState(() => _currentNavIndex = 0);
          return;
        }

        final now = DateTime.now();
        if (_lastBackPressTime == null ||
            now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
          _lastBackPressTime = now;
          ThePamsToast.info(context, 'Tekan sekali lagi untuk keluar dari aplikasi');
          return;
        }

        SystemNavigator.pop();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useRail = constraints.maxWidth >= AppBreakpoints.compactMax;
          final extendRail = constraints.maxWidth >= AppBreakpoints.mediumMax;
          final colors = context.appColors;

          final tabStack = LiquidGlassBackground(
            child: IndexedStack(
              index: _currentNavIndex.clamp(0, 4),
              children: [
                // Tab 0: Beranda
                TickerMode(
                  enabled: _currentNavIndex == 0,
                  child: RepaintBoundary(
                    child: HomeDashboardScreen(
                      onSwitchTab: _selectTab,
                      onCheckUpdate: _manualCheckUpdate,
                      onOpenAiTools: _showAiPowerToolsMenu,
                    ),
                  ),
                ),
                // Tab 1: Jadwal Kuliah (lazy-mounted + TickerMode agar hemat CPU/GPU)
                _mountedTabs.contains(1)
                    ? TickerMode(
                        enabled: _currentNavIndex == 1,
                        child: const RepaintBoundary(
                          child: LectureScheduleScreen(),
                        ),
                      )
                    : const SizedBox.shrink(),
                // Tab 2: Presensi Kehadiran (lazy-mounted + TickerMode)
                _mountedTabs.contains(2)
                    ? TickerMode(
                        enabled: _currentNavIndex == 2,
                        child: const RepaintBoundary(
                          child: AttendanceScreen(),
                        ),
                      )
                    : const SizedBox.shrink(),
                // Tab 3: Profil & Layanan Akademik (lazy-mounted + TickerMode)
                _mountedTabs.contains(3)
                    ? TickerMode(
                        enabled: _currentNavIndex == 3,
                        child: RepaintBoundary(
                          child: AcademicHubScreen(
                            isEmbedded: true,
                            onOpenDeadlineUrl: (url) => _selectTab(1),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
                // Tab 4: Chat Komunitas & Admin (lazy-mounted + TickerMode)
                _mountedTabs.contains(4)
                    ? TickerMode(
                        enabled: _currentNavIndex == 4,
                        child: const RepaintBoundary(
                          child: ChatHubScreen(),
                        ),
                      )
                    : const SizedBox.shrink(),
              ],
            ),
          );

          return Scaffold(
            extendBody: false,
            backgroundColor: colors.canvas,
            body: useRail
                ? Row(
                    children: [
                      NavigationRail(
                        extended: extendRail,
                        selectedIndex: _currentNavIndex.clamp(0, 4),
                        onDestinationSelected: _selectTab,
                        labelType: extendRail
                            ? NavigationRailLabelType.none
                            : NavigationRailLabelType.all,
                        leading: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: colors.accent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.school_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        ),
                        destinations: PortalBottomNav.tabs
                            .map(
                              (tab) => NavigationRailDestination(
                                icon: Icon(tab.icon),
                                selectedIcon: Icon(tab.activeIcon),
                                label: Text(tab.label),
                              ),
                            )
                            .toList(),
                      ),
                      VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: colors.border,
                      ),
                      Expanded(child: tabStack),
                    ],
                  )
                : tabStack,
            bottomNavigationBar: useRail
                ? null
                : PortalBottomNav(
                    currentIndex: _currentNavIndex,
                    onDestinationSelected: _selectTab,
                    chatUnreadCount: chatUnreadCount,
                  ),
          );
        },
      ),
    );
  }

  Future<void> _showStartupDevelopmentDialog() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Informasi Pengembangan'),
        content: const Text(
          'Aplikasi ini sedang dalam pengembangan oleh Dimas Alfa Pratama, '
          'Anda mungkin akan sering update aplikasi.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Lanjutkan'),
          ),
        ],
      ),
    );
  }
}
