import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/features/updater/data/update_checker_service.dart';
import 'package:unpam_mobile/features/updater/domain/models/app_update_info.dart';
import 'package:unpam_mobile/features/updater/presentation/dialogs/update_dialog.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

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

    test('shouldResetPartialDownload resets Range on 416/400/403 or repeated failures', () {
      expect(
        UpdateCheckerService.shouldResetPartialDownload(
          statusCode: 416,
          existingBytes: 1024,
          rangeFailures: 1,
        ),
        isTrue,
      );
      expect(
        UpdateCheckerService.shouldResetPartialDownload(
          statusCode: 403,
          existingBytes: 1024,
          rangeFailures: 1,
        ),
        isTrue,
      );
      expect(
        UpdateCheckerService.shouldResetPartialDownload(
          statusCode: null,
          existingBytes: 1024,
          rangeFailures: 1,
        ),
        isFalse,
      );
      expect(
        UpdateCheckerService.shouldResetPartialDownload(
          statusCode: null,
          existingBytes: 1024,
          rangeFailures: 2,
        ),
        isTrue,
      );
      expect(
        UpdateCheckerService.shouldResetPartialDownload(
          statusCode: 416,
          existingBytes: 0,
          rangeFailures: 2,
        ),
        isFalse,
      );
    });

    testWidgets('UpdateDialog Nanti Saja snoozes prompt and Lewati skips version', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final service = UpdateCheckerService();
      const info = AppUpdateInfo(
        currentVersion: '1.0.73',
        latestVersion: 'v1.0.74',
        releaseTitle: 'Pembaruan The PAMs v1.0.74',
        changelog: 'Perbaikan OTA',
        apkDownloadUrl: 'https://example.com/app.apk',
        apkSizeBytes: 22900000,
        hasUpdate: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => UpdateDialog.show(
                  context: ctx,
                  updateInfo: info,
                  updateService: service,
                ),
                child: const Text('Buka'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Buka'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Nanti Saja'), findsOneWidget);
      await tester.tap(find.text('Nanti Saja'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(await service.shouldPromptSilently(info), isFalse);

      SharedPreferences.setMockInitialValues({});
      await tester.tap(find.text('Buka'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Lewati'), findsOneWidget);
      await tester.tap(find.text('Lewati'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(await service.shouldPromptSilently(info), isFalse);
    });
  });
}
