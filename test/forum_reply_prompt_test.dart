import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/ai_assistant/data/ai_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Peer forum reply fallback does not use rigid "Izin menanggapi pendapat dari rekan" template',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      final aiService = AiService(storage);

      final reply = await aiService.askRawLlm(
        systemPrompt: 'Berdiskusi aktif di forum kelas Mentari.',
        userPrompt:
            'Mata Kuliah: JARINGAN KOMPUTER\nPendapat Teman Sekelas (ARIEF ALIFIAN):\n"""Topologi star lebih mudah dirawat."""',
      );

      expect(
        reply.toLowerCase(),
        isNot(contains('izin menanggapi pendapat dari rekan')),
      );
      expect(
        reply.toLowerCase(),
        isNot(contains('saya setuju dengan penjelasan yang diberikan')),
      );
      expect(reply, contains('ARIEF ALIFIAN'));
    },
  );
}
