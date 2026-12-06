import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import '../../features/mentari/data/mentari_service.dart';
import '../../features/mentari/presentation/providers/mentari_provider.dart';
import '../../features/schedule/data/deadline_reminder_service.dart';
import '../utils/app_logger.dart';
import 'notification_service.dart';
import 'storage_service.dart';

/// Entry point background isolate untuk WorkManager.
@pragma('vm:entry-point')
void backgroundWatcherCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      final storage = await StorageService.getInstance();
      final isEnabled = BackgroundWatcherService.isEnabledFromPrefs(
        storage.rawPreferences,
      );
      if (!BackgroundWatcherService.shouldRunBackgroundSync(
        hasMentariToken: storage.hasMentariToken,
        isEnabled: isEnabled,
      )) {
        return true;
      }

      await NotificationService().initialize();
      await DeadlineReminderService().initialize();

      final mentariService = MentariService(storage);
      final mentari = MentariProvider(mentariService, storage);
      await mentari.fetchCourses(forceRefresh: false);
      if (mentari.hasCourses) {
        await mentari.syncForumTopicsAndNotifications(forceRefresh: true);
      }

      await BackgroundWatcherService.recordLastRunAt(storage.rawPreferences);
    } catch (err) {
      AppLogger.warn('BackgroundWatcher', err);
    }
    return true;
  });
}

/// Layanan pemantau balasan forum & tenggat di latar belakang menggunakan WorkManager.
class BackgroundWatcherService {
  static final BackgroundWatcherService _instance =
      BackgroundWatcherService._internal();
  factory BackgroundWatcherService() => _instance;
  BackgroundWatcherService._internal();

  static const String uniqueTaskName = 'the_pams_forum_deadline_watcher_v1';
  static const String taskName = 'the_pams_background_sync';
  static const String prefEnabledKey = 'thepams_bg_watcher_enabled_v1';
  static const String prefLastRunAtKey = 'thepams_bg_watcher_last_run_v1';

  bool _isInitialized = false;

  static bool isEnabledFromPrefs(SharedPreferences prefs) {
    return prefs.getBool(prefEnabledKey) ?? true;
  }

  static DateTime? lastRunAtFromPrefs(SharedPreferences prefs) {
    final millis = prefs.getInt(prefLastRunAtKey);
    if (millis == null || millis <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(millis);
  }

  static Future<void> recordLastRunAt(
    SharedPreferences prefs, {
    DateTime? now,
  }) async {
    final ts = (now ?? DateTime.now()).millisecondsSinceEpoch;
    await prefs.setInt(prefLastRunAtKey, ts);
  }

  static bool shouldRunBackgroundSync({
    required bool hasMentariToken,
    required bool isEnabled,
  }) {
    return isEnabled && hasMentariToken;
  }

  Future<void> initializeAndSchedule() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      if (!_isInitialized) {
        await Workmanager().initialize(
          backgroundWatcherCallbackDispatcher,
          isInDebugMode: false,
        );
        _isInitialized = true;
      }

      final storage = await StorageService.getInstance();
      if (isEnabledFromPrefs(storage.rawPreferences)) {
        await _registerPeriodicTask();
      } else {
        await Workmanager().cancelByUniqueName(uniqueTaskName);
      }
    } catch (err) {
      AppLogger.warn('BackgroundWatcherService', err);
    }
  }

  Future<void> setEnabled(bool enabled, {SharedPreferences? prefs}) async {
    final targetPrefs =
        prefs ?? (await StorageService.getInstance()).rawPreferences;
    await targetPrefs.setBool(prefEnabledKey, enabled);

    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      if (!_isInitialized) {
        await Workmanager().initialize(
          backgroundWatcherCallbackDispatcher,
          isInDebugMode: false,
        );
        _isInitialized = true;
      }
      if (enabled) {
        await _registerPeriodicTask();
      } else {
        await Workmanager().cancelByUniqueName(uniqueTaskName);
      }
    } catch (err) {
      AppLogger.warn('BackgroundWatcherService', err);
    }
  }

  Future<void> _registerPeriodicTask() async {
    await Workmanager().registerPeriodicTask(
      uniqueTaskName,
      taskName,
      frequency: const Duration(minutes: 15),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      constraints: Constraints(
        networkType: NetworkType.connected,
      ),
    );
  }
}
