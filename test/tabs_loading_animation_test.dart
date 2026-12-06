import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
import 'package:unpam_mobile/features/academic/presentation/screens/academic_hub_screen.dart';
import 'package:unpam_mobile/features/academic/presentation/screens/attendance_screen.dart';
import 'package:unpam_mobile/features/academic/presentation/widgets/gpa_chart_card.dart';
import 'package:unpam_mobile/features/mentari/data/mentari_service.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_course_model.dart';
import 'package:unpam_mobile/features/mentari/presentation/providers/mentari_provider.dart';
import 'package:unpam_mobile/features/mentari/presentation/screens/mentari_home_screen.dart';
import 'package:unpam_mobile/features/mentari/presentation/widgets/mentari_course_card.dart';
import 'package:unpam_mobile/features/schedule/presentation/screens/schedule_screen.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

class _CompleterMentariService extends MentariService {
  _CompleterMentariService(super.storage);

  final Completer<List<MentariCourseModel>> coursesCompleter =
      Completer<List<MentariCourseModel>>();

  @override
  Future<List<MentariCourseModel>> fetchEnrolledCourses({
    bool forceRefresh = false,
  }) {
    return coursesCompleter.future;
  }
}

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
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: const [
                    SizedBox(height: 380, child: ScheduleLoadingSkeleton()),
                    SizedBox(height: 16),
                    SizedBox(height: 380, child: AttendanceLoadingSkeleton()),
                    SizedBox(height: 16),
                    AttendanceMeetingsSkeleton(),
                    SizedBox(height: 16),
                    MentariClassroomSkeleton(),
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
          find.text('Memuat jadwal kuliah & tenggat aktif...'),
          findsOneWidget,
        );
        expect(
          find.text('Memuat ringkasan & daftar presensi semester ini...'),
          findsOneWidget,
        );
        expect(find.text('Memuat rincian pertemuan...'), findsOneWidget);
        expect(
          find.text('Memuat ruang kelas E-Learning Mentari...'),
          findsOneWidget,
        );
        expect(find.text('Memuat grafik IPK & IPS...'), findsOneWidget);
      },
    );

    testWidgets(
      'MentariHomeScreen shows MentariClassroomSkeleton while fetching and transitions to MentariCourseCard',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final storage = await StorageService.getInstance();
        await storage.resetAll();

        final mentariService = _CompleterMentariService(storage);
        final mentariProvider = MentariProvider(mentariService, storage);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<StorageService>.value(value: storage),
              ChangeNotifierProvider.value(value: mentariProvider),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const Scaffold(body: MentariHomeScreen()),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(MentariClassroomSkeleton), findsOneWidget);
        expect(
          find.text('Memuat ruang kelas E-Learning Mentari...'),
          findsOneWidget,
        );

        mentariService.coursesCompleter.complete([
          const MentariCourseModel(
            id: 301,
            fullName: 'SISTEM OPERASI',
            shortName: 'SO301',
            courseCode: 'SO301',
          ),
        ]);

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.byType(MentariClassroomSkeleton), findsNothing);
        expect(find.byType(MentariCourseCard), findsOneWidget);
        expect(find.text('SISTEM OPERASI'), findsOneWidget);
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
