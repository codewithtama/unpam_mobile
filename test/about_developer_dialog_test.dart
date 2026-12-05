import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/features/academic/presentation/screens/academic_hub_screen.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

void main() {
  testWidgets(
    'AboutDeveloperDialog displays developer name, email, and close action',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const AboutDeveloperDialog(),
                  ),
                  child: const Text('Buka Tentang'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Buka Tentang'));
      await tester.pumpAndSettle();

      expect(find.text('Tentang The PAMs Mobile'), findsOneWidget);
      expect(find.text('codewithtama'), findsOneWidget);
      expect(find.text('tamavons12@gmail.com'), findsOneWidget);
      expect(find.text('Kirim Masukan'), findsOneWidget);

      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();
      expect(find.text('Tentang The PAMs Mobile'), findsNothing);
    },
  );
}
