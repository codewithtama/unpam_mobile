import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/providers/theme_provider.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/portal_token_utils.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../theme/app_theme.dart';
import '../../../academic/data/my_unpam_session.dart';
import '../../../academic/domain/models/campus_info_model.dart';
import '../../../academic/presentation/providers/academic_portal_provider.dart';
import '../../../academic/presentation/providers/finance_provider.dart';
import '../../../academic/presentation/screens/campus_info_screen.dart';
import '../../../academic/presentation/screens/exam_card_screen.dart';
import '../../../academic/presentation/screens/finance_screen.dart';
import '../../../academic/presentation/screens/khs_screen.dart';
import '../../../academic/presentation/screens/krs_screen.dart';
import '../../../academic/presentation/screens/seminar_certificate_screen.dart';
import '../../../academic/presentation/screens/student_profile_screen.dart';
import '../../../academic/presentation/widgets/my_unpam_menu_sheet.dart';
import '../../../academic/presentation/widgets/sso_auth_modal.dart';
import '../../../ai_assistant/presentation/screens/ai_assistant_screen.dart';
import '../../../mentari/domain/models/mentari_course_model.dart';
import '../../../mentari/presentation/providers/mentari_provider.dart';
import '../../../mentari/presentation/screens/mentari_course_detail_screen.dart';
import '../../../schedule/domain/models/schedule_model.dart';
import '../../../schedule/presentation/providers/schedule_provider.dart';
import '../../data/weather_service.dart';
import '../widgets/unpam_web_apps_sheet.dart';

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
  late final WeatherService _weatherService;
  Timer? _greetingTimer;
  int _lastGreetingHour = DateTime.now().toLocal().hour;
  DateTime? _lastBackgroundSyncAt;

  String _searchQuery = '';
  PamulangWeatherForecast? _weather;
  bool _isLoadingWeather = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _weatherService = WeatherService(context.read<StorageService>());
    _weather = _weatherService.getCachedForecast();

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
      _syncStaleSessionsSilently();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _greetingTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _syncStaleSessionsSilently() {
    if (!mounted) return;
    final session = context.read<MyUnpamSession>();
    final storage = context.read<StorageService>();
    final portal = context.read<AcademicPortalProvider>();
    final mentari = context.read<MentariProvider>();

    final now = DateTime.now();
    final isPastInterval = _lastBackgroundSyncAt == null ||
        now.difference(_lastBackgroundSyncAt!) > const Duration(minutes: 15);

    final myToken = session.myUnpamAuthToken;
    final hasSatuSession = storage.getSatuUnpamToken() != null ||
        storage.getSatuUnpamSsoTicket() != null ||
        storage.getSatuUnpamCookies() != null;
    final myUnpamNeedsSilentRefresh = !session.needsLogin &&
        !session.isRefreshing &&
        hasSatuSession &&
        (myToken == null ||
            !PortalTokenUtils.isTokenFresh(
              myToken,
              leeway: const Duration(minutes: 2),
            ));

    if (!isPastInterval && !myUnpamNeedsSilentRefresh) return;
    _lastBackgroundSyncAt = now;

    if (myUnpamNeedsSilentRefresh || (!session.needsLogin && session.hasToken)) {
      unawaited(portal.fetchBiodata(forceRefresh: myUnpamNeedsSilentRefresh));
    }
    if (mentari.hasActiveSession && !mentari.isLoading) {
      unawaited(mentari.fetchCourses(forceRefresh: isPastInterval));
    }
  }

  Future<void> _bootstrapData() async {
    _lastBackgroundSyncAt = DateTime.now();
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
    if (!portal.campusInfo.hasData && !portal.campusInfo.isLoading) {
      unawaited(portal.fetchCampusInfo());
    }
    if (portal.studentPhotoBytes == null && !portal.isLoadingStudentPhoto) {
      unawaited(portal.fetchStudentPhoto());
    }
    if ((!mentari.hasCourses || (hasSatuContext && !storage.hasMentariToken)) &&
        !mentari.isLoading) {
      unawaited(
        mentari.fetchCourses(
          forceRefresh: hasSatuContext && !storage.hasMentariToken,
        ),
      );
    }
    if (!schedule.hasSchedules && !schedule.isScheduleLoading) {
      unawaited(schedule.syncScheduleWithPortal());
    }
    await _loadWeather(forceRefresh: false);
  }

  Future<void> _loadWeather({bool forceRefresh = false}) async {
    if (_isLoadingWeather) return;
    setState(() => _isLoadingWeather = true);
    final forecast =
        await _weatherService.fetchPamulangWeather(forceRefresh: forceRefresh);
    if (!mounted) return;
    setState(() {
      if (forecast != null) _weather = forecast;
      _isLoadingWeather = false;
    });
  }

  Future<void> _refreshAll() async {
    final portal = context.read<AcademicPortalProvider>();
    final finance = context.read<FinanceProvider>();
    final mentari = context.read<MentariProvider>();
    final schedule = context.read<ScheduleProvider>();

    await Future.wait([
      portal.refreshAll(),
      portal.fetchCampusInfo(forceRefresh: true),
      finance.refresh(),
      mentari.fetchCourses(forceRefresh: true),
      schedule.syncScheduleWithPortal(forceRefresh: true),
      _loadWeather(forceRefresh: true),
    ]);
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
                              'Notifikasi Tanggungan Aktif',
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                            Text(
                              activeDeadlines.isEmpty
                                  ? 'Tidak ada tanggungan aktif saat ini'
                                  : '${summary.total} Tanggungan Aktif (${summary.quiz} Kuis, ${summary.forum} Forum, ${summary.tugas} Tugas)',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: activeDeadlines.isEmpty
                                    ? colors.textMuted
                                    : colors.accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Segarkan',
                        onPressed: () {
                          mentari.syncForumTopicsAndNotifications(
                            forceRefresh: true,
                          );
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 20),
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
                  Expanded(
                    child: activeDeadlines.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.task_alt_rounded,
                                  size: 44,
                                  color: AppTheme.successGreen
                                      .withValues(alpha: 0.85),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Semua Beres!',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Tidak ada kuis, forum diskusi, atau tugas yang belum selesai pada pertemuan aktif.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            controller: scrollCtrl,
                            itemCount: activeDeadlines.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final d = activeDeadlines[idx];
                              return InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  widget.onSwitchTab(3);
                                },
                                child: LiquidGlassSurface(
                                  borderRadius: 16,
                                  padding: const EdgeInsets.all(12),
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
                                              overflow: TextOverflow.ellipsis,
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
                                              overflow: TextOverflow.ellipsis,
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

  void _showMoreServicesSheet() {
    MyUnpamMenuSheet.show(
      context,
      onOpenHome: () => widget.onSwitchTab(0),
      onOpenAiTools: widget.onOpenAiTools,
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
                          isDarkMode: themeProv.isDarkMode,
                          hasNotif:
                              mentari.getPendingSummaryCounts().total > 0,
                          onTapProfile: () {
                            Navigator.of(ctx).push(
                              MaterialPageRoute(
                                builder: (_) => const StudentProfileScreen(),
                              ),
                            );
                          },
                          onToggleTheme: () => themeProv.toggleTheme(),
                          onTapNotif: _showNotificationsSheet,
                        );
                      },
                    ),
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
                    if (searchTrimmed.isNotEmpty)
                      Consumer<MentariProvider>(
                        builder: (_, mentari, __) {
                          final filteredCourses = mentari.courses
                              .where(
                                (c) =>
                                    c.cleanTitle
                                        .toLowerCase()
                                        .contains(searchTrimmed) ||
                                    c.cleanCode
                                        .toLowerCase()
                                        .contains(searchTrimmed),
                              )
                              .take(5)
                              .toList();
                          if (filteredCourses.isEmpty) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: _SearchResultsCard(
                              courses: filteredCourses,
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: 14),
                    Consumer2<MyUnpamSession, MentariProvider>(
                      builder: (ctx, session, mentari, _) {
                        if (session.needsLogin && mentari.hasCourses) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: LiquidGlassSurface(
                              borderRadius: 14,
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
                    Consumer2<MentariProvider, ScheduleProvider>(
                      builder: (_, mentari, schedule, __) =>
                          _ActiveCourseCarousel(
                        courses: mentari.courses,
                        mentari: mentari,
                        schedules: schedule.schedules,
                        isLoading: mentari.isLoadingCourses,
                        onRefresh: () =>
                            mentari.fetchCourses(forceRefresh: true),
                        onOpenAllCourses: () => widget.onSwitchTab(3),
                      ),
                    ),
                    const SizedBox(height: 14),
                    RepaintBoundary(
                      child: _PamulangWeatherCard(
                        forecast: _weather,
                        isLoading: _isLoadingWeather,
                        onRefresh: () => _loadWeather(forceRefresh: true),
                      ),
                    ),
                    const SizedBox(height: 18),
                    RepaintBoundary(
                      child: _QuickMenuGrid(
                        onOpenMentari: () => widget.onSwitchTab(3),
                        onOpenWebApps: () => UnpamWebAppsSheet.show(
                          context,
                          onSwitchTab: widget.onSwitchTab,
                        ),
                        onOpenMore: _showMoreServicesSheet,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Consumer<AcademicPortalProvider>(
                      builder: (_, portal, __) {
                        final items =
                            portal.campusInfo.data ?? const <CampusInfoItem>[];
                        return _CampusInfoCarouselSection(
                          items: items,
                          isLoading: portal.campusInfo.isLoading,
                        );
                      },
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
    return Row(
      children: [
        InkWell(
          onTap: onTapProfile,
          borderRadius: BorderRadius.circular(26),
          child: Container(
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
          ),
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
                Text(
                  studentName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                    letterSpacing: -0.25,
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
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: TextStyle(color: colors.textPrimary, fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Cari mata kuliah ...',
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

class _SearchResultsCard extends StatelessWidget {
  final List<MentariCourseModel> courses;

  const _SearchResultsCard({required this.courses});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return LiquidGlassSurface(
      borderRadius: 16,
      child: Column(
        children: courses
            .map(
              (c) => ListTile(
                dense: true,
                leading: CircleAvatar(
                  radius: 16,
                  backgroundColor: colors.accentMuted,
                  child: Text(
                    c.initials,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: colors.accent,
                    ),
                  ),
                ),
                title: Text(
                  c.cleanTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                subtitle: Text(
                  c.cleanCode,
                  style: TextStyle(fontSize: 11.5, color: colors.textMuted),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: colors.textMuted,
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => MentariCourseDetailScreen(course: c),
                    ),
                  );
                },
              ),
            )
            .toList(),
      ),
    );
  }
}

class _ActiveCourseCarousel extends StatelessWidget {
  final List<MentariCourseModel> courses;
  final MentariProvider mentari;
  final List<CourseSchedule> schedules;
  final bool isLoading;
  final VoidCallback onRefresh;
  final VoidCallback onOpenAllCourses;

  const _ActiveCourseCarousel({
    required this.courses,
    required this.mentari,
    required this.schedules,
    required this.isLoading,
    required this.onRefresh,
    required this.onOpenAllCourses,
  });

  static const List<Color> _blueGradient = [
    Color(0xFF355CEB),
    Color(0xFF2845C7),
  ];
  static const List<Color> _amberGradient = [
    Color(0xFFD97706),
    Color(0xFFB45309),
  ];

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
    if (isLoading && courses.isEmpty) {
      return const LiquidGlassSurface(
        height: 222,
        borderRadius: 20,
        child: ThePamsLottieLoader(
          message: 'Memuat mata kuliah Mentari...',
          size: 140,
        ),
      );
    }

    if (courses.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: _blueGradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Mentari E-Learning',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Hubungkan akun Satu UNPAM (SSO) untuk membuka My UNPAM, Mentari LMS, Jadwal, Presensi, dan Grafik IPK sekaligus.',
              style: TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: _blueGradient.last,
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
    final displayCourses = sortedCourses.take(10).toList();

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final cardWidth = constraints.maxWidth < AppBreakpoints.compactMax
            ? (constraints.maxWidth * 0.88).clamp(268.0, 380.0)
            : 360.0;

        return SizedBox(
          height: 224,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: displayCourses.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (ctx, idx) {
              final course = displayCourses[idx];
              final stepStatus = mentari.getCourseStepStatus(course);
              final isAmber =
                  stepStatus.forumNotOpenedByLecturer && !stepStatus.forumDone;
              final gradient = isAmber ? _amberGradient : _blueGradient;
              final courseTime = _findCourseTime(course);
              final timeOrDay =
                  courseTime ?? course.namaHari ?? course.cleanCode;
              final subtitle = stepStatus.hasLoadedSections &&
                      stepStatus.activeMeetingNumber > 0
                  ? '$timeOrDay • Pertemuan ${stepStatus.activeMeetingNumber}/${stepStatus.totalMeetingsCount}'
                  : timeOrDay;

              final allStepsDone = stepStatus.hasLoadedSections &&
                  stepStatus.pretestDone &&
                  stepStatus.forumDone &&
                  stepStatus.posttestDone &&
                  stepStatus.questionnaireDone;

              final String buttonLabel;
              final bool hasPendingAction;
              if (allStepsDone) {
                buttonLabel = 'Pertemuan Selesai';
                hasPendingAction = false;
              } else if (stepStatus.hasLoadedSections &&
                  stepStatus.activeMeetingNumber > 0) {
                buttonLabel =
                    'Buka Pertemuan ${stepStatus.activeMeetingNumber}';
                hasPendingAction = !stepStatus.forumNotOpenedByLecturer;
              } else {
                buttonLabel = 'Lihat Pertemuan';
                hasPendingAction = false;
              }

              void openCourseDetail() {
                Navigator.of(ctx).push(
                  MaterialPageRoute(
                    builder: (_) => MentariCourseDetailScreen(
                      course: course,
                      initialMeetingNumber: stepStatus.hasLoadedSections &&
                              stepStatus.activeMeetingNumber > 0
                          ? stepStatus.activeMeetingNumber
                          : null,
                    ),
                  ),
                );
              }

              return GestureDetector(
                onTap: openCourseDetail,
                child: Container(
                width: cardWidth,
                padding: const EdgeInsets.fromLTRB(18, 16, 16, 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: gradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: gradient.first.withValues(alpha: 0.24),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: 0,
                      bottom: 2,
                      child: _CourseCardIllustrationBadge(
                        isAmber: isAmber,
                        allDone: allStepsDone,
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    course.cleanTitle.toUpperCase(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      height: 1.2,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              tooltip: 'Segarkan',
                              icon: const Icon(
                                Icons.refresh_rounded,
                                color: Colors.white,
                                size: 19,
                              ),
                              onPressed: onRefresh,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.only(right: 84),
                          child: _TimelineSteps(
                            pretestText: stepStatus.pretestDone
                                ? 'Pretest - Sudah Selesai'
                                : 'Pretest',
                            pretestDone: stepStatus.pretestDone,
                            forumText: stepStatus.forumDone
                                ? 'Forum Diskusi - Sudah Selesai'
                                : (stepStatus.forumNotOpenedByLecturer
                                    ? 'Forum belum dibuka dosen'
                                    : 'Forum Diskusi'),
                            forumDone: stepStatus.forumDone,
                            posttestText: stepStatus.posttestDone
                                ? 'Posttest - Sudah Selesai'
                                : 'Posttest',
                            posttestDone: stepStatus.posttestDone,
                            questionnaireText: stepStatus.questionnaireDone
                                ? 'Kuesioner - Sudah Selesai'
                                : 'Kuesioner',
                            questionnaireDone: stepStatus.questionnaireDone,
                          ),
                        ),
                        const Spacer(),
                        Row(
                          children: [
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: allStepsDone
                                    ? const Color(0xFF059669)
                                    : gradient.last,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                minimumSize: const Size(0, 34),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: openCourseDetail,
                              icon: Icon(
                                allStepsDone
                                    ? Icons.check_circle_rounded
                                    : (hasPendingAction
                                        ? Icons.play_arrow_rounded
                                        : Icons.menu_book_rounded),
                                size: 16,
                              ),
                              label: Text(
                                buttonLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (hasPendingAction) ...[
                              const SizedBox(width: 8),
                              Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.7),
                                    width: 1.5,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: const Text(
                                  '!',
                                  style: TextStyle(
                                    color: Color(0xFFB45309),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
            },
          ),
        );
      },
    );
  }
}

class _TimelineSteps extends StatelessWidget {
  final String pretestText;
  final bool pretestDone;
  final String forumText;
  final bool forumDone;
  final String posttestText;
  final bool posttestDone;
  final String questionnaireText;
  final bool questionnaireDone;

  const _TimelineSteps({
    required this.pretestText,
    required this.pretestDone,
    required this.forumText,
    required this.forumDone,
    required this.posttestText,
    required this.posttestDone,
    required this.questionnaireText,
    required this.questionnaireDone,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          left: 3,
          top: 6,
          bottom: 6,
          child: Container(
            width: 1.5,
            color: Colors.white38,
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StepRow(label: pretestText, done: pretestDone),
            const SizedBox(height: 4),
            _StepRow(label: forumText, done: forumDone),
            const SizedBox(height: 4),
            _StepRow(label: posttestText, done: posttestDone),
            const SizedBox(height: 4),
            _StepRow(label: questionnaireText, done: questionnaireDone),
          ],
        ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  final String label;
  final bool done;

  const _StepRow({required this.label, required this.done});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 7.5,
          height: 7.5,
          decoration: BoxDecoration(
            color: done ? const Color(0xFF4ADE80) : Colors.white,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: done ? 1.0 : 0.90),
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
        ),
      ],
    );
  }
}

class _CourseCardIllustrationBadge extends StatelessWidget {
  final bool isAmber;
  final bool allDone;

  const _CourseCardIllustrationBadge({
    required this.isAmber,
    required this.allDone,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 74,
      height: 74,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 1.5,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            allDone
                ? Icons.verified_rounded
                : (isAmber
                    ? Icons.hourglass_top_rounded
                    : Icons.auto_stories_rounded),
            color: Colors.white.withValues(alpha: 0.92),
            size: 36,
          ),
          Positioned(
            right: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: allDone
                    ? const Color(0xFF059669)
                    : (isAmber
                        ? const Color(0xFF9A3412)
                        : const Color(0xFF1E3A8A)),
                shape: BoxShape.circle,
              ),
              child: Icon(
                allDone ? Icons.check_rounded : Icons.bolt_rounded,
                color: Colors.white,
                size: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PamulangWeatherCard extends StatelessWidget {
  final PamulangWeatherForecast? forecast;
  final bool isLoading;
  final VoidCallback onRefresh;

  const _PamulangWeatherCard({
    required this.forecast,
    required this.isLoading,
    required this.onRefresh,
  });

  IconData _iconForWeather(String desc) {
    final lower = desc.toLowerCase();
    if (lower.contains('petir')) return Icons.thunderstorm_rounded;
    if (lower.contains('hujan')) return Icons.grain_rounded;
    if (lower.contains('cerah berawan')) return Icons.wb_cloudy_rounded;
    if (lower.contains('cerah')) return Icons.wb_sunny_rounded;
    return Icons.cloud_rounded;
  }

  Color _colorForWeather(String desc) {
    final lower = desc.toLowerCase();
    if (lower.contains('petir') || lower.contains('hujan')) {
      return const Color(0xFF355CEB);
    }
    if (lower.contains('cerah')) return const Color(0xFFF59E0B);
    return const Color(0xFF60A5FA);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final slots = forecast?.slots ?? const <HourlyWeatherSlot>[];

    return LiquidGlassSurface(
      borderRadius: 18,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.location_on_outlined,
                color: colors.accent,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Perkiraan Cuaca Pamulang',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: colors.accent,
                  ),
                ),
              ),
              if (isLoading)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: ThePamsMiniLoader(size: 16, assetPath: ThePamsLottieAssets.refresh),
                )
              else
                InkWell(
                  onTap: onRefresh,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.refresh_rounded,
                      size: 18,
                      color: colors.textMuted,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            forecast?.locationLabel ??
                'Kelurahan Pamulang Barat, Kota Tangerang Selatan (BMKG)',
            style: TextStyle(
              fontSize: 11.5,
              color: colors.textMuted,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 12),
          if (slots.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      isLoading
                          ? 'Sedang memuat perkiraan cuaca Pamulang...'
                          : 'Data cuaca belum termuat. Ketuk muat ulang.',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.textMuted,
                      ),
                    ),
                  ),
                  if (!isLoading)
                    TextButton(
                      onPressed: onRefresh,
                      child: const Text('Muat Ulang'),
                    ),
                ],
              ),
            )
          else
            Row(
              children: slots.map((slot) {
                return Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                    decoration: BoxDecoration(
                      color: colors.surfaceAlt,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: colors.border.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          slot.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Icon(
                          _iconForWeather(slot.weatherDesc),
                          color: _colorForWeather(slot.weatherDesc),
                          size: 23,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${slot.tempCelsius}°C',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}

class _QuickMenuGrid extends StatelessWidget {
  final VoidCallback onOpenMentari;
  final VoidCallback onOpenWebApps;
  final VoidCallback onOpenMore;

  const _QuickMenuGrid({
    required this.onOpenMentari,
    required this.onOpenWebApps,
    required this.onOpenMore,
  });

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    // 10 menu inti dengan ikon pastel squircle seragam (5 kolom di ponsel = 2 baris rapi)
    final items = <_QuickMenuItem>[
      _QuickMenuItem(
        label: 'Rencana Studi',
        icon: Icons.edit_note_rounded,
        color: const Color(0xFF355CEB),
        onTap: () => _push(context, const KrsScreen()),
      ),
      _QuickMenuItem(
        label: 'Hasil Studi',
        icon: Icons.bar_chart_rounded,
        color: const Color(0xFF0284C7),
        onTap: () => _push(context, const KhsScreen()),
      ),
      _QuickMenuItem(
        label: 'Kartu Ujian',
        icon: Icons.badge_outlined,
        color: const Color(0xFF059669),
        onTap: () => _push(context, const ExamCardScreen()),
      ),
      _QuickMenuItem(
        label: 'Mentari',
        icon: Icons.wb_sunny_rounded,
        color: const Color(0xFFEA580C),
        onTap: onOpenMentari,
      ),
      _QuickMenuItem(
        label: 'Event & Info',
        icon: Icons.campaign_rounded,
        color: const Color(0xFF7C3AED),
        onTap: () => _push(context, const CampusInfoScreen()),
      ),
      _QuickMenuItem(
        label: 'Keuangan',
        icon: Icons.account_balance_wallet_outlined,
        color: const Color(0xFFDB2777),
        onTap: () => _push(context, const FinanceScreen()),
      ),
      _QuickMenuItem(
        label: 'Sertifikat',
        icon: Icons.workspace_premium_outlined,
        color: const Color(0xFF0891B2),
        onTap: () => _push(context, const SeminarCertificateScreen()),
      ),
      _QuickMenuItem(
        label: 'AI Assistant',
        icon: Icons.auto_awesome_rounded,
        color: const Color(0xFFD97706),
        onTap: () => _push(context, const AiAssistantScreen()),
      ),
      _QuickMenuItem(
        label: 'Aplikasi Web',
        icon: Icons.language_rounded,
        color: const Color(0xFF4F46E5),
        onTap: onOpenWebApps,
      ),
      _QuickMenuItem(
        label: 'Menu Lainnya',
        icon: Icons.grid_view_rounded,
        color: const Color(0xFF475569),
        onTap: onOpenMore,
      ),
    ];

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final cols = AppBreakpoints.quickMenuColumnsFor(constraints.maxWidth);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 12,
            crossAxisSpacing: 6,
            childAspectRatio: cols >= 6 ? 0.92 : 0.78,
          ),
          itemBuilder: (_, index) {
            final item = items[index];
            return InkWell(
              onTap: item.onTap,
              borderRadius: BorderRadius.circular(14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  GlassAppIconBadge(
                    icon: item.icon,
                    color: item.color,
                    size: 48,
                    iconSize: 22,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                      height: 1.18,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _QuickMenuItem {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _QuickMenuItem({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
}

class _CampusInfoCarouselSection extends StatelessWidget {
  final List<CampusInfoItem> items;
  final bool isLoading;

  const _CampusInfoCarouselSection({
    required this.items,
    required this.isLoading,
  });

  Future<void> _openItem(BuildContext context, CampusInfoItem info) async {
    final uri = Uri.tryParse(info.url);
    if (uri != null && info.url.startsWith('http')) {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) return;
    }
    if (!context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const CampusInfoScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final displayItems = items.take(6).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Informasi & Event Kampus',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CampusInfoScreen()),
                );
              },
              child: Text(
                'Lihat Semua',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: colors.accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (displayItems.isEmpty)
          LiquidGlassSurface(
            borderRadius: 16,
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                GlassAppIconBadge(
                  icon: Icons.campaign_rounded,
                  color: colors.accent,
                  size: 42,
                  iconSize: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isLoading
                            ? 'Memuat pengumuman kampus...'
                            : 'Pengumuman Resmi UNPAM',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Buka daftar edaran akademik, kalender, dan informasi kemahasiswaan.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const CampusInfoScreen(),
                      ),
                    );
                  },
                  icon: Icon(
                    Icons.chevron_right_rounded,
                    color: colors.textMuted,
                  ),
                ),
              ],
            ),
          )
        else
          SizedBox(
            height: 152,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: displayItems.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (ctx, idx) {
                final info = displayItems[idx];
                const accents = [
                  Color(0xFF355CEB),
                  Color(0xFF0284C7),
                  Color(0xFF059669),
                  Color(0xFF7C3AED),
                ];
                final accent = accents[idx % accents.length];

                return InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _openItem(ctx, info),
                  child: Container(
                    width: 256,
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: colors.border),
                      boxShadow: [
                        BoxShadow(
                          color: context.isDarkMode
                              ? Colors.black.withValues(alpha: 0.22)
                              : const Color(0xFF0F172A).withValues(alpha: 0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                accent,
                                Color.lerp(accent, Colors.black, 0.22) ?? accent,
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.campaign_rounded,
                                color: Colors.white,
                                size: 17,
                              ),
                              const SizedBox(width: 7),
                              const Expanded(
                                child: Text(
                                  'Pengumuman UNPAM',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (info.url.startsWith('http'))
                                const Icon(
                                  Icons.open_in_new_rounded,
                                  color: Colors.white70,
                                  size: 14,
                                ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  info.judul,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                    height: 1.25,
                                  ),
                                ),
                                if (info.pesan.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Expanded(
                                    child: Text(
                                      info.pesan,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: colors.textMuted,
                                        height: 1.3,
                                      ),
                                    ),
                                  ),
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
          ),
      ],
    );
  }
}
