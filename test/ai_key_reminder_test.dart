import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/ai_assistant/data/ai_service.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_model_config.dart';
import 'package:unpam_mobile/features/ai_assistant/presentation/providers/ai_provider.dart';
import 'package:unpam_mobile/features/home/presentation/screens/home_dashboard_screen.dart';
import 'package:unpam_mobile/features/portal/presentation/screens/main_navigation_screen.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

void main() {
  test('AiProvider.hasAnyCustomApiKey reflects saved provider keys', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.getInstance();
    for (final m in AiModelOption.availableModels) {
      if (m.provider != AiProviderType.freeCloud) {
        await storage.saveProviderApiKey(m.provider, '');
      }
    }

    final provider = AiProvider(AiService(storage), storage);
    expect(provider.hasAnyCustomApiKey, isFalse);

    await storage.saveProviderApiKey(AiProviderType.groq, 'gsk_test_123');
    expect(provider.hasAnyCustomApiKey, isTrue);
  });

  test('MainNavigationScreen.shouldSendAiKeyReminder respects key & 24h cooldown', () {
    final now = DateTime(2026, 12, 5, 19, 30);

    expect(
      MainNavigationScreen.shouldSendAiKeyReminder(
        hasAnyCustomApiKey: true,
        lastNotifiedMillis: null,
        now: now,
      ),
      isFalse,
    );

    expect(
      MainNavigationScreen.shouldSendAiKeyReminder(
        hasAnyCustomApiKey: false,
        lastNotifiedMillis: null,
        now: now,
      ),
      isTrue,
    );

    final twoHoursAgo =
        now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch;
    expect(
      MainNavigationScreen.shouldSendAiKeyReminder(
        hasAnyCustomApiKey: false,
        lastNotifiedMillis: twoHoursAgo,
        now: now,
      ),
      isFalse,
    );

    final twentyFiveHoursAgo =
        now.subtract(const Duration(hours: 25)).millisecondsSinceEpoch;
    expect(
      MainNavigationScreen.shouldSendAiKeyReminder(
        hasAnyCustomApiKey: false,
        lastNotifiedMillis: twentyFiveHoursAgo,
        now: now,
      ),
      isTrue,
    );
  });

  testWidgets('AiApiKeyReminderBanner triggers configure and dismiss callbacks',
      (tester) async {
    var configured = false;
    var dismissed = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: AiApiKeyReminderBanner(
              onConfigureTap: () => configured = true,
              onDismissTap: () => dismissed = true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Pasang API Key AI'), findsOneWidget);
    expect(find.text('Atur Key'), findsOneWidget);

    await tester.tap(find.text('Atur Key'));
    await tester.pump();
    expect(configured, isTrue);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    expect(dismissed, isTrue);
  });
}
