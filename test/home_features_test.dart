import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/constants/mentari_scripts.dart';
import 'package:unpam_mobile/core/constants/my_unpam_scripts.dart';
import 'package:unpam_mobile/core/network/cloudflare_clearance_modal.dart';
import 'package:unpam_mobile/core/providers/theme_provider.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
import 'package:unpam_mobile/features/academic/data/academic_portal_service.dart';
import 'package:unpam_mobile/features/academic/data/my_unpam_session.dart';
import 'package:unpam_mobile/features/academic/domain/models/academic_grades_model.dart';
import 'package:unpam_mobile/features/academic/presentation/providers/academic_portal_provider.dart';
import 'package:unpam_mobile/features/academic/presentation/widgets/gpa_chart_card.dart';
import 'package:unpam_mobile/features/academic/presentation/widgets/sso_auth_modal.dart';
import 'package:unpam_mobile/features/ai_assistant/data/ai_service.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_model_config.dart';
import 'package:unpam_mobile/features/ai_assistant/presentation/providers/ai_provider.dart';
import 'package:unpam_mobile/features/ai_assistant/presentation/widgets/ai_model_config_sheet.dart';
import 'package:unpam_mobile/features/home/presentation/screens/home_dashboard_screen.dart';
import 'package:unpam_mobile/features/mentari/data/code_screenshot_renderer.dart';
import 'package:unpam_mobile/features/mentari/data/mentari_service.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_course_model.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_interactive_models.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_module_model.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_section_model.dart';
import 'package:unpam_mobile/features/mentari/presentation/providers/mentari_provider.dart';
import 'package:unpam_mobile/features/mentari/presentation/screens/mentari_native_forum_screen.dart';
import 'package:unpam_mobile/features/mentari/presentation/screens/mentari_native_quiz_screen.dart';
import 'package:unpam_mobile/features/schedule/data/schedule_service.dart';
import 'package:unpam_mobile/features/schedule/presentation/providers/schedule_provider.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ThemeProvider', () {
    test('defaults to light mode and persists toggle to dark mode', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      final provider = ThemeProvider(storage);

      expect(provider.themeMode, ThemeMode.light);
      expect(provider.isDarkMode, isFalse);

      await provider.toggleTheme();
      expect(provider.themeMode, ThemeMode.dark);
      expect(provider.isDarkMode, isTrue);

      final reloaded = ThemeProvider(storage);
      expect(reloaded.themeMode, ThemeMode.dark);
    });
  });

  group('Real Mentari API JSON Parsers', () {
    test('parses real /api/quiz/soal question & options accurately', () {
      final raw = {
        'id': '9f0c06bf-74d6-4513-a57f-41be5fe5e068',
        'jenis_soal': 'MULTIPLE_CHOICE',
        'page': 1,
        'sort': 1,
        'deskripsi': '<p>Apa yang dimaksud dengan Data Mining?</p>',
        'id_jawaban': 'b0e7176b-173d-411b-8583-d2a49f09e0d9',
        'list_jawaban': [
          {
            'id': '6685e716-ea25-408a-af2a-20dc3e20a22b',
            'jawaban': '<p>Cara menampilkan grafik</p>',
            'sort': 2,
          },
          {
            'id': 'b0e7176b-173d-411b-8583-d2a49f09e0d9',
            'jawaban': '<p>Teknik menggali pola dalam data</p>',
            'sort': 1,
          },
        ],
      };

      final q = MentariQuizQuestionModel.fromJson(raw, index: 0);
      expect(q.id, '9f0c06bf-74d6-4513-a57f-41be5fe5e068');
      expect(q.questionText, 'Apa yang dimaksud dengan Data Mining?');
      expect(q.selectedOptionId, 'b0e7176b-173d-411b-8583-d2a49f09e0d9');
      expect(q.options.length, 2);
      expect(q.options.first.label, 'A');
      expect(q.options.first.text, 'Teknik menggali pola dalam data');
      expect(q.options[1].label, 'B');
    });

    test('parses real /api/forum/reply student post accurately', () {
      final raw = {
        'id': 'e9000257-4eaf-42ab-bdf9-6d43f330a8c6',
        'nim': '241011750022',
        'konten': '<p>Clustering untuk pengelompokan tanpa label.</p>',
        'createdAt': '2026-11-23T01:00:00.000Z',
        'files': [],
        'mahasiswa': {'nim': '241011750022', 'nama_mahasiswa': 'BUDI SANTOSO'},
      };

      final post = MentariForumPostModel.fromJson(raw);
      expect(post.authorName, 'BUDI SANTOSO');
      expect(post.authorNim, '241011750022');
      expect(post.content, 'Clustering untuk pengelompokan tanpa label.');
      expect(post.isLecturer, isFalse);
    });

    test('parses real /api/user-course metadata and preserves fields across JSON round-trip', () {
      final rawCourse = {
        'id': 'ffa1168d-5a44-4033-8cbc-5d3b4b37b548',
        'kode_course': '20261-04SIFE001-22SIF0173',
        'coursename': '[3] JARINGAN KOMPUTER # 04SIFE001 (Sabtu) [E-1]',
        'shortname': '57201-22SIF0173-04SIFE001-20261-1',
        'id_mata_kuliah': '22SIF0173',
        'id_prodi': '57201',
        'id_semester_registrasi': '20261',
        'id_periode': '1',
        'id_kelas': '04SIFE001',
        'id_shift': 'E',
        'id_hari_waktu_kuliah': '6',
        'nama_hari': 'Sabtu',
        'nama_mata_kuliah': 'JARINGAN KOMPUTER',
        'sks': 3,
        'nama_dosen': 'GUSMAYENI S.Kom., M.Kom.',
      };

      final course = MentariCourseModel.fromJson(rawCourse);
      expect(course.rawUuid, 'ffa1168d-5a44-4033-8cbc-5d3b4b37b548');
      expect(course.courseCode, '20261-04SIFE001-22SIF0173');
      expect(course.kodeMataKuliah, '22SIF0173');
      expect(course.namaMataKuliah, 'JARINGAN KOMPUTER');
      expect(course.idKelas, '04SIFE001');
      expect(course.namaHari, 'Sabtu');
      expect(course.namaDosen, 'GUSMAYENI S.Kom., M.Kom.');
      expect(course.sks, 3);
      expect(course.idSemesterRegistrasi, '20261');
      expect(course.cleanTitle, 'JARINGAN KOMPUTER');
      expect(course.cleanCode, '04SIFE001');

      final roundTrip = MentariCourseModel.fromJson(course.toJson());
      expect(roundTrip.namaDosen, 'GUSMAYENI S.Kom., M.Kom.');
      expect(roundTrip.sks, 3);
      expect(roundTrip.idKelas, '04SIFE001');
      expect(roundTrip.namaHari, 'Sabtu');
    });

    test('parses RPS as downloadable resource and resolves raw Sakura UUID on UTS/UAS assignment', () {
      final rawRps = {
        'id': '237e4c6e-59ba-44c7-9e38-2f0c4dcba964',
        'tipe': 'LINK',
        'kode_template': 'RPS',
        'sort': 1,
        'judul': 'RPS',
        'link': 'https://sakura.unpam.ac.id/api/file/48ddd40b-7183-4f99-9f86-c5400b3002dc',
        'file': null,
        'completion': false,
        'haveAction': false,
      };

      final rps = MentariModuleModel.fromJson(rawRps);
      expect(rps.type, MentariModuleType.resource);
      expect(
        rps.fileUrl,
        'https://sakura.unpam.ac.id/api/file/48ddd40b-7183-4f99-9f86-c5400b3002dc',
      );
      expect(rps.isDownloadable, isTrue);

      final rawUts = {
        'id': '8d54caae-7430-4493-935f-6aac665122fc',
        'tipe': 'ASSIGNMENT',
        'kode_template': null,
        'sort': 1,
        'judul': 'UTS',
        'konten': '<p>Kerjakan soal UTS berikut.</p>',
        'file': 'b44879d3-8d3c-4b4a-bd86-a4b7a8e96ff8',
        'completion': true,
        'haveAction': false,
      };

      final uts = MentariModuleModel.fromJson(rawUts);
      expect(uts.type, MentariModuleType.assign);
      expect(
        uts.fileUrl,
        'https://sakura.unpam.ac.id/api/file/b44879d3-8d3c-4b4a-bd86-a4b7a8e96ff8',
      );
      expect(uts.isCompleted, isTrue);
    });

    test('parses PERTEMUAN_3 sectionNumber, topicTitle, and isElearningCompleted from HAR', () {
      final rawSection = {
        'kode_section': 'PERTEMUAN_3',
        'sort': 4,
        'nama_section': 'Pertemuan 3',
        'nama_pertemuan': 'PERANGKAT JARINGAN',
        'sub_section': [
          {
            'id': 'a1',
            'tipe': 'QUIZ',
            'kode_template': 'PRE_TEST',
            'judul': 'Pretest',
            'completion': true,
          },
          {
            'id': 'a2',
            'tipe': 'QUIZ',
            'kode_template': 'POST_TEST',
            'judul': 'Posttest',
            'completion': true,
          },
          {
            'id': 'a3',
            'tipe': 'QUESIONER',
            'kode_template': 'KUESIONER',
            'judul': 'Kuesioner',
            'completion': true,
          },
        ],
      };

      final sec = MentariSectionModel.fromJson(rawSection);
      expect(sec.sectionNumber, 3);
      expect(sec.name, 'Pertemuan 3');
      expect(sec.topicTitle, 'PERANGKAT JARINGAN');
      expect(sec.isElearningCompleted, isTrue);
    });
  });

  group('SSO & Mentari Authentication Scripts and Session Cross-Seeding', () {
    test('MentariScripts and MyUnpamScripts extract JWT from access JSON and handle MUI selectors', () {
      expect(MentariScripts.extractStoredJwtJs, contains("'access'"));
      expect(MentariScripts.extractStoredJwtJs, contains('Array.isArray(parsed)'));
      expect(MyUnpamScripts.extractStoredJwtJs, contains("'access_token'"));
      expect(MyUnpamScripts.extractStoredJwtJs, contains("'access'"));

      final mentariFill = MentariScripts.fillLogin('241011750041', 'TestPass#1');
      expect(mentariFill, contains('241011750041'));
      expect(mentariFill, contains('__reactProps'));
      expect(mentariFill, contains('__mentariFillTimer'));

      final satuFill = MyUnpamScripts.fillLogin('241011750041', 'TestPass#1');
      expect(satuFill, contains('241011750041'));
      expect(satuFill, contains('__satuAutoSubmitted'));
      expect(satuFill, contains('__satuFillTimer'));
    });

    test('MyUnpamSession.captureToken isolates Satu UNPAM JWT without poisoning MyUnpam or Mentari', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.resetAll();
      final session = MyUnpamSession(storage);

      const sampleJwt =
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpZCI6IjA0YTIwY2ExIiwidXNlcm5hbWUiOiIyNDEwMTE3NTAwNDEiLCJleHAiOjE5OTk5OTk5OTl9.signature';

      final host = await session.captureToken(
        jsonEncode({'host': 'satu.unpam.ac.id', 'token': sampleJwt}),
      );
      expect(host, 'satu.unpam.ac.id');
      expect(storage.getSatuUnpamToken(), sampleJwt);
      expect(storage.getMyUnpamToken(), isNull);
      expect(storage.getMentariToken(), isNull);
    });

    test('MyUnpamSession.buildFallbackBiodataFromJwt decodes real UNPAM SSO JWT claims into StudentBiodata', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.resetAll();
      final session = MyUnpamSession(storage);

      const realClaimsJwt =
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpZCI6IjA0YTIwY2ExLTMyNjUtNGJiNS05MjhiLWE0MzBhMjkzNDg3OCIsInVzZXJuYW1lIjoiMjQxMDExNzUwMDQxIiwicm9sZSI6Ik1BSEFTSVNXQSIsImZ1bGxuYW1lIjoiRElNQVMgQUxGQSBQUkFUQU1BIiwicHJvZGkiOlsiNTcyMDEiXSwiaWF0IjoxNzk1NDMzOTE3LCJleHAiOjE5OTk5OTk5OTl9.sig';
      await storage.saveMentariToken(realClaimsJwt);

      final biodata = session.buildFallbackBiodataFromJwt();
      expect(biodata, isNotNull);
      expect(biodata!.nim, '241011750041');
      expect(biodata.namaMahasiswa, 'DIMAS ALFA PRATAMA');
      expect(biodata.programStudi?.idProdi, '57201');
      expect(biodata.programStudi?.namaProdi, 'Sistem Informasi');
    });

    test('ScheduleProvider.syncFromMentariCourses and MentariProvider.extractPendingDeadlines synchronize cross-tab data', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.resetAll();

      final rawCourses = [
        {
          'id': 'ffa1168d-5a44-4033-8cbc-5d3b4b37b548',
          'kode_course': '20261-04SIFE001-22SIF0173',
          'coursename': '[3] JARINGAN KOMPUTER # 04SIFE001 (Sabtu) [E-1]',
          'id_mata_kuliah': '22SIF0173',
          'id_kelas': '04SIFE001',
          'nama_hari': 'Sabtu',
          'nama_mata_kuliah': 'JARINGAN KOMPUTER',
          'sks': 3,
          'nama_dosen': 'GUSMAYENI S.Kom., M.Kom.',
          'id_semester_registrasi': '20261',
        },
      ];
      final courseModel = MentariCourseModel.fromJson(rawCourses.first);
      await storage.saveMentariCachedCourses(jsonEncode([courseModel.toJson()]));

      final sectionModel = MentariSectionModel.fromJson({
        'kode_section': 'PERTEMUAN_4',
        'nama_section': 'Pertemuan 4',
        'nama_pertemuan': 'TOPOLOGI JARINGAN',
        'sub_section': [
          {
            'id': 'uuid-pretest-4',
            'tipe': 'QUIZ',
            'kode_template': 'PRE_TEST',
            'judul': 'Pretest',
            'completion': false,
          },
          {
            'id': 'uuid-forum-4',
            'tipe': 'FORUM',
            'kode_template': 'FORUM_DISKUSI',
            'judul': 'Forum Diskusi',
            'completion': false,
          },
        ],
      });
      await storage.saveMentariCachedCourseDetail(
        courseModel.id,
        jsonEncode([sectionModel.toJson()]),
      );

      final mentariProvider =
          MentariProvider(MentariService(storage), storage);
      await mentariProvider.fetchCourses(forceRefresh: false);

      // Pertemuan yang belum dibuka dosen (belum terverifikasi punya topik) tidak boleh masuk notifikasi atau tampil di Home
      expect(mentariProvider.hasOpenForum(mentariProvider.courses.first), isFalse);
      expect(mentariProvider.extractPendingDeadlines(), isEmpty);

      // Setelah topik forum dibuka dosen, Pretest & Forum pada pertemuan tersebut otomatis masuk tanggungan
      mentariProvider.markForumTopicVerifiedForTest(
        'uuid-forum-4',
        hasTopic: true,
      );
      expect(mentariProvider.hasOpenForum(mentariProvider.courses.first), isTrue);
      final pending = mentariProvider.extractPendingDeadlines();
      expect(pending.length, 2);
      expect(pending.first.namaMataKuliah, 'JARINGAN KOMPUTER');

      // Saat Pretest diselesaikan, deadline otomatis berkurang menjadi 1
      final pretestMod = sectionModel.modules.first;
      mentariProvider.markModuleCompleted(pretestMod.id);
      expect(mentariProvider.isModuleCompleted(pretestMod), isTrue);
      expect(mentariProvider.extractPendingDeadlines().length, 1);

      final scheduleProv = ScheduleProvider(
        ScheduleService(storage.rawPreferences),
        storage.rawPreferences,
      );
      await scheduleProv.syncFromMentariCourses(mentariProvider.courses);
      expect(scheduleProv.schedules.length, 1);

      // Skenario multi-pertemuan: Pertemuan 1 (lama) sudah ada forum & selesai,
      // Pertemuan 2 (aktif) pretest sudah selesai tetapi forum belum dibuka dosen.
      // hasOpenForum harus false agar tidak ikut muncul di Home Dashboard.
      final multiCourse = MentariCourseModel.fromJson({
        'id': 902,
        'kode_course': '20261-04SIFE001-22SIF0999',
        'nama_mata_kuliah': 'KECERDASAN BUATAN',
        'coursename': '[3] KECERDASAN BUATAN # 04SIFE001 (Sabtu) [E-1]',
        'shortname': 'KB-01',
        'id_mata_kuliah': '22SIF0999',
      });
      final multiSec1 = MentariSectionModel.fromJson({
        'id': 201,
        'name': 'Pertemuan 1',
        'section': 1,
        'modules': [
          {
            'id': 2011,
            'rawId': 'uuid-forum-kb-1',
            'name': 'Forum Diskusi',
            'kode_template': 'FORUM_DISKUSI',
            'modname': 'forum',
            'completion': 1,
          },
        ],
      });
      final multiSec2 = MentariSectionModel.fromJson({
        'id': 202,
        'name': 'Pertemuan 2',
        'section': 2,
        'modules': [
          {
            'id': 2021,
            'rawId': 'uuid-pre-kb-2',
            'name': 'Pretest',
            'kode_template': 'PRE_TEST',
            'modname': 'quiz',
            'completion': 1,
          },
          {
            'id': 2022,
            'rawId': 'uuid-forum-kb-2',
            'name': 'Forum Diskusi',
            'kode_template': 'FORUM_DISKUSI',
            'modname': 'forum',
            'completion': 0,
          },
        ],
      });
      await storage.saveMentariCachedCourses(
        jsonEncode([courseModel.toJson(), multiCourse.toJson()]),
      );
      await storage.saveMentariCachedCourseDetail(
        multiCourse.id,
        jsonEncode([multiSec1.toJson(), multiSec2.toJson()]),
      );
      await mentariProvider.fetchCourses(forceRefresh: false);
      mentariProvider.markForumTopicVerifiedForTest(
        'uuid-forum-kb-1',
        hasTopic: true,
      );
      mentariProvider.markForumTopicVerifiedForTest(
        'uuid-forum-kb-2',
        hasTopic: false,
      );
      expect(mentariProvider.hasOpenForum(multiCourse), isFalse);
      expect(scheduleProv.schedules.first.namaMataKuliah, 'JARINGAN KOMPUTER');
      expect(scheduleProv.schedules.first.dosen, 'GUSMAYENI S.Kom., M.Kom.');
      expect(scheduleProv.schedules.first.hari, 'Sabtu');
    });

    test('HomeDashboardScreen.greetingForHour matches Indonesian morning/afternoon/evening/night accurately', () {
      expect(HomeDashboardScreen.greetingForHour(0), 'Selamat malam,');
      expect(HomeDashboardScreen.greetingForHour(1), 'Selamat malam,');
      expect(HomeDashboardScreen.greetingForHour(3), 'Selamat malam,');
      expect(HomeDashboardScreen.greetingForHour(4), 'Selamat pagi,');
      expect(HomeDashboardScreen.greetingForHour(10), 'Selamat pagi,');
      expect(HomeDashboardScreen.greetingForHour(11), 'Selamat siang,');
      expect(HomeDashboardScreen.greetingForHour(14), 'Selamat siang,');
      expect(HomeDashboardScreen.greetingForHour(15), 'Selamat sore,');
      expect(HomeDashboardScreen.greetingForHour(17), 'Selamat sore,');
      expect(HomeDashboardScreen.greetingForHour(18), 'Selamat malam,');
      expect(HomeDashboardScreen.greetingForHour(23), 'Selamat malam,');
    });

    test('AiService.cleanPlainForumText preserves inner text without literal \$1', () {
      const sample = 'Tentu, berikut adalah:\n### Judul\nIni **penting**, *jelas*, dan __tegas__.';
      final cleaned = AiService.cleanPlainForumText(sample);
      expect(cleaned, contains('penting'));
      expect(cleaned, contains('jelas'));
      expect(cleaned, contains('tegas'));
      expect(cleaned, isNot(contains(r'$1')));
      expect(cleaned, isNot(contains('**')));
    });

    testWidgets('HomeDashboardScreen renders vertical layout with zero horizontal Scrollables', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.resetAll();

      final session = MyUnpamSession(storage);
      final academicService = AcademicPortalService(session, storage);
      final mentariService = MentariService(storage);
      final scheduleService = ScheduleService(storage.rawPreferences);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<StorageService>.value(value: storage),
            ChangeNotifierProvider(create: (_) => ThemeProvider(storage)),
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider(create: (_) => AcademicPortalProvider(academicService)),
            ChangeNotifierProvider(create: (_) => MentariProvider(mentariService, storage)),
            ChangeNotifierProvider(
              create: (_) => ScheduleProvider(
                scheduleService,
                storage.rawPreferences,
                academicPortalService: academicService,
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
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      for (final lv in tester.widgetList<ListView>(find.byType(ListView))) {
        expect(lv.scrollDirection, isNot(Axis.horizontal));
      }
      for (final gv in tester.widgetList<GridView>(find.byType(GridView))) {
        expect(gv.scrollDirection, isNot(Axis.horizontal));
      }
      for (final sv in tester.widgetList<SingleChildScrollView>(find.byType(SingleChildScrollView))) {
        expect(sv.scrollDirection, isNot(Axis.horizontal));
      }
      expect(find.byType(PageView), findsNothing);
      expect(find.text('AI Assistant'), findsOneWidget);
      expect(find.text('AI Parafrase'), findsOneWidget);
      expect(find.text('Presensi'), findsNothing);
      expect(find.text('Menu Lainnya'), findsNothing);
    });

    testWidgets('HomeDashboardScreen hides courses without open forum and filters AI providers in sheet', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.resetAll();

      const openCourse = MentariCourseModel(
        id: 101,
        fullName: 'ALGORITMA TERBUKA',
        shortName: 'ALG101',
        courseCode: 'ALG101',
        sections: [
          MentariSectionModel(
            id: 1,
            name: 'Pertemuan 1',
            sectionNumber: 1,
            summary: '',
            modules: [
              MentariModuleModel(
                id: 5001,
                rawId: 'forum-open-101',
                name: 'Forum Diskusi 1',
                type: MentariModuleType.forum,
                kodeTemplate: 'FORUM_DISKUSI',
              ),
            ],
          ),
        ],
      );
      const closedCourse = MentariCourseModel(
        id: 102,
        fullName: 'MATKUL BELUM BUKA',
        shortName: 'MTB102',
        courseCode: 'MTB102',
        sections: [
          MentariSectionModel(
            id: 2,
            name: 'Pertemuan 1',
            sectionNumber: 1,
            summary: '',
            modules: [
              MentariModuleModel(
                id: 5002,
                rawId: 'forum-closed-102',
                name: 'Forum Diskusi 1',
                type: MentariModuleType.forum,
                kodeTemplate: 'FORUM_DISKUSI',
              ),
            ],
          ),
        ],
      );

      await storage.saveMentariCachedCourses(
        jsonEncode([openCourse.toJson(), closedCourse.toJson()]),
      );
      await storage.saveMentariCachedCourseDetail(
        openCourse.id,
        jsonEncode(openCourse.sections.map((s) => s.toJson()).toList()),
      );
      await storage.saveMentariCachedCourseDetail(
        closedCourse.id,
        jsonEncode(closedCourse.sections.map((s) => s.toJson()).toList()),
      );

      final mentariProvider = MentariProvider(MentariService(storage), storage);
      await mentariProvider.fetchCourses(forceRefresh: false);
      mentariProvider.markForumTopicVerifiedForTest('forum-open-101', hasTopic: true);
      mentariProvider.markForumTopicVerifiedForTest('forum-closed-102', hasTopic: false);

      expect(mentariProvider.hasOpenForum(openCourse), isTrue);
      expect(mentariProvider.hasOpenForum(closedCourse), isFalse);

      mentariProvider.dismissForumReplyNotification('notif-123');
      final rehydrated = MentariProvider(MentariService(storage), storage);
      expect(
        rehydrated.undismissedForumReplyNotifications.any((n) => n.id == 'notif-123'),
        isFalse,
      );

      // Pastikan ID lama di thepams_dismissed_forum_replies_v1 tidak lagi menyembunyikan card di Home
      await storage.saveCachedJson(
        'thepams_dismissed_forum_replies_v1',
        jsonEncode(['reply-legacy-1']),
      );
      final migratedProvider = MentariProvider(MentariService(storage), storage);
      migratedProvider.setForumReplyNotificationsForTest([
        MentariForumReplyNotificationModel(
          id: 'reply-legacy-1',
          courseId: 101,
          courseCode: 'IF-101',
          courseName: 'ALGORITMA TERBUKA',
          subSectionId: 'forum-open-101',
          sectionTitle: 'Pertemuan 1',
          topicId: 'topic-1',
          topicTitle: 'Diskusi 1',
          authorName: 'MIA HARMIATI',
          roleLabel: 'Mahasiswa',
          contentPreview: 'Balasan untuk kamu',
          createdAt: DateTime(2026, 12, 5, 8, 0),
        ),
      ]);
      expect(migratedProvider.undismissedForumReplyNotifications, hasLength(1));

      final session = MyUnpamSession(storage);
      final academicService = AcademicPortalService(session, storage);
      final scheduleService = ScheduleService(storage.rawPreferences);

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<StorageService>.value(value: storage),
            ChangeNotifierProvider(create: (_) => ThemeProvider(storage)),
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider(create: (_) => AcademicPortalProvider(academicService)),
            ChangeNotifierProvider.value(value: mentariProvider),
            ChangeNotifierProvider(
              create: (_) => ScheduleProvider(
                scheduleService,
                storage.rawPreferences,
                academicPortalService: academicService,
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
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      mentariProvider.markForumTopicVerifiedForTest('forum-open-101', hasTopic: true);
      mentariProvider.markForumTopicVerifiedForTest('forum-closed-102', hasTopic: false);
      await tester.pump();

      expect(mentariProvider.courses.length, 2);
      expect(mentariProvider.hasOpenForum(mentariProvider.courses.first), isTrue);

      expect(
        find.text('ALGORITMA TERBUKA', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.text('MATKUL BELUM BUKA', skipOffstage: false),
        findsNothing,
      );

      // Verifikasi HomeDashboardScreen menampilkan maksimal 10 card balasan forum (bukan 3)
      mentariProvider.setForumReplyNotificationsForTest(
        List.generate(
          12,
          (i) => MentariForumReplyNotificationModel(
            id: 'reply-${i + 1}',
            courseId: 101,
            courseCode: 'IF-101',
            courseName: 'ALGORITMA TERBUKA',
            subSectionId: 'forum-open-101',
            sectionTitle: 'Pertemuan 1',
            topicId: 'topic-1',
            topicTitle: 'Diskusi 1',
            authorName: 'Penjawab ${i + 1}',
            roleLabel: 'Mahasiswa',
            contentPreview: 'Balasan ke-${i + 1}',
            createdAt: DateTime(2026, 12, 5, 0, 10 - (i ~/ 2)),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Penjawab 1', skipOffstage: false), findsOneWidget);
      expect(find.text('Penjawab 4', skipOffstage: false), findsOneWidget);
      expect(find.text('Penjawab 10', skipOffstage: false), findsOneWidget);
      expect(find.text('Penjawab 11', skipOffstage: false), findsNothing);

      // Verifikasi Sheet Lonceng menampilkan tombol Verifikasi Mentari saat lastForumScanNote berisi Cloudflare
      final cfMentari = MentariProvider(
        _CloudflareSyncMentariService(storage),
        storage,
      );
      await cfMentari.fetchCourses(forceRefresh: true);
      expect(
        cfMentari.lastForumScanNote?.toLowerCase().contains('cloudflare'),
        isTrue,
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<StorageService>.value(value: storage),
            ChangeNotifierProvider(create: (_) => ThemeProvider(storage)),
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider(
              create: (_) => AcademicPortalProvider(academicService),
            ),
            ChangeNotifierProvider.value(value: cfMentari),
            ChangeNotifierProvider(
              create: (_) => ScheduleProvider(
                scheduleService,
                storage.rawPreferences,
                academicPortalService: academicService,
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
      await tester.pump();
      await tester.tap(find.byIcon(Icons.notifications_none_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Cek Sekarang'), findsNothing);
      expect(find.byIcon(Icons.refresh_rounded), findsNothing);
      expect(find.text('Verifikasi Mentari'), findsOneWidget);

      final aiService = AiService(storage);
      final aiProvider = AiProvider(aiService, storage);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<StorageService>.value(value: storage),
            ChangeNotifierProvider(create: (_) => ThemeProvider(storage)),
            ChangeNotifierProvider.value(value: aiProvider),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: AiModelConfigSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'kimi');
      await tester.pumpAndSettle();
      expect(find.text('Kimi (Moonshot AI)'), findsOneWidget);
      expect(find.text('BazaarLink AI'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'nvidia');
      await tester.pumpAndSettle();
      expect(find.text('NVIDIA NIM'), findsOneWidget);

      expect(aiProvider.autoFailoverEnabled, isTrue);
      await tester.tap(find.text('Pindah Otomatis jika AI Penuh/Error'));
      await tester.pumpAndSettle();
      expect(aiProvider.autoFailoverEnabled, isFalse);

      final emptyDiag = await aiService.testProviderConnectionDetailed(
        AiModelOption.getById('kimi'),
        '   ',
      );
      expect(emptyDiag.ok, isFalse);
      expect(emptyDiag.message, contains('kosong'));
    });

    test('StorageService supports storing multiple AI provider keys simultaneously (Gemini, Groq, OpenRouter)', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.resetAll();

      await storage.saveProviderApiKey(AiProviderType.gemini, 'AIzaSy-test-gemini-1\nAIzaSy-test-gemini-2');
      await storage.saveProviderApiKey(AiProviderType.groq, 'gsk_test_groq_key_123');
      await storage.saveProviderApiKey(AiProviderType.openrouter, 'sk-or-v1-test-openrouter-456');
      await storage.saveProviderApiKey(AiProviderType.bazaarlink, 'bl_test_key_1\nbl_test_key_2');
      await storage.saveProviderApiKey(AiProviderType.kimi, 'sk-kimi-test-789');

      expect(storage.getProviderKeyPool(AiProviderType.gemini).length, 2);
      expect(storage.getProviderApiKey(AiProviderType.groq), 'gsk_test_groq_key_123');
      expect(storage.getProviderApiKey(AiProviderType.openrouter), 'sk-or-v1-test-openrouter-456');
      expect(storage.getProviderKeyPool(AiProviderType.bazaarlink).length, 2);
      expect(storage.getProviderApiKey(AiProviderType.kimi), 'sk-kimi-test-789');
    });

    test('CloudflareClearanceModal.parseClearancePayload decodes Android double-encoded JSON strings', () {
      const androidDoubleEncoded =
          r'"{\"isChallenge\":false,\"bodyReady\":true,\"cookie\":\"cf_clearance=abc\",\"href\":\"https://mentari.unpam.ac.id/\"}"';
      final parsedAndroid =
          CloudflareClearanceModal.parseClearancePayload(androidDoubleEncoded);
      expect(parsedAndroid, isNotNull);
      expect(parsedAndroid!['isChallenge'], isFalse);
      expect(parsedAndroid['bodyReady'], isTrue);

      const singleEncoded =
          '{"isChallenge":true,"bodyReady":false,"href":"https://mentari.unpam.ac.id/"}';
      final parsedSingle =
          CloudflareClearanceModal.parseClearancePayload(singleEncoded);
      expect(parsedSingle, isNotNull);
      expect(parsedSingle!['isChallenge'], isTrue);
      expect(parsedSingle['bodyReady'], isFalse);

      expect(CloudflareClearanceModal.parseClearancePayload('null'), isNull);
    });

    test('Login status payload parser handles Android double-encoded OTP, Cloudflare, and errorMsg', () {
      const androidLoginPayload =
          r'"{\"isCf\":true,\"hasOtp\":true,\"hasPass\":false,\"errorMsg\":\"NIM atau password salah\"}"';
      final parsed =
          CloudflareClearanceModal.parseClearancePayload(androidLoginPayload);
      expect(parsed, isNotNull);
      expect(parsed!['isCf'], isTrue);
      expect(parsed['hasOtp'], isTrue);
      expect(parsed['hasPass'], isFalse);
      expect(parsed['errorMsg'], 'NIM atau password salah');
    });

    test('MentariNativeForumScreen.buildLecturerOnlyPrompt focuses strictly on lecturer question with zero peer leakage', () {
      final prompt = MentariNativeForumScreen.buildLecturerOnlyPrompt(
        topicTitle: 'Pertemuan 18 - Pengujian Perangkat Lunak',
        courseTitle: 'REKAYASA PERANGKAT LUNAK',
        lecturerName: 'Bapak Dosen RPL',
        lecturerQuestion: 'Jelaskan perbedaan Black-box dan White-box testing!',
        toneGuide: 'Natural Mahasiswa',
      );
      expect(prompt, contains('Jelaskan perbedaan Black-box dan White-box testing!'));
      expect(prompt, contains('ATURAN FOKUS KETAT'));
      expect(prompt, isNot(contains('Teman Sekelas')));
    });

    test('AiService.parseThePamsBatchResponse parses The PAMs quiz.js JSON items accurately', () {
      const raw = '{"items":[{"id_urut":1,"jenis_soal":"jebakan_negatif","analisis":"Opsi C menyimpang dari definisi.","jawaban":"c","keyakinan":95}]}';
      final parsed = AiService.parseThePamsBatchResponse(raw, [
        {
          'question': 'Manakah yang BUKAN fase SDLC?',
          'options': ['Analisis', 'Desain', 'Memasak', 'Implementasi'],
        }
      ]);
      expect(parsed[0], isNotNull);
      expect(parsed[0]!.optionIndex, 2);
      expect(parsed[0]!.confidence, 95);
      expect(parsed[0]!.reason, contains('Opsi C menyimpang'));
    });

    test('MentariNativeQuizScreen.matchSolutionForQuestion never shifts answers off-by-one across 10 questions', () {
      final questions = List.generate(
        10,
        (i) => MentariQuizQuestionModel(
          id: 'soal_uuid_${i + 1}',
          number: i + 1,
          questionText: 'Pertanyaan ke-${i + 1}',
          options: const [
            MentariQuizOptionModel(id: 'a', label: 'A', text: 'Opsi A'),
            MentariQuizOptionModel(id: 'b', label: 'B', text: 'Opsi B'),
          ],
        ),
      );
      final results = List.generate(
        10,
        (i) => <String, dynamic>{
          'id': 'soal_uuid_${i + 1}',
          'index': i + 1,
          'bestOptionIndex': i % 2,
          'reason': 'Penjelasan asli untuk soal ${i + 1}',
        },
      );

      for (var i = 0; i < questions.length; i++) {
        final matched = MentariNativeQuizScreen.matchSolutionForQuestion(
          question: questions[i],
          position: i,
          results: results,
        );
        expect(matched, isNotNull);
        expect(matched!['index'], i + 1);
        expect(matched['reason'], 'Penjelasan asli untuk soal ${i + 1}');
      }

      // Uji juga kasus tanpa field 'id' (hanya 'index' 1..10) agar tidak pernah tergeser
      final resultsWithoutId = List.generate(
        10,
        (i) => <String, dynamic>{
          'index': i + 1,
          'bestOptionIndex': i % 2,
          'reason': 'Penjelasan soal ${i + 1}',
        },
      );
      final q4Match = MentariNativeQuizScreen.matchSolutionForQuestion(
        question: questions[3],
        position: 3,
        results: resultsWithoutId,
      );
      expect(q4Match?['index'], 4);
      expect(q4Match?['reason'], 'Penjelasan soal 4');
    });

    test('AiService.parseThePamsBatchResponse handles wrapped letters, text cross-check, and truncated JSON', () {
      final batch = [
        {
          'index': 1,
          'question': 'Protokol web terenkripsi adalah?',
          'options': ['A. FTP', 'B. HTTP', 'C. HTTPS', 'D. SMTP'],
        },
        {
          'index': 2,
          'question': 'Port default DNS adalah?',
          'options': ['A. 21', 'B. 53', 'C. 80', 'D. 443'],
        },
      ];
      // Kasus 1: huruf dibungkus "(c)" dan kasus 2: AI salah tulis huruf "a" tapi jawaban_teks jelas "53" (opsi B)
      const raw = '{"items":['
          '{"id_urut":1,"analisis":"HTTPS memakai TLS.","jawaban":"(c)","jawaban_teks":"HTTPS","keyakinan":96},'
          '{"id_urut":2,"analisis":"DNS berjalan di port 53.","jawaban":"a","jawaban_teks":"53","keyakinan":94}'
          ']}';
      final parsed = AiService.parseThePamsBatchResponse(raw, batch);
      expect(parsed[0]?.optionIndex, 2);
      expect(parsed[1]?.optionIndex, 1);

      // Kasus 3: JSON terpotong di tengah item ke-2 tetap menyelamatkan item ke-1
      const truncated = '{"items":[{"id_urut":1,"analisis":"OK","jawaban":"opsi c","keyakinan":91},{"id_urut":2,"analisis":"terpot';
      final parsedTrunc = AiService.parseThePamsBatchResponse(truncated, batch);
      expect(parsedTrunc[0]?.optionIndex, 2);
      expect(parsedTrunc.containsKey(1), isFalse);
    });

    test('AiService.isLikelyTruncated detects cut-off forum replies accurately', () {
      expect(
        AiService.isLikelyTruncated(
          'Izin menjawab Bapak/Ibu Dosen, penerapan sistem basis data relasional sangat membantu menjaga integritas data karena',
        ),
        isTrue,
      );
      expect(
        AiService.isLikelyTruncated(
          'Izin menjawab Bapak/Ibu Dosen, penerapan sistem basis data relasional sangat membantu menjaga integritas data secara menyeluruh. Terima kasih.',
        ),
        isFalse,
      );
    });

    test('AiService.stripReasoningTags cleans <think> blocks for DeepSeek/Qwen/Groq/OpenRouter', () {
      const rawWithThink = '<think>Pertama hitung 2+2=4, cek opsi B.</think>\n{"items":[{"id_urut":1,"analisis":"2+2=4","jawaban":"b","jawaban_teks":"4","keyakinan":98}]}';
      final parsed = AiService.parseThePamsBatchResponse(rawWithThink, [
        {
          'index': 1,
          'question': 'Berapa 2 + 2?',
          'options': ['3', '4', '5', '6'],
        }
      ]);
      expect(parsed[0]?.optionIndex, 1);

      final forumClean = AiService.cleanPlainForumText(
        '<think>Saya harus menjawab sopan.</think>\nIzin menjawab Bapak/Ibu Dosen, **basis data** sangat penting. Terima kasih.',
      );
      expect(forumClean, isNot(contains('<think>')));
      expect(forumClean, startsWith('Izin menjawab Bapak/Ibu Dosen'));
      expect(forumClean, isNot(contains('**')));
    });

    test('AiService slot cooldown 65s & Cache-First 0-Token quiz lookup work offline', () async {
      AiService.clearSlotCooldowns();
      expect(AiService.isSlotInCooldown(AiProviderType.gemini, 'AIzaSyTestKey123456'), isFalse);
      AiService.markSlotCooldown(AiProviderType.gemini, 'AIzaSyTestKey123456');
      expect(AiService.isSlotInCooldown(AiProviderType.gemini, 'AIzaSyTestKey123456'), isTrue);
      AiService.clearSlotCooldowns();

      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.saveCachedQuizAnswer(
        questionText: 'Apa kepanjangan dari HTTP?',
        optionText: 'Hypertext Transfer Protocol',
      );
      final ai = AiService(storage);
      final solved = await ai.solveQuizQuestions(
        questions: [
          {
            'index': 1,
            'question': 'Apa kepanjangan dari HTTP?',
            'options': [
              'A. High Text Protocol',
              'B. Hypertext Transfer Protocol',
              'C. Host Transfer Path',
            ],
          }
        ],
      );
      expect(solved.length, 1);
      expect(solved.first['bestOptionIndex'], 1);
      expect(solved.first['confidence'], 99);
      expect(solved.first['sourceLabel'], 'Dari kuis sebelumnya');
      expect(solved.first['reason'].toString(), contains('kuis sebelumnya'));

      // Uji penghapusan cache jawaban salah
      await storage.removeCachedQuizAnswer('Apa kepanjangan dari HTTP?');
      expect(storage.getCachedQuizAnswer('Apa kepanjangan dari HTTP?'), isNull);
    });

    test('MentariQuizQuestionModel.stripHtml preserves exponents, math entities, and image markers', () {
      const rawHtml =
          '<p>Hitung nilai 2<sup>8</sup> &times; x<sub>1</sub> &le; 512 dan lihat diagram <img src="chart.png" /></p>';
      final cleaned = MentariQuizQuestionModel.stripHtml(rawHtml);
      expect(cleaned, contains('2^8'));
      expect(cleaned, contains('×'));
      expect(cleaned, contains('x_1'));
      expect(cleaned, contains('≤'));
      expect(cleaned, contains('[Gambar pada soal]'));
    });

    test('AiService.rankDiscoveredModels filters non-chat models and ranks strongest across all 7 providers', () {
      final groq = AiService.rankDiscoveredModels(AiProviderType.groq, [
        'whisper-large-v3',
        'playai-tts',
        'llama-3.1-8b-instant',
        'llama-3.3-70b-versatile',
        'qwen/qwen3-32b',
      ]);
      expect(groq.first, 'llama-3.3-70b-versatile');
      expect(groq, isNot(contains('whisper-large-v3')));
      expect(groq, isNot(contains('playai-tts')));

      final openai = AiService.rankDiscoveredModels(AiProviderType.openai, [
        'text-embedding-3-large',
        'gpt-4o-realtime-preview',
        'gpt-4o-mini',
        'gpt-5-mini',
      ]);
      expect(openai.first, 'gpt-5-mini');
      expect(openai, isNot(contains('text-embedding-3-large')));
      expect(openai, isNot(contains('gpt-4o-realtime-preview')));

      final claude = AiService.rankDiscoveredModels(AiProviderType.claude, [
        'claude-3-5-haiku-20241022',
        'claude-sonnet-4-5',
      ]);
      expect(claude.first, 'claude-sonnet-4-5');

      final openrouter = AiService.rankDiscoveredModels(AiProviderType.openrouter, [
        'deepseek/deepseek-chat',
        'meta-llama/llama-3.3-70b-instruct:free',
        'deepseek/deepseek-r1:free',
      ]);
      expect(openrouter.any((m) => m.endsWith(':free')), isTrue);
      expect(openrouter.first, 'deepseek/deepseek-chat');

      final deepseek = AiService.rankDiscoveredModels(AiProviderType.deepseek, [
        'deepseek-reasoner',
        'deepseek-chat',
      ]);
      expect(deepseek.first, 'deepseek-chat');

      final qwen = AiService.rankDiscoveredModels(AiProviderType.qwen, [
        'qwen-turbo',
        'qwen-max',
        'text-embedding-v3',
      ]);
      expect(qwen.first, 'qwen-max');
      expect(qwen, isNot(contains('text-embedding-v3')));

      final bazaarlink = AiService.rankDiscoveredModels(AiProviderType.bazaarlink, [
        'openai/gpt-4o-mini',
        'deepseek/deepseek-flash-free',
        'openai/text-embedding-3-small',
      ]);
      expect(bazaarlink.first, 'deepseek/deepseek-flash-free');
      expect(bazaarlink, isNot(contains('openai/text-embedding-3-small')));

      final kimi = AiService.rankDiscoveredModels(AiProviderType.kimi, [
        'moonshot-v1-8k',
        'kimi-k2',
        'kimi-k3',
      ]);
      expect(kimi.first, 'kimi-k3');
      expect(kimi[1], 'kimi-k2');
    });

    test('MentariForumPostModel.fromJson resolves owner NIM across user.username and created_by fallbacks', () {
      final fromUser = MentariForumPostModel.fromJson(const {
        'id': 'post-1',
        'konten': 'Jawaban saya',
        'user': {'username': '241011400123'},
        'id_parent': 'topic-1',
      });
      expect(fromUser.authorNim, '241011400123');
      expect(fromUser.parentId, 'topic-1');

      final fromCreatedBy = MentariForumPostModel.fromJson(const {
        'id': 'post-2',
        'konten': 'Balasan teman',
        'created_by': '241011400999',
        'id_parent': 'post-1',
      });
      expect(fromCreatedBy.authorNim, '241011400999');
      expect(fromCreatedBy.parentId, 'post-1');
    });

    test('MentariNativeForumScreen.isOwnForumPost matches student NIM/name and excludes lecturers', () {
      final ownPost = MentariForumPostModel(
        id: 'p1',
        authorName: 'Budi Santoso',
        authorNim: '231011400001',
        content: 'Izin menjawab...',
        createdAt: DateTime.now(),
        isLecturer: false,
      );
      final lecturerPost = MentariForumPostModel(
        id: 'p2',
        authorName: 'Dr. Dosen',
        authorNim: '231011400001',
        content: 'Silakan diskusikan...',
        createdAt: DateTime.now(),
        isLecturer: true,
      );
      expect(
        MentariNativeForumScreen.isOwnForumPost(
          post: ownPost,
          currentNim: '231011400001',
          currentName: 'Budi Santoso',
        ),
        isTrue,
      );
      expect(
        MentariNativeForumScreen.isOwnForumPost(
          post: lecturerPost,
          currentNim: '231011400001',
          currentName: 'Dr. Dosen',
        ),
        isFalse,
      );
    });

    test('GpaChartCard.buildPointsFromGrades computes Semester 2 IPS via ambil_mutu*sks when imutu is empty and skips ungraded semester', () {
      final resp = AcademicGradesResponse.fromJson({
        'ipk': '3.63',
        'rangkuman': [
          {'isemester': '1', 'snama': 'ALGORITMA', 'isks': '3', 'fgrade': 'A-', 'ambil_mutu': '3.67', 'imutu': '11.01'},
          {'isemester': '2', 'snama': 'SISTEM OPERASI', 'isks': '3', 'fgrade': '', 'ambil_mutu': '3.67', 'imutu': ''},
          {'isemester': '2', 'snama': 'PANCASILA', 'isks': '2', 'fgrade': '', 'ambil_mutu': '4.00', 'imutu': ''},
          {'isemester': '3', 'snama': 'ALJABAR', 'isks': '2', 'fgrade': 'B', 'ambil_mutu': '3.00', 'imutu': '6.00'},
          {'isemester': '4', 'snama': 'MOBILE PROG', 'isks': '2', 'fgrade': '', 'ambil_mutu': '', 'imutu': ''},
        ],
      });

      final points = GpaChartCard.buildPointsFromGrades(resp);
      expect(points.length, 3);
      expect(points[0].semester, 1);
      expect(points[0].ips, closeTo(3.67, 0.01));
      expect(points[1].semester, 2);
      expect(points[1].ips, closeTo((3 * 3.67 + 2 * 4.0) / 5, 0.01));
      expect(points[2].semester, 3);
      expect(points[2].ips, closeTo(3.00, 0.01));
    });

    test('SsoAuthModal.isPostOtpSatuDashboard rejects /login and /otp pre-OTP URLs', () {
      expect(
        SsoAuthModal.isPostOtpSatuDashboard('https://satu.unpam.ac.id/login'),
        isFalse,
      );
      expect(
        SsoAuthModal.isPostOtpSatuDashboard('https://satu.unpam.ac.id/otp'),
        isFalse,
      );
      expect(
        SsoAuthModal.isPostOtpSatuDashboard('https://satu.unpam.ac.id/verify-otp'),
        isFalse,
      );
      expect(
        SsoAuthModal.isPostOtpSatuDashboard('https://satu.unpam.ac.id/'),
        isTrue,
      );
      expect(
        SsoAuthModal.isPostOtpSatuDashboard('https://satu.unpam.ac.id/dashboard'),
        isTrue,
      );
    });
  });

  group('Code-to-Screenshot & Inline Forum Images', () {
    test('CodeScreenshotRenderer.detectLanguage detects common languages and plaintext output', () {
      expect(
        CodeScreenshotRenderer.detectLanguage('#include <iostream>\nusing namespace std;\nint main() { cout << "Halo"; }'),
        'cpp',
      );
      expect(
        CodeScreenshotRenderer.detectLanguage('def hitung(n):\n    return n * 2'),
        'python',
      );
      expect(
        CodeScreenshotRenderer.detectLanguage('public class Main {\n  public static void main(String[] args) {\n    System.out.println("OK");\n  }\n}'),
        'java',
      );
      expect(
        CodeScreenshotRenderer.detectLanguage('SELECT nama, nim FROM mahasiswa WHERE prodi = 57201;'),
        'sql',
      );
      expect(
        CodeScreenshotRenderer.detectLanguage('Total harga: Rp 45.000\nStatus: Lunas'),
        'plaintext',
      );
    });

    test('CodeScreenshotRenderer.renderToPngBytes produces valid PNG bytes for code and output', () async {
      final cppBytes = await CodeScreenshotRenderer.renderToPngBytes(
        code: '#include <iostream>\nint main() {\n  return 0;\n}',
        language: 'auto',
      );
      expect(cppBytes.length, greaterThan(200));
      // PNG magic header: 0x89 0x50 0x4E 0x47
      expect(cppBytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);

      final outputBytes = await CodeScreenshotRenderer.renderToPngBytes(
        code: 'Hasil running:\nNilai akhir = 95\nLulus!',
        language: 'plaintext',
      );
      expect(outputBytes.length, greaterThan(200));
      expect(outputBytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    });

    test('MentariService.buildForumContentWithAttachments embeds images inline when requested and keeps docs as links', () {
      final html = MentariService.buildForumContentWithAttachments(
        plainText: 'Berikut kode program dan dokumennya.',
        uploadedFiles: const [
          (filePath: '/api/file/img-uuid-1', fileName: 'kode_cpp_123.png'),
          (filePath: '/api/file/doc-uuid-2', fileName: 'laporan.pdf'),
        ],
        embedImagesInline: true,
      );
      expect(html, contains('<p>Berikut kode program dan dokumennya.</p>'));
      expect(html, contains('<img src="/api/file/img-uuid-1" alt="kode_cpp_123.png"'));
      expect(html, contains('<a href="/api/file/doc-uuid-2">laporan.pdf</a>'));
    });

    test('MentariForumPostModel.fromJson extracts inline <img> URLs into inlineImageUrls', () {
      final post = MentariForumPostModel.fromJson({
        'id': 'p1',
        'nama_user': 'Mahasiswa Test',
        'nim': '241011750041',
        'konten': '<p>Ini hasil kode saya</p><p><img src="/api/file/abc-123" alt="kode_cpp.png" /></p><p><img src="https://example.com/out.png" /></p>',
        'createdAt': '2026-11-26T10:00:00.000Z',
      });
      expect(post.inlineImageUrls, [
        'https://mentari.unpam.ac.id/api/file/abc-123',
        'https://example.com/out.png',
      ]);
    });

    testWidgets('ForumTopicSwitcherBar and ForumTopicPickerSheet display all topics vertically and switch on tap', (tester) async {
      final topics = [
        const MentariForumTopicSummary(
          id: 't1',
          title: 'Konsep Dasar OOP',
          contentPreview: 'Jelaskan perbedaan class dan object pada Java.',
          replyCount: 12,
        ),
        const MentariForumTopicSummary(
          id: 't2',
          title: 'Studi Kasus Inheritance',
          contentPreview: 'Berikan contoh pewarisan kelas untuk aplikasi kasir.',
          replyCount: 5,
        ),
      ];
      String? selectedId;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ForumTopicSwitcherBar(
                topics: topics,
                activeTopicId: 't1',
                isSwitching: false,
                onTap: () {
                  showModalBottomSheet<void>(
                    context: ctx,
                    builder: (_) => ForumTopicPickerSheet(
                      topics: topics,
                      activeTopicId: 't1',
                      onSelectTopic: (id) {
                        selectedId = id;
                        Navigator.of(ctx).pop();
                      },
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('Topik 1/2'), findsOneWidget);
      expect(find.text('Konsep Dasar OOP'), findsOneWidget);
      expect(find.text('Ganti Topik'), findsOneWidget);

      await tester.tap(find.text('Ganti Topik'));
      await tester.pumpAndSettle();

      expect(find.text('Pilih Topik Diskusi'), findsOneWidget);
      expect(find.text('Sedang Dibuka'), findsOneWidget);
      expect(find.text('Studi Kasus Inheritance'), findsOneWidget);
      expect(
        find.text('Berikan contoh pewarisan kelas untuk aplikasi kasir.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Studi Kasus Inheritance'));
      await tester.pumpAndSettle();

      expect(selectedId, 't2');
    });

    test('MentariProvider.getCourseStepStatus reports unloaded sections honestly and picks latest active meeting', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      final provider = MentariProvider(MentariService(storage), storage);

      const emptyCourse = MentariCourseModel(
        id: 101,
        shortName: 'MK1',
        fullName: 'Algoritma',
      );
      final emptyStatus = provider.getCourseStepStatus(emptyCourse);
      expect(emptyStatus.hasLoadedSections, isFalse);
      expect(emptyStatus.activeMeetingNumber, 0);

      const courseWithMeetings = MentariCourseModel(
        id: 102,
        shortName: 'MK2',
        fullName: 'Mobile Programming',
        sections: [
          MentariSectionModel(
            id: 1,
            name: 'Pertemuan 1',
            summary: '',
            sectionNumber: 1,
            modules: [
              MentariModuleModel(
                id: 11,
                rawId: 'm11',
                name: 'Pretest',
                kodeTemplate: 'PRE_TEST',
                type: MentariModuleType.quiz,
                isCompleted: true,
              ),
              MentariModuleModel(
                id: 12,
                rawId: 'm12',
                name: 'Forum Diskusi',
                kodeTemplate: 'FORUM_DISKUSI',
                type: MentariModuleType.forum,
                isCompleted: false,
              ),
            ],
          ),
          MentariSectionModel(
            id: 2,
            name: 'Pertemuan 2',
            summary: '',
            sectionNumber: 2,
            modules: [
              MentariModuleModel(
                id: 21,
                rawId: 'm21',
                name: 'Pretest',
                kodeTemplate: 'PRE_TEST',
                type: MentariModuleType.quiz,
                isCompleted: true,
              ),
              MentariModuleModel(
                id: 22,
                rawId: 'm22',
                name: 'Forum Diskusi',
                kodeTemplate: 'FORUM_DISKUSI',
                type: MentariModuleType.forum,
                isCompleted: false,
              ),
            ],
          ),
          MentariSectionModel(
            id: 3,
            name: 'Pertemuan 3',
            summary: '',
            sectionNumber: 3,
            modules: [
              MentariModuleModel(
                id: 31,
                rawId: 'm31',
                name: 'Pretest',
                kodeTemplate: 'PRE_TEST',
                type: MentariModuleType.quiz,
                isCompleted: false,
                warningAlert: 'Belum dibuka dosen',
              ),
            ],
          ),
        ],
      );

      final status = provider.getCourseStepStatus(courseWithMeetings);
      expect(status.hasLoadedSections, isTrue);
      expect(status.activeMeetingNumber, 2);
      expect(status.pretestDone, isTrue);
      expect(status.forumDone, isFalse);
    });

    test('MyUnpamSession.refreshSession applies cooldown after failure and resets on markConnected or force', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      final session = MyUnpamSession(storage);

      var refreshCalls = 0;
      session.refresher = () async {
        refreshCalls++;
        return RefreshOutcome.failed;
      };

      expect(await session.refreshSession(), RefreshOutcome.failed);
      expect(refreshCalls, 1);

      // Panggilan kedua segera setelah gagal ditahan oleh cooldown (tidak looping)
      expect(await session.refreshSession(), RefreshOutcome.failed);
      expect(refreshCalls, 1);

      // Paksa refresh (force: true) tetap diizinkan
      expect(await session.refreshSession(force: true), RefreshOutcome.failed);
      expect(refreshCalls, 2);

      // Setelah terhubung kembali, cooldown ter-reset
      session.markConnected();
      session.refresher = () async {
        refreshCalls++;
        return RefreshOutcome.refreshed;
      };
      expect(await session.refreshSession(), RefreshOutcome.refreshed);
      expect(refreshCalls, 3);
    });

    testWidgets('ThePamsLottieLoader and ShimmerSkeletonList render cleanly in light and dark themes', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: ShimmerSkeletonList(
              message: 'Memuat data KRS...',
              itemCount: 2,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Memuat data KRS...'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(
            body: ThePamsLottieLoader(
              message: 'Memuat soal kuis...',
              subtitle: 'Mohon tunggu sebentar',
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Memuat soal kuis...'), findsOneWidget);
      expect(find.text('Mohon tunggu sebentar'), findsOneWidget);
    });

    test('All 20 Lottie animation assets exist and decode cleanly', () async {
      expect(ThePamsLottieAssets.all.length, 20);
      for (final assetPath in ThePamsLottieAssets.all) {
        final file = File(assetPath);
        expect(
          file.existsSync(),
          isTrue,
          reason: 'Missing Lottie asset: $assetPath',
        );
        final bytes = await file.readAsBytes();
        expect(
          bytes.length,
          greaterThan(100),
          reason: 'Empty Lottie asset: $assetPath',
        );
        if (assetPath.endsWith('.lottie')) {
          final comp = await decodeDotLottie(bytes);
          expect(
            comp,
            isNotNull,
            reason: 'Failed to decode dotLottie asset: $assetPath',
          );
        } else {
          final parsed = jsonDecode(utf8.decode(bytes));
          expect(
            parsed,
            isA<Map<String, dynamic>>(),
            reason: 'Invalid Lottie JSON asset: $assetPath',
          );
        }
      }
    });

    testWidgets('ThePamsToast shows floating top notification with Lottie and auto-dismisses', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => ThePamsToast.success(
                    ctx,
                    'Komentar berhasil dikirim!',
                    assetPath: ThePamsLottieAssets.submit,
                    duration: const Duration(milliseconds: 300),
                  ),
                  child: const Text('Kirim'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Kirim'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Komentar berhasil dikirim!'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Komentar berhasil dikirim!'), findsNothing);
    });

    testWidgets('ThePamsRefreshIndicator triggers onRefresh when pulled down past threshold', (tester) async {
      var refreshed = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: ThePamsRefreshIndicator(
              onRefresh: () async {
                refreshed = true;
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 200, child: Center(child: Text('Konten'))),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.drag(find.text('Konten'), const Offset(0, 140));
      await tester.pumpAndSettle();

      expect(refreshed, isTrue);
    });

    test('AiService.lastUsedAiLabel falls back cleanly to active AI model shortName', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      final svc = AiService(storage);
      expect(svc.lastUsedAiLabel.isNotEmpty, isTrue);
    });

    testWidgets(
      'HomeDashboardScreen auto-refreshes on cold start but NOT on AppLifecycleState.paused -> resumed (screen lock/unlock)',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final storage = await StorageService.getInstance();
        await storage.saveMentariToken('header.payload.sig');

        final countingService = _CountingSyncMentariService(storage);
        final mentari = MentariProvider(countingService, storage);
        final session = MyUnpamSession(storage);
        final academicService = AcademicPortalService(session, storage);
        final scheduleService = ScheduleService(storage.rawPreferences);

        tester.view.physicalSize = const Size(1080, 2400);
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
              ChangeNotifierProvider(
                create: (_) => AiProvider(AiService(storage), storage),
              ),
              ChangeNotifierProvider.value(value: mentari),
              ChangeNotifierProvider(
                create: (_) => ScheduleProvider(
                  scheduleService,
                  storage.rawPreferences,
                  academicPortalService: academicService,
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

        // Cold start: tunggu _bootstrapData() (650ms) selesai memicu fetchCourses(forceRefresh: true)
        await tester.pump(const Duration(milliseconds: 750));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        expect(countingService.forceCourseRefreshCalls, greaterThanOrEqualTo(1));

        final afterBootstrap = countingService.forceCourseRefreshCalls;

        // Simulasikan layar terkunci lalu dibuka (paused -> hidden -> inactive -> resumed): TIDAK boleh refresh ulang
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();

        expect(
          countingService.forceCourseRefreshCalls,
          equals(afterBootstrap),
        );
      },
    );

    testWidgets(
      'MentariNativeForumScreen opens initialTopicId and scrolls/highlights highlightReplyId',
      (tester) async {
        await initializeDateFormatting('id_ID', null);
        SharedPreferences.setMockInitialValues({});
        final storage = await StorageService.getInstance();
        await storage.saveMentariToken('header.payload.sig');

        final fakeService = _DeepLinkForumMentariService(storage);
        final mentari = MentariProvider(fakeService, storage);
        final session = MyUnpamSession(storage);
        final academicService = AcademicPortalService(session, storage);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<StorageService>.value(value: storage),
              ChangeNotifierProvider(create: (_) => ThemeProvider(storage)),
              ChangeNotifierProvider.value(value: session),
              ChangeNotifierProvider(
                create: (_) => AcademicPortalProvider(academicService),
              ),
              ChangeNotifierProvider(
                create: (_) => AiProvider(AiService(storage), storage),
              ),
              ChangeNotifierProvider.value(value: mentari),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const MentariNativeForumScreen(
                module: MentariModuleModel(
                  id: 77,
                  rawId: 'forum-77',
                  name: 'Forum Diskusi',
                  type: MentariModuleType.forum,
                  kodeTemplate: 'FORUM_DISKUSI',
                ),
                courseTitle: 'SISTEM PAKAR',
                sectionTitle: 'Pertemuan 5',
                initialTopicId: 'topic-2',
                highlightReplyId: 'reply-target',
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(fakeService.requestedTopicId, 'topic-2');
        expect(find.text('Balasan untuk Anda'), findsOneWidget);
        expect(find.text('Balasan Target Dari Mia'), findsOneWidget);
      },
    );
  });
}

class _DeepLinkForumMentariService extends MentariService {
  String? requestedTopicId;

  _DeepLinkForumMentariService(super.storage);

  @override
  Future<MentariForumThreadBundle> loadForumThread(
    MentariModuleModel module, {
    String? selectedTopicId,
  }) async {
    requestedTopicId = selectedTopicId;
    return MentariForumThreadBundle(
      topicId: selectedTopicId ?? 'topic-2',
      topicTitle: 'Topik Kedua',
      topicContent: 'Pertanyaan dosen topik kedua',
      topics: const [
        MentariForumTopicSummary(id: 'topic-1', title: 'Topik Pertama'),
        MentariForumTopicSummary(id: 'topic-2', title: 'Topik Kedua'),
      ],
      replies: [
        for (var i = 1; i <= 40; i++)
          MentariForumPostModel(
            id: 'reply-$i',
            authorName: 'Mahasiswa $i',
            authorNim: '24101175000$i',
            content:
                'Komentar ke-$i dengan pembahasan akademik yang sangat panjang dan terperinci.\n\nParagraf kedua menjelaskan implementasi algoritma, analisis kompleksitas waktu, serta studi kasus nyata di perkuliahan agar tinggi card bervariasi dan mendorong balasan target jauh ke bawah viewport.',
            createdAt: DateTime(2026, 12, 4, 20, i % 60),
            topicId: 'topic-2',
          ),
        MentariForumPostModel(
          id: 'reply-target',
          authorName: 'MIA HARMIATI',
          authorNim: '241011750999',
          content: 'Balasan Target Dari Mia',
          createdAt: DateTime(2026, 12, 4, 22, 58),
          parentId: 'reply-1',
          topicId: 'topic-2',
          replyLevel: 2,
        ),
      ],
    );
  }
}

class _CountingSyncMentariService extends MentariService {
  int forceCourseRefreshCalls = 0;

  _CountingSyncMentariService(super.storage);

  @override
  Future<List<MentariCourseModel>> fetchEnrolledCourses({
    bool forceRefresh = false,
  }) async {
    if (forceRefresh) {
      forceCourseRefreshCalls++;
    }
    return const [];
  }

  @override
  Future<List<ThePamsNoticeModel>> fetchThePamsNotices({
    String? nim,
    String? fullname,
  }) async =>
      const [];
}

class _CloudflareSyncMentariService extends MentariService {
  final StorageService _testStorage;
  _CloudflareSyncMentariService(this._testStorage) : super(_testStorage);

  @override
  Future<List<MentariCourseModel>> fetchEnrolledCourses({
    bool forceRefresh = false,
  }) async {
    final raw = _testStorage.getMentariCachedCourses();
    if (raw == null || raw.isEmpty) return const [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .whereType<Map<String, dynamic>>()
        .map(MentariCourseModel.fromJson)
        .toList();
  }

  @override
  Future<(List<MentariSectionModel>, List<MentariParticipantModel>)>
      fetchCourseDetailBundle(
    int courseId, {
    String? courseCode,
    bool forceRefresh = false,
  }) async {
    final raw = _testStorage.getMentariCachedCourseDetail(courseId);
    if (raw == null || raw.isEmpty) {
      return (const <MentariSectionModel>[], const <MentariParticipantModel>[]);
    }
    final list = jsonDecode(raw) as List<dynamic>;
    final secs = list
        .whereType<Map<String, dynamic>>()
        .map(MentariSectionModel.fromJson)
        .toList();
    return (secs, const <MentariParticipantModel>[]);
  }

  @override
  Future<List<ThePamsNoticeModel>> fetchThePamsNotices({
    String? nim,
    String? fullname,
  }) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> fetchRawForumTopics(
    String subSectionId, {
    bool allowWebFallback = true,
  }) async {
    throw CloudflareChallengeException(
      targetUrl: 'https://mentari.unpam.ac.id/api/forum/topic/$subSectionId',
    );
  }
}
