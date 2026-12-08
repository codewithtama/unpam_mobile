import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_model_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('clearPortalDataKeepAiKeys menghapus sesi portal tapi mempertahankan API Key AI', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.getInstance();

    await storage.saveCookies('cf_clearance=old_cookie');
    await storage.saveMentariCookies('mentari_cookie=abc');
    await storage.saveRuntimeUserAgent('Mozilla/5.0 Test');
    await storage.saveMentariCachedCourses('[{"id":1}]');
    await storage.saveProviderApiKey(AiProviderType.gemini, 'AIza-secret-test');
    await storage.saveProviderApiKey(AiProviderType.groq, 'gsk_secret_test');
    await storage.saveActiveAiModelId('gemini-2.5-flash');

    await storage.clearPortalDataKeepAiKeys();

    expect(storage.getCookies(), isNull);
    expect(storage.getMentariCookies(), isNull);
    expect(storage.getRuntimeUserAgent(), isNull);
    expect(storage.getMentariCachedCourses(), isNull);

    expect(storage.getProviderApiKey(AiProviderType.gemini), 'AIza-secret-test');
    expect(storage.getProviderApiKey(AiProviderType.groq), 'gsk_secret_test');
    expect(storage.getActiveAiModelId(), 'gemini-2.5-flash');
  });
}
