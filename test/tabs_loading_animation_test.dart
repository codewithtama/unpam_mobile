import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
import 'package:unpam_mobile/features/academic/presentation/screens/academic_hub_screen.dart';
import 'package:unpam_mobile/features/academic/presentation/screens/attendance_screen.dart';
import 'package:unpam_mobile/features/academic/presentation/widgets/gpa_chart_card.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('4-tab loading animations (Paket A)', () {
    testWidgets(
      'All tab loading skeletons render without overflow on compact 320px width',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    SizedBox(height: 380, child: AttendanceLoadingSkeleton()),
                    SizedBox(height: 16),
                    AttendanceMeetingsSkeleton(),
                    SizedBox(height: 16),
                    ProfileIdentitySkeleton(),
                    SizedBox(height: 16),
                    GpaChartLoadingSkeleton(),
                  ],
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 150));

        expect(find.byType(ThePamsShimmer), findsWidgets);
        expect(
          find.text('Memuat ringkasan & daftar presensi semester ini...'),
          findsOneWidget,
        );
        expect(find.text('Memuat rincian pertemuan...'), findsOneWidget);
        expect(find.text('Memuat grafik IPK & IPS...'), findsOneWidget);
      },
    );

    testWidgets(
      'GpaChartCard shows GpaChartLoadingSkeleton when isLoading is true and grades is null',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: GpaChartCard(
                grades: null,
                isLoading: true,
                onRefresh: () {},
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(GpaChartLoadingSkeleton), findsOneWidget);
        expect(find.text('Memuat grafik IPK & IPS...'), findsOneWidget);
      },
    );
  });
}
