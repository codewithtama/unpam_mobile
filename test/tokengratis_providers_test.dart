import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/ai_assistant/data/ai_service.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_model_config.dart';

void main() {
  group('TokenGratis.id Directory Providers & Dec 2026 Models Tests', () {
    test('All 29 API-key providers in availableModels store and isolate multi-line keys', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.resetAll();

      final apiProviders = AiModelOption.availableModels
          .where((m) => m.provider != AiProviderType.freeCloud)
          .toList();

      expect(apiProviders.length, greaterThanOrEqualTo(29));

      for (final opt in apiProviders) {
        final key1 = 'key_${opt.id}_1';
        final key2 = 'key_${opt.id}_2';
        await storage.saveProviderApiKey(opt.provider, '$key1\n$key2');

        expect(storage.hasProviderApiKey(opt.provider), isTrue, reason: opt.id);
        final pool = storage.getProviderKeyPool(opt.provider);
        expect(pool, [key1, key2], reason: 'Multi-key pool failed for ${opt.id}');
      }
    });

    test('AiService.rankDiscoveredModels prioritizes latest Dec 2026 models across providers', () {
      final nvidia = AiService.rankDiscoveredModels(AiProviderType.nvidiaNim, [
        'meta/llama-3.1-8b-instruct',
        'deepseek-ai-deepseek-v4-1-flash',
        'moonshotai-kimi-k3-1-pro',
        'nvidia/nv-embedqa-e5-v5',
      ]);
      expect(nvidia.first, 'deepseek-ai-deepseek-v4-1-flash');
      expect(nvidia, contains('moonshotai-kimi-k3-1-pro'));
      expect(nvidia, isNot(contains('nvidia/nv-embedqa-e5-v5')));

      final mistral = AiService.rankDiscoveredModels(AiProviderType.mistral, [
        'ministral-3-8b',
        'mistral-large-3',
      ]);
      expect(mistral.first, 'mistral-large-3');

      final zhipu = AiService.rankDiscoveredModels(AiProviderType.zhipu, [
        'glm-4-5-air',
        'glm-4.7-flash',
      ]);
      expect(zhipu.first, 'glm-4.7-flash');

      final kilo = AiService.rankDiscoveredModels(AiProviderType.kiloCode, [
        'anthropic/claude-sonnet-4',
        'nvidia/nemotron-3-ultra-550b-a55b:free',
      ]);
      expect(kilo.first, 'nvidia/nemotron-3-ultra-550b-a55b:free');

      final axforge = AiService.rankDiscoveredModels(AiProviderType.axforge, [
        'qwen3.8-27b',
        'glm-5.3-flash',
      ]);
      expect(axforge.first, 'glm-5.3-flash');

      final llm7 = AiService.rankDiscoveredModels(AiProviderType.llm7, [
        'minimax-m3',
        'deepseek-v4-pro',
      ]);
      expect(llm7.first, 'deepseek-v4-pro');

      final cloudflare = AiService.rankDiscoveredModels(AiProviderType.cloudflare, [
        '@cf/mistralai/mistral-small-3.1-24b-instruct',
        '@cf/google/gemma-4-26b-a4b-it',
      ]);
      expect(cloudflare.first, '@cf/google/gemma-4-26b-a4b-it');
    });

    test('Cloudflare validateApiKey rejects keys missing accountId|token separator', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      final aiService = AiService(storage);

      expect(await aiService.validateApiKey(AiProviderType.cloudflare, 'only_token_no_account'), isFalse);
      expect(await aiService.validateApiKey(AiProviderType.cloudflare, '   '), isFalse);
    });
  });
}
