import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../data/academic_portal_service.dart';
import '../../domain/models/academic_extra_models.dart';
import '../../domain/models/academic_grades_model.dart';
import '../../domain/models/attendance_model.dart';
import '../../domain/models/lecture_schedule_model.dart';
import '../../domain/models/student_biodata_model.dart';
import '../../domain/models/student_finance_model.dart';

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
  final PortalResource<List<AttendanceCourseItem>> attendance;
  final PortalResource<StudentFinanceResponse> finance;
  final Map<String, PortalResource<List<AttendanceMeetingItem>>> _meetings = {};

  final PortalResource<ProfileAccountStatusBundle> profileAccountStatus;
  final PortalResource<AttendanceActiveSemester> attendanceActiveSemester;
  final PortalResource<AcademicHistoryBundle> academicHistory;
  final PortalResource<List<AuthorizedPortalApp>> authorizedPortalApps;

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
        attendance = PortalResource(_service.getCachedAttendanceCourses()),
        finance = PortalResource(_service.getCachedFinance()),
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

  Future<void> _load<T>(
      PortalResource<T> resource, Future<T> Function() fetch) async {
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
      final bytes =
          await _service.fetchStudentPhoto(forceRefresh: forceRefresh);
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

  Future<void> fetchGrades({bool forceRefresh = false}) => _load(
      grades, () => _service.fetchAcademicGrades(forceRefresh: forceRefresh));

  Future<void> fetchSchedule({bool forceRefresh = false}) => _load(schedule,
      () => _service.fetchLectureSchedule(forceRefresh: forceRefresh));

  Future<void> fetchFinance({bool forceRefresh = false, String? semester}) =>
      _load(
        finance,
        () => _service.fetchStudentFinance(
          forceRefresh: forceRefresh,
          semester: semester,
        ),
      );

  Future<void> fetchAttendanceCourses({bool forceRefresh = false}) {
    if (forceRefresh) _meetings.clear();
    return _load(attendance,
        () => _service.fetchAttendanceCourses(forceRefresh: forceRefresh));
  }

  PortalResource<List<AttendanceMeetingItem>> meetings(
          String idKelas, String idMatakuliah) =>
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
      () => _service.fetchAttendanceMeetings(
          idKelas: idKelas, idMatakuliah: idMatakuliah),
    );
  }

  Future<File> downloadTranscriptPdf() => _service.downloadTranscriptPdf();

  Future<File> downloadSchedulePdf({String? semesterId}) =>
      _service.downloadSchedulePdf(semesterId: semesterId);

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
      attendanceActiveSemester.error =
          e.toString().replaceFirst('Exception: ', '');
    } finally {
      attendanceActiveSemester.isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshAll() => Future.wait([
        fetchBiodata(forceRefresh: true),
        fetchStudentPhoto(forceRefresh: true),
        fetchGrades(forceRefresh: true),
        fetchAcademicHistory(),
        fetchSchedule(forceRefresh: true),
        fetchAttendanceCourses(forceRefresh: true),
        fetchFinance(forceRefresh: true),
      ]);

  void clear() {
    _studentPhotoBytes = null;
    _service.clearCachedStudentPhoto();
    for (final resource in [
      biodata,
      grades,
      schedule,
      attendance,
      finance,
      profileAccountStatus,
      attendanceActiveSemester,
      academicHistory,
      authorizedPortalApps,
    ]) {
      resource.reset();
    }
    _meetings.clear();
    notifyListeners();
  }
}
