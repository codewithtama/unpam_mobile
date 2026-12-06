import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/providers/theme_provider.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
import 'package:unpam_mobile/features/academic/data/academic_portal_service.dart';
import 'package:unpam_mobile/features/academic/data/my_unpam_session.dart';
import 'package:unpam_mobile/features/academic/presentation/providers/academic_portal_provider.dart';
import 'package:unpam_mobile/features/home/presentation/screens/home_dashboard_screen.dart';
import 'package:unpam_mobile/features/mentari/data/mentari_service.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_course_model.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_module_model.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_section_model.dart';
import 'package:unpam_mobile/features/mentari/presentation/providers/mentari_provider.dart';
import 'package:unpam_mobile/features/schedule/data/schedule_service.dart';
import 'package:unpam_mobile/features/schedule/presentation/providers/schedule_provider.dart';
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

  group('Home loading animations (Paket A)', () {
    testWidgets(
      'HomeHeroLoadingSkeleton & HomeCourseListSkeleton render shimmer and status without overflow on compact 320px width',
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
                    HomeHeroLoadingSkeleton(),
                    SizedBox(height: 16),
                    HomeCourseListSkeleton(
                      statusMessage: 'Memuat daftar mata kuliah Mentari...',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 150));

        expect(find.byType(ThePamsShimmer), findsNWidgets(2));
        expect(find.byType(ThePamsMiniLoader), findsNWidgets(2));
        expect(
          find.text('Menghubungkan & memuat ringkasan Mentari...'),
          findsOneWidget,
        );
        expect(
          find.text('Memuat daftar mata kuliah Mentari...'),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.refresh_rounded), findsNothing);
      },
    );

    testWidgets(
      'HomeDashboardScreen shows animated skeletons while fetching courses and transitions to course cards',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final storage = await StorageService.getInstance();
        await storage.resetAll();
        await storage.saveMentariToken('header.payload.sig');

        final mentariService = _CompleterMentariService(storage);
        final mentariProvider = MentariProvider(mentariService, storage);
        final session = MyUnpamSession(storage);
        final academicService = AcademicPortalService(session, storage);
        final scheduleService = ScheduleService(storage.rawPreferences);

        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<StorageService>.value(value: storage),
              ChangeNotifierProvider(create: (_) => ThemeProvider(storage)),
              ChangeNotifierProvider.value(value: session),
              ChangeNotifierProvider(
                create: (_) => AcademicPortalProvider(academicService),
              ),
              ChangeNotifierProvider.value(value: mentariProvider),
              ChangeNotifierProvider(
                create: (_) => ScheduleProvider(
                  scheduleService,
                  storage.rawPreferences,
                ),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: HomeDashboardScreen(
                  onSwitchTab: (_) {},
                  onCheckUpdate: () {},
                  onOpenAiTools: () {},
                ),
              ),
            ),
          ),
        );

        // Tunggu _bootstrapData() (650ms) memicu fetchCourses(forceRefresh: true)
        await tester.pump(const Duration(milliseconds: 700));

        expect(find.byType(HomeHeroLoadingSkeleton), findsOneWidget);
        expect(find.byType(HomeCourseListSkeleton), findsOneWidget);
        expect(
          find.text('Memuat daftar mata kuliah Mentari...'),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.refresh_rounded), findsNothing);

        const loadedCourse = MentariCourseModel(
          id: 201,
          fullName: 'KECERDASAN BUATAN',
          shortName: 'KB201',
          courseCode: 'KB201',
          sections: [
            MentariSectionModel(
              id: 1,
              name: 'Pertemuan 1',
              sectionNumber: 1,
              summary: '',
              modules: [
                MentariModuleModel(
                  id: 7001,
                  rawId: 'forum-open-201',
                  name: 'Forum Diskusi 1',
                  type: MentariModuleType.forum,
                  kodeTemplate: 'FORUM_DISKUSI',
                ),
              ],
            ),
          ],
        );

        mentariProvider.markForumTopicVerifiedForTest(
          'forum-open-201',
          hasTopic: true,
        );
        mentariService.coursesCompleter.complete([loadedCourse]);

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.byType(HomeHeroLoadingSkeleton), findsNothing);
        expect(find.byType(HomeCourseListSkeleton), findsNothing);
        expect(find.text('KECERDASAN BUATAN'), findsOneWidget);
        expect(find.byIcon(Icons.refresh_rounded), findsNothing);
      },
    );
  });
}
