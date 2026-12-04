import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/features/ai_assistant/presentation/widgets/ai_message_content_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AiMessageContentView.parseSegments', () {
    test('splits prose and fenced code block with language', () {
      const sample = '''
Berikut contoh fungsi faktorial:

```python
def faktorial(n):
    return 1 if n <= 1 else n * faktorial(n - 1)
```

Semoga membantu!
''';
      final segments = AiMessageContentView.parseSegments(sample);
      expect(segments, hasLength(3));
      expect(segments[0].isCodeBlock, isFalse);
      expect(segments[0].text, 'Berikut contoh fungsi faktorial:');
      expect(segments[1].isCodeBlock, isTrue);
      expect(segments[1].language, 'python');
      expect(segments[1].text, contains('def faktorial(n):'));
      expect(segments[2].isCodeBlock, isFalse);
      expect(segments[2].text, 'Semoga membantu!');
    });

    test('handles unclosed trailing fenced block gracefully', () {
      const sample = 'Kode:\n```dart\nvoid main() => print("hi");';
      final segments = AiMessageContentView.parseSegments(sample);
      expect(segments, hasLength(2));
      expect(segments[1].isCodeBlock, isTrue);
      expect(segments[1].language, 'dart');
    });
  });

  group('AiMessageContentView widget', () {
    testWidgets('renders dark IDE card and copies code on Salin tap', (
      tester,
    ) async {
      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: AiMessageContentView(
                content: 'Ini script Python:\n```python\nprint("UNPAM")\n```',
                baseTextStyle: TextStyle(fontSize: 13.5, color: Colors.black),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('python'), findsOneWidget);
      expect(find.text('Salin'), findsOneWidget);

      final darkContainer = tester.widgetList<Container>(find.byType(Container)).where(
        (c) {
          final dec = c.decoration;
          return dec is BoxDecoration && dec.color == const Color(0xFF0F172A);
        },
      );
      expect(darkContainer, isNotEmpty);

      await tester.tap(find.text('Salin'));
      await tester.pumpAndSettle(const Duration(seconds: 3));
      expect(copiedText, 'print("UNPAM")');
    });

    testWidgets('does not render IDE dark card for normal prose', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AiMessageContentView(
              content: 'Ini hanya penjelasan **teori** biasa tanpa kode.',
              baseTextStyle: TextStyle(fontSize: 13.5, color: Colors.black),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Salin'), findsNothing);
    });
  });
}
