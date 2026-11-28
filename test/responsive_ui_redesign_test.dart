import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/core/widgets/responsive_layout.dart';
import 'package:unpam_mobile/features/ai_assistant/data/ai_service.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_model_config.dart';
import 'package:unpam_mobile/features/ai_assistant/presentation/providers/ai_provider.dart';
import 'package:unpam_mobile/features/ai_assistant/presentation/widgets/ai_model_config_sheet.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_interactive_models.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_module_model.dart';
import 'package:unpam_mobile/features/mentari/presentation/screens/mentari_quiz_recap_screen.dart';
import 'package:unpam_mobile/features/mentari/presentation/widgets/mentari_activity_tile.dart';
import 'package:unpam_mobile/features/portal/presentation/widgets/portal_bottom_nav.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

void main() {
  group('Responsive Design System & MAU UI Redesign', () {
    test('AppBreakpoints returns adaptive column counts by window width', () {
      expect(AppBreakpoints.quickMenuColumnsFor(390), 5);
      expect(AppBreakpoints.quickMenuColumnsFor(720), 6);
      expect(AppBreakpoints.quickMenuColumnsFor(1024), 8);

      expect(AppBreakpoints.cardListColumnsFor(390), 1);
      expect(AppBreakpoints.cardListColumnsFor(720), 2);
      expect(AppBreakpoints.cardListColumnsFor(1120), 3);
    });

    testWidgets('PortalBottomNav renders all 5 tabs cleanly with active callback',
        (tester) async {
      var selected = 0;
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: const SizedBox.expand(),
            bottomNavigationBar: StatefulBuilder(
              builder: (context, setState) => PortalBottomNav(
                currentIndex: selected,
                onDestinationSelected: (idx) => setState(() => selected = idx),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Jadwal'), findsOneWidget);
      expect(find.text('Presensi'), findsOneWidget);
      expect(find.text('E-Learning'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);

      await tester.tap(find.text('E-Learning'));
      await tester.pumpAndSettle();
      expect(selected, 3);
    });

    testWidgets(
      'MentariActivityTile renders Detail + Kerjakan for Quiz and triggers recap callback',
      (tester) async {
        var recapOpened = false;
        var primaryTapped = false;

        const quizMod = MentariModuleModel(
          id: 101,
          rawId: 'sub-quiz-101',
          name: 'Posttest',
          type: MentariModuleType.quiz,
          url: '',
        );
        const questDoneMod = MentariModuleModel(
          id: 102,
          rawId: 'sub-quest-102',
          name: 'Kuesioner Pertemuan 1',
          type: MentariModuleType.questionnaire,
          url: '',
          isCompleted: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Column(
                children: [
                  MentariActivityTile(
                    module: quizMod,
                    onTap: (_) => primaryTapped = true,
                    onOpenQuizRecap: (_) => recapOpened = true,
                  ),
                  const MentariActivityTile(module: questDoneMod),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Detail'), findsOneWidget);
        expect(find.text('Kerjakan'), findsOneWidget);
        expect(find.text('Sudah Diisi'), findsOneWidget);

        await tester.tap(find.text('Detail'));
        await tester.pumpAndSettle();
        expect(recapOpened, isTrue);

        await tester.tap(find.text('Kerjakan'));
        await tester.pumpAndSettle();
        expect(primaryTapped, isTrue);
      },
    );

    testWidgets(
      'MentariQuizRecapScreen switches Sudah/Belum tabs cleanly on mobile and tablet',
      (tester) async {
        final recap = MentariQuizRecapModel.fromJson({
          'kode_course': '20261-04SIFE001-22SIF0193',
          'kode_section': 'PERTEMUAN_18',
          'judul': 'Posttest',
          'quiz': {'grade': 100, 'end_at': '2026-11-24T04:01:00.000Z'},
          'data': [
            {
              'nim': '241011750005',
              'nama_mahasiswa': 'ALLYA ROHALI',
              'quiz': {
                'end_in_second': 78,
                'grade': 100,
                'end_at': '2026-11-24T04:01:18.000Z',
              },
            },
            {
              'nim': '241011750027',
              'nama_mahasiswa': 'AGUN SAIFUL FAJAR',
              'quiz': null,
            },
          ],
        });

        const quizMod = MentariModuleModel(
          id: 200,
          rawId: 'sub-200',
          name: 'Posttest',
          type: MentariModuleType.quiz,
          url: '',
        );

        for (final size in const [Size(390, 844), Size(1024, 768)]) {
          await tester.binding.setSurfaceSize(size);
          await tester.pumpWidget(
            MaterialApp(
              theme: size.width >= 900 ? AppTheme.darkTheme : AppTheme.lightTheme,
              home: MentariQuizRecapScreen(
                key: ValueKey(size),
                module: quizMod,
                courseTitle: 'MOBILE PROGRAMMING',
                sectionTitle: 'Pertemuan 18',
                kodeSection: 'PERTEMUAN_18',
                initialRecap: recap,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Rekapitulasi Kuis'), findsOneWidget);
          expect(find.text('50% selesai'), findsOneWidget);
          expect(find.text('Sudah (1)'), findsOneWidget);
          expect(find.text('Belum (1)'), findsOneWidget);
          expect(find.text('ALLYA ROHALI'), findsOneWidget);
          expect(find.text('1 mnt 18 dtk'), findsOneWidget);

          await tester.tap(find.text('Belum (1)'));
          await tester.pumpAndSettle();

          expect(find.text('AGUN SAIFUL FAJAR'), findsOneWidget);
          expect(find.text('Belum'), findsOneWidget);
        }
        await tester.binding.setSurfaceSize(null);
      },
    );

    testWidgets(
      'AiModelConfigSheet stays completely above soft keyboard and counts multi-line keys',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final storage = await StorageService.getInstance();
        await storage.resetAll();
        final aiProv = AiProvider(AiService(storage), storage);
        final geminiOpt = AiModelOption.getById('gemini');

        const screenHeight = 844.0;
        const keyboardHeight = 340.0;
        await tester.binding.setSurfaceSize(const Size(390, screenHeight));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final isDark in const [false, true]) {
          await tester.pumpWidget(
            ChangeNotifierProvider<AiProvider>.value(
              value: aiProv,
              child: MaterialApp(
                theme: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
                home: MediaQuery(
                  data: const MediaQueryData(
                    size: Size(390, screenHeight),
                    viewInsets: EdgeInsets.only(bottom: keyboardHeight),
                  ),
                  child: Scaffold(
                    body: Align(
                      alignment: Alignment.bottomCenter,
                      child: AiModelConfigSheet(
                        key: ValueKey('sheet_$isDark'),
                        initialEditingOption: geminiOpt,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final fieldFinder = find.byKey(const Key('ai_api_key_textfield'));
          final saveBtnFinder = find.text('Simpan & Aktifkan');
          expect(fieldFinder, findsOneWidget);
          expect(saveBtnFinder, findsOneWidget);

          final fieldRect = tester.getRect(fieldFinder);
          final saveRect = tester.getRect(saveBtnFinder);
          const keyboardTopY = screenHeight - keyboardHeight;

          // Kotak input cukup lega (>= 96dp untuk 4 baris) & tidak tertutup keyboard
          expect(fieldRect.height, greaterThanOrEqualTo(96));
          expect(fieldRect.bottom, lessThanOrEqualTo(keyboardTopY));
          expect(saveRect.bottom, lessThanOrEqualTo(keyboardTopY));

          // Tes input multi-baris 2 kunci API
          await tester.enterText(
            fieldFinder,
            'AIzaSyKeyPertama12345\nAIzaSyKeyKedua67890',
          );
          await tester.pumpAndSettle();
          expect(find.text('2 kunci • rotasi aktif'), findsOneWidget);
        }
      },
    );
  });
}
