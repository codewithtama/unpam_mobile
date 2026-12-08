import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/ai_assistant/data/ai_service.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_model_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('getRotatedInstalledOptions memutar semua AI terpasang secara adil', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.getInstance();

    await storage.saveProviderApiKey(AiProviderType.gemini, 'AIza-key-1');
    await storage.saveProviderApiKey(AiProviderType.groq, 'gsk-key-2');
    await storage.saveProviderApiKey(AiProviderType.openrouter, 'sk-or-key-3');
    await storage.saveProviderApiKey(AiProviderType.mistral, 'mistral-key-4');
    await storage.saveProviderApiKey(AiProviderType.nvidiaNim, 'nvapi-key-5');

    final aiService = AiService(storage);

    final firstCall = aiService.getRotatedInstalledOptions().first.provider;
    final secondCall = aiService.getRotatedInstalledOptions().first.provider;
    final thirdCall = aiService.getRotatedInstalledOptions().first.provider;
    final fourthCall = aiService.getRotatedInstalledOptions().first.provider;
    final fifthCall = aiService.getRotatedInstalledOptions().first.provider;

    expect(
      [firstCall, secondCall, thirdCall, fourthCall, fifthCall],
      [
        AiProviderType.gemini,
        AiProviderType.groq,
        AiProviderType.openrouter,
        AiProviderType.mistral,
        AiProviderType.nvidiaNim,
      ],
    );

    final visionOnly =
        aiService.getRotatedInstalledOptions(requireVision: true);
    expect(
      visionOnly.any((m) => m.provider == AiProviderType.groq),
      isFalse,
    );
    expect(
      visionOnly.map((m) => m.provider).toSet(),
      containsAll([
        AiProviderType.gemini,
        AiProviderType.openrouter,
        AiProviderType.mistral,
        AiProviderType.nvidiaNim,
      ]),
    );
  });

  test('isAiRoundRobinAllEnabled aktif otomatis jika >= 2 AI terpasang dan menghormati toggle', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.getInstance();
    for (final opt in AiModelOption.availableModels) {
      if (opt.provider != AiProviderType.freeCloud) {
        await storage.clearProviderApiKey(opt.provider);
      }
    }

    expect(storage.isAiRoundRobinAllEnabled(), isFalse);

    await storage.saveProviderApiKey(AiProviderType.gemini, 'AIza-key-1');
    expect(storage.isAiRoundRobinAllEnabled(), isFalse);

    await storage.saveProviderApiKey(AiProviderType.openrouter, 'sk-or-key-2');
    expect(storage.isAiRoundRobinAllEnabled(), isTrue);

    await storage.setAiRoundRobinAllEnabled(false);
    expect(storage.isAiRoundRobinAllEnabled(), isFalse);
  });
}
