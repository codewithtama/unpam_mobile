import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/ai_assistant/data/ai_service.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/paraphrase_model.dart';
import 'package:unpam_mobile/features/ai_assistant/presentation/providers/ai_provider.dart';
import 'package:unpam_mobile/features/ai_assistant/presentation/screens/ai_paraphrase_screen.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

class _FakeParaphraseAiService extends AiService {
  final bool shouldFail;

  _FakeParaphraseAiService(super.storage, {this.shouldFail = false});

  @override
  Future<ParaphraseResult> paraphraseAcademicText({
    required String text,
    required ParaphraseMode mode,
    bool includeCitationAdvice = false,
    String? courseName,
  }) async {
    if (shouldFail) {
      throw Exception('Groq: kunci AI belum aktif atau salah.');
    }
    return ParaphraseResult(
      originalText: text,
      paraphrasedText:
          'Perkembangan kecerdasan buatan berlangsung pesat dan banyak dimanfaatkan mahasiswa.',
      mode: mode,
      originalWordCount: ParaphraseResult.countWords(text),
      resultWordCount: 10,
      responseDurationMs: 520,
      providerLabel: 'Groq',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AiService.paraphraseAcademicText', () {
    test(
      'throws explicit error in strict mode when key missing instead of echoing original text',
      () async {
        SharedPreferences.setMockInitialValues({});
        final storage = await StorageService.getInstance();
        await storage.saveActiveAiModelId('groq');
        await storage.setAiAutoFailoverEnabled(false);
        final service = AiService(storage);

        expect(
          () => service.paraphraseAcademicText(
            text:
                'Kecerdasan buatan berkembang sangat pesat di kalangan mahasiswa.',
            mode: ParaphraseMode.academic,
          ),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('kunci AI belum diisi'),
            ),
          ),
        );
      },
    );
  });

  group('AiParaphraseScreen', () {
    testWidgets('shows error card with Atur / Tes AI when paraphrase fails', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.saveActiveAiModelId('groq');
      await storage.setAiAutoFailoverEnabled(true);
      final provider = AiProvider(
        _FakeParaphraseAiService(storage, shouldFail: true),
        storage,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<AiProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AiParaphraseScreen(
              initialText:
                  'Kecerdasan buatan berkembang sangat pesat di masa sekarang.',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Header menampilkan chip AI aktif
      expect(find.text('Groq'), findsOneWidget);

      await tester.ensureVisible(find.text('Mulai Parafrase Cerdas'));
      await tester.tap(find.text('Mulai Parafrase Cerdas'));
      await tester.pumpAndSettle();

      expect(find.text('Gagal Melakukan Parafrase'), findsOneWidget);
      expect(
        find.text('Groq: kunci AI belum aktif atau salah.'),
        findsOneWidget,
      );
      expect(find.text('Atur / Tes AI'), findsOneWidget);
    });

    testWidgets('shows result card with provider and response time in detik', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'ai_active_model_id': 'groq'});
      final storage = await StorageService.getInstance();
      final provider = AiProvider(
        _FakeParaphraseAiService(storage, shouldFail: false),
        storage,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<AiProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AiParaphraseScreen(
              initialText:
                  'Kecerdasan buatan berkembang sangat pesat di masa sekarang.',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Mulai Parafrase Cerdas'));
      await tester.tap(find.text('Mulai Parafrase Cerdas'));
      await tester.pumpAndSettle();

      expect(find.text('Hasil Parafrase'), findsOneWidget);
      expect(find.text('Groq • 0.5 dtk'), findsOneWidget);
    });
  });
}
