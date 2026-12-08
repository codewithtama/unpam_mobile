import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/ai_assistant/data/ai_service.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_model_config.dart';
import 'package:unpam_mobile/features/mentari/data/mentari_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('decodeDataImageUri mem-parse URI base64 gambar dengan benar', () {
    final sampleBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A]);
    final uri = 'data:image/png;base64,${base64Encode(sampleBytes)}';

    final decoded = MentariService.decodeDataImageUri(uri);
    expect(decoded, isNotNull);
    expect(decoded!.mimeType, 'image/png');
    expect(decoded.bytes, sampleBytes);

    expect(MentariService.decodeDataImageUri('https://example.com/a.png'), isNull);
    expect(MentariService.isProbableImageUrl(uri), isTrue);
    expect(
      MentariService.isProbableImageUrl('https://mentari.unpam.ac.id/api/file/abc'),
      isTrue,
    );
    expect(
      MentariService.isProbableImageUrl('https://mentari.unpam.ac.id/modul.pdf'),
      isFalse,
    );
  });

  test('getRotatedInstalledOptions(requireVision: true) hanya memutar provider Vision', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.getInstance();
    for (final opt in AiModelOption.availableModels) {
      if (opt.provider != AiProviderType.freeCloud) {
        await storage.clearProviderApiKey(opt.provider);
      }
    }

    await storage.saveProviderApiKey(AiProviderType.groq, 'gsk-text-only');
    await storage.saveProviderApiKey(AiProviderType.gemini, 'AIza-vision');
    await storage.saveProviderApiKey(AiProviderType.nvidiaNim, 'nvapi-vision');

    final aiService = AiService(storage);
    final visionProviders = aiService
        .getRotatedInstalledOptions(requireVision: true)
        .map((e) => e.provider)
        .toList();

    expect(visionProviders, isNot(contains(AiProviderType.groq)));
    expect(visionProviders, containsAll([AiProviderType.gemini, AiProviderType.nvidiaNim]));
  });
}
