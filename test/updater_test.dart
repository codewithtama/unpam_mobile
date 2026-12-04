import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/features/updater/data/update_checker_service.dart';
import 'package:unpam_mobile/features/updater/domain/models/app_update_info.dart';

void main() {
  group('OTA Updater Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('AppUpdateInfo.isNewerVersion compares semver and ignores build metadata', () {
      expect(AppUpdateInfo.isNewerVersion('v1.0.73', '1.0.73+73'), isFalse);
      expect(AppUpdateInfo.isNewerVersion('v1.0.74', '1.0.73+73'), isTrue);
      expect(AppUpdateInfo.isNewerVersion('v1.0.72', '1.0.73+73'), isFalse);
      expect(AppUpdateInfo.isNewerVersion('main', '1.0.73'), isFalse);
    });

    test('UpdateCheckerService.shouldPromptSilently respects snooze and skipVersion', () async {
      final service = UpdateCheckerService();
      const info74 = AppUpdateInfo(
        currentVersion: '1.0.73',
        latestVersion: 'v1.0.74',
        releaseTitle: 'v1.0.74',
        changelog: 'Perbaikan',
        apkDownloadUrl: 'https://example.com/app.apk',
        apkSizeBytes: 1000,
        hasUpdate: true,
      );
      const info75 = AppUpdateInfo(
        currentVersion: '1.0.73',
        latestVersion: 'v1.0.75',
        releaseTitle: 'v1.0.75',
        changelog: 'Perbaikan lagi',
        apkDownloadUrl: 'https://example.com/app75.apk',
        apkSizeBytes: 1000,
        hasUpdate: true,
      );

      expect(await service.shouldPromptSilently(info74), isTrue);

      await service.snoozeUpdatePrompt(duration: const Duration(hours: 24));
      expect(await service.shouldPromptSilently(info74), isFalse);

      SharedPreferences.setMockInitialValues({});
      await service.skipUpdateVersion('v1.0.74');
      expect(await service.shouldPromptSilently(info74), isFalse);
      expect(await service.shouldPromptSilently(info75), isTrue);
    });
  });
}
