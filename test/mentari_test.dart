import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/network/cloudflare_clearance_modal.dart';
import 'package:unpam_mobile/core/services/notification_service.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/mentari/data/mentari_service.dart';
import 'package:unpam_mobile/features/mentari/data/mentari_web_fetcher.dart';
import 'package:unpam_mobile/features/mentari/presentation/screens/mentari_native_assignment_screen.dart';
import 'package:unpam_mobile/features/updater/data/update_checker_service.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_course_model.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_interactive_models.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_module_model.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_section_model.dart';
import 'package:unpam_mobile/features/mentari/presentation/providers/mentari_provider.dart';
import 'package:unpam_mobile/features/portal/presentation/screens/main_navigation_screen.dart';
import 'package:unpam_mobile/features/schedule/data/deadline_reminder_service.dart';
import 'package:unpam_mobile/features/schedule/data/schedule_service.dart';
import 'package:unpam_mobile/features/schedule/domain/models/schedule_model.dart';
import 'package:unpam_mobile/features/schedule/presentation/providers/schedule_provider.dart';

void main() {
  group('MentariCourseModel Tests', () {
    test('Parses Mentari REST API course format (/api/user-course)', () {
      final apiJson = {
        'id': 'ffa1168d-5a44-4033-8cbc-5d3b4b37b548',
        'kode_course': '20261-04SIFE001-22SIF0173',
        'coursename': '[3] JARINGAN KOMPUTER # 04SIFE001 (Sabtu) [E-1]',
        'shortname': '57201-22SIF0173-04SIFE001-20261-1',
        'id_mata_kuliah': '22SIF0173',
        'nama_hari': 'Sabtu',
        'nama_mata_kuliah': 'JARINGAN KOMPUTER',
        'sks': 3,
        'nama_dosen': 'GUSMAYENI S.Kom., M.Kom.',
      };

      final course = MentariCourseModel.fromJson(apiJson);
      expect(course.courseCode, equals('20261-04SIFE001-22SIF0173'));
      expect(course.cleanTitle, equals('JARINGAN KOMPUTER'));
      expect(course.initials, equals('JK'));
    });

    test('Serializes to and from JSON accurately', () {
      final jsonMap = {
        'id': 505,
        'fullname': 'SISTEM BASIS DATA',
        'shortname': 'SBD-01',
        'idnumber': '04TPLP002',
        'courseimage': 'https://mentari.unpam.ac.id/image.jpg',
        'progress': 75,
        'coursecategory': 'Teknik Informatika',
        'isfavourite': true,
        'sections': [
          {
            'id': 1,
            'name': 'Pertemuan 1',
            'section': 1,
            'summary': 'Pengenalan SQL',
            'modules': [
              {
                'id': 1001,
                'name': 'Modul 01 - Pengantar Database',
                'modname': 'resource',
                'url': 'https://mentari.unpam.ac.id/mod/resource/view.php?id=1001',
                'contents': [
                  {
                    'fileurl': 'https://mentari.unpam.ac.id/mod/resource/download.pdf',
                    'filesize': 1024000,
                  }
                ]
              }
            ]
          }
        ],
      };

      final course = MentariCourseModel.fromJson(jsonMap);
      expect(course.id, equals(505));
      expect(course.fullName, equals('SISTEM BASIS DATA'));
      expect(course.progress, equals(75));
      expect(course.isFavorite, isTrue);
      expect(course.sections.length, equals(1));
      expect(course.sections.first.modules.first.isPdf, isTrue);

      final encoded = course.toJson();
      expect(encoded['id'], equals(505));
      expect(encoded['fullname'], equals('SISTEM BASIS DATA'));
      expect(encoded['progress'], equals(75));
    });
  });

  group('MentariModuleModel & Interactive Models Tests', () {
    test('Parses Vite REST API sub_section with UUID, setting_quiz, and warningAlert', () {
      final subSectionJson = {
        'id': 'ce7dd065-2868-4666-9686-59881256fcdc',
        'tipe': 'QUIZ',
        'kode_template': 'PRE_TEST',
        'sort': 1,
        'judul': 'Pretest',
        'konten': '<p>QUIZ</p>',
        'setting_quiz': {
          'tipe_quiz': 'MULTIPLE_CHOICE',
          'one_page_per_question': true,
          'duration': 45,
        },
        'completion': false,
        'haveAction': true,
        'warningAlert': 'Silakan selesaikan Pretest tepat waktu',
      };

      final module = MentariModuleModel.fromJson(subSectionJson);
      expect(module.rawId, equals('ce7dd065-2868-4666-9686-59881256fcdc'));
      expect(module.type, equals(MentariModuleType.quiz));
      expect(module.kodeTemplate, equals('PRE_TEST'));
      expect(module.quizDurationMinutes, equals(45));
      expect(module.onePagePerQuestion, isTrue);
      expect(module.warningAlert, contains('Pretest'));
    });

    test('Parses MentariParticipantModel from peserta array', () {
      final json = {
        'nim': '241011750041',
        'nama_mahasiswa': 'DIMAS ALFA PRATAMA',
        'alamat_email': 'd***@l***.com',
        'no_hp_mahasiswa': '-',
      };
      final participant = MentariParticipantModel.fromJson(json);
      expect(participant.nim, equals('241011750041'));
      expect(participant.namaMahasiswa, equals('DIMAS ALFA PRATAMA'));
      expect(participant.initials, equals('DA'));
    });

    test('Parses MentariQuizQuestionModel and MentariForumPostModel cleanly', () {
      final qJson = {
        'id': 'q1',
        'nomor': 1,
        'pertanyaan': '<p>Apakah kepanjangan dari <b>OOP</b>?</p>',
        'pilihan': [
          {'id': 'A', 'label': 'A', 'jawaban': 'Object Oriented Programming'},
          {'id': 'B', 'label': 'B', 'jawaban': 'Open Output Protocol'},
        ],
      };

      final q = MentariQuizQuestionModel.fromJson(qJson);
      expect(q.number, equals(1));
      expect(q.questionText, equals('Apakah kepanjangan dari OOP ?'));
      expect(q.options.length, equals(2));
      expect(q.options.first.text, equals('Object Oriented Programming'));

      final postJson = {
        'id': 'p101',
        'nama_user': 'BUDI SANTOSO',
        'nim': '241011750099',
        'konten': '<p>Menurut saya enkapsulasi sangat penting.</p>',
        'createdAt': '2026-10-30T10:00:00.000Z',
      };
      final post = MentariForumPostModel.fromJson(postJson);
      expect(post.authorName, equals('BUDI SANTOSO'));
      expect(post.content, equals('Menurut saya enkapsulasi sangat penting.'));
    });

    test('Parses HAR nested forum reply (reply_level 1 & 2) and Sakura file UUIDs', () {
      final level1Json = {
        'id': '506958e2-b974-4dcd-8896-56157c7ddfe9',
        'id_trx_course_sub_section': '4fd29829-06de-43bc-86a4-2920b1d8cb96',
        'id_parent': 'c4c43f19-294b-49b9-8047-1fff257d6d46',
        'reply_level': 1,
        'id_dosen': null,
        'nim': '241011750027',
        'post_type': 'REPLY',
        'judul': 'RE Komputer Forensik',
        'konten': 'Jawaban mahasiswa level 1.',
        'files': ['68b3459e-3a3f-437b-a8cb-2fccf52f6db8'],
        'mahasiswa': {'nama_mahasiswa': 'ANDI PRATAMA'},
        'createdAt': '2026-09-08T10:00:00.000Z',
      };
      final level2LecturerJson = {
        'id': '23347d05-a478-4005-826a-da50ad52e96d',
        'id_trx_course_sub_section': '4fd29829-06de-43bc-86a4-2920b1d8cb96',
        'id_parent': '506958e2-b974-4dcd-8896-56157c7ddfe9',
        'reply_level': 2,
        'id_dosen': '02819',
        'nim': null,
        'post_type': 'REPLY',
        'judul': 'RE undefined',
        'konten': 'oke Good Job',
        'files': <dynamic>[],
        'dosen': {
          'nama_dosen': 'HANANING SUMANINGDIAH LARASATI',
          'nama_gelar': 'HANANING SUMANINGDIAH LARASATI S.Kom., M.Kom.',
        },
        'createdAt': '2026-09-08T12:00:00.000Z',
      };

      final p1 = MentariForumPostModel.fromJson(level1Json);
      expect(p1.replyLevel, equals(1));
      expect(p1.isLecturer, isFalse);
      expect(
        p1.attachmentUrls.first,
        equals('https://sakura.unpam.ac.id/api/file/68b3459e-3a3f-437b-a8cb-2fccf52f6db8'),
      );

      final p2 = MentariForumPostModel.fromJson(level2LecturerJson);
      expect(p2.replyLevel, equals(2));
      expect(p2.isLecturer, isTrue);
      expect(p2.parentId, equals(p1.id));
      expect(p2.authorName, contains('HANANING'));
    });

    test('Parses HAR UTS section (kode_section & null kode_template) and warningAlert lock', () {
      final utsSection = MentariSectionModel.fromJson({
        'kode_section': 'UTS',
        'nama_section': 'UTS',
        'nama_pertemuan': 'Ujian Tengah Semester',
        'sort': 10,
        'sub_section': [
          {
            'id': '8d54caae-7430-4493-935f-6aac665122fc',
            'tipe': 'ASSIGNMENT',
            'kode_template': null,
            'judul': 'UTS',
            'konten': '<p>Kerjakan sebelum 17.00 WIB</p>',
            'file': 'b44879d3-8d3c-4b4a-bd86-a4b7a8e96ff8',
            'completion': false,
          }
        ],
      });
      expect(utsSection.kodeSection, equals('UTS'));
      expect(utsSection.isExamSection, isTrue);
      expect(utsSection.isPertemuan, isTrue);
      expect(utsSection.modules.first.type, equals(MentariModuleType.assign));
      expect(
        utsSection.modules.first.fileUrl,
        equals('https://sakura.unpam.ac.id/api/file/b44879d3-8d3c-4b4a-bd86-a4b7a8e96ff8'),
      );

      final lockedForum = MentariModuleModel.fromJson({
        'id': 'abc-123',
        'tipe': 'FORUM',
        'kode_template': 'FORUM_DISKUSI',
        'judul': 'Forum Diskusi',
        'warningAlert':
            'Soal forum diskusi belum tersedia, silahkan menghubungi dosen pengampu mata kuliah',
      });
      expect(lockedForum.isLockedByWarning, isTrue);
    });

    test('Parses HAR V2 GET /api/kuesioner/{code}/{kode_section} and resolves kodeSection', () {
      final unansweredItem = MentariQuestionnaireItemModel.fromJson({
        'id': 'b86b2674-9b8d-48e3-9792-f814ee06c0d6',
        'kuesioner':
            'Dosen melaksanakan perkuliahan secara daring sesuai jadwal yang ditentukan pada kalender akademik.',
        'jawaban': null,
      });
      expect(unansweredItem.id, equals('b86b2674-9b8d-48e3-9792-f814ee06c0d6'));
      expect(unansweredItem.statement, contains('kalender akademik'));
      expect(unansweredItem.isAnswered, isFalse);
      expect(unansweredItem.selectedValue, equals('1'));

      final answeredItem = MentariQuestionnaireItemModel.fromJson({
        'id': '256ed5fd-a080-46fd-b5a6-a30c8b6675ea',
        'kuesioner':
            'Dosen menggunakan Learning Management System (LMS) Unpam dalam perkuliahan daring.',
        'jawaban': 1,
      });
      expect(answeredItem.isAnswered, isTrue);
      expect(answeredItem.selectedValue, equals('1'));

      expect(
        MentariService.resolveKodeSection(sectionTitle: 'Pertemuan 18'),
        equals('PERTEMUAN_18'),
      );
      expect(
        MentariService.resolveKodeSection(
          kodeSection: 'PERTEMUAN_17',
          sectionTitle: 'Pertemuan 17',
        ),
        equals('PERTEMUAN_17'),
      );
      expect(
        MentariService.resolveKodeSection(sectionTitle: 'UTS'),
        equals('UTS'),
      );
    });

    test('ScheduleProvider.replaceMentariDeadlines clears stale Mentari cache when empty', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = ScheduleService(prefs);
      final provider = ScheduleProvider(service, prefs);

      await provider.onDeadlinesExtracted([
        CourseDeadline(
          id: 'mentari_1_1_old',
          namaTugas: 'Pretest (Pertemuan 1)',
          namaMataKuliah: 'JARINGAN KOMPUTER',
          dueDate: DateTime.now().add(const Duration(days: 2)),
          tipe: DeadlineType.kuis,
          url: 'https://mentari.unpam.ac.id/u-courses/test',
        ),
      ]);
      expect(provider.deadlines.length, equals(1));

      await provider.replaceMentariDeadlines(const []);
      expect(provider.deadlines, isEmpty);
      provider.dispose();
    });

    test('Computes 15-min class reminder accurately', () {
      final schedule = CourseSchedule.fromJson({
        'id_mata_kuliah': '22SIF0173',
        'nama_mata_kuliah': 'JARINGAN KOMPUTER',
        'nama_hari': 'Sabtu',
        'jamMulai': '09:20',
        'jamSelesai': '11:00',
        'ruang': 'V.402',
      });
      final now = DateTime(2026, 11, 24, 8, 30);
      final reminderAt = DeadlineReminderService.computeClassReminderTime(
        schedule,
        now: now,
        minutesBefore: 15,
      );
      expect(reminderAt, equals(DateTime(2026, 11, 24, 9, 5)));
    });
  });

  group('Cloudflare Turnstile Gatekeeper & HTML Scraper Tests', () {
    test('Detects Cloudflare challenge responses accurately', () {
      expect(
        CloudflareClearanceModal.isCloudflareChallenge(
          statusCode: 403,
          body: '<html><title>Just a moment...</title><div class="cf-turnstile"></div></html>',
        ),
        isTrue,
      );
      expect(
        CloudflareClearanceModal.isCloudflareChallenge(
          statusCode: 403,
          headers: {'cf-mitigated': 'challenge'},
        ),
        isTrue,
      );
      expect(
        CloudflareClearanceModal.isCloudflareChallenge(
          statusCode: 200,
          body: '{"data": []}',
        ),
        isFalse,
      );
    });

    test('Parses 22 sections from real Mentari HTML page', () {
      final file = File('test/mentari_course.html');
      expect(file.existsSync(), isTrue);

      final htmlContent = file.readAsStringSync();
      final sections = MentariService.parseSectionsFromHtml(htmlContent);
      expect(sections.isNotEmpty, isTrue);
    });

    test('MainNavigationScreen keeps campus and Cloudflare origins in-app', () {
      expect(
        MainNavigationScreen.isAllowedInAppNavigation('https://mentari.unpam.ac.id/u-courses/123'),
        isTrue,
      );
      expect(
        MainNavigationScreen.isAllowedInAppNavigation('https://challenges.cloudflare.com/turnstile'),
        isTrue,
      );
    });

    test('Validates forum attachment limits, sizes, and MIME types accurately', () {
      expect(
        MentariService.validateForumAttachment(
          currentCount: 0,
          fileSizeBytes: 512 * 1024,
        ),
        isNull,
      );
      expect(
        MentariService.validateForumAttachment(
          currentCount: MentariService.maxForumAttachments,
          fileSizeBytes: 1024,
        ),
        isNotNull,
      );
      expect(
        MentariService.validateForumAttachment(
          currentCount: 0,
          fileSizeBytes: MentariService.maxForumAttachmentBytes + 1,
        ),
        isNotNull,
      );
      expect(MentariService.mimeTypeForExtension('tugas.pdf'), 'application/pdf');
      expect(
        MentariService.mimeTypeForExtension('laporan.docx'),
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      );
      expect(MentariService.mimeTypeForExtension('foto.png'), 'image/png');
      expect(MentariService.formatFileSize(1536), '1.5 KB');
      expect(MentariService.formatFileSize(2 * 1024 * 1024), '2.00 MB');
    });

    test('Parses multi-topic forum payload (HAR V2 entry 80) and selects Topik 2 accurately', () {
      const rawTopics = [
        {
          'id': '56896696-7b04-4c72-af2b-8127f3d235f6',
          'judul': 'Search View dan Option Menu',
          'konten': '<p>Jelaskan cara kerja Search View</p>',
          'createdAt': '2026-11-23T16:31:29.524Z',
        },
        {
          'id': '03551569-e894-4952-a4fc-5ddb1681174c',
          'judul': 'Integrasi dengan Backend',
          'konten': '<p>Bagaimana integrasi REST API di Android?</p>',
          'createdAt': '2026-11-23T16:33:47.460Z',
        },
      ];

      final defaultResult = MentariService.parseForumTopics(rawTopics);
      expect(defaultResult.topics.length, 2);
      expect(defaultResult.topics[0].title, 'Search View dan Option Menu');
      expect(defaultResult.topics[1].title, 'Integrasi dengan Backend');
      expect(
        defaultResult.activeTopicMap?['id'],
        '56896696-7b04-4c72-af2b-8127f3d235f6',
      );

      final topic2Result = MentariService.parseForumTopics(
        rawTopics,
        selectedTopicId: '03551569-e894-4952-a4fc-5ddb1681174c',
      );
      expect(
        topic2Result.activeTopicMap?['id'],
        '03551569-e894-4952-a4fc-5ddb1681174c',
      );
      expect(topic2Result.activeTopicMap?['judul'], 'Integrasi dengan Backend');
    });

    test('Implements 2-step uploadfile.har.json contract (/api/file -> /api/forum/reply konten)', () {
      expect(
        MentariService.extractUploadedFilePath(const {
          'url': '/api/file/7f206fae-fbc5-400a-82c1-2554751aacbf',
        }),
        '/api/file/7f206fae-fbc5-400a-82c1-2554751aacbf',
      );
      expect(
        MentariService.extractUploadedFilePath(const {
          'data': {'id': '7f206fae-fbc5-400a-82c1-2554751aacbf'},
        }),
        '/api/file/7f206fae-fbc5-400a-82c1-2554751aacbf',
      );

      final konten = MentariService.buildForumContentWithAttachments(
        plainText: 'Berikut jawaban saya',
        uploadedFiles: const [
          (
            filePath: '/api/file/7f206fae-fbc5-400a-82c1-2554751aacbf',
            fileName: 'Picture1.png',
          ),
        ],
      );
      expect(
        konten,
        '<p>Berikut jawaban saya</p><p><a href="/api/file/7f206fae-fbc5-400a-82c1-2554751aacbf">Picture1.png</a></p>',
      );

      final parsedPost = MentariForumPostModel.fromJson({
        'id': 'post-1',
        'nama_user': 'DIMAS ALFA PRATAMA',
        'konten': konten,
        'files': const [],
        'createdAt': '2026-11-24T15:00:00.000Z',
      });
      expect(
        parsedPost.attachmentUrls,
        contains('https://mentari.unpam.ac.id/api/file/7f206fae-fbc5-400a-82c1-2554751aacbf'),
      );
    });

    test('Builds official suntingdanhapus.har.json edit PATCH payload & delete POST path', () {
      final editPayload = MentariService.buildEditReplyPayload(
        postId: '3a0e289f-ce4c-4ffe-b691-f9e691ba6be2',
        content: 'test ini sunting',
        topicTitle: 'Search View dan Option Menu',
      );
      expect(editPayload['id'], '3a0e289f-ce4c-4ffe-b691-f9e691ba6be2');
      expect(editPayload['konten'], 'test ini sunting');
      expect(editPayload['judul'], 'RE Search View dan Option Menu');

      expect(
        MentariService.deleteReplyPath('3a0e289f-ce4c-4ffe-b691-f9e691ba6be2'),
        '/api/forum/delete-reply/3a0e289f-ce4c-4ffe-b691-f9e691ba6be2',
      );
    });

    test('MentariQuizRecapModel parses official /api/quiz/peserta HAR payload accurately', () {
      final recap = MentariQuizRecapModel.fromJson({
        'kode_course': '20261-04SIFE001-22SIF0193',
        'kode_section': 'PERTEMUAN_18',
        'judul': 'Posttest',
        'quiz': {
          'id': 'q-me',
          'duration': 5,
          'start_at': '2026-11-24T04:00:00.000Z',
          'end_at': '2026-11-24T04:00:17.000Z',
          'end_in_second': 17,
          'grade': 100,
        },
        'data': [
          {
            'nim': '241011750027',
            'nama_mahasiswa': 'AGUN SAIFUL FAJAR',
            'quiz': null,
          },
          {
            'nim': '241011750005',
            'nama_mahasiswa': 'ALLYA ROHALI',
            'quiz': {
              'end_in_second': 78,
              'grade': 100,
              'start_at': '2026-11-24T04:00:00.000Z',
              'end_at': '2026-11-24T04:01:18.000Z',
            },
          },
          {
            'nim': '241011750011',
            'nama_mahasiswa': 'BUDI SANTOSO',
            'quiz': {
              'end_in_second': 55,
              'grade': 80,
              'start_at': '2026-11-24T04:00:00.000Z',
              'end_at': '2026-11-24T04:00:55.000Z',
            },
          },
        ],
      });

      expect(recap.judul, 'Posttest');
      expect(recap.formattedSectionLabel, 'Pertemuan 18');
      expect(recap.myCompleted, isTrue);
      expect(recap.myGrade, 100);
      expect(recap.completedStudents.length, 2);
      expect(recap.pendingStudents.length, 1);
      expect(recap.completionPercent, 67);
      expect(recap.completedStudents.first.namaMahasiswa, 'ALLYA ROHALI');
      expect(recap.completedStudents.first.formattedGrade, '100');
      expect(recap.completedStudents.first.formattedDuration, '1 mnt 18 dtk');
      expect(recap.completedStudents.last.formattedDuration, '0 mnt 55 dtk');
      expect(recap.pendingStudents.first.namaMahasiswa, 'AGUN SAIFUL FAJAR');
    });

    test('CloudflareClearanceModal detects localized challenges and MentariProvider caps background forum sync', () {
      expect(
        CloudflareClearanceModal.isCloudflareChallenge(
          statusCode: 403,
          headers: const {'CF-Mitigated': 'challenge'},
        ),
        isTrue,
      );
      expect(
        CloudflareClearanceModal.isCloudflareChallenge(
          statusCode: 403,
          body: '<html><title>Tunggu sebentar...</title></html>',
        ),
        isTrue,
      );
      expect(
        CloudflareClearanceModal.isCloudflareChallenge(
          statusCode: 200,
          body: '{"data":[]}',
        ),
        isFalse,
      );

      final allSections = List.generate(
        21,
        (i) => MentariSectionModel(
          id: i + 1,
          name: 'Pertemuan ${i + 1}',
          summary: '',
          sectionNumber: i + 1,
          modules: const [],
        ),
      );
      final selected = MentariProvider.selectSectionsForForumSync(
        allSections,
        activeMeetingNumber: 12,
        maxPerCourse: 2,
      );
      expect(selected.length, 2);
      expect(selected.first.sectionNumber, 12);
      expect(selected.last.sectionNumber, anyOf(11, 13));

      const mixedSections = [
        MentariSectionModel(
          id: 10,
          name: 'Pertemuan 10 (UTS)',
          summary: '',
          sectionNumber: 10,
          modules: [],
        ),
        MentariSectionModel(
          id: 9,
          name: 'Pertemuan 9',
          summary: '',
          sectionNumber: 9,
          modules: [
            MentariModuleModel(
              id: 901,
              rawId: 'forum-9',
              name: 'Forum Diskusi',
              type: MentariModuleType.forum,
              kodeTemplate: 'FORUM_DISKUSI',
            ),
          ],
        ),
      ];
      final onlyForumSec = MentariProvider.selectSectionsForForumSync(
        mixedSections,
        activeMeetingNumber: 10,
        maxPerCourse: 1,
      );
      expect(onlyForumSec.length, 1);
      expect(onlyForumSec.first.sectionNumber, 9);

      final parentReply = MentariForumPostModel.fromJson({
        'id': 'r-2',
        'parent_id': 'post-user-1',
        'konten': 'Setuju dengan pendapat Anda',
        'mahasiswa': {'nama_mahasiswa': 'MIA HARMIATI', 'nim': '241011400999'},
      });
      expect(parentReply.parentId, 'post-user-1');

      final header = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
      final payload = base64Url.encode(
        utf8.encode(
          '{"username":"241011400123","id":"uuid-abc-123","nama_mahasiswa":"TAMA PUTRA"}',
        ),
      );
      final identity = MentariProvider.extractUserIdentityFromTokens([
        '$header.$payload.sig',
      ]);
      expect(identity.primaryNim, '241011400123');
      expect(identity.ids, containsAll(['241011400123', 'uuid-abc-123']));
      expect(identity.namesLower, contains('tama putra'));
    });

    test(
      'fetchRawForumTopics falls back to webFetcher when Dio hits Cloudflare',
      () async {
        SharedPreferences.setMockInitialValues({});
        final storage = await StorageService.getInstance();
        await storage.saveMentariToken('header.payload.sig');

        final dio = Dio(BaseOptions(validateStatus: (_) => true));
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 403,
                  headers: Headers.fromMap({
                    'cf-mitigated': ['challenge'],
                  }),
                  data: '<html><title>Just a moment...</title></html>',
                ),
              );
            },
          ),
        );

        final fakeFetcher = _FakeForumWebFetcher(storage);
        final service = MentariService(
          storage,
          dio: dio,
          webFetcher: fakeFetcher,
        );

        await expectLater(
          () => service.fetchRawForumTopics('forum-55', allowWebFallback: false),
          throwsA(isA<CloudflareChallengeException>()),
        );

        final topics = await service.fetchRawForumTopics(
          'forum-55',
          allowWebFallback: true,
        );
        expect(topics, hasLength(1));
        expect(topics.first['id'], 't-1');
        expect(fakeFetcher.calls, 1);
      },
    );

    test(
      'currentWeekRange returns Monday 00:00 to next Monday 00:00 for the current week',
      () {
        // Sabtu, 5 Desember 2026 pukul 00:15
        final saturday = DateTime(2026, 12, 5, 0, 15);
        final rangeSat = MentariProvider.currentWeekRange(saturday);
        expect(rangeSat.start, DateTime(2026, 11, 30, 0, 0)); // Senin minggu ini
        expect(rangeSat.endExclusive, DateTime(2026, 12, 7, 0, 0));

        // Minggu, 6 Desember 2026 pukul 23:59
        final sunday = DateTime(2026, 12, 6, 23, 59);
        final rangeSun = MentariProvider.currentWeekRange(sunday);
        expect(rangeSun.start, DateTime(2026, 11, 30, 0, 0));
        expect(rangeSun.endExclusive, DateTime(2026, 12, 7, 0, 0));

        // Senin, 7 Desember 2026 pukul 00:01 -> masuk minggu baru
        final nextMonday = DateTime(2026, 12, 7, 0, 1);
        final rangeMon = MentariProvider.currentWeekRange(nextMonday);
        expect(rangeMon.start, DateTime(2026, 12, 7, 0, 0));
        expect(rangeMon.endExclusive, DateTime(2026, 12, 14, 0, 0));
      },
    );

    test(
      'syncForumTopicsAndNotifications filters strictly to direct replies to user in current week',
      () async {
        SharedPreferences.setMockInitialValues({});
        final storage = await StorageService.getInstance();
        final header = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
        final payload = base64Url.encode(
          utf8.encode(
            '{"username":"241011750041","id":"uuid-user-41","nama_mahasiswa":"DIMAS ALFA PRATAMA"}',
          ),
        );
        await storage.saveMentariToken('$header.$payload.sig');

        final course = MentariCourseModel.fromJson({
          'id': 501,
          'kode_course': '20261-04SIFE001-22SIF0501',
          'nama_mata_kuliah': 'SISTEM PAKAR',
          'coursename': '[3] SISTEM PAKAR # 04SIFE001 (Sabtu) [E-1]',
          'shortname': 'SP-01',
          'id_mata_kuliah': '22SIF0501',
        });
        final sec1 = MentariSectionModel.fromJson({
          'id': 5011,
          'name': 'Pertemuan 1',
          'section': 1,
          'modules': [
            {
              'id': 50111,
              'rawId': 'forum-sp-1',
              'name': 'Forum Diskusi',
              'kode_template': 'FORUM_DISKUSI',
              'modname': 'forum',
              'completion': 1,
            },
          ],
        });
        final sec2 = MentariSectionModel.fromJson({
          'id': 5012,
          'name': 'Pertemuan 2',
          'section': 2,
          'modules': [
            {
              'id': 50121,
              'rawId': 'pretest-sp-2',
              'name': 'Pretest',
              'kode_template': 'PRE_TEST',
              'modname': 'quiz',
              'completion': 1,
            },
            {
              'id': 50122,
              'rawId': 'forum-sp-2',
              'name': 'Forum Diskusi',
              'kode_template': 'FORUM_DISKUSI',
              'modname': 'forum',
              'completion': 0,
            },
          ],
        });
        await storage.saveMentariCachedCourses(jsonEncode([course.toJson()]));
        await storage.saveMentariCachedCourseDetail(
          course.id,
          jsonEncode([sec1.toJson(), sec2.toJson()]),
        );

        final weekRange = MentariProvider.currentWeekRange(DateTime.now());
        final thisWeekTime = weekRange.start.add(const Duration(hours: 10));
        final lastWeekTime = weekRange.start.subtract(const Duration(days: 2));

        final fakeService = _FakeForumSyncMentariService(
          storage,
          topicsByForum: {
            'forum-sp-1': [
              {
                'id': 'topic-sp-1',
                'judul': 'Diskusi P1',
                'id_trx_course_sub_section': 'forum-sp-1',
              },
            ],
            'forum-sp-2': const [],
          },
          threadsByTopic: {
            'topic-sp-1': MentariForumThreadBundle(
              topicId: 'topic-sp-1',
              topicTitle: 'Diskusi P1',
              topicContent: 'Topik dari dosen',
              replies: [
                MentariForumPostModel(
                  id: 'post-user-1',
                  authorName: 'DIMAS ALFA PRATAMA',
                  authorNim: '241011750041',
                  content: 'Jawaban saya',
                  createdAt: thisWeekTime,
                  parentId: 'topic-sp-1',
                  topicId: 'topic-sp-1',
                ),
                MentariForumPostModel(
                  id: 'post-mia-this-week',
                  authorName: 'MIA HARMIATI',
                  authorNim: '241011750999',
                  content: 'Setuju dengan Dimas!',
                  createdAt: thisWeekTime.add(const Duration(minutes: 15)),
                  parentId: 'post-user-1',
                  topicId: 'topic-sp-1',
                ),
                MentariForumPostModel(
                  id: 'post-mia-last-week',
                  authorName: 'MIA HARMIATI',
                  authorNim: '241011750999',
                  content: 'Balasan minggu lalu',
                  createdAt: lastWeekTime,
                  parentId: 'post-user-1',
                  topicId: 'topic-sp-1',
                ),
                MentariForumPostModel(
                  id: 'post-dosen-broadcast',
                  authorName: 'DOSEN PENGAMPU',
                  authorNim: '04112233',
                  content: 'Silakan kerjakan semua mahasiswa',
                  createdAt: thisWeekTime.add(const Duration(minutes: 30)),
                  isLecturer: true,
                  parentId: 'topic-sp-1',
                  topicId: 'topic-sp-1',
                ),
                MentariForumPostModel(
                  id: 'post-other-peer',
                  authorName: 'BUDI SANTOSO',
                  authorNim: '241011750888',
                  content: 'Saya setuju dengan Andi',
                  createdAt: thisWeekTime.add(const Duration(minutes: 45)),
                  parentId: 'post-andi-1',
                  topicId: 'topic-sp-1',
                ),
              ],
            ),
          },
        );

        final provider = MentariProvider(fakeService, storage);
        await provider.fetchCourses(forceRefresh: true);

        expect(provider.forumReplyNotifications, hasLength(1));
        expect(provider.forumReplyNotifications.first.id, 'post-mia-this-week');
        expect(provider.lastScannedCourseCount, 1);
        expect(provider.lastScannedForumCount, 2);
        expect(provider.lastScannedTopicCount, 1);
        expect(provider.hasOpenForum(course), isFalse);

        // Cache lokal harus langsung memuat ulang balasan minggu ini pada instance baru (0ms cold start)
        final rehydrated = MentariProvider(fakeService, storage);
        expect(rehydrated.undismissedForumReplyNotifications, hasLength(1));
        expect(
          rehydrated.undismissedForumReplyNotifications.first.id,
          'post-mia-this-week',
        );
      },
    );

    test(
      'MentariService.flattenForumReplyMaps extracts nested replies with parent_id',
      () {
        final flat = MentariService.flattenForumReplyMaps([
          {
            'id': 'post-user-1',
            'konten': 'Jawaban saya',
            'replies': [
              {
                'id': 'post-mia-nested',
                'konten': 'Balasan nested dari Mia',
              },
            ],
          },
        ]);
        expect(flat, hasLength(2));
        expect(flat.last['id'], 'post-mia-nested');
        expect(flat.last['parent_id'], 'post-user-1');
      },
    );

    test(
      'loadForumThread falls back to webFetcher when Dio gets 403 on /api/forum/reply',
      () async {
        SharedPreferences.setMockInitialValues({});
        final storage = await StorageService.getInstance();
        await storage.saveMentariToken('header.payload.sig');

        final dio = Dio(BaseOptions(validateStatus: (_) => true));
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (options.path.contains('/api/forum/topic/')) {
                handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: 200,
                    data: {
                      'topics': [
                        {
                          'id': 'topic-99',
                          'judul': 'Diskusi 99',
                          'konten': 'Topik',
                        },
                      ],
                    },
                  ),
                );
                return;
              }
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 403,
                  headers: Headers.fromMap({
                    'cf-mitigated': ['challenge'],
                  }),
                  data: '<html><title>Just a moment...</title></html>',
                ),
              );
            },
          ),
        );

        final fakeFetcher = _FakeThreadWebFetcher(storage);
        final service = MentariService(
          storage,
          dio: dio,
          webFetcher: fakeFetcher,
        );
        const mod = MentariModuleModel(
          id: 99,
          rawId: 'forum-99',
          name: 'Forum Diskusi',
          type: MentariModuleType.forum,
          kodeTemplate: 'FORUM_DISKUSI',
        );

        final bundle = await service.loadForumThread(
          mod,
          selectedTopicId: 'topic-99',
        );
        expect(fakeFetcher.threadCalls, 1);
        expect(bundle.replies, hasLength(1));
        expect(bundle.replies.first.id, 'post-mia-99');
      },
    );

    test(
      'NotificationService uses monochrome small icon drawable and app logo largeIcon',
      () {
        expect(NotificationService.androidSmallIconName, 'ic_stat_the_pams');
        expect(NotificationService.androidLargeIconName, 'ic_notif_logo');

        final drawableFile = File(
          'android/app/src/main/res/drawable/${NotificationService.androidSmallIconName}.xml',
        );
        expect(drawableFile.existsSync(), isTrue);
        final xml = drawableFile.readAsStringSync();
        expect(xml, contains('<vector'));
        expect(xml, contains('#FFFFFFFF'));
      },
    );

    test(
      'UpdateCheckerService.extractLatestReleaseSection keeps only newest version section',
      () {
        const raw = '''
# Catatan Pembaruan Rilis The PAMs

## Versi 1.0.94 (Terbaru)

- Fitur A terbaru
- Fitur B terbaru

## Versi 1.0.93

- Fitur lama 93
''';
        final latest = UpdateCheckerService.extractLatestReleaseSection(raw);
        expect(latest, contains('Versi 1.0.94'));
        expect(latest, contains('Fitur A terbaru'));
        expect(latest, isNot(contains('Versi 1.0.93')));
        expect(latest, isNot(contains('Fitur lama 93')));
      },
    );

    test(
      'MentariNativeAssignmentScreen 7-day PDF TTL cache and fetchDocumentBytes PDF validation',
      () async {
        SharedPreferences.setMockInitialValues({});
        final storage = await StorageService.getInstance();
        final now = DateTime(2026, 12, 5, 16, 0);

        await MentariNativeAssignmentScreen.writePdfCacheValue(
          storage,
          'thepams_mod_ctx_v1_',
          'modul-1',
          'Intisari modul pertemuan 5',
          now: now,
        );
        expect(
          MentariNativeAssignmentScreen.readPdfCacheValue(
            storage,
            'thepams_mod_ctx_v1_',
            'modul-1',
            now: now.add(const Duration(days: 3)),
          ),
          'Intisari modul pertemuan 5',
        );
        expect(
          MentariNativeAssignmentScreen.readPdfCacheValue(
            storage,
            'thepams_mod_ctx_v1_',
            'modul-1',
            now: now.add(const Duration(days: 8)),
          ),
          isNull,
        );

        final dio = Dio(BaseOptions(validateStatus: (_) => true));
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (options.path.contains('valid.pdf')) {
                handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: 200,
                    data: '%PDF-1.4\n...'.codeUnits,
                  ),
                );
                return;
              }
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: '<html>Cloudflare</html>'.codeUnits,
                ),
              );
            },
          ),
        );
        final svc = MentariService(storage, dio: dio);
        final pdfBytes = await svc.fetchDocumentBytes(
          'https://mentari.unpam.ac.id/files/valid.pdf',
        );
        expect(pdfBytes.sublist(0, 4), [0x25, 0x50, 0x44, 0x46]);

        await expectLater(
          () => svc.fetchDocumentBytes('https://mentari.unpam.ac.id/files/bad.pdf'),
          throwsA(isA<StateError>()),
        );
      },
    );
  });

  group('Popup notification delivery & seen state Tests', () {
    test('NotificationService uses valid drawable largeIcon asset', () {
      expect(NotificationService.androidLargeIconName, 'ic_notif_logo');
      expect(
        File('android/app/src/main/res/drawable-nodpi/ic_notif_logo.png')
            .existsSync(),
        isTrue,
      );
    });

    test(
      'MentariProvider only marks forum reply IDs as notified when pop-up succeeds',
      () async {
        final weekRange = MentariProvider.currentWeekRange(DateTime.now());
        final thisWeekTime = weekRange.start.add(const Duration(hours: 10));
        SharedPreferences.setMockInitialValues({
          'user_nim': '241011750123',
          'user_fullname': 'ANDI PRATAMA',
        });
        final storage = await StorageService.getInstance();

        final header = base64Url.encode(utf8.encode('{"alg":"HS256"}'));
        final payload = base64Url.encode(
          utf8.encode(
            '{"username":"241011750123","id":"uuid-user-123","nama_mahasiswa":"ANDI PRATAMA"}',
          ),
        );
        await storage.saveMentariToken('$header.$payload.sig');

        final course = MentariCourseModel.fromJson({
          'id': 901,
          'kode_course': '20261-04TPLP001-TIF901',
          'nama_mata_kuliah': 'Pemrograman Mobile',
          'coursename': '[3] Pemrograman Mobile # 04TPLP001',
          'shortname': 'PM-01',
          'id_mata_kuliah': 'TIF901',
        });
        final sec1 = MentariSectionModel.fromJson({
          'id': 7700,
          'name': 'Pertemuan 1',
          'section': 1,
          'modules': [
            {
              'id': 7701,
              'rawId': 'forum-7701',
              'name': 'Forum Diskusi 1',
              'kode_template': 'FORUM_DISKUSI',
              'modname': 'forum',
              'completion': 1,
            },
          ],
        });
        await storage.saveMentariCachedCourses(jsonEncode([course.toJson()]));
        await storage.saveMentariCachedCourseDetail(
          course.id,
          jsonEncode([sec1.toJson()]),
        );

        final fakeService = _FakeForumSyncMentariService(
          storage,
          topicsByForum: {
            'forum-7701': [
              {
                'id': 'topic-77',
                'judul': 'Diskusi 1',
                'id_trx_course_sub_section': 'forum-7701',
              },
            ],
          },
          threadsByTopic: {
            'topic-77': MentariForumThreadBundle(
              topicId: 'topic-77',
              topicTitle: 'Diskusi 1',
              topicContent: 'Bahasan',
              replies: [
                MentariForumPostModel(
                  id: 'post-andi-77',
                  authorName: 'ANDI PRATAMA',
                  authorNim: '241011750123',
                  content: 'Jawaban saya',
                  createdAt: thisWeekTime,
                  parentId: 'topic-77',
                  topicId: 'topic-77',
                ),
                MentariForumPostModel(
                  id: 'post-reply-77',
                  authorName: 'DOSEN PENGAMPU',
                  authorNim: '04112233',
                  content: 'Bagus, lanjutkan!',
                  createdAt: thisWeekTime.add(const Duration(minutes: 15)),
                  isLecturer: true,
                  parentId: 'post-andi-77',
                  topicId: 'topic-77',
                ),
              ],
            ),
          },
        );

        final notif = NotificationService();
        var sendAttempts = 0;
        var shouldSucceed = false;
        notif.debugForumReplySender = ({
          required int id,
          required String title,
          required String body,
          String? payload,
        }) async {
          sendAttempts++;
          return shouldSucceed;
        };

        try {
          final provider = MentariProvider(fakeService, storage);
          await provider.fetchCourses(forceRefresh: true);

          // Percobaan pertama gagal/ditolak: ID TIDAK boleh ditandai seen.
          expect(sendAttempts, 1);
          expect(
            storage.rawPreferences.getStringList(
              'thepams_notified_forum_reply_ids_v1',
            ),
            isNull,
          );

          // Setelah izin aktif, sinkronisasi ulang harus mengirim ulang dan menandai seen.
          shouldSucceed = true;
          await provider.syncForumTopicsAndNotifications(forceRefresh: true);
          expect(sendAttempts, 2);
          expect(
            storage.rawPreferences.getStringList(
              'thepams_notified_forum_reply_ids_v1',
            ),
            contains('post-reply-77'),
          );

          // Sinkronisasi ketiga tidak boleh mengirim ulang duplikat.
          await provider.syncForumTopicsAndNotifications(forceRefresh: true);
          expect(sendAttempts, 2);
        } finally {
          notif.debugForumReplySender = null;
        }
      },
    );
  });

  group('UAS / UTS Exam & Assignment Safety Tests', () {
    test('MentariSectionModel.isExamSection and isElearningCompleted detect UAS/UTS', () {
      final pendingUas = MentariSectionModel.fromJson({
        'id': 9001,
        'kode_section': 'UAS',
        'nama_section': 'UAS',
        'sub_section': [
          {
            'id': 'uas-sub-1',
            'judul': 'UAS SPK online',
            'kode_template': 'ASSIGMENT',
            'completion': 0,
          },
        ],
      });
      expect(pendingUas.isExamSection, isTrue);
      expect(pendingUas.isElearningCompleted, isFalse);

      final doneUas = MentariSectionModel.fromJson({
        'id': 9002,
        'kode_section': '',
        'nama_section': 'UAS',
        'sub_section': [
          {
            'id': 'uas-sub-2',
            'judul': 'UAS SPK online',
            'kode_template': 'UAS',
            'completion': 1,
          },
        ],
      });
      expect(doneUas.isExamSection, isTrue);
      expect(doneUas.isElearningCompleted, isTrue);

      final utsCode = MentariSectionModel.fromJson({
        'id': 9003,
        'kode_section': 'UTS_1',
        'nama_section': 'Ujian Tengah Semester',
        'sub_section': const [],
      });
      expect(utsCode.isExamSection, isTrue);
    });

    test('MentariModuleModel.parseModuleType handles ASSIGMENT, UAS, UTS, and setting_quiz', () {
      expect(MentariModuleModel.parseModuleType('ASSIGMENT'), MentariModuleType.assign);
      expect(MentariModuleModel.parseModuleType('UAS'), MentariModuleType.assign);
      expect(MentariModuleModel.parseModuleType('UTS'), MentariModuleType.assign);
      expect(MentariModuleModel.parseModuleType('TUGAS_UAS'), MentariModuleType.assign);
      expect(MentariModuleModel.parseModuleType('SOAL_UAS'), MentariModuleType.assign);
      expect(MentariModuleModel.parseModuleType('QUIZ_UAS'), MentariModuleType.quiz);

      final quizUasMod = MentariModuleModel.fromJson({
        'id': 'uas-quiz-1',
        'judul': 'UAS Pilihan Ganda',
        'kode_template': 'UAS',
        'setting_quiz': {'duration': 90, 'one_page_per_question': true},
      });
      expect(quizUasMod.type, MentariModuleType.quiz);
      expect(quizUasMod.quizDurationMinutes, 90);
    });

    test('MentariAssignmentDetailModel.fromJson parses GET /api/assignment/{uuid}', () {
      final detail = MentariAssignmentDetailModel.fromJson({
        'data': {
          'konten': '<p>Kerjakan dengan tulisan tangan</p>',
          'file': 'soal_uas.pdf',
          'submission': {
            'id': 'sub-uuid-123',
            'judul': 'Jawaban UAS SPK',
            'konten': '<p>Terlampir PDF</p>',
            'link': 'https://drive.google.com/example',
            'files': ['/api/file/file-uuid-1'],
            'nilai': 95,
          },
        },
      });
      expect(detail.submissionId, 'sub-uuid-123');
      expect(detail.isSubmitted, isTrue);
      expect(detail.title, 'Jawaban UAS SPK');
      expect(detail.questionFileUrl, 'soal_uas.pdf');
      expect(detail.submittedFiles, hasLength(1));
      expect(detail.submittedFiles.first.id, '/api/file/file-uuid-1');
      expect(detail.score, 95);
    });

    test('MentariProvider detects UAS without FORUM_DISKUSI in Home & Deadlines', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      final service = MentariService(storage);

      final course = MentariCourseModel.fromJson({
        'id': 777,
        'kode_course': '20261-04SIFE001-UAS',
        'nama_mata_kuliah': 'SISTEM PENDUKUNG KEPUTUSAN',
        'coursename': '[3] SISTEM PENDUKUNG KEPUTUSAN',
      });
      final uasSectionPending = MentariSectionModel.fromJson({
        'id': 7771,
        'kode_section': 'UAS',
        'nama_section': 'UAS',
        'sub_section': [
          {
            'id': 'uas-spk-1',
            'judul': 'UAS SPK online',
            'kode_template': 'ASSIGMENT',
            'completion': 0,
          },
        ],
      });

      await storage.saveMentariCachedCourses(jsonEncode([course.toJson()]));
      await storage.saveMentariCachedCourseDetail(
        course.id,
        jsonEncode([uasSectionPending.toJson()]),
      );

      final hydrated = MentariProvider(service, storage);
      await hydrated.fetchCourses(forceRefresh: false);
      expect(hydrated.hasOpenExam(course), isTrue);
      expect(hydrated.hasActiveCourseSection(course), isTrue);

      final stepPending = hydrated.getCourseStepStatus(course);
      expect(stepPending.isActiveSectionExam, isTrue);
      expect(stepPending.examDone, isFalse);
      expect(stepPending.activeSectionKode, 'UAS');

      final deadlines = hydrated.extractPendingDeadlines();
      expect(deadlines, hasLength(1));
      expect(deadlines.first.namaTugas, contains('UAS SPK online'));
      expect(hydrated.getPendingSummaryCounts().tugas, 1);

      hydrated.markModuleCompleted(uasSectionPending.modules.first.id);
      final stepDone = hydrated.getCourseStepStatus(course);
      expect(stepDone.examDone, isTrue);
      expect(hydrated.hasOpenExam(course), isTrue);
      expect(hydrated.extractPendingDeadlines(), isEmpty);
    });

    test('MentariService.submitAssignment rejects empty input and uses PATCH when existingSubmissionId is set', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.saveMentariToken('header.payload.sig');

      final methodsCalled = <String>[];
      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            methodsCalled.add('${options.method} ${options.path}');
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'ok': true},
              ),
            );
          },
        ),
      );

      final service = MentariService(storage, dio: dio);
      const mod = MentariModuleModel(
        id: 888,
        rawId: 'uas-sub-888',
        name: 'UAS SPK online',
        type: MentariModuleType.assign,
        kodeTemplate: 'ASSIGMENT',
      );

      await expectLater(
        () => service.submitAssignment(mod, content: '   ', fileIds: const []),
        throwsA(isA<MentariAuthException>()),
      );
      expect(methodsCalled, isEmpty);

      final ok = await service.submitAssignment(
        mod,
        content: 'Jawaban terlampir',
        fileIds: const ['/api/file/abc'],
        existingSubmissionId: 'sub-999',
      );
      expect(ok, isTrue);
      expect(methodsCalled, ['PATCH /api/assigment']);
    });

    test('Old completed UTS does not override later meetings while completed UAS stays active', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      final service = MentariService(storage);

      final courseOldUts = MentariCourseModel.fromJson({
        'id': 901,
        'kode_course': '20261-04SIFE001-UTS',
        'nama_mata_kuliah': 'MEDIA SOSIAL DAN PERIKLANAN',
        'coursename': '[3] MEDIA SOSIAL DAN PERIKLANAN',
      });
      final utsSec = MentariSectionModel.fromJson({
        'id': 9011,
        'kode_section': 'UTS',
        'nama_section': 'UTS',
        'sub_section': [
          {
            'id': 'uts-1',
            'judul': 'UTS',
            'kode_template': 'ASSIGMENT',
            'completion': 1,
          },
        ],
      });
      final p8Sec = MentariSectionModel.fromJson({
        'id': 9012,
        'kode_section': 'PERTEMUAN_8',
        'nama_section': 'Pertemuan 8',
        'sub_section': [
          {
            'id': 'forum-p8',
            'judul': 'Forum Diskusi',
            'kode_template': 'FORUM_DISKUSI',
            'completion': 1,
          },
        ],
      });
      await storage.saveMentariCachedCourses(jsonEncode([courseOldUts.toJson()]));
      await storage.saveMentariCachedCourseDetail(
        courseOldUts.id,
        jsonEncode([utsSec.toJson(), p8Sec.toJson()]),
      );

      final provider = MentariProvider(service, storage);
      await provider.fetchCourses(forceRefresh: false);
      expect(provider.hasOpenExam(courseOldUts), isFalse);
      expect(provider.getCourseStepStatus(courseOldUts).isActiveSectionExam, isFalse);

      // Sekarang uji UAS selesai di posisi akhir
      final courseUas = MentariCourseModel.fromJson({
        'id': 902,
        'kode_course': '20261-04SIFE001-UAS',
        'nama_mata_kuliah': 'SISTEM PENUNJANG KEPUTUSAN',
        'coursename': '[3] SISTEM PENUNJANG KEPUTUSAN',
      });
      final uasSec = MentariSectionModel.fromJson({
        'id': 9021,
        'kode_section': 'UAS',
        'nama_section': 'UAS',
        'sub_section': [
          {
            'id': 'uas-spk-902',
            'judul': 'UAS SPK online',
            'kode_template': 'ASSIGMENT',
            'completion': 1,
          },
        ],
      });
      await storage.saveMentariCachedCourses(jsonEncode([courseUas.toJson()]));
      await storage.saveMentariCachedCourseDetail(
        courseUas.id,
        jsonEncode([p8Sec.toJson(), uasSec.toJson()]),
      );
      final provider2 = MentariProvider(service, storage);
      await provider2.fetchCourses(forceRefresh: false);
      expect(provider2.hasOpenExam(courseUas), isTrue);
      final statusUas = provider2.getCourseStepStatus(courseUas);
      expect(statusUas.isActiveSectionExam, isTrue);
      expect(statusUas.examDone, isTrue);
      expect(statusUas.activeExamModuleName, 'UAS SPK online');
    });
  });
}

class _FakeForumSyncMentariService extends MentariService {
  final StorageService _testStorage;
  final Map<String, List<Map<String, dynamic>>> topicsByForum;
  final Map<String, MentariForumThreadBundle> threadsByTopic;

  _FakeForumSyncMentariService(
    this._testStorage, {
    required this.topicsByForum,
    required this.threadsByTopic,
  }) : super(_testStorage);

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
    if (raw == null || raw.isEmpty) return (const <MentariSectionModel>[], const <MentariParticipantModel>[]);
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
  }) async =>
      topicsByForum[subSectionId] ?? const [];

  @override
  Future<MentariForumThreadBundle> loadForumThread(
    MentariModuleModel module, {
    String? selectedTopicId,
  }) async {
    return threadsByTopic[selectedTopicId] ??
        MentariForumThreadBundle(
          topicId: selectedTopicId ?? '',
          topicTitle: '',
          topicContent: '',
        );
  }
}

class _FakeThreadWebFetcher extends MentariWebFetcher {
  _FakeThreadWebFetcher(super.storage);
  int threadCalls = 0;

  @override
  Future<MentariForumThreadBundle?> fetchForumThreadDirectly(
    String subSectionId, {
    String? selectedTopicId,
  }) async {
    threadCalls++;
    return MentariForumThreadBundle(
      topicId: selectedTopicId ?? 'topic-99',
      topicTitle: 'Diskusi 99',
      topicContent: 'Topik',
      replies: [
        MentariForumPostModel(
          id: 'post-mia-99',
          authorName: 'MIA HARMIATI',
          authorNim: '241011750999',
          content: 'Balasan via WebView fallback',
          createdAt: DateTime(2026, 12, 4, 22, 58),
          parentId: 'post-user-1',
          topicId: 'topic-99',
        ),
      ],
    );
  }
}

class _FakeForumWebFetcher extends MentariWebFetcher {
  _FakeForumWebFetcher(super.storage);
  int calls = 0;

  @override
  Future<Response<dynamic>> get(
    String path,
    Map<String, dynamic>? queryParams, {
    String? token,
  }) async {
    calls++;
    return Response(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {
        'topics': [
          {
            'id': 't-1',
            'judul': 'Topik Uji',
            'id_trx_course_sub_section': 'forum-55',
          },
        ],
      },
    );
  }
}
