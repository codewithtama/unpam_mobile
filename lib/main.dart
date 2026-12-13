import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'core/providers/theme_provider.dart';
import 'core/services/storage_service.dart';
import 'core/services/ai_service.dart';
import 'core/services/biometric_auth_service.dart';
import 'core/services/background_watcher_service.dart';
import 'core/services/notification_service.dart';
import 'features/ai_assistant/presentation/providers/ai_provider.dart';
import 'features/auth/presentation/providers/biometric_provider.dart';
import 'features/chat/data/chat_service.dart';
import 'features/chat/presentation/providers/chat_provider.dart';
import 'features/academic/data/academic_portal_service.dart';
import 'features/academic/data/my_unpam_refresher.dart';
import 'features/academic/data/my_unpam_session.dart';
import 'features/academic/data/my_unpam_web_fetcher.dart';
import 'features/academic/presentation/providers/academic_portal_provider.dart';
import 'features/mentari/data/mentari_service.dart';
import 'features/mentari/data/mentari_web_fetcher.dart';
import 'features/mentari/presentation/providers/mentari_provider.dart';
import 'features/schedule/data/schedule_service.dart';
import 'features/schedule/data/deadline_reminder_service.dart';
import 'features/schedule/presentation/providers/schedule_provider.dart';
import 'theme/app_theme.dart';
import 'features/onboarding/presentation/widgets/app_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Aktifkan penyelarasan input sentuhan untuk layar 90Hz/120Hz agar scroll bebas patah-patah
  GestureBinding.instance.resamplingEnabled = true;

  // Optimasi cache gambar agar ringan di RAM dan tetap mulus 60-120 FPS
  PaintingBinding.instance.imageCache
    ..maximumSize = 100
    ..maximumSizeBytes = 50 << 20;

  // Jalankan hanya inisialisasi krusial sebelum frame pertama agar cold-start lebih cepat
  final results = await Future.wait<dynamic>([
    initializeDateFormatting('id_ID', null),
    StorageService.getInstance(),
  ]);

  final storage = results[1] as StorageService;
  final aiService = AiService(storage);
  final biometricService = BiometricAuthService(prefs: storage.rawPreferences);
  final scheduleService = ScheduleService(storage.rawPreferences);

  // Inisialisasi Sesi & Fetcher My UNPAM
  final portalSession = MyUnpamSession(storage);
  final portalRefresher = MyUnpamRefresher(portalSession);
  final portalFetcher = MyUnpamWebFetcher(portalSession);
  portalSession
    ..refresher = portalRefresher.run
    ..fetcher = portalFetcher.get
    ..bytesFetcher = portalFetcher.getBytes;

  final academicService = AcademicPortalService(portalSession, storage);
  final mentariFetcher = MentariWebFetcher(storage);
  final mentariService = MentariService(
    storage,
    webFetcher: mentariFetcher,
    silentSsoRefresher: portalRefresher.syncMentariViaSso,
  );

  runApp(
    MultiProvider(
      providers: [
        Provider<StorageService>.value(value: storage),
        ChangeNotifierProvider(create: (_) => ThemeProvider(storage)),
        ChangeNotifierProvider(create: (_) => AiProvider(aiService, storage)),
        ChangeNotifierProvider(create: (_) => BiometricProvider(biometricService)),
        ChangeNotifierProvider(
          create: (_) => ScheduleProvider(
            scheduleService,
            storage.rawPreferences,
            academicPortalService: academicService,
          ),
        ),
        ChangeNotifierProvider.value(value: portalSession),
        ChangeNotifierProvider(
          create: (_) => AcademicPortalProvider(academicService),
        ),
        ChangeNotifierProvider(
          create: (_) => MentariProvider(mentariService, storage),
        ),
        ChangeNotifierProvider(
          create: (_) => ChatProvider(ChatService()),
        ),
        Provider<MentariWebFetcher>.value(value: mentariFetcher),
      ],
      child: ThePamsApp(
        storageService: storage,
        portalWebViews: [
          portalRefresher.controller,
          portalFetcher.controller,
          mentariFetcher.controller,
        ],
      ),
    ),
  );

  // Inisialisasi notifikasi & pengingat secara non-blocking setelah UI tampil
  unawaited(NotificationService().initialize());
  unawaited(DeadlineReminderService().initialize());
  unawaited(BackgroundWatcherService().initializeAndSchedule());
}

class ThePamsApp extends StatelessWidget {
  final StorageService storageService;
  final List<ValueListenable<WebViewController?>> portalWebViews;

  const ThePamsApp({
    super.key,
    required this.storageService,
    required this.portalWebViews,
  });

  @override
  Widget build(BuildContext context) {
    final themeMode = context.watch<ThemeProvider>().themeMode;
    return MaterialApp(
      title: 'The PAMs',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const _Smooth120HzScrollBehavior(),
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      builder: (context, child) => MyUnpamRefreshHost(
        controllers: portalWebViews,
        child: child ?? const SizedBox.shrink(),
      ),
      home: AppGate(storageService: storageService),
    );
  }
}

class _Smooth120HzScrollBehavior extends MaterialScrollBehavior {
  const _Smooth120HzScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const BouncingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    );
  }
}

/// Backward compatibility alias
typedef UnpamMobileApp = ThePamsApp;
