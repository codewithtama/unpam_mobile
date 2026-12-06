import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/background_watcher_service.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BackgroundWatcherService', () {
    test('defaults to enabled and persists toggle state', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.rawPreferences.clear();

      expect(
        BackgroundWatcherService.isEnabledFromPrefs(storage.rawPreferences),
        isTrue,
      );

      await BackgroundWatcherService().setEnabled(
        false,
        prefs: storage.rawPreferences,
      );
      expect(
        BackgroundWatcherService.isEnabledFromPrefs(storage.rawPreferences),
        isFalse,
      );

      await BackgroundWatcherService().setEnabled(
        true,
        prefs: storage.rawPreferences,
      );
      expect(
        BackgroundWatcherService.isEnabledFromPrefs(storage.rawPreferences),
        isTrue,
      );
    });

    test('shouldRunBackgroundSync requires both enabled and Mentari token', () {
      expect(
        BackgroundWatcherService.shouldRunBackgroundSync(
          hasMentariToken: true,
          isEnabled: true,
        ),
        isTrue,
      );
      expect(
        BackgroundWatcherService.shouldRunBackgroundSync(
          hasMentariToken: false,
          isEnabled: true,
        ),
        isFalse,
      );
      expect(
        BackgroundWatcherService.shouldRunBackgroundSync(
          hasMentariToken: true,
          isEnabled: false,
        ),
        isFalse,
      );
    });

    test('recordLastRunAt stores and reads timestamp accurately', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.rawPreferences.clear();

      expect(
        BackgroundWatcherService.lastRunAtFromPrefs(storage.rawPreferences),
        isNull,
      );

      final sample = DateTime(2026, 12, 6, 20, 55);
      await BackgroundWatcherService.recordLastRunAt(
        storage.rawPreferences,
        now: sample,
      );

      final loaded = BackgroundWatcherService.lastRunAtFromPrefs(
        storage.rawPreferences,
      );
      expect(loaded, isNotNull);
      expect(
        loaded!.millisecondsSinceEpoch,
        sample.millisecondsSinceEpoch,
      );
    });
  });
}
