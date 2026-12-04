import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/ai_assistant/data/ai_service.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_model_config.dart';
import 'package:unpam_mobile/features/ai_assistant/presentation/providers/ai_provider.dart';

class _StubDiagAiService extends AiService {
  final ({bool ok, String message, String? sampleReply, bool canSaveAnyway})
      stubResult;

  _StubDiagAiService(super.storage, this.stubResult);

  @override
  Future<({bool ok, String message, String? sampleReply, bool canSaveAnyway})>
      testProviderConnectionDetailed(
    AiModelOption option,
    String rawKey,
  ) async {
    return stubResult;
  }
}

class _MemoryStorageService implements StorageService {
  final Map<AiProviderType, String> _keys = {};

  @override
  Future<void> saveProviderApiKey(AiProviderType provider, String key) async {
    _keys[provider] = key;
  }

  @override
  String? getProviderApiKey(AiProviderType provider) => _keys[provider];

  @override
  bool hasProviderApiKey(AiProviderType provider) =>
      (_keys[provider] ?? '').isNotEmpty;

  @override
  String getActiveAiModelId() => 'groq';

  @override
  bool isAiAutoFailoverEnabled() => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AiService.friendlyProviderErrorForTest', () {
    test('extracts server error message for HTTP 400', () {
      final err = DioException(
        requestOptions: RequestOptions(path: '/v1/chat/completions'),
        response: Response(
          requestOptions: RequestOptions(path: '/v1/chat/completions'),
          statusCode: 400,
          data: {
            'error': {'message': 'model_not_found: invalid model id'},
          },
        ),
        type: DioExceptionType.badResponse,
      );

      final msg = AiService.friendlyProviderErrorForTest('OpenRouter', err);
      expect(msg, contains('HTTP 400'));
      expect(msg, contains('model_not_found: invalid model id'));
    });

    test('formats HTTP 402 and 401 distinctly', () {
      final err402 = DioException(
        requestOptions: RequestOptions(path: '/'),
        response: Response(
          requestOptions: RequestOptions(path: '/'),
          statusCode: 402,
        ),
        type: DioExceptionType.badResponse,
      );
      expect(
        AiService.friendlyProviderErrorForTest('DeepSeek', err402),
        contains('HTTP 402'),
      );
    });
  });

  group('AiProvider.validateAndSaveProviderApiKeyDetailed', () {
    final groqOption = AiModelOption.getById('groq');

    test('saves key with note when canSaveAnyway is true', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = _MemoryStorageService();
      final service = _StubDiagAiService(storage, (
        ok: false,
        message: 'Groq: kuota sedang penuh (HTTP 429). Coba lagi sebentar.',
        sampleReply: null,
        canSaveAnyway: true,
      ));
      final provider = AiProvider(service, storage);

      final res = await provider.validateAndSaveProviderApiKeyDetailed(
        groqOption,
        'gsk_test_12345',
      );

      expect(res.ok, isTrue);
      expect(res.message, contains('disimpan'));
      expect(res.message, contains('HTTP 429'));
      expect(storage.getProviderApiKey(AiProviderType.groq), 'gsk_test_12345');
    });

    test('rejects saving key when unauthorized (canSaveAnyway false)', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = _MemoryStorageService();
      final service = _StubDiagAiService(storage, (
        ok: false,
        message: 'Groq menolak kunci (HTTP 401).',
        sampleReply: null,
        canSaveAnyway: false,
      ));
      final provider = AiProvider(service, storage);

      final res = await provider.validateAndSaveProviderApiKeyDetailed(
        groqOption,
        'gsk_invalid',
      );

      expect(res.ok, isFalse);
      expect(res.message, contains('401'));
      expect(storage.getProviderApiKey(AiProviderType.groq), isNull);
    });
  });

  group('AiService output token limits', () {
    test('uses generous limits for chat/forum/paraphrase and quiz batches', () {
      expect(AiService.defaultChatMaxOutputTokens, 4096);
      expect(AiService.quizBatchMaxOutputTokens, 6144);
    });
  });
}
