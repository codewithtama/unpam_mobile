import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/features/academic/presentation/widgets/login_tutorial_sheet.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

void main() {
  testWidgets(
    'LoginTutorialDialog displays 3 mandatory login steps and saves preference',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showLoginTutorialDialog(
                    context,
                    prefs: prefs,
                  ),
                  child: const Text('Buka Tutorial'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Buka Tutorial'));
      await tester.pumpAndSettle();

      expect(find.text('Panduan Sinkronisasi Login'), findsOneWidget);
      expect(find.text('Login Satu UNPAM'), findsOneWidget);
      expect(find.text('Klik / Buka My UNPAM'), findsOneWidget);
      expect(find.text('Klik / Buka Mentari'), findsOneWidget);

      await tester.ensureVisible(find.text('Jangan tampilkan otomatis lagi'));
      await tester.tap(find.text('Jangan tampilkan otomatis lagi'));
      await tester.pump();

      await tester.ensureVisible(find.text('Mengerti, Mulai Login'));
      await tester.tap(find.text('Mengerti, Mulai Login'));
      await tester.pumpAndSettle();

      expect(find.text('Panduan Sinkronisasi Login'), findsNothing);
      expect(prefs.getBool(hideLoginTutorialPrefKey), isTrue);
    },
  );
}
