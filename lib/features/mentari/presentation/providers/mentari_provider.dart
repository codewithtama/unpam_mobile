import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../academic/domain/models/student_biodata_model.dart';
import '../../../schedule/domain/models/schedule_model.dart';
import '../../data/mentari_service.dart';
import '../../domain/models/mentari_course_model.dart';
import '../../domain/models/mentari_interactive_models.dart';
import '../../domain/models/mentari_module_model.dart';
import '../../domain/models/mentari_section_model.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';
class MentariProvider extends ChangeNotifier {
  final MentariService _service;
  final StorageService _storage;

  List<MentariCourseModel> _courses = [];
  final Map<int, List<MentariSectionModel>> _courseSections = {};
  final Map<int, List<MentariParticipantModel>> _courseParticipants = {};
  final Set<int> _completedModuleIds = {};
  /// Set ID sub_section `FORUM_DISKUSI` yang sudah diverifikasi memiliki topik dari dosen (`forumWithTopics` di `token.js`)
  final Set<String> _activeForumIds = {};
  /// Set ID sub_section `FORUM_DISKUSI` yang masih kosong/belum dibuka dosen (`emptyForumIds` di `taskSnapshot.js`)
  final Set<String> _emptyForumIds = {};
  List<MentariForumReplyNotificationModel> _forumReplyNotifications = [];
  final Set<String> _dismissedForumReplyIds = {};
  List<ThePamsNoticeModel> _notices = [];
  final Set<String> _readNoticeIds = {};
  bool _isLoadingCourses = false;
  bool _isLoadingSections = false;
  bool _isPrefetchingDetails = false;
  Future<void>? _prefetchFuture;
  bool _isSyncingTopicsAndNotifs = false;
  int _lastScannedCourseCount = 0;
  int _lastScannedForumCount = 0;
  int _lastScannedTopicCount = 0;
  int _lastScannedReplyCount = 0;
  String? _lastForumScanNote;
  DateTime? _lastForumScanCompletedAt;
  bool _needsCloudflareVerify = false;

  void _markCloudflareNeeded() {
    if (_needsCloudflareVerify) return;
    _needsCloudflareVerify = true;
    notifyListeners();
  }
  String? _error;
  DateTime? _lastSyncedAt;
  VoidCallback? onCoursesOrSectionsSynced;

  MentariProvider(this._service, this._storage) {
    _hydrateFromCache();
  }

  MentariService get service => _service;
  /// Saring kursus non-perkuliahan seperti PKKMB persis `taskSnapshot.js`
  List<MentariCourseModel> get courses =>
      _courses.where((c) => !c.isPkkmbCourse).toList();
  bool get hasCourses => courses.isNotEmpty;
  bool get isLoading => _isLoadingCourses || _isLoadingSections;
  bool get isLoadingCourses => _isLoadingCourses;
  bool get isLoadingSections => _isLoadingSections;
  bool get isSyncingTopicsAndNotifs => _isSyncingTopicsAndNotifs;
  int get lastScannedCourseCount => _lastScannedCourseCount;
  int get lastScannedForumCount => _lastScannedForumCount;
  int get lastScannedTopicCount => _lastScannedTopicCount;
  int get lastScannedReplyCount => _lastScannedReplyCount;
  String? get lastForumScanNote => _lastForumScanNote;
  DateTime? get lastForumScanCompletedAt => _lastForumScanCompletedAt;
  bool get needsCloudflareVerify => _needsCloudflareVerify;
  String? get error => _error;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String get syncStatusLabel {
    final synced = _lastSyncedAt;
    if (synced == null) {
      return _courses.isNotEmpty ? 'Data tersimpan di perangkat' : 'Belum disinkronkan';
    }
    final diff = DateTime.now().difference(synced);
    if (diff.inSeconds < 60) return 'Sinkron baru saja';
    if (diff.inMinutes < 60) return 'Sinkron ${diff.inMinutes} mnt lalu';
    return 'Sinkron ${diff.inHours} jam lalu';
  }
  bool get hasActiveSession => _service.hasActiveSession || _courses.isNotEmpty;

  List<MentariForumReplyNotificationModel> get forumReplyNotifications =>
      _forumReplyNotifications;
  List<MentariForumReplyNotificationModel>
      get undismissedForumReplyNotifications => _forumReplyNotifications
          .where((n) => !_dismissedForumReplyIds.contains(n.id))
          .toList();

  void dismissForumReplyNotification(String id) {
    if (_dismissedForumReplyIds.add(id)) {
      _storage.saveCachedJson(
        'thepams_dismissed_forum_replies_v2',
        jsonEncode(_dismissedForumReplyIds.take(150).toList()),
      );
      notifyListeners();
    }
  }
  List<ThePamsNoticeModel> get notices => _notices;
  int get unreadNoticeCount =>
      _notices.where((n) => !_readNoticeIds.contains(n.id)).length;

  bool isNoticeRead(String id) => _readNoticeIds.contains(id);

  void markNoticeRead(String id) {
    if (_readNoticeIds.add(id)) {
      _storage.saveCachedJson(
        'mentari_read_notices',
        jsonEncode(_readNoticeIds.toList()),
      );
      notifyListeners();
    }
  }

  void markAllNoticesRead() {
    for (final n in _notices) {
      _readNoticeIds.add(n.id);
    }
    _storage.saveCachedJson(
      'mentari_read_notices',
      jsonEncode(_readNoticeIds.toList()),
    );
    notifyListeners();
  }

  List<MentariSectionModel> getSectionsForCourse(int courseId) =>
      _courseSections[courseId] ?? const [];

  /// Mengembalikan true jika pertemuan aktif pada mata kuliah memiliki forum diskusi
  /// yang sudah terverifikasi memiliki topik terbuka dari dosen.
  bool hasOpenForum(MentariCourseModel course) {
    final secs = _courseSections[course.id] ?? course.sections;
    if (secs.isEmpty) return false;
    final step = getCourseStepStatus(course);
    if (!step.hasLoadedSections || step.forumNotOpenedByLecturer) {
      return false;
    }
    final activeSec = secs.cast<MentariSectionModel?>().firstWhere(
          (s) => s != null && s.sectionNumber == step.activeMeetingNumber,
          orElse: () => null,
        );
    final targetSecs = activeSec != null ? [activeSec] : secs;
    for (final sec in targetSecs) {
      for (final mod in sec.modules) {
        final isForum = mod.type == MentariModuleType.forum ||
            mod.kodeTemplate.toUpperCase() == 'FORUM_DISKUSI';
        if (isForum &&
            mod.rawId.isNotEmpty &&
            !mod.isLockedByWarning &&
            isForumVerifiedActive(mod.rawId)) {
          return true;
        }
      }
    }
    return false;
  }

  bool _isCurrentActiveExamSection(List<MentariSectionModel> secs, int index) {
    final sec = secs[index];
    if (!sec.isExamSection) return false;
    final examMods = sec.modules
        .where(
          (mod) =>
              mod.rawId.isNotEmpty &&
              !mod.isLockedByWarning &&
              (mod.type == MentariModuleType.assign ||
                  mod.type == MentariModuleType.quiz),
        )
        .toList();
    if (examMods.isEmpty) return false;
    if (examMods.any((mod) => !isModuleCompleted(mod))) {
      return true;
    }
    // Jika ujian sudah selesai, anggap aktif hanya jika belum ada pertemuan lebih baru yang berjalan/selesai.
    for (var j = index + 1; j < secs.length; j++) {
      final hasNewerActivity = secs[j].modules.any(
            (m) =>
                isModuleCompleted(m) ||
                (m.rawId.isNotEmpty && isForumVerifiedActive(m.rawId)),
          );
      if (hasNewerActivity) return false;
    }
    return true;
  }

  /// Mengembalikan true jika mata kuliah memiliki section ujian (UTS/UAS)
  /// yang sedang aktif (belum selesai, atau sudah selesai di posisi terbaru).
  bool hasOpenExam(MentariCourseModel course) {
    final secs = _courseSections[course.id] ?? course.sections;
    for (var i = 0; i < secs.length; i++) {
      if (_isCurrentActiveExamSection(secs, i)) return true;
    }
    return false;
  }

  /// Mengembalikan true jika mata kuliah memiliki forum diskusi atau ujian (UTS/UAS) terbuka.
  bool hasActiveCourseSection(MentariCourseModel course) =>
      hasOpenForum(course) || hasOpenExam(course);

  List<MentariParticipantModel> getParticipantsForCourse(int courseId) {
    final list = List<MentariParticipantModel>.from(
      _courseParticipants[courseId] ?? const [],
    );
    list.sort(
      (a, b) => a.namaMahasiswa
          .toLowerCase()
          .compareTo(b.namaMahasiswa.toLowerCase()),
    );
    return list;
  }

  /// Gabungkan seluruh teman sekelas unik berdasarkan NIM di semua mata kuliah,
  /// diurutkan sesuai abjad A-Z (persis fungsi `mhs()` di `token.js`).
  List<MentariParticipantModel> get allUniqueClassmates {
    final seenNims = <String>{};
    final all = <MentariParticipantModel>[];
    for (final c in courses) {
      final list = _courseParticipants[c.id] ?? const [];
      for (final p in list) {
        final cleanNim = p.nim.trim();
        if (cleanNim.isNotEmpty && seenNims.add(cleanNim)) {
          all.add(p);
        }
      }
    }
    all.sort(
      (a, b) => a.namaMahasiswa
          .toLowerCase()
          .compareTo(b.namaMahasiswa.toLowerCase()),
    );
    return all;
  }

  /// Format nama mahasiswa menjadi Title Case rapi seperti `formatStudentName` di `taskSnapshot.js`
  static String formatStudentName(String raw) {
    final clean = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) return 'Mahasiswa UNPAM';
    return clean
        .split(' ')
        .map((w) => w.isEmpty
            ? ''
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  /// Apakah forum pada pertemuan ini sudah diverifikasi kosong/belum dibuka oleh dosen
  bool isForumVerifiedEmpty(String forumRawId) =>
      forumRawId.isNotEmpty && _emptyForumIds.contains(forumRawId);

  @visibleForTesting
  void markForumTopicVerifiedForTest(String forumRawId, {required bool hasTopic}) {
    if (hasTopic) {
      _activeForumIds.add(forumRawId);
      _emptyForumIds.remove(forumRawId);
    } else {
      _emptyForumIds.add(forumRawId);
      _activeForumIds.remove(forumRawId);
    }
    notifyListeners();
  }

  @visibleForTesting
  void setForumReplyNotificationsForTest(
    List<MentariForumReplyNotificationModel> items,
  ) {
    _forumReplyNotifications = List.of(items);
    notifyListeners();
  }

  /// Apakah forum pada pertemuan ini sudah diverifikasi memiliki topik aktif dari dosen
  bool isForumVerifiedActive(String forumRawId) =>
      forumRawId.isNotEmpty && _activeForumIds.contains(forumRawId);

  bool isModuleCompleted(MentariModuleModel module) =>
      module.isCompleted || _completedModuleIds.contains(module.id);

  ({
    bool hasLoadedSections,
    bool pretestDone,
    bool forumDone,
    bool forumNotOpenedByLecturer,
    bool posttestDone,
    bool questionnaireDone,
    bool isActiveSectionExam,
    bool examDone,
    int progressPercent,
    int completedActivitiesCount,
    int totalActivitiesCount,
    int activeMeetingNumber,
    int totalMeetingsCount,
    String? activeSectionName,
    String? activeSectionKode,
    String? activeExamModuleName,
  }) getCourseStepStatus(MentariCourseModel course) {
    final sections = _courseSections[course.id] ?? course.sections;
    if (sections.isEmpty) {
      return (
        hasLoadedSections: false,
        pretestDone: false,
        forumDone: false,
        forumNotOpenedByLecturer: false,
        posttestDone: false,
        questionnaireDone: false,
        isActiveSectionExam: false,
        examDone: false,
        progressPercent: course.calculatedProgress,
        completedActivitiesCount: 0,
        totalActivitiesCount: 0,
        activeMeetingNumber: 0,
        totalMeetingsCount: 0,
        activeSectionName: null,
        activeSectionKode: null,
        activeExamModuleName: null,
      );
    }

    final allModules = sections.expand((s) => s.modules).toList();
    final totalActivitiesCount = allModules.length;
    final completedActivitiesCount = allModules.where(isModuleCompleted).length;

    final allPublished = allModules.where((m) => m.rawId.isNotEmpty).toList();
    final totalCount = allPublished.isNotEmpty ? allPublished.length : totalActivitiesCount;
    final doneCount = (allPublished.isNotEmpty ? allPublished : allModules)
        .where(isModuleCompleted)
        .length;
    final progressPercent = course.progress ??
        (totalCount == 0 ? 0 : ((doneCount / totalCount) * 100).round().clamp(0, 100));

    final meetingSections = sections.where((s) => s.sectionNumber > 0).toList();
    final totalMeetingsCount = meetingSections.isNotEmpty ? meetingSections.length : sections.length;

    bool isPretest(MentariModuleModel m) =>
        m.kodeTemplate.toUpperCase() == 'PRE_TEST' ||
        m.name.toLowerCase().contains('pretest');
    bool isForum(MentariModuleModel m) =>
        m.type == MentariModuleType.forum ||
        m.kodeTemplate.toUpperCase() == 'FORUM_DISKUSI';
    bool isPosttest(MentariModuleModel m) =>
        m.kodeTemplate.toUpperCase() == 'POST_TEST' ||
        m.name.toLowerCase().contains('posttest');
    bool isInteractive(MentariModuleModel m) =>
        m.rawId.isNotEmpty && (isPretest(m) || isForum(m) || isPosttest(m));

    bool isSectionUnlocked(MentariSectionModel s) {
      final interactiveMods = s.modules.where(isInteractive).toList();
      if (interactiveMods.isEmpty) return false;
      final hasUnlockedInteractive =
          interactiveMods.any((m) => !m.isLockedByWarning);
      if (!hasUnlockedInteractive) return false;
      final forumMod = s.modules.cast<MentariModuleModel?>().firstWhere(
            (m) => m != null && isForum(m) && m.rawId.isNotEmpty,
            orElse: () => null,
          );
      if (forumMod != null && isForumVerifiedEmpty(forumMod.rawId)) {
        return false;
      }
      return true;
    }

    bool isExamInteractive(MentariModuleModel m) =>
        m.rawId.isNotEmpty &&
        !m.isLockedByWarning &&
        (m.type == MentariModuleType.assign || m.type == MentariModuleType.quiz);

    MentariSectionModel? activeSection;
    // 0. Prioritaskan section ujian (UAS/UTS) yang terbuka & belum selesai
    for (var i = sections.length - 1; i >= 0; i--) {
      final s = sections[i];
      if (s.isExamSection &&
          s.modules.any((m) => isExamInteractive(m) && !isModuleCompleted(m))) {
        activeSection = s;
        break;
      }
    }

    // 1. Prioritaskan pertemuan TERBARU (dari belakang) yang forumnya sudah terverifikasi dibuka dosen & belum selesai
    if (activeSection == null) {
      for (var i = sections.length - 1; i >= 0; i--) {
        final s = sections[i];
        if (s.modules.any((m) =>
            m.rawId.isNotEmpty &&
            isForum(m) &&
            !m.isLockedByWarning &&
            !isForumVerifiedEmpty(m.rawId) &&
            isForumVerifiedActive(m.rawId) &&
            !isModuleCompleted(m))) {
          activeSection = s;
          break;
        }
      }
    }

    // 1b. Jika tidak ada forum aktif yang belum selesai, cek section ujian (UAS/UTS) yang sudah selesai di posisi terbaru
    if (activeSection == null) {
      for (var i = sections.length - 1; i >= 0; i--) {
        if (_isCurrentActiveExamSection(sections, i)) {
          activeSection = sections[i];
          break;
        }
      }
    }

    // 2. Cari pertemuan TERBARU yang sudah memiliki aktivitas selesai
    if (activeSection == null) {
      var lastDoneIdx = -1;
      for (var i = 0; i < sections.length; i++) {
        if (sections[i]
            .modules
            .any((m) => isInteractive(m) && isModuleCompleted(m))) {
          lastDoneIdx = i;
        }
      }
      if (lastDoneIdx >= 0) {
        final lastSec = sections[lastDoneIdx];
        final hasPendingInLast = lastSec.modules.any(
          (m) =>
              isInteractive(m) && !m.isLockedByWarning && !isModuleCompleted(m),
        );
        if (hasPendingInLast) {
          activeSection = lastSec;
        } else if (lastDoneIdx + 1 < sections.length &&
            isSectionUnlocked(sections[lastDoneIdx + 1])) {
          activeSection = sections[lastDoneIdx + 1];
        } else {
          activeSection = lastSec;
        }
      }
    }

    // 3. Fallback bila belum ada aktivitas selesai: pertemuan pertama yang tidak terkunci
    activeSection ??= sections.cast<MentariSectionModel?>().firstWhere(
          (s) => s != null && isSectionUnlocked(s),
          orElse: () => null,
        );
    activeSection ??= sections.cast<MentariSectionModel?>().firstWhere(
          (s) => s != null && s.modules.any(isInteractive),
          orElse: () => sections.first,
        );

    final mods = activeSection?.modules ?? const <MentariModuleModel>[];
    final pretestDone = mods.any((m) => isPretest(m) && isModuleCompleted(m));
    final forumMods = mods.where(isForum).toList();
    final forumDone = forumMods.any(isModuleCompleted);
    final forumNotOpenedByLecturer = !forumDone &&
        (forumMods.isEmpty ||
            forumMods.every((m) =>
                m.rawId.isEmpty ||
                isForumVerifiedEmpty(m.rawId) ||
                (m.warningAlert != null && m.warningAlert!.trim().isNotEmpty)));
    final posttestDone = mods.any((m) => isPosttest(m) && isModuleCompleted(m));
    final questionnaireDone = mods.any(
      (m) =>
          (m.type == MentariModuleType.questionnaire ||
              m.kodeTemplate.toUpperCase() == 'KUESIONER' ||
              m.name.toLowerCase().contains('kuesioner')) &&
          isModuleCompleted(m),
    );

    final isActiveSectionExam = activeSection?.isExamSection ?? false;
    final examMods = mods.where(isExamInteractive).toList();
    final examDone =
        isActiveSectionExam && examMods.isNotEmpty && examMods.every(isModuleCompleted);
    final activeExamModuleName =
        isActiveSectionExam && examMods.isNotEmpty ? examMods.first.name : null;

    final activeMeetingNumber = (activeSection?.sectionNumber ?? 0) > 0
        ? activeSection!.sectionNumber
        : (isActiveSectionExam ? 0 : 1);

    return (
      hasLoadedSections: true,
      pretestDone: pretestDone,
      forumDone: forumDone,
      forumNotOpenedByLecturer: forumNotOpenedByLecturer,
      posttestDone: posttestDone,
      questionnaireDone: questionnaireDone,
      isActiveSectionExam: isActiveSectionExam,
      examDone: examDone,
      progressPercent: progressPercent,
      completedActivitiesCount: completedActivitiesCount,
      totalActivitiesCount: totalActivitiesCount,
      activeMeetingNumber: activeMeetingNumber,
      totalMeetingsCount: totalMeetingsCount,
      activeSectionName: activeSection?.name,
      activeSectionKode: activeSection?.kodeSection,
      activeExamModuleName: activeExamModuleName,
    );
  }

  void _hydrateSectionsFromCache(List<MentariCourseModel> courses) {
    for (final course in courses) {
      if (_courseSections[course.id]?.isNotEmpty == true) continue;
      final cachedJson = _storage.getMentariCachedCourseDetail(course.id);
      if (cachedJson == null || cachedJson.isEmpty) continue;
      try {
        final list = jsonDecode(cachedJson) as List<dynamic>;
        final parsed = list
            .whereType<Map<String, dynamic>>()
            .map(MentariSectionModel.fromJson)
            .toList();
        if (parsed.isNotEmpty) {
          _courseSections[course.id] = parsed;
        }
      } catch (err) {
        AppLogger.warn('MentariProvider', err);
      }
      final cachedParticipants =
          _storage.getCachedJson('mentari_participants_${course.id}');
      if (cachedParticipants != null && cachedParticipants.isNotEmpty) {
        try {
          final pList = jsonDecode(cachedParticipants) as List<dynamic>;
          final parsedP = pList
              .whereType<Map<String, dynamic>>()
              .map(MentariParticipantModel.fromJson)
              .toList();
          if (parsedP.isNotEmpty) {
            _courseParticipants[course.id] = parsedP;
          }
        } catch (err) {
          AppLogger.warn('MentariProvider', err);
        }
      }
    }
  }

  /// Mengekstrak seluruh aktivitas E-Learning (Pretest, Forum, Posttest, Tugas, Kuesioner)
  /// menggunakan aturan `computeDashboardSnapshot` dari `taskSnapshot.js` & `token.js`:
  /// - Abaikan kursus PKKMB.
  /// - Pertemuan tanpa `FORUM_DISKUSI` adalah silabus/header -> abaikan.
  /// - Jika `FORUM_DISKUSI` pada pertemuan tersebut sudah dicek ke `/api/forum/topic/{id}` dan kosong (`_emptyForumIds`),
  ///   artinya pertemuan belum dibuka oleh dosen -> jangan hitung sebagai tanggungan tugas!
  List<CourseDeadline> extractPendingDeadlines() {
    final result = <CourseDeadline>[];
    final now = DateTime.now();

    for (final course in courses) {
      final sections = _courseSections[course.id] ?? course.sections;
      if (sections.isEmpty) continue;

      final step = getCourseStepStatus(course);
      final activeNum = step.activeMeetingNumber;

      for (final section in sections) {
        if (section.sectionNumber <= 0 && !section.isExamSection) continue;

        final forumMod =
            section.modules.cast<MentariModuleModel?>().firstWhere(
                  (m) =>
                      m != null &&
                      (m.type == MentariModuleType.forum ||
                          m.kodeTemplate.toUpperCase() == 'FORUM_DISKUSI') &&
                      m.rawId.isNotEmpty,
                  orElse: () => null,
                );
        // Hanya hitung pertemuan reguler jika forum diskusi sudah dibuka dosen.
        // Section ujian (UTS/UAS) tidak memiliki forum diskusi, jadi tetap dihitung.
        final hasOpenedTopic =
            forumMod != null && isForumVerifiedActive(forumMod.rawId);
        if (!section.isExamSection && !hasOpenedTopic) continue;
        if (section.isElearningCompleted) continue;
        if (!section.isExamSection &&
            forumMod != null &&
            isForumVerifiedEmpty(forumMod.rawId)) {
          continue;
        }

        for (final mod in section.modules) {
          if (mod.rawId.isEmpty || isModuleCompleted(mod)) continue;
          if (mod.isLockedByWarning ||
              (mod.warningAlert != null &&
                  mod.warningAlert!.trim().isNotEmpty)) {
            continue;
          }
          // Jika forum pada pertemuan ini belum dibuka dosen, hanya penugasan yang punya soal/file yang masuk notifikasi
          if (!section.isExamSection &&
              !hasOpenedTopic &&
              mod.type != MentariModuleType.assign) {
            continue;
          }
          final isInteractive = mod.type == MentariModuleType.quiz ||
              mod.type == MentariModuleType.forum ||
              mod.type == MentariModuleType.questionnaire ||
              mod.type == MentariModuleType.assign;
          if (!isInteractive) continue;

          // Untuk PENUGASAN_TERSTRUKTUR reguler, pastikan memiliki konten/soal seperti isValidAssignmentSub di taskSnapshot.js.
          // Untuk section ujian (UTS/UAS), tetap tampilkan karena detail soal/file dapat dimuat dari /api/assignment/{uuid}.
          if (mod.type == MentariModuleType.assign && !section.isExamSection) {
            final hasTaskContent = (mod.fileUrl?.trim().isNotEmpty == true) ||
                (mod.description != null &&
                    MentariQuizQuestionModel.stripHtml(mod.description!)
                        .isNotEmpty);
            if (!hasTaskContent) continue;
          }

          final DeadlineType dtype = switch (mod.type) {
            MentariModuleType.quiz => DeadlineType.kuis,
            MentariModuleType.assign => DeadlineType.tugas,
            MentariModuleType.forum => DeadlineType.tugas,
            MentariModuleType.questionnaire => DeadlineType.lainnya,
            _ => DeadlineType.lainnya,
          };

          final daysOffset =
              (section.sectionNumber - activeNum).clamp(0, 14) + 2;
          final due = mod.dueDate ??
              DateTime(now.year, now.month, now.day, 23, 59)
                  .add(Duration(days: daysOffset));

          result.add(
            CourseDeadline(
              id: 'mentari_${course.id}_${section.sectionNumber}_${mod.rawId}',
              namaTugas: '${mod.name} (${section.name})',
              namaMataKuliah: course.cleanTitle,
              dueDate: due,
              tipe: dtype,
              url:
                  'https://mentari.unpam.ac.id/u-courses/${course.courseCode ?? course.idNumber}',
            ),
          );
        }
      }
    }
    result.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return result;
  }

  /// Ringkasan jumlah tanggungan per kategori persis `getPendingSummary` di `background.js`
  ({int total, int quiz, int forum, int tugas, int kuesioner})
      getPendingSummaryCounts() {
    var quizCount = 0;
    var forumCount = 0;
    var tugasCount = 0;
    var kuesionerCount = 0;

    for (final course in courses) {
      final sections = _courseSections[course.id] ?? course.sections;
      for (final section in sections) {
        if (section.sectionNumber <= 0 && !section.isExamSection) continue;
        final forumMod =
            section.modules.cast<MentariModuleModel?>().firstWhere(
                  (m) =>
                      m != null &&
                      (m.type == MentariModuleType.forum ||
                          m.kodeTemplate.toUpperCase() == 'FORUM_DISKUSI') &&
                      m.rawId.isNotEmpty,
                  orElse: () => null,
                );
        final hasOpenedTopic =
            forumMod != null && isForumVerifiedActive(forumMod.rawId);
        if (!section.isExamSection && !hasOpenedTopic) continue;
        if (section.isElearningCompleted) continue;

        for (final mod in section.modules) {
          if (mod.rawId.isEmpty || isModuleCompleted(mod)) continue;
          if (mod.isLockedByWarning ||
              (mod.warningAlert != null &&
                  mod.warningAlert!.trim().isNotEmpty)) {
            continue;
          }
          if (mod.type == MentariModuleType.quiz) {
            quizCount++;
          } else if (mod.type == MentariModuleType.forum) {
            forumCount++;
          } else if (mod.type == MentariModuleType.assign) {
            final hasTaskContent = section.isExamSection ||
                (mod.fileUrl?.trim().isNotEmpty == true) ||
                (mod.description != null &&
                    MentariQuizQuestionModel.stripHtml(mod.description!)
                        .isNotEmpty);
            if (hasTaskContent) tugasCount++;
          } else if (mod.type == MentariModuleType.questionnaire) {
            kuesionerCount++;
          }
        }
      }
    }
    final total = quizCount + forumCount + tugasCount + kuesionerCount;
    return (
      total: total,
      quiz: quizCount,
      forum: forumCount,
      tugas: tugasCount,
      kuesioner: kuesionerCount,
    );
  }

  /// Melengkapi biodata mahasiswa (`idKelas`, `sksSemesterBerjalan`, `semester`, `alamatEmail`, `noHpMahasiswa`)
  /// menggunakan metadata kursus & daftar peserta dari Mentari LMS jika API My UNPAM belum merespons.
  StudentBiodata? enrichBiodataFromCourses(StudentBiodata? base) {
    if (_courses.isEmpty && base == null) return null;
    final nim = base?.nim ?? '';

    String? idKelas = base?.idKelas;
    if (idKelas == null || idKelas.isEmpty || idKelas == '-') {
      for (final c in _courses) {
        if (c.idKelas != null && c.idKelas!.trim().isNotEmpty) {
          idKelas = c.idKelas!.trim();
          break;
        }
      }
    }

    String? semester = base?.semester;
    if ((semester == null || semester.isEmpty) &&
        idKelas != null &&
        idKelas.length >= 2) {
      final parsedSem = int.tryParse(idKelas.substring(0, 2));
      if (parsedSem != null && parsedSem > 0) {
        semester = '$parsedSem';
      }
    }

    String? sks = base?.sksSemesterBerjalan;
    if (sks == null || sks.isEmpty || sks == '0') {
      final totalSks =
          _courses.fold<int>(0, (sum, c) => sum + (c.sks ?? 0));
      if (totalSks > 0) sks = '$totalSks';
    }

    String? email = base?.alamatEmail;
    String? phone = base?.noHpMahasiswa;
    String? name = base?.namaMahasiswa;
    if (nim.isNotEmpty) {
      for (final list in _courseParticipants.values) {
        for (final p in list) {
          if (p.nim == nim) {
            if ((name == null || name.isEmpty || name == 'MAHASISWA UNPAM') &&
                p.namaMahasiswa.isNotEmpty) {
              name = p.namaMahasiswa;
            }
            if ((email == null || email.isEmpty) &&
                p.alamatEmail.isNotEmpty &&
                p.alamatEmail != '-') {
              email = p.alamatEmail;
            }
            if ((phone == null || phone.isEmpty) &&
                p.noHpMahasiswa.isNotEmpty &&
                p.noHpMahasiswa != '-') {
              phone = p.noHpMahasiswa;
            }
            break;
          }
        }
      }
    }

    if (base == null && (name == null || name.isEmpty)) return null;

    return StudentBiodata(
      nim: nim,
      namaMahasiswa: name ?? 'MAHASISWA UNPAM',
      alamatMahasiswa: base?.alamatMahasiswa,
      tempatLahirMahasiswa: base?.tempatLahirMahasiswa,
      tanggalLahirMahasiswa: base?.tanggalLahirMahasiswa,
      noIdentitas: base?.noIdentitas,
      noTeleponMahasiswa: base?.noTeleponMahasiswa,
      noHpMahasiswa: phone,
      alamatEmail: email,
      tanggalDiterima: base?.tanggalDiterima,
      ipkSemesterBerjalan: base?.ipkSemesterBerjalan,
      sksSemesterBerjalan: sks,
      semester: semester,
      namaIbuKandung: base?.namaIbuKandung,
      namaOrangTua: base?.namaOrangTua,
      alamatOrangTua: base?.alamatOrangTua,
      noTeleponOrangTua: base?.noTeleponOrangTua,
      noHpOrangTua: base?.noHpOrangTua,
      pekerjaanOrangTua: base?.pekerjaanOrangTua,
      idJenisKelamin: base?.idJenisKelamin,
      idAgama: base?.idAgama,
      asalSekolah: base?.asalSekolah,
      alamatSekolahAsal: base?.alamatSekolahAsal,
      nomorSttb: base?.nomorSttb,
      tanggalSttb: base?.tanggalSttb,
      nomorIjazah: base?.nomorIjazah,
      tanggalIjazah: base?.tanggalIjazah,
      pekerjaan: base?.pekerjaan,
      idKelas: idKelas,
      shift: base?.shift,
      statusMahasiswa: base?.statusMahasiswa,
      programStudi: base?.programStudi,
    );
  }

  DateTime? _lastForumTopicSyncAt;

  Future<void> _prefetchCourseDetailsInBackground(
    List<MentariCourseModel> courses, {
    bool forceRefresh = false,
  }) async {
    if (_isPrefetchingDetails) {
      if (!forceRefresh) return;
      await _prefetchFuture;
    }
    _isPrefetchingDetails = true;
    final run = _runPrefetchCourseDetails(
      courses,
      forceRefresh: forceRefresh,
    );
    _prefetchFuture = run;
    try {
      await run;
    } finally {
      if (identical(_prefetchFuture, run)) {
        _prefetchFuture = null;
      }
      _isPrefetchingDetails = false;
    }
  }

  Future<void> _runPrefetchCourseDetails(
    List<MentariCourseModel> courses, {
    bool forceRefresh = false,
  }) async {
    var anyUpdated = false;
    try {
      final targets = courses
          .take(12)
          .where((c) => forceRefresh || (_courseSections[c.id]?.isNotEmpty != true))
          .toList();

      var hitCloudflare = false;
      const batchSize = 2;
      for (var i = 0; i < targets.length && !hitCloudflare; i += batchSize) {
        final batch = targets.skip(i).take(batchSize).toList();
        await Future.wait(
          batch.map((course) async {
            if (hitCloudflare) return;
            try {
              final bundle = await _service.fetchCourseDetailBundle(
                course.id,
                courseCode: course.courseCode ??
                    (course.idNumber.isNotEmpty ? course.idNumber : null),
                forceRefresh: forceRefresh,
              );
              if (bundle.$1.isNotEmpty) {
                _courseSections[course.id] = bundle.$1;
                if (bundle.$2.isNotEmpty) {
                  _courseParticipants[course.id] = bundle.$2;
                }
                anyUpdated = true;
              }
            } on CloudflareChallengeException {
              hitCloudflare = true;
              _markCloudflareNeeded();
            } catch (err) {
              AppLogger.warn('MentariProvider', err);
            }
          }),
        );
        // Beri ruang bagi UI thread agar scroll tetap mulus 60-120 FPS
        if (i + batchSize < targets.length && !hitCloudflare) {
          await Future.delayed(const Duration(milliseconds: 80));
        }
      }
      await syncForumTopicsAndNotifications(forceRefresh: forceRefresh);
    } finally {
      if (anyUpdated) {
        notifyListeners();
      }
      onCoursesOrSectionsSynced?.call();
    }
  }

  static ({String primaryNim, Set<String> ids, Set<String> namesLower})
      extractUserIdentityFromTokens(List<String?> rawTokens) {
    var primaryNim = '';
    final ids = <String>{};
    final namesLower = <String>{};

    for (final rawToken in rawTokens) {
      if (rawToken == null || rawToken.isEmpty) continue;
      final parts = rawToken.split('.');
      if (parts.length < 2) continue;
      try {
        final payload = jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
        );
        if (payload is! Map) continue;

        for (final key in [
          'username',
          'nim',
          'id',
          'sub',
          'user_id',
          'mahasiswa_id',
        ]) {
          final val = (payload[key] ?? '').toString().trim();
          if (val.isNotEmpty) {
            ids.add(val);
            if (primaryNim.isEmpty && (key == 'username' || key == 'nim')) {
              primaryNim = val;
            }
          }
        }
        if (primaryNim.isEmpty && ids.isNotEmpty) {
          primaryNim = ids.first;
        }

        for (final nameKey in ['nama_mahasiswa', 'nama', 'name', 'full_name']) {
          final val = (payload[nameKey] ?? '').toString().trim().toLowerCase();
          if (val.isNotEmpty) {
            namesLower.add(val);
          }
        }
      } catch (err) {
        AppLogger.warn('MentariProvider', err);
      }
    }
    return (primaryNim: primaryNim, ids: ids, namesLower: namesLower);
  }

  ({String primaryNim, Set<String> ids, Set<String> namesLower})
      _extractCurrentUserIdentity() {
    final base = extractUserIdentityFromTokens([
      _storage.getMentariToken(),
      _storage.getMyUnpamToken(),
      _storage.getSatuUnpamToken(),
    ]);
    var primaryNim = base.primaryNim;
    final ids = Set<String>.from(base.ids);
    final namesLower = Set<String>.from(base.namesLower);

    final cachedBio = _storage.getCachedJson(ApiConstants.myUnpamCachedBiodataKey);
    if (cachedBio != null && cachedBio.isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedBio);
        if (decoded is Map) {
          final nim = (decoded['nim'] ?? '').toString().trim();
          if (nim.isNotEmpty) {
            ids.add(nim);
            if (primaryNim.isEmpty) primaryNim = nim;
          }
          final nama =
              (decoded['nama_mahasiswa'] ?? decoded['nama'] ?? '').toString().trim().toLowerCase();
          if (nama.isNotEmpty) namesLower.add(nama);
        }
      } catch (err) {
        AppLogger.warn('MentariProvider', err);
      }
    }
    return (primaryNim: primaryNim, ids: ids, namesLower: namesLower);
  }

  /// Memilih maksimal [maxPerCourse] pertemuan paling relevan (pertemuan aktif + tetangganya)
  /// untuk sinkronisasi topik forum latar belakang agar tidak memicu rate-limit/WAF Cloudflare.
  static bool _sectionHasForum(MentariSectionModel sec) {
    return sec.modules.any(
      (mod) =>
          (mod.type == MentariModuleType.forum ||
              mod.kodeTemplate.toUpperCase() == 'FORUM_DISKUSI') &&
          mod.rawId.isNotEmpty,
    );
  }

  static List<MentariSectionModel> selectSectionsForForumSync(
    List<MentariSectionModel> sections, {
    required int activeMeetingNumber,
    int maxPerCourse = 3,
  }) {
    final withForum =
        sections.where((s) => s.sectionNumber > 0 && _sectionHasForum(s)).toList();
    final valid = withForum.isNotEmpty
        ? withForum
        : sections.where((s) => s.sectionNumber > 0).toList();
    if (valid.length <= maxPerCourse) return valid;

    final ranked = List<MentariSectionModel>.from(valid)
      ..sort((a, b) {
        final distA = (a.sectionNumber - activeMeetingNumber).abs();
        final distB = (b.sectionNumber - activeMeetingNumber).abs();
        if (distA != distB) return distA.compareTo(distB);
        return b.sectionNumber.compareTo(a.sectionNumber);
      });
    return ranked.take(maxPerCourse).toList();
  }

  /// Mengembalikan rentang minggu berjalan (Senin 00:00:00 lokal s/d Senin
  /// minggu depan 00:00:00 lokal) untuk memfilter balasan forum minggu ini.
  @visibleForTesting
  static ({DateTime start, DateTime endExclusive}) currentWeekRange(
    DateTime now,
  ) {
    final local = now.toLocal();
    final todayStart = DateTime(local.year, local.month, local.day);
    final start = todayStart.subtract(
      Duration(days: local.weekday - DateTime.monday),
    );
    return (start: start, endExclusive: start.add(const Duration(days: 7)));
  }

  /// Porting terkontrol `loadAllTopicsAsync()` + `fetchAllNotifications()`:
  /// 1. Hanya mengecek pertemuan aktif per mata kuliah (maks 2/MK, jeda 350ms, Dio-only)
  ///    agar tidak mengirim burst 100+ request yang memicu pembatasan Cloudflare.
  /// 2. Circuit-breaker: berhenti seketika jika menerima `CloudflareChallengeException`.
  Future<void> syncForumTopicsAndNotifications({
    bool forceRefresh = false,
  }) async {
    if (_isSyncingTopicsAndNotifs) return;
    if (!forceRefresh &&
        _lastForumTopicSyncAt != null &&
        DateTime.now().difference(_lastForumTopicSyncAt!) <
            const Duration(minutes: 15)) {
      return;
    }
    _isSyncingTopicsAndNotifs = true;
    _lastForumTopicSyncAt = DateTime.now();
    _lastForumScanNote = null;
    notifyListeners();
    try {
      final userIdentity = _extractCurrentUserIdentity();
      final currentNim = userIdentity.primaryNim;
      final userIds = userIdentity.ids;
      final userNamesLower = userIdentity.namesLower;
      if (userIds.isEmpty && userNamesLower.isEmpty) {
        _lastForumScanNote =
            'Identitas NIM/Nama belum terbaca. Buka tab Mentari/Profil sebentar.';
      }

      // 1. Muat pengumuman The PAMs (notice.js) secara paralel
      _service.fetchThePamsNotices(nim: currentNim).then((fetchedNotices) {
        if (fetchedNotices.isNotEmpty) {
          _notices = fetchedNotices;
          notifyListeners();
        }
      }).catchError((_) {});

      // 1b. Pastikan SEMUA mata kuliah yang belum punya sections termuat dulu
      if (_courses.isEmpty && hasActiveSession) {
        try {
          final fetched = await _service.fetchEnrolledCourses();
          if (fetched.isNotEmpty) {
            _courses = fetched;
            _hydrateSectionsFromCache(fetched);
          }
        } catch (err) {
          AppLogger.warn('MentariProvider', err);
        }
      }

      final missingSectionCourses = courses
          .where((c) => (_courseSections[c.id] ?? c.sections).isEmpty)
          .toList();
      var hitSectionCloudflare = false;
      for (var i = 0;
          i < missingSectionCourses.length && !hitSectionCloudflare;
          i += 2) {
        final batch = missingSectionCourses.skip(i).take(2).toList();
        await Future.wait(
          batch.map((course) async {
            if (hitSectionCloudflare) return;
            try {
              final bundle = await _service.fetchCourseDetailBundle(
                course.id,
                courseCode: course.courseCode ??
                    (course.idNumber.isNotEmpty ? course.idNumber : null),
              );
              if (bundle.$1.isNotEmpty) {
                _courseSections[course.id] = bundle.$1;
              }
            } on CloudflareChallengeException {
              hitSectionCloudflare = true;
              _markCloudflareNeeded();
            } catch (err) {
              AppLogger.warn('MentariProvider', err);
            }
          }),
        );
        if (i + 2 < missingSectionCourses.length && !hitSectionCloudflare) {
          await Future.delayed(const Duration(milliseconds: 120));
        }
      }

      // 2. Kumpulkan forum dari SELURUH mata kuliah (terbuka maupun belum dibuka)
      final forumMetaList = <({
        int courseId,
        String courseCode,
        String courseName,
        String sectionTitle,
        String forumId,
        bool isCompleted,
      })>[];

      for (final course in courses) {
        final secs = _courseSections[course.id] ?? course.sections;
        if (secs.isEmpty) continue;
        final step = getCourseStepStatus(course);
        final targetSections = selectSectionsForForumSync(
          secs,
          activeMeetingNumber: step.activeMeetingNumber,
          maxPerCourse: 21,
        );
        for (final sec in targetSections) {
          for (final mod in sec.modules) {
            if ((mod.type == MentariModuleType.forum ||
                    mod.kodeTemplate.toUpperCase() == 'FORUM_DISKUSI') &&
                mod.rawId.isNotEmpty) {
              forumMetaList.add((
                courseId: course.id,
                courseCode: course.courseCode ?? course.idNumber,
                courseName: course.cleanTitle,
                sectionTitle: sec.name,
                forumId: mod.rawId,
                isCompleted: isModuleCompleted(mod),
              ));
            }
          }
        }
      }

      _lastScannedCourseCount = courses.length;
      _lastScannedForumCount = forumMetaList.length;
      if (forumMetaList.isEmpty) {
        _lastScannedTopicCount = 0;
        _lastScannedReplyCount = 0;
        if (hitSectionCloudflare) {
          _lastForumScanNote =
              'Terhalang Cloudflare saat memuat MK. Buka tab Mentari sebentar lalu coba lagi.';
        }
        _lastForumScanCompletedAt = DateTime.now();
        return;
      }

      // Hanya ambil balasan forum pada minggu berjalan (Senin 00:00 s/d Minggu 23:59)
      final weekRange = currentWeekRange(DateTime.now());

      final newReplyNotifs = <MentariForumReplyNotificationModel>[];
      var scannedTopicsCount = 0;
      var scannedRepliesCount = 0;

      var hitCloudflare = false;
      const batchSize = 2;
      for (var i = 0; i < forumMetaList.length && !hitCloudflare; i += batchSize) {
        final batch = forumMetaList.skip(i).take(batchSize).toList();
        await Future.wait(
          batch.map((meta) async {
            if (hitCloudflare) return;
            try {
              final topics = await _service.fetchRawForumTopics(
                meta.forumId,
                allowWebFallback: forceRefresh,
              );
              if (topics.isNotEmpty) {
                _activeForumIds.add(meta.forumId);
                _emptyForumIds.remove(meta.forumId);
              } else {
                _emptyForumIds.add(meta.forumId);
                _activeForumIds.remove(meta.forumId);
                return;
              }

              // Cek balasan pada SEMUA topik aktif di forum (hingga 5 topik) seperti token.js
              final forumMod = MentariModuleModel(
                id: meta.forumId.hashCode,
                rawId: meta.forumId,
                name: 'Forum Diskusi',
                type: MentariModuleType.forum,
              );

              final userOwnedIds = <String>{};
              final topicIds = <String>[];
              for (final t in topics.take(5)) {
                final tid = (t['id'] ?? '').toString().trim();
                if (tid.isNotEmpty && !topicIds.contains(tid)) {
                  topicIds.add(tid);
                }
                if (userIds.isNotEmpty) {
                  final mhsMap = t['mahasiswa'] is Map ? t['mahasiswa'] as Map : const {};
                  final usrMap = t['user'] is Map ? t['user'] as Map : const {};
                  final candidates = [
                    t['nim'],
                    t['username'],
                    mhsMap['nim'],
                    mhsMap['username'],
                    usrMap['nim'],
                    usrMap['username'],
                    t['created_by'],
                    t['user_id'],
                    t['author_id'],
                    t['creator_id'],
                  ];
                  final matched = candidates.any(
                    (c) => c != null && userIds.contains(c.toString().trim()),
                  );
                  if (matched && tid.isNotEmpty) {
                    userOwnedIds.add(tid);
                  }
                }
              }

              final seenReplyIds = <String>{};
              scannedTopicsCount += topicIds.length;
              for (final tid in topicIds) {
                final thread = await _service.loadForumThread(
                  forumMod,
                  selectedTopicId: tid,
                );
                scannedRepliesCount += thread.replies.length;
                bool isPostOwnedByUser(MentariForumPostModel post) {
                  if (post.authorNim.isNotEmpty &&
                      userIds.contains(post.authorNim)) {
                    return true;
                  }
                  if (userNamesLower.isNotEmpty &&
                      userNamesLower.contains(post.authorName.toLowerCase())) {
                    return true;
                  }
                  return false;
                }

                for (final post in thread.replies) {
                  if (isPostOwnedByUser(post) && post.id.isNotEmpty) {
                    userOwnedIds.add(post.id);
                  }
                }
                for (final post in thread.replies) {
                  if (post.id.isNotEmpty && !seenReplyIds.add(post.id)) continue;
                  if (isPostOwnedByUser(post)) continue;
                  final localCreated = post.createdAt.toLocal();
                  if (localCreated.isBefore(weekRange.start) ||
                      !localCreated.isBefore(weekRange.endExclusive)) {
                    continue;
                  }

                  final isReplyToUser = userOwnedIds.isNotEmpty &&
                      (userOwnedIds.contains(post.parentId) ||
                          userOwnedIds.contains(post.topicId));
                  if (isReplyToUser) {
                    final preview = post.content.length > 100
                        ? '${post.content.substring(0, 100)}...'
                        : post.content;
                    newReplyNotifs.add(
                      MentariForumReplyNotificationModel(
                        id: post.id,
                        courseId: meta.courseId,
                        courseCode: meta.courseCode,
                        courseName: meta.courseName,
                        subSectionId: meta.forumId,
                        sectionTitle: meta.sectionTitle,
                        topicId: thread.topicId,
                        topicTitle: thread.topicTitle,
                        authorName: post.authorName,
                        roleLabel: post.isLecturer ? 'Dosen' : 'Mahasiswa',
                        contentPreview: preview,
                        createdAt: post.createdAt,
                      ),
                    );
                    newReplyNotifs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
                    _forumReplyNotifications = newReplyNotifs.take(50).toList();
                    notifyListeners();
                  }
                }
              }
            } on CloudflareChallengeException {
              hitCloudflare = true;
              _markCloudflareNeeded();
            } catch (err) {
              AppLogger.warn('MentariProvider', err);
            }
          }),
        );
        if (i + batchSize < forumMetaList.length && !hitCloudflare) {
          await Future.delayed(const Duration(milliseconds: 350));
        }
      }

      newReplyNotifs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (!hitCloudflare || newReplyNotifs.isNotEmpty) {
        _forumReplyNotifications = newReplyNotifs.take(50).toList();
      }
      _lastScannedTopicCount = scannedTopicsCount;
      _lastScannedReplyCount = scannedRepliesCount;
      if (hitCloudflare || hitSectionCloudflare) {
        _lastForumScanNote =
            'Sebagian terhalang Cloudflare. Buka tab Mentari atau tekan Verifikasi Mentari lalu tarik ke bawah untuk refresh.';
      }
      _lastForumScanCompletedAt = DateTime.now();
      await _notifyNewForumReplies(_forumReplyNotifications);

      // Simpan cache status topik forum seperti `thepams_forum_topic_status_v1`
      await _storage.saveCachedJson(
        'thepams_forum_topic_status_v1',
        jsonEncode({
          'checkedAt': DateTime.now().millisecondsSinceEpoch,
          'activeForumIds': _activeForumIds.toList(),
          'emptyForumIds': _emptyForumIds.toList(),
        }),
      );
      await _storage.saveCachedJson(
        'thepams_forum_replies_cache_v1',
        jsonEncode(_forumReplyNotifications.map((e) => e.toJson()).toList()),
      );

      notifyListeners();
      onCoursesOrSectionsSynced?.call();
    } finally {
      _isSyncingTopicsAndNotifs = false;
      notifyListeners();
    }
  }

  Future<void> _notifyNewForumReplies(
    List<MentariForumReplyNotificationModel> replies,
  ) async {
    if (replies.isEmpty) return;
    final prefs = _storage.rawPreferences;
    const prefKey = 'thepams_notified_forum_reply_ids_v1';
    final existing = prefs.getStringList(prefKey);
    final seen = existing?.toSet() ?? <String>{};
    final fresh = replies.where((r) => r.id.isNotEmpty && !seen.contains(r.id)).toList();
    if (fresh.isEmpty) return;

    final notif = NotificationService();
    final target = fresh.first;
    final payload = jsonEncode({
      'type': 'forum_reply',
      'courseId': target.courseId,
      'courseCode': target.courseCode,
      'courseName': target.courseName,
      'subSectionId': target.subSectionId,
      'sectionTitle': target.sectionTitle,
      'topicId': target.topicId,
      'topicTitle': target.topicTitle,
      'replyId': target.id,
    });

    final bool sent;
    if (fresh.length == 1) {
      sent = await notif.showForumReplyNotification(
        id: 3100 + (target.id.hashCode.abs() % 500),
        title: 'Balasan Baru di Forum • ${target.courseName}',
        body: '${target.authorName} (${target.roleLabel}): ${target.contentPreview}',
        payload: payload,
      );
    } else {
      sent = await notif.showForumReplyNotification(
        id: 3100,
        title: '${fresh.length} Balasan Baru di Forum Diskusi',
        body:
            'Terbaru dari ${target.authorName} di ${target.courseName}: ${target.contentPreview}',
        payload: payload,
      );
    }

    if (!sent) return;
    final updated = <String>{...fresh.map((r) => r.id), ...seen}.take(120).toList();
    await prefs.setStringList(prefKey, updated);
  }

  void markModuleCompleted(int moduleId) {
    _completedModuleIds.add(moduleId);
    for (final entry in _courseSections.entries) {
      var changed = false;
      final updatedSections = entry.value.map((sec) {
        var secChanged = false;
        final updatedMods = sec.modules.map((mod) {
          if (mod.id == moduleId && !mod.isCompleted) {
            secChanged = true;
            changed = true;
            return mod.copyWith(isCompleted: true);
          }
          return mod;
        }).toList();
        return secChanged ? sec.copyWith(modules: updatedMods) : sec;
      }).toList();

      if (changed) {
        _courseSections[entry.key] = updatedSections;
        _storage.saveMentariCachedCourseDetail(
          entry.key,
          jsonEncode(updatedSections.map((s) => s.toJson()).toList()),
        );
      }
    }
    notifyListeners();
    onCoursesOrSectionsSynced?.call();
  }

  void clearCloudflareFlag() {
    _service.webFetcher?.resetSession();
    if (_needsCloudflareVerify) {
      _needsCloudflareVerify = false;
      notifyListeners();
    }
  }

  void _hydrateFromCache() {
    try {
      final rawReadNotices = _storage.getCachedJson('mentari_read_notices');
      if (rawReadNotices != null && rawReadNotices.isNotEmpty) {
        final list = jsonDecode(rawReadNotices) as List<dynamic>;
        _readNoticeIds.addAll(list.map((e) => e.toString()));
      }
      final rawDismissed =
          _storage.getCachedJson('thepams_dismissed_forum_replies_v2');
      if (rawDismissed != null && rawDismissed.isNotEmpty) {
        final list = jsonDecode(rawDismissed) as List<dynamic>;
        _dismissedForumReplyIds.addAll(list.map((e) => e.toString()));
      }
      final rawTopicStatus =
          _storage.getCachedJson('thepams_forum_topic_status_v1');
      if (rawTopicStatus != null && rawTopicStatus.isNotEmpty) {
        final map = jsonDecode(rawTopicStatus) as Map<String, dynamic>;
        final active = map['activeForumIds'] as List<dynamic>? ?? const [];
        final empty = map['emptyForumIds'] as List<dynamic>? ?? const [];
        _activeForumIds.addAll(active.map((e) => e.toString()));
        _emptyForumIds.addAll(empty.map((e) => e.toString()));
      }
      final rawReplies =
          _storage.getCachedJson('thepams_forum_replies_cache_v1');
      if (rawReplies != null && rawReplies.isNotEmpty) {
        final weekRange = currentWeekRange(DateTime.now());
        final list = jsonDecode(rawReplies) as List<dynamic>;
        _forumReplyNotifications = list
            .whereType<Map<String, dynamic>>()
            .map(MentariForumReplyNotificationModel.fromJson)
            .where((n) {
              final localCreated = n.createdAt.toLocal();
              return !localCreated.isBefore(weekRange.start) &&
                  localCreated.isBefore(weekRange.endExclusive);
            })
            .take(50)
            .toList();
      }
      final raw = _storage.getMentariCachedCourses();
      if (raw != null && raw.isNotEmpty) {
        _service.fetchEnrolledCourses(forceRefresh: false).then((cached) {
          if (cached.isNotEmpty) {
            _courses = cached;
            _hydrateSectionsFromCache(cached);
            notifyListeners();
            onCoursesOrSectionsSynced?.call();
          }
        }).catchError((_) {});
      }
    } catch (err) {
      AppLogger.warn('MentariProvider', err);
    }
  }

  Future<void> fetchCourses({bool forceRefresh = false}) async {
    _isLoadingCourses = true;
    _error = null;
    _needsCloudflareVerify = false;
    notifyListeners();

    try {
      final result = await _service.fetchEnrolledCourses(forceRefresh: forceRefresh);
      _courses = result;
      _lastSyncedAt = DateTime.now();
      _hydrateSectionsFromCache(result);
      onCoursesOrSectionsSynced?.call();
      if (forceRefresh) {
        await _prefetchCourseDetailsInBackground(result, forceRefresh: true);
      } else {
        _prefetchCourseDetailsInBackground(result, forceRefresh: false);
      }
    } on CloudflareChallengeException catch (e) {
      _needsCloudflareVerify = true;
      _error = e.message;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoadingCourses = false;
      notifyListeners();
    }
  }

  Future<void> fetchCourseSections(
    int courseId, {
    String? courseCode,
    bool forceRefresh = false,
  }) async {
    _isLoadingSections = true;
    _error = null;
    _needsCloudflareVerify = false;
    notifyListeners();

    try {
      final bundle = await _service.fetchCourseDetailBundle(
        courseId,
        courseCode: courseCode,
        forceRefresh: forceRefresh,
      );
      _courseSections[courseId] = bundle.$1;
      if (bundle.$2.isNotEmpty) {
        _courseParticipants[courseId] = bundle.$2;
      }
      onCoursesOrSectionsSynced?.call();
      if (forceRefresh) {
        syncForumTopicsAndNotifications(forceRefresh: true);
      }
    } on CloudflareChallengeException catch (e) {
      _needsCloudflareVerify = true;
      _error = e.message;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoadingSections = false;
      notifyListeners();
    }
  }

  Future<MentariQuizRecapModel> fetchQuizRecap(
    MentariModuleModel module, {
    String fallbackSection = '',
  }) =>
      _service.fetchQuizRecap(module, fallbackSection: fallbackSection);

  Future<void> disconnectSession() async {
    await _storage.clearMentariSession();
    _courses = [];
    _courseSections.clear();
    _courseParticipants.clear();
    _activeForumIds.clear();
    _emptyForumIds.clear();
    _forumReplyNotifications = [];
    _lastSyncedAt = null;
    _lastForumTopicSyncAt = null;
    notifyListeners();
  }
}
