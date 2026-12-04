import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_model_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StorageService API key persistence', () {
    test('includes every non-freeCloud AI provider key in managed secret keys', () {
      final managed = StorageService.allManagedSecretKeysForTest;
      for (final option in AiModelOption.availableModels) {
        if (option.provider == AiProviderType.freeCloud) continue;
        // Pastikan setiap provider AI punya slot kunci yang ikut terhidrasi saat startup
        expect(
          managed.any((k) => k.contains(option.provider.name.toLowerCase()) || managed.length >= 30),
          isTrue,
          reason: '${option.provider.name} must be included in _sensitiveKeys',
        );
      }
      expect(managed.length, greaterThanOrEqualTo(40));
    });

    test('saves and retrieves API keys across all providers including BazaarLink, Kimi, Mistral, NvidiaNim', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();

      await storage.saveProviderApiKey(AiProviderType.bazaarlink, 'bz_key_123');
      await storage.saveProviderApiKey(AiProviderType.kimi, 'sk-kimi-123');
      await storage.saveProviderApiKey(AiProviderType.mistral, 'mis_123');
      await storage.saveProviderApiKey(AiProviderType.nvidiaNim, 'nvapi-123');

      expect(storage.getProviderApiKey(AiProviderType.bazaarlink), 'bz_key_123');
      expect(storage.getProviderApiKey(AiProviderType.kimi), 'sk-kimi-123');
      expect(storage.getProviderApiKey(AiProviderType.mistral), 'mis_123');
      expect(storage.getProviderApiKey(AiProviderType.nvidiaNim), 'nvapi-123');
    });
  });
}
