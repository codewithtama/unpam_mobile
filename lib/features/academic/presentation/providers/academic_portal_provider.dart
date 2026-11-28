import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../data/academic_portal_service.dart';
import '../../domain/models/academic_document_model.dart';
import '../../domain/models/academic_extra_models.dart';
import '../../domain/models/academic_grades_model.dart';
import '../../domain/models/absence_permit_model.dart';
import '../../domain/models/attendance_model.dart';
import '../../domain/models/campus_info_model.dart';
import '../../domain/models/course_project_model.dart';
import '../../domain/models/finance_model.dart';
import '../../domain/models/khs_model.dart';
import '../../domain/models/krs_model.dart';
import '../../domain/models/lecture_schedule_model.dart';
import '../../domain/models/seminar_certificate_model.dart';
import '../../domain/models/student_biodata_model.dart';
import '../../domain/models/thesis_model.dart';

class PortalResource<T> {
  T? data;
  bool isLoading = false;
  String? error;

  PortalResource([this.data]);

  bool get hasData => data != null;

  void reset() {
    data = null;
    isLoading = false;
    error = null;
  }
}

class AcademicPortalProvider extends ChangeNotifier {
  final AcademicPortalService _service;

  final PortalResource<StudentBiodata> biodata;
  final PortalResource<AcademicGradesResponse> grades;
  final PortalResource<LectureScheduleResponse> schedule;
  final PortalResource<List<SeminarCertificateItem>> certificates;
  final PortalResource<List<AttendanceCourseItem>> attendance;
  final Map<String, PortalResource<List<AttendanceMeetingItem>>> _meetings = {};

  final PortalResource<KrsResponse> krs;
  final PortalResource<KhsResponse> khs;
  final PortalResource<List<SemesterItem>> semesters;
  final PortalResource<List<AcademicDocumentItem>> documents;
  final PortalResource<List<AcademicDocumentCategory>> documentCategories;
  final PortalResource<ThesisResponse> thesis;
  final PortalResource<CourseProjectResponse> courseProjects;
  final PortalResource<AbsencePermitResponse> absencePermits;
  final PortalResource<List<CampusInfoItem>> campusInfo;
  final PortalResource<ProfileAccountStatusBundle> profileAccountStatus;
  final PortalResource<AttendanceActiveSemester> attendanceActiveSemester;
  final PortalResource<ThesisExplorationBundle> thesisExploration =
      PortalResource();
  final PortalResource<AcademicHistoryBundle> academicHistory;
  final PortalResource<List<AuthorizedPortalApp>> authorizedPortalApps;

  String? _selectedKhsSemesterId;
  String? get selectedKhsSemesterId => _selectedKhsSemesterId;

  String? _selectedKrsSemesterId;
  String? get selectedKrsSemesterId => _selectedKrsSemesterId;

  Uint8List? _studentPhotoBytes;
  Uint8List? get studentPhotoBytes => _studentPhotoBytes;
  bool _isLoadingStudentPhoto = false;
  bool get isLoadingStudentPhoto => _isLoadingStudentPhoto;
  bool get photoNeedsCloudflareVerify =>
      _studentPhotoBytes == null && _service.lastPhotoBlockedByCloudflare;

  AcademicPortalProvider(this._service)
      : biodata = PortalResource(_service.getCachedBiodata()),
        grades = PortalResource(_service.getCachedGrades()),
        schedule = PortalResource(_service.getCachedSchedule()),
        certificates = PortalResource(_service.getCachedCertificates()),
        attendance = PortalResource(_service.getCachedAttendanceCourses()),
        krs = PortalResource(_service.getCachedKrs()),
        khs = PortalResource(_service.getCachedKhs()),
        semesters = PortalResource(_service.getCachedSemesters()),
        documents = PortalResource(_service.getCachedDocuments()),
        documentCategories = PortalResource(_service.getCachedDocumentCategories()),
        thesis = PortalResource(_service.getCachedThesis()),
        courseProjects = PortalResource(_service.getCachedCourseProjects()),
        absencePermits = PortalResource(_service.getCachedAbsencePermits()),
        campusInfo = PortalResource(_service.getCachedCampusInfo()),
        profileAccountStatus =
            PortalResource(_service.getCachedProfileAccountStatus()),
        attendanceActiveSemester =
            PortalResource(_service.getCachedAttendanceActiveSemester()),
        academicHistory = PortalResource(_service.getCachedAcademicHistory()),
        authorizedPortalApps =
            PortalResource(_service.getCachedAuthorizedPortalApps()) {
    unawaited(_hydrateCachedPhoto());
  }

  Future<void> _hydrateCachedPhoto() async {
    if (_studentPhotoBytes != null) return;
    final cached = await _service.getCachedStudentPhoto();
    if (cached != null && _studentPhotoBytes == null) {
      _studentPhotoBytes = cached;
      notifyListeners();
    }
  }

  Future<void> _load<T>(PortalResource<T> resource, Future<T> Function() fetch) async {
    if (resource.isLoading) return;
    resource.isLoading = true;
    resource.error = null;
    notifyListeners();

    try {
      resource.data = await fetch();
    } catch (e) {
      resource.error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      resource.isLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchBiodata({bool forceRefresh = false}) async {
    await _load(
      biodata,
      () => _service.fetchStudentBiodata(forceRefresh: forceRefresh),
    );
    if (biodata.hasData &&
        (_studentPhotoBytes == null || forceRefresh) &&
        !_isLoadingStudentPhoto) {
      await fetchStudentPhoto(forceRefresh: forceRefresh);
    }
  }

  Future<void> fetchStudentPhoto({bool forceRefresh = false}) async {
    if (_isLoadingStudentPhoto) return;
    _isLoadingStudentPhoto = true;
    notifyListeners();
    try {
      if (_studentPhotoBytes == null) {
        final cached = await _service.getCachedStudentPhoto();
        if (cached != null) {
          _studentPhotoBytes = cached;
          notifyListeners();
          if (!forceRefresh) return;
        }
      }
      final bytes = await _service.fetchStudentPhoto(forceRefresh: forceRefresh);
      if (bytes != null) {
        _studentPhotoBytes = bytes;
      }
    } finally {
      _isLoadingStudentPhoto = false;
      notifyListeners();
    }
  }

  Future<void> retryStudentPhotoAfterClearance() async {
    await _service.syncPortalCookies();
    await fetchStudentPhoto(forceRefresh: true);
  }

  Future<void> fetchGrades({bool forceRefresh = false}) =>
      _load(grades, () => _service.fetchAcademicGrades(forceRefresh: forceRefresh));

  Future<void> fetchSchedule({bool forceRefresh = false}) =>
      _load(schedule, () => _service.fetchLectureSchedule(forceRefresh: forceRefresh));

  Future<void> fetchCertificates({bool forceRefresh = false}) =>
      _load(certificates, () => _service.fetchSeminarCertificates(forceRefresh: forceRefresh));

  Future<void> fetchCampusInfo({bool forceRefresh = false}) =>
      _load(campusInfo, () => _service.fetchCampusInfo(forceRefresh: forceRefresh));

  Future<void> fetchAttendanceCourses({bool forceRefresh = false}) {
    if (forceRefresh) _meetings.clear();
    return _load(attendance, () => _service.fetchAttendanceCourses(forceRefresh: forceRefresh));
  }

  PortalResource<List<AttendanceMeetingItem>> meetings(String idKelas, String idMatakuliah) =>
      _meetings.putIfAbsent('${idKelas}_$idMatakuliah', () => PortalResource());

  Future<void> fetchAttendanceMeetings({
    required String idKelas,
    required String idMatakuliah,
    bool forceRefresh = false,
  }) {
    final resource = meetings(idKelas, idMatakuliah);
    if (!forceRefresh && resource.hasData) return Future.value();
    return _load(
      resource,
      () => _service.fetchAttendanceMeetings(idKelas: idKelas, idMatakuliah: idMatakuliah),
    );
  }

  Future<void> fetchKrs({
    String? semesterId,
    bool forceRefresh = false,
  }) {
    final effectiveId = semesterId ?? _selectedKrsSemesterId;
    final matchedSem = availableKhsSemesters
        .where((s) => s.idSemesterRegistrasi == effectiveId)
        .firstOrNull;
    return _load(
      krs,
      () => _service.fetchKrs(
        semesterId: effectiveId,
        semesterName: matchedSem?.displayName,
        forceRefresh: forceRefresh,
      ),
    );
  }

  Future<void> selectKrsSemester(String? semesterId) async {
    final normalized = semesterId?.trim();
    final activeId = (semesters.data ?? const <SemesterItem>[])
        .where((s) => s.isActive)
        .map((s) => s.idSemesterRegistrasi.trim())
        .firstOrNull;

    final targetId =
        (normalized == null || normalized.isEmpty || normalized == activeId)
            ? null
            : normalized;
    _selectedKrsSemesterId = targetId;

    final cached = _service.getCachedKrs(semesterId: targetId);
    if (cached != null) {
      krs.data = cached;
      krs.error = null;
      notifyListeners();
    }

    await fetchKrs(semesterId: targetId, forceRefresh: false);
  }

  Future<void> fetchSemesters({bool forceRefresh = false}) =>
      _load(semesters, () => _service.fetchSemesters(forceRefresh: forceRefresh));

  /// Daftar semester relevan untuk pemilih KHS (semester aktif + semester yang
  /// pernah diambil di rangkuman nilai/biodata, urut terbaru → terlama).
  List<SemesterItem> get availableKhsSemesters {
    final map = <String, SemesterItem>{};
    final allSemesters = semesters.data ?? const <SemesterItem>[];
    final byId = <String, SemesterItem>{
      for (final s in allSemesters)
        if (s.idSemesterRegistrasi.trim().isNotEmpty)
          s.idSemesterRegistrasi.trim(): s,
    };

    void addCode(String rawCode, {String? fallbackName, String? flags}) {
      final code = rawCode.trim();
      if (code.isEmpty) return;
      if (map.containsKey(code)) return;
      final known = byId[code];
      if (known != null) {
        map[code] = known;
      } else {
        map[code] = SemesterItem(
          idSemesterRegistrasi: code,
          namaSemesterRegistrasi: (fallbackName != null && fallbackName.trim().isNotEmpty)
              ? fallbackName.trim()
              : KhsResponse.formatSemesterCode(code),
          flags: flags,
        );
      }
    }

    // 1. Semester aktif dari KHS saat ini atau flags=='1' di /api/semester
    final currentKhsSem = khs.data?.semester;
    if (currentKhsSem != null &&
        currentKhsSem.idSemesterRegistrasi.trim().isNotEmpty) {
      addCode(
        currentKhsSem.idSemesterRegistrasi,
        fallbackName: currentKhsSem.namaSemesterRegistrasi,
      );
    }
    for (final s in allSemesters) {
      if (s.isActive) {
        addCode(s.idSemesterRegistrasi);
      }
    }

    // 2. Semua semester yang muncul di /api/rangkuman-nilai (fmasa)
    final gradeItems = grades.data?.rangkuman ?? const [];
    for (final item in gradeItems) {
      addCode(item.fmasa);
    }

    // 3. Jika daftar semester dari /api/semester tersedia, sertakan semester
    //    reguler di antara semester masuk mahasiswa dan semester aktif.
    final activeInt = allSemesters
        .where((s) => s.isActive)
        .map((s) => int.tryParse(s.idSemesterRegistrasi.trim()) ?? 0)
        .fold<int>(0, (a, b) => a > b ? a : b);
    final earliestCode = map.keys
        .map((k) => int.tryParse(k) ?? 0)
        .where((v) => v > 0)
        .fold<int>(0, (a, b) => (a == 0 || b < a) ? b : a);
    if (activeInt > 0 && earliestCode > 0) {
      for (final s in allSemesters) {
        final codeNum = int.tryParse(s.idSemesterRegistrasi.trim()) ?? 0;
        if (codeNum >= earliestCode &&
            codeNum <= activeInt &&
            !s.isShortSemester) {
          addCode(s.idSemesterRegistrasi);
        }
      }
    }

    final list = map.values.toList()
      ..sort(
        (a, b) => b.idSemesterRegistrasi.compareTo(a.idSemesterRegistrasi),
      );
    return list;
  }

  Future<void> fetchKhs({
    String? semesterId,
    bool forceRefresh = false,
  }) {
    final effectiveId = semesterId ?? _selectedKhsSemesterId;
    final matchedSem = availableKhsSemesters
        .where((s) => s.idSemesterRegistrasi == effectiveId)
        .firstOrNull;
    return _load(
      khs,
      () => _service.fetchKhs(
        semesterId: effectiveId,
        semesterName: matchedSem?.displayName,
        forceRefresh: forceRefresh,
      ),
    );
  }

  Future<void> selectKhsSemester(String? semesterId) async {
    final normalized = semesterId?.trim();
    final activeId = (semesters.data ?? const <SemesterItem>[])
        .where((s) => s.isActive)
        .map((s) => s.idSemesterRegistrasi.trim())
        .firstOrNull;

    // Jika memilih semester aktif, biarkan null agar memanggil /api/khs default
    final targetId =
        (normalized == null || normalized.isEmpty || normalized == activeId)
            ? null
            : normalized;
    _selectedKhsSemesterId = targetId;

    final cached = _service.getCachedKhs(semesterId: targetId);
    if (cached != null) {
      khs.data = cached;
      khs.error = null;
      notifyListeners();
    }

    await fetchKhs(semesterId: targetId, forceRefresh: false);
  }

  Future<void> fetchDocuments({bool forceRefresh = false}) =>
      _load(documents, () => _service.fetchDocuments(forceRefresh: forceRefresh));

  Future<void> fetchDocumentCategories({bool forceRefresh = false}) =>
      _load(documentCategories, () => _service.fetchDocumentCategories(forceRefresh: forceRefresh));

  Future<void> fetchThesis({bool forceRefresh = false}) =>
      _load(thesis, () => _service.fetchThesis(forceRefresh: forceRefresh));

  Future<void> fetchCourseProjects({bool forceRefresh = false, int page = 1}) =>
      _load(courseProjects, () => _service.fetchCourseProjects(forceRefresh: forceRefresh, page: page));

  Future<File> downloadTranscriptPdf() => _service.downloadTranscriptPdf();

  Future<File> downloadKrsPdf({String? semesterId}) =>
      _service.downloadKrsPdf(semesterId: semesterId ?? _selectedKrsSemesterId);

  Future<File> downloadSchedulePdf({String? semesterId}) =>
      _service.downloadSchedulePdf(semesterId: semesterId);

  Future<List<Map<String, String>>> fetchAttachmentTypes() =>
      _service.fetchAttachmentTypes();

  Future<String> submitCourseProject({
    required String idMataKuliah,
    required String idJenisLampiran,
    required String catatanLampiran,
    String? filePath,
    String? fileName,
  }) async {
    final msg = await _service.submitCourseProject(
      idMataKuliah: idMataKuliah,
      idJenisLampiran: idJenisLampiran,
      catatanLampiran: catatanLampiran,
      filePath: filePath,
      fileName: fileName,
    );
    await fetchCourseProjects(forceRefresh: true);
    return msg;
  }

  Future<void> fetchAbsencePermits({bool forceRefresh = false, int page = 1}) =>
      _load(absencePermits, () => _service.fetchAbsencePermits(forceRefresh: forceRefresh, page: page));

  Future<void> fetchProfileAccountStatus() =>
      _load(profileAccountStatus, _service.fetchProfileAccountStatus);

  Future<void> fetchAcademicHistory() async {
    if (academicHistory.isLoading) return;
    academicHistory.isLoading = true;
    academicHistory.error = null;
    notifyListeners();
    try {
      final res = await _service.fetchAcademicHistory();
      if (res != null) academicHistory.data = res;
    } catch (e) {
      academicHistory.error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      academicHistory.isLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchAuthorizedPortalApps() =>
      _load(authorizedPortalApps, _service.fetchAuthorizedPortalApps);

  Future<void> fetchAttendanceActiveSemester() async {
    if (attendanceActiveSemester.isLoading) return;
    attendanceActiveSemester.isLoading = true;
    attendanceActiveSemester.error = null;
    notifyListeners();
    try {
      final result = await _service.fetchAttendanceActiveSemester();
      if (result != null) {
        attendanceActiveSemester.data = result;
      }
    } catch (e) {
      attendanceActiveSemester.error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      attendanceActiveSemester.isLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchThesisExploration({
    int page = 1,
    bool appendResearch = false,
  }) async {
    if (thesisExploration.isLoading) return;
    thesisExploration.isLoading = true;
    thesisExploration.error = null;
    notifyListeners();

    try {
      final fetched = await _service.fetchThesisExploration(page: page);
      final existing = thesisExploration.data;
      if (appendResearch && existing != null) {
        final mergedItems = <ResearchRecommendationItem>[
          ...?existing.researchPage?.items,
        ];
        final seenIds = mergedItems.map((e) => e.proposalId).toSet();
        for (final item in fetched.researchPage?.items ?? const <ResearchRecommendationItem>[]) {
          if (item.proposalId == 0 || seenIds.add(item.proposalId)) {
            mergedItems.add(item);
          }
        }
        final mergedResearch = fetched.researchPage != null
            ? ResearchRecommendationPage(
                currentPage: fetched.researchPage!.currentPage,
                lastPage: fetched.researchPage!.lastPage,
                items: mergedItems,
              )
            : existing.researchPage;
        thesisExploration.data = ThesisExplorationBundle(
          thesisTypes: fetched.thesisTypes.isNotEmpty
              ? fetched.thesisTypes
              : existing.thesisTypes,
          advisors: fetched.advisors.isNotEmpty
              ? fetched.advisors
              : existing.advisors,
          researchPage: mergedResearch,
          advisorChanges: fetched.advisorChanges.isNotEmpty
              ? fetched.advisorChanges
              : existing.advisorChanges,
          hasChangePermission:
              fetched.hasChangePermission || existing.hasChangePermission,
        );
      } else {
        thesisExploration.data = fetched;
      }
    } catch (e) {
      thesisExploration.error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      thesisExploration.isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshAll() => Future.wait([
        fetchBiodata(forceRefresh: true),
        fetchStudentPhoto(forceRefresh: true),
        fetchGrades(forceRefresh: true),
        fetchSchedule(forceRefresh: true),
        fetchCertificates(forceRefresh: true),
        fetchAttendanceCourses(forceRefresh: true),
        fetchKrs(forceRefresh: true),
        fetchKhs(forceRefresh: true),
        fetchDocuments(forceRefresh: true),
        fetchDocumentCategories(forceRefresh: true),
        fetchThesis(forceRefresh: true),
        fetchCourseProjects(forceRefresh: true),
        fetchAbsencePermits(forceRefresh: true),
      ]);

  void clear() {
    _selectedKhsSemesterId = null;
    _selectedKrsSemesterId = null;
    _studentPhotoBytes = null;
    _service.clearCachedStudentPhoto();
    for (final resource in [
      biodata,
      grades,
      schedule,
      certificates,
      attendance,
      krs,
      khs,
      semesters,
      documents,
      documentCategories,
      thesis,
      courseProjects,
      absencePermits,
      profileAccountStatus,
      attendanceActiveSemester,
      thesisExploration,
      academicHistory,
      authorizedPortalApps,
    ]) {
      resource.reset();
    }
    _meetings.clear();
    notifyListeners();
  }
}
