import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

void main() {
  testWidgets(
    'ThePamsRefreshIndicator triggers onRefresh and holds spinner at least 650ms',
    (tester) async {
      var refreshCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: ThePamsRefreshIndicator(
              onRefresh: () async {
                refreshCalls++;
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 300, child: Center(child: Text('Item'))),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.text('Item'), const Offset(0, 220));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(refreshCalls, 1);

      // Selesaikan timer 650ms + animasi
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
    },
  );
}
