import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/features/updater/data/update_checker_service.dart';
import 'package:unpam_mobile/features/updater/domain/models/app_update_info.dart';
import 'package:unpam_mobile/features/updater/presentation/dialogs/update_dialog.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('UpdateDialog mengikuti token warna Dark Mode dengan kontras tinggi', (tester) async {
    final service = UpdateCheckerService();
    final darkTokens = AppTheme.darkTheme.extension<AppColorTokens>()!;
    const info = AppUpdateInfo(
      currentVersion: '1.0.145',
      latestVersion: 'v1.0.146',
      releaseTitle: 'Pembaruan The PAMs v1.0.146',
      changelog: 'Perbaikan tema dialog update OTA.',
      apkDownloadUrl: 'https://example.com/app.apk',
      apkSizeBytes: 24 * 1024 * 1024,
      hasUpdate: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.dark,
        home: Scaffold(
          body: UpdateDialog(
            updateInfo: info,
            updateService: service,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final titleWidget = tester.widget<Text>(find.text('Pembaruan Tersedia!'));
    expect(titleWidget.style?.color, darkTokens.textPrimary);

    final changelogText =
        tester.widget<Text>(find.text('Perbaikan tema dialog update OTA.'));
    expect(changelogText.style?.color, darkTokens.textPrimary);

    final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
    expect(dialog.backgroundColor, darkTokens.surface);
  });
}
