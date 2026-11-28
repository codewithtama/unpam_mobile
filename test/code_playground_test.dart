import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/features/dev_tools/data/code_runner_service.dart';
import 'package:unpam_mobile/features/dev_tools/data/code_snippet_repository.dart';
import 'package:unpam_mobile/features/dev_tools/domain/models/code_playground_model.dart';
import 'package:unpam_mobile/features/dev_tools/presentation/widgets/code_syntax_controller.dart';

void main() {
  group('Code Playground Ultra & Judge0 CE Tests', () {
    test('All 15 language presets, extension detector, and 4 editor themes are valid', () {
      expect(PlaygroundLanguage.presets.length, 15);
      for (final lang in PlaygroundLanguage.presets) {
        if (lang.isWebPreview) {
          expect(lang.id, 'html');
        } else {
          expect(lang.judge0Id, greaterThan(0));
        }
        expect(lang.fileName, isNotEmpty);
        expect(lang.starterCode.trim(), isNotEmpty);
      }
      expect(PlaygroundLanguage.byId('typescript').judge0Id, 101);
      expect(PlaygroundLanguage.byId('go').judge0Id, 107);
      expect(PlaygroundLanguage.byId('rust').judge0Id, 108);
      expect(PlaygroundLanguage.byId('kotlin').judge0Id, 111);
      expect(PlaygroundLanguage.byId('csharp').judge0Id, 51);
      expect(PlaygroundLanguage.byId('bash').judge0Id, 46);
      expect(PlaygroundLanguage.fromFileName('app.rs')?.id, 'rust');
      expect(PlaygroundLanguage.fromFileName('index.ts')?.id, 'typescript');
      expect(PlaygroundLanguage.fromFileName('page.html')?.id, 'html');
      expect(EditorThemePreset.all.length, 4);
      expect(EditorThemePreset.byId('dracula').name, 'Dracula');
    });

    test('CodeFormatterUtils.autoIndent formats brace languages cleanly', () {
      const messy = 'int main() {\nint x = 1;\nif (x > 0) {\nreturn x;\n}\n}';
      final formatted = CodeFormatterUtils.autoIndent(messy, languageId: 'cpp');
      expect(formatted, contains('    int x = 1;'));
      expect(formatted, contains('        return x;'));
    });

    test('SqlTableParser parses SQLite pipe-delimited output into columns and rows', () {
      const raw = 'nim|nama|ipk\n241011750041|Budi|3.78\n241011750042|Siti|3.85\n';
      final table = SqlTableParser.tryParse(raw);
      expect(table, isNotNull);
      expect(table!.columns, ['nim', 'nama', 'ipk']);
      expect(table.rows.length, 2);
      expect(table.rows.first[1], 'Budi');
      expect(SqlTableParser.tryParse('Halo dunia'), isNull);
    });

    test('CodeSnippetRepository saves, lists, and deletes snippets', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = CodeSnippetRepository(prefs);

      expect(repo.loadAll(), isEmpty);
      final saved = await repo.save(
        title: 'Tugas_Sorting.cpp',
        languageId: 'cpp',
        code: 'int main() { return 0; }',
      );
      expect(repo.loadAll().length, 1);
      expect(repo.loadAll().first.title, 'Tugas_Sorting.cpp');

      await repo.delete(saved.id);
      expect(repo.loadAll(), isEmpty);
    });

    testWidgets('CodeSyntaxTextController highlights syntax with Dracula theme and Undo/Redo', (tester) async {
      final ctrl = CodeSyntaxTextController(
        text: 'fn main() {\n    // rust\n    let x = 42;\n}',
        languageId: 'rust',
        themePreset: EditorThemePreset.dracula,
      );
      ctrl.recordSnapshot('println!("baru");');
      ctrl.text = 'println!("baru");';
      expect(ctrl.canUndo, isTrue);
      expect(ctrl.undo(), isTrue);
      expect(ctrl.text, contains('fn main'));
      expect(ctrl.canRedo, isTrue);
      expect(ctrl.redo(), isTrue);

      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: TextField(controller: ctrl))),
      );
      expect(tester.takeException(), isNull);
      ctrl.dispose();
    });

    test('Parses Judge0 CE success and runtime error responses', () {
      final ok = CodeExecutionResult.fromJudge0Json(const {
        'stdout': 'Halo UNPAM 5\n',
        'stderr': null,
        'compile_output': null,
        'time': '0.011',
        'memory': 3300,
        'status': {'id': 3, 'description': 'Accepted'},
      });
      expect(ok.isSuccess, isTrue);
      expect(ok.hasError, isFalse);
      expect(ok.combinedOutput, 'Halo UNPAM 5');
      expect(ok.formattedMetrics, contains('11 ms'));

      final err = CodeExecutionResult.fromJudge0Json(const {
        'stdout': '',
        'stderr': 'NameError: name "x" is not defined',
        'compile_output': null,
        'status': {'id': 11, 'description': 'Runtime Error (NZEC)'},
      });
      expect(err.isSuccess, isFalse);
      expect(err.hasError, isTrue);
      expect(err.combinedOutput, contains('NameError'));
    });

    test('CodeRunnerService.execute sends expected Judge0 payload', () async {
      Map<String, dynamic>? capturedData;
      final dio = Dio(BaseOptions(baseUrl: 'https://ce.judge0.com'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            capturedData = Map<String, dynamic>.from(options.data as Map);
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'stdout': '42\n',
                  'stderr': null,
                  'compile_output': null,
                  'time': '0.015',
                  'memory': 2048,
                  'status': {'id': 3, 'description': 'Accepted'},
                },
              ),
            );
          },
        ),
      );

      final service = CodeRunnerService(dio: dio);
      final res = await service.execute(
        language: PlaygroundLanguage.byId('go'),
        sourceCode: 'package main',
        stdin: '10',
      );

      expect(res.isSuccess, isTrue);
      expect(res.combinedOutput, '42');
      expect(capturedData?['language_id'], 107);
    });
  });
}
