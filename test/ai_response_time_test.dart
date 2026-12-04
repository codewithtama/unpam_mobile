import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/ai_assistant/data/ai_service.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_message_model.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/paraphrase_model.dart';
import 'package:unpam_mobile/features/ai_assistant/presentation/providers/ai_provider.dart';
import 'package:unpam_mobile/features/ai_assistant/presentation/screens/ai_assistant_screen.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

class _FakeFastAiService extends AiService {
  _FakeFastAiService(super.storage);

  @override
  Future<AiMessage> askAssistant({
    required String prompt,
    String? courseName,
    List<String>? availableCourses,
    dynamic imageBytes,
    String? mimeType,
  }) async {
    return AiMessage(
      id: 'fake_reply_1',
      content: 'Jawaban cepat dari Groq LPU.',
      isUser: false,
      timestamp: DateTime.now(),
      responseDurationMs: 420,
      providerLabel: 'Groq',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AiMessage.formatResponseSeconds', () {
    test('formats milliseconds into detik strings', () {
      expect(AiMessage.formatResponseSeconds(null), isNull);
      expect(AiMessage.formatResponseSeconds(-10), isNull);
      expect(AiMessage.formatResponseSeconds(0), '0.00 dtk');
      expect(AiMessage.formatResponseSeconds(46), '0.05 dtk');
      expect(AiMessage.formatResponseSeconds(420), '0.4 dtk');
      expect(AiMessage.formatResponseSeconds(1250), '1.3 dtk');
    });

    test('AiMessage.copyWith and ParaphraseResult.copyWith preserve metadata', () {
      final msg = AiMessage(
        id: '1',
        content: 'Halo',
        isUser: false,
        timestamp: DateTime(2026),
      ).copyWith(responseDurationMs: 650, providerLabel: 'Groq');

      expect(msg.responseDurationMs, 650);
      expect(msg.providerLabel, 'Groq');

      const para = ParaphraseResult(
        originalText: 'Asli',
        paraphrasedText: 'Hasil',
        mode: ParaphraseMode.academic,
        originalWordCount: 1,
        resultWordCount: 1,
      );
      final updatedPara = para.copyWith(
        responseDurationMs: 890,
        providerLabel: 'Gemini',
      );
      expect(updatedPara.responseDurationMs, 890);
      expect(updatedPara.providerLabel, 'Gemini');
    });
  });

  group('AiAssistantScreen response time badge', () {
    testWidgets('displays provider label and response time in detik', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      final fakeService = _FakeFastAiService(storage);
      final aiProvider = AiProvider(fakeService, storage);

      await tester.pumpWidget(
        ChangeNotifierProvider<AiProvider>.value(
          value: aiProvider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AiAssistantScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Header sederhana & tidak ada bar bertumpuk/quick-chip hiasan
      expect(find.text('The PAMs AI'), findsWidgets);
      expect(find.textContaining('**'), findsNothing);
      expect(find.text('Buat Kuis Latihan'), findsNothing);

      await aiProvider.sendMessage('Tes kecepatan Groq');
      await tester.pumpAndSettle();

      expect(find.text('Jawaban cepat dari Groq LPU.'), findsOneWidget);
      expect(find.text('Groq • 0.4 dtk'), findsOneWidget);
    });
  });

  group('AiService unsolicited quiz guard', () {
    test('isQuizGenerationRequest only triggers on explicit quiz requests', () {
      expect(AiService.isQuizGenerationRequest('halo'), isFalse);
      expect(AiService.isQuizGenerationRequest('jelaskan apa itu OOP'), isFalse);
      expect(
        AiService.isQuizGenerationRequest('buatkan kuis latihan basis data'),
        isTrue,
      );
      expect(
        AiService.isQuizGenerationRequest('minta latihan soal algoritma'),
        isTrue,
      );
    });

    test('strips json_quiz block when allowQuizCards is false', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      final service = AiService(storage);

      const rawWithQuiz = '''
Halo! Ada yang bisa saya bantu?
```json_quiz
[{"question": "1+1?", "options": ["A. 1", "B. 2"], "correctIndex": 1, "explanation": "2"}]
```
''';

      final blocked = service.parseQuizAndBuildMessageForTest(
        rawWithQuiz,
        null,
        allowQuizCards: false,
      );
      expect(blocked.type, AiMessageType.text);
      expect(blocked.quizItems, isNull);
      expect(blocked.content, 'Halo! Ada yang bisa saya bantu?');

      final allowed = service.parseQuizAndBuildMessageForTest(
        rawWithQuiz,
        null,
        allowQuizCards: true,
      );
      expect(allowed.type, AiMessageType.quiz);
      expect(allowed.quizItems, hasLength(1));
    });
  });
}
