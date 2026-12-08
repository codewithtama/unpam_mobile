import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../../../../core/constants/api_constants.dart';
import '../domain/models/academic_extra_models.dart';
import '../domain/models/academic_grades_model.dart';
import '../domain/models/attendance_model.dart';
import '../domain/models/lecture_schedule_model.dart';
import '../domain/models/student_biodata_model.dart';
import '../domain/models/student_finance_model.dart';
import 'my_unpam_session.dart';
import '../../../../core/services/storage_service.dart';


import 'package:unpam_mobile/core/utils/app_logger.dart';
class AcademicPortalService {
  final MyUnpamSession _session;
  final StorageService _storage;

  AcademicPortalService(this._session, this._storage);

  T? _readCache<T>(String key, T Function(dynamic json) parse) {
    final cached = _storage.getCachedJson(key);
    if (cached == null) return null;
    try {
      return parse(jsonDecode(cached));
    } catch (e) {
      debugPrint('[AcademicPortalService] invalid cache $key: $e');
      return null;
    }
  }

  Future<T> _fetch<T>({
    required String path,
    required String cacheKey,
    required T Function(dynamic json) parse,
    required bool forceRefresh,
    Map<String, dynamic>? query,
  }) async {
    if (!forceRefresh) {
      final cached = _readCache(cacheKey, parse);
      if (cached != null) return cached;
    }

    try {
      final json = await _session.get(path, query: query);
      final result = parse(json);
      await _storage.saveCachedJson(cacheKey, jsonEncode(json));
      return result;
    } catch (e) {
      final cached = _readCache(cacheKey, parse);
      if (cached != null) return cached;
      rethrow;
    }
  }

  static StudentBiodata _parseBiodata(dynamic json) =>
      StudentBiodata.fromJson(json as Map<String, dynamic>);

  static AcademicGradesResponse _parseGrades(dynamic json) =>
      AcademicGradesResponse.fromJson(json as Map<String, dynamic>);

  static LectureScheduleResponse _parseSchedule(dynamic json) =>
      LectureScheduleResponse.fromJson(json as Map<String, dynamic>);

  static StudentFinanceResponse _parseFinance(dynamic json) =>
      StudentFinanceResponse.fromJson(json as Map<String, dynamic>);

  static List<dynamic> _extractListPayload(dynamic json) {
    if (json is List) return json;
    if (json is Map) {
      for (final key in const ['data', 'jadwal', 'pertemuan', 'items']) {
        if (json[key] is List) return json[key] as List;
      }
    }
    return const [];
  }

  static List<AttendanceCourseItem> _parseAttendanceCourses(dynamic json) =>
      _extractListPayload(json)
          .whereType<Map<String, dynamic>>()
          .map(AttendanceCourseItem.fromJson)
          .toList();

  static List<AttendanceMeetingItem> _parseAttendanceMeetings(dynamic json) =>
      _extractListPayload(json)
          .whereType<Map<String, dynamic>>()
          .map(AttendanceMeetingItem.fromJson)
          .toList();

  // Cache Readers
  StudentBiodata? getCachedBiodata() =>
      _readCache(ApiConstants.myUnpamCachedBiodataKey, _parseBiodata) ??
      _session.buildFallbackBiodataFromJwt();

  AcademicGradesResponse? getCachedGrades() =>
      _readCache(ApiConstants.myUnpamCachedGradesKey, _parseGrades);

  LectureScheduleResponse? getCachedSchedule() =>
      _readCache(ApiConstants.myUnpamCachedScheduleKey, _parseSchedule);

  List<AttendanceCourseItem>? getCachedAttendanceCourses() =>
      _readCache(ApiConstants.myUnpamCachedAttendanceCoursesKey, _parseAttendanceCourses);

  StudentFinanceResponse? getCachedFinance() =>
      _readCache(ApiConstants.myUnpamCachedKeuanganKey, _parseFinance);

  /// Validasi magic bytes JPEG / PNG / WebP agar HTML error tidak tersimpan sebagai foto.
  static bool isValidImageBytes(List<int> bytes) {
    if (bytes.length < 12) return false;
    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return true;
    // PNG: 89 50 4E 47
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }
    // WebP: RIFF....WEBP
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }
    return false;
  }

  Future<File> _studentPhotoCacheFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/myunpam_student_photo.jpg');
  }

  Future<Uint8List?> getCachedStudentPhoto() async {
    try {
      final file = await _studentPhotoCacheFile();
      if (!file.existsSync()) return null;
      final bytes = await file.readAsBytes();
      return isValidImageBytes(bytes) ? bytes : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearCachedStudentPhoto() async {
    try {
      final file = await _studentPhotoCacheFile();
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (err) {
      AppLogger.warn('AcademicPortalService', err);
    }
  }

  bool get lastPhotoBlockedByCloudflare =>
      _session.lastBytesBlockedByCloudflare;

  Future<void> syncPortalCookies() => _session.syncCookies();

  /// Ambil foto profil resmi mahasiswa dari `GET https://my.unpam.ac.id/api/biodata/mahasiswa/foto`
  /// (terverifikasi dari `MY UNPAM.har.json` entry [55], mengembalikan biner `image/jpeg`).
  /// Menggunakan `MyUnpamSession.getBytes()` agar mewarisi token SSO aktif,
  /// auto-refresh JWT, dan header Cloudflare-safe yang sama dengan endpoint My UNPAM lain.
  Future<Uint8List?> fetchStudentPhoto({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cached = await getCachedStudentPhoto();
      if (cached != null) return cached;
    }

    try {
      final rawBytes = await _session.getBytes('/api/biodata/mahasiswa/foto');
      if (rawBytes != null && isValidImageBytes(rawBytes)) {
        try {
          final file = await _studentPhotoCacheFile();
          await file.writeAsBytes(rawBytes, flush: true);
        } catch (err) {
          AppLogger.warn('AcademicPortalService', err);
        }
        return rawBytes;
      }
    } catch (e) {
      debugPrint('[AcademicPortalService] fetchStudentPhoto fallback: $e');
    }

    return getCachedStudentPhoto();
  }

  // Network Fetchers
  Future<StudentBiodata> fetchStudentBiodata({bool forceRefresh = false}) async {
    try {
      return await _fetch(
        path: '/api/biodata/mahasiswa',
        cacheKey: ApiConstants.myUnpamCachedBiodataKey,
        parse: _parseBiodata,
        forceRefresh: forceRefresh,
      );
    } catch (e) {
      // Saat forceRefresh (atau cache detail belum ada), jangan menelan error
      // agar UI dapat menampilkan banner sinkronisasi / verifikasi Cloudflare.
      if (!forceRefresh) {
        final fallback = _session.buildFallbackBiodataFromJwt();
        if (fallback != null) return fallback;
      }
      rethrow;
    }
  }

  Future<AcademicGradesResponse> fetchAcademicGrades({bool forceRefresh = false}) => _fetch(
        path: '/api/rangkuman-nilai',
        cacheKey: ApiConstants.myUnpamCachedGradesKey,
        parse: _parseGrades,
        forceRefresh: forceRefresh,
      );

  Future<LectureScheduleResponse> fetchLectureSchedule({bool forceRefresh = false}) => _fetch(
        path: '/api/jadwal-kuliah',
        cacheKey: ApiConstants.myUnpamCachedScheduleKey,
        parse: _parseSchedule,
        forceRefresh: forceRefresh,
      );

  Future<StudentFinanceResponse> fetchStudentFinance({
    bool forceRefresh = false,
    String? semester,
  }) =>
      _fetch(
        path: '/api/keuangan',
        query: {'semester': semester ?? ''},
        cacheKey: ApiConstants.myUnpamCachedKeuanganKey,
        parse: _parseFinance,
        forceRefresh: forceRefresh,
      );

  Future<List<AttendanceCourseItem>> fetchAttendanceCourses({bool forceRefresh = false}) async {
    try {
      return await _fetch(
        path: '/api/presensi/mahasiswa/jadwal-kuliah',
        cacheKey: ApiConstants.myUnpamCachedAttendanceCoursesKey,
        parse: _parseAttendanceCourses,
        forceRefresh: forceRefresh,
      );
    } on SessionExpiredException {
      rethrow;
    } catch (e) {
      debugPrint('[AcademicPortalService] /api/presensi/mahasiswa/jadwal-kuliah fallback to /api/jadwal-kuliah: $e');
      try {
        final schedule = await fetchLectureSchedule(forceRefresh: forceRefresh);
        if (schedule.jadwal.isNotEmpty) {
          final seen = <String>{};
          final mapped = <AttendanceCourseItem>[];
          for (final item in schedule.jadwal) {
            final key = '${item.idKelas}_${item.idMataKuliah}';
            if (!seen.add(key)) continue;
            mapped.add(
              AttendanceCourseItem(
                nim: schedule.mahasiswa?.nim ?? '',
                namaMahasiswa: schedule.mahasiswa?.namaMahasiswa ?? '',
                idSemesterRegistrasi: schedule.mahasiswa?.semester ?? '',
                namaSemesterRegistrasi: 'Semester Aktif',
                idKelas: item.idKelas,
                idMataKuliah: item.idMataKuliah,
                namaMataKuliah: item.namaMataKuliah,
                sks: '',
              ),
            );
          }
          if (mapped.isNotEmpty) return mapped;
        }
      } catch (err) {
        AppLogger.warn('AcademicPortalService', err);
      }
      rethrow;
    }
  }

  Future<List<AttendanceMeetingItem>> fetchAttendanceMeetings({
    required String idKelas,
    required String idMatakuliah,
  }) async {
    final json =
        await _session.get('/api/presensi/mahasiswa/jadwal-pertemuan/$idKelas/$idMatakuliah');
    return _parseAttendanceMeetings(json);
  }

  /// Validasi magic bytes PDF (`%PDF-`) agar respons HTML error tidak tersimpan sebagai PDF.
  static bool isValidPdfBytes(List<int> bytes) {
    if (bytes.length < 5) return false;
    return bytes[0] == 0x25 && // %
        bytes[1] == 0x50 && // P
        bytes[2] == 0x44 && // D
        bytes[3] == 0x46 && // F
        bytes[4] == 0x2D; // -
  }

  /// Mengunduh dokumen PDF resmi dari server My UNPAM (`DLL.har.json`) dan menyimpannya ke file lokal.
  Future<File> downloadOfficialPdf({
    required String path,
    required String fileName,
    Map<String, dynamic>? query,
  }) async {
    final bytes = await _session.getBytes(path, query: query);
    if (bytes == null || !isValidPdfBytes(bytes)) {
      throw const PortalRequestException(
        'Gagal mengunduh PDF resmi dari My UNPAM. Pastikan sesi aktif dan data semester tersedia.',
      );
    }
    final dir = await getApplicationDocumentsDirectory();
    final safeName = fileName.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    final file = File('${dir.path}/$safeName');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// `GET /api/rangkuman-nilai/cetak` -> `RANGKUMAN NILAI.PDF` (terverifikasi `DLL.har.json` [0]).
  Future<File> downloadTranscriptPdf() => downloadOfficialPdf(
        path: '/api/rangkuman-nilai/cetak',
        fileName: 'RANGKUMAN_NILAI_UNPAM.pdf',
      );

  /// `GET /api/jadwal-kuliah/cetak?semester={id}` -> `JADWAL KULIAH.PDF` (terverifikasi `DLL.har.json` [8]).
  Future<File> downloadSchedulePdf({String? semesterId}) {
    final sem = semesterId?.trim();
    return downloadOfficialPdf(
      path: '/api/jadwal-kuliah/cetak',
      query: (sem != null && sem.isNotEmpty) ? {'semester': sem} : null,
      fileName:
          'JADWAL_KULIAH_UNPAM_${(sem != null && sem.isNotEmpty) ? sem : 'AKTIF'}.pdf',
    );
  }

  static const String _cacheKeyProfileAccountStatus =
      'myunpam_profile_account_status_v1';
  static const String _cacheKeyAttendanceActiveSem =
      'myunpam_attendance_active_sem_v1';
  static const String _cacheKeyAcademicHistory = 'myunpam_academic_history_v1';
  static const String _cacheKeyAuthorizedPortalApps =
      'myunpam_authorized_portal_apps_v1';

  ProfileAccountStatusBundle? getCachedProfileAccountStatus() => _readCache(
        _cacheKeyProfileAccountStatus,
        (raw) {
          if (raw is! Map) {
            throw const FormatException('Invalid profile account status cache');
          }
          final map = Map<String, dynamic>.from(raw);
          return ProfileAccountStatusBundle(
            studyProgress: map['study'] is Map
                ? StudyProgressStatus.fromJson(
                    Map<String, dynamic>.from(map['study'] as Map),
                  )
                : null,
            pmbDocument: map['pmb'] is Map
                ? PmbDocumentStatus.fromJson(
                    Map<String, dynamic>.from(map['pmb'] as Map),
                  )
                : null,
            telegramStatus: map['telegram'] is Map
                ? TelegramConnectionStatus.fromJson(
                    Map<String, dynamic>.from(map['telegram'] as Map),
                  )
                : null,
          );
        },
      );

  AttendanceActiveSemester? getCachedAttendanceActiveSemester() => _readCache(
        _cacheKeyAttendanceActiveSem,
        (raw) => AttendanceActiveSemester.fromJson(
          Map<String, dynamic>.from(raw as Map),
        ),
      );

  AcademicHistoryBundle? getCachedAcademicHistory() => _readCache(
        _cacheKeyAcademicHistory,
        (raw) => AcademicHistoryBundle.fromJson(
          Map<String, dynamic>.from(raw as Map),
        ),
      );

  List<AuthorizedPortalApp>? getCachedAuthorizedPortalApps() => _readCache(
        _cacheKeyAuthorizedPortalApps,
        (raw) => (raw as List)
            .whereType<Map>()
            .map((e) => AuthorizedPortalApp.fromJson(Map<String, dynamic>.from(e)))
            .where((a) => a.name.isNotEmpty)
            .toList(),
      );

  /// Paket 1 HAR (`MY UNPAM.har.json`): Progres Masa Studi, Status Berkas PMB,
  /// & Status Koneksi Telegram diambil secara paralel dan aman.
  Future<ProfileAccountStatusBundle> fetchProfileAccountStatus() async {
    Future<Map<String, dynamic>?> loadStudy() async {
      try {
        final raw = await _session.get('/api/biodata/mahasiswa/posisi-semester');
        if (raw is Map) return Map<String, dynamic>.from(raw);
      } catch (e) {
        debugPrint('[AcademicPortalService] posisi-semester: $e');
      }
      return null;
    }

    Future<Map<String, dynamic>?> loadPmb() async {
      try {
        final raw = await _session.get('/api/periksa/berkas-pmb');
        if (raw is Map) return Map<String, dynamic>.from(raw);
      } catch (e) {
        debugPrint('[AcademicPortalService] berkas-pmb: $e');
      }
      return null;
    }

    Future<Map<String, dynamic>?> loadTelegram() async {
      try {
        final raw = await _session.get('/api/telegram-status-koneksi');
        if (raw is Map) return Map<String, dynamic>.from(raw);
      } catch (e) {
        debugPrint('[AcademicPortalService] telegram-status: $e');
      }
      return null;
    }

    final results = await Future.wait([loadStudy(), loadPmb(), loadTelegram()]);
    final studyMap = results[0];
    final pmbMap = results[1];
    final telegramMap = results[2];

    if (studyMap != null || pmbMap != null || telegramMap != null) {
      await _storage.saveCachedJson(
        _cacheKeyProfileAccountStatus,
        jsonEncode({
          'study': studyMap,
          'pmb': pmbMap,
          'telegram': telegramMap,
        }),
      );
      return ProfileAccountStatusBundle(
        studyProgress:
            studyMap != null ? StudyProgressStatus.fromJson(studyMap) : null,
        pmbDocument: pmbMap != null ? PmbDocumentStatus.fromJson(pmbMap) : null,
        telegramStatus: telegramMap != null
            ? TelegramConnectionStatus.fromJson(telegramMap)
            : null,
      );
    }

    return getCachedProfileAccountStatus() ?? const ProfileAccountStatusBundle();
  }

  /// Paket 3 HAR: `GET /api/presensi/semester-aktif`.
  Future<AttendanceActiveSemester?> fetchAttendanceActiveSemester() async {
    try {
      final raw = await _session.get('/api/presensi/semester-aktif');
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        final parsed = AttendanceActiveSemester.fromJson(map);
        if (parsed.semesterName.isNotEmpty || parsed.semesterId.isNotEmpty) {
          await _storage.saveCachedJson(
            _cacheKeyAttendanceActiveSem,
            jsonEncode(map),
          );
          return parsed;
        }
      }
    } catch (e) {
      debugPrint('[AcademicPortalService] presensi/semester-aktif: $e');
    }
    return getCachedAttendanceActiveSemester();
  }

  /// Paket 2 HAR: Eksplorasi UAPS (Jalur TA, Direktori Dosen Pembimbing,

  /// Riwayat akademik resmi per semester (`IPK`, `IPS`, SKS, & ajuan cuti)
  /// dari `GET /api/biodata/mahasiswa/akademik` (terverifikasi dari `myprofil.har.json`).
  Future<AcademicHistoryBundle?> fetchAcademicHistory() async {
    try {
      final raw = await _session.get('/api/biodata/mahasiswa/akademik');
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        await _storage.saveCachedJson(_cacheKeyAcademicHistory, jsonEncode(map));
        return AcademicHistoryBundle.fromJson(map);
      }
    } catch (e) {
      debugPrint('[AcademicPortalService] biodata/akademik: $e');
    }
    return getCachedAcademicHistory();
  }

  /// Daftar aplikasi portal terotorisasi akun (`LB`, `LSP`, `SISPEMA`, `SISKERMA`)
  /// dari `GET /api/portal/aplikasi` (terverifikasi dari `myprofil.har.json`).
  Future<List<AuthorizedPortalApp>> fetchAuthorizedPortalApps() async {
    try {
      final raw = await _session.get('/api/portal/aplikasi');
      if (raw is List) {
        await _storage.saveCachedJson(
          _cacheKeyAuthorizedPortalApps,
          jsonEncode(raw),
        );
        return raw
            .whereType<Map>()
            .map((e) => AuthorizedPortalApp.fromJson(Map<String, dynamic>.from(e)))
            .where((a) => a.name.isNotEmpty)
            .toList();
      }
    } catch (e) {
      debugPrint('[AcademicPortalService] portal/aplikasi: $e');
    }
    return getCachedAuthorizedPortalApps() ?? const [];
  }
}
