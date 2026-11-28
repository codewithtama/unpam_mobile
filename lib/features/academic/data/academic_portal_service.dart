import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../../../../core/constants/api_constants.dart';
import '../domain/models/academic_document_model.dart';
import '../domain/models/academic_extra_models.dart';
import '../domain/models/academic_grades_model.dart';
import '../domain/models/absence_permit_model.dart';
import '../domain/models/attendance_model.dart';
import '../domain/models/campus_info_model.dart';
import '../domain/models/course_project_model.dart';
import '../domain/models/finance_model.dart';
import '../domain/models/khs_model.dart';
import '../domain/models/krs_model.dart';
import '../domain/models/lecture_schedule_model.dart';
import '../domain/models/seminar_certificate_model.dart';
import '../domain/models/student_biodata_model.dart';
import '../domain/models/thesis_model.dart';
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

  static List<SeminarCertificateItem> _parseCertificates(dynamic json) => (json as List)
      .map((e) => SeminarCertificateItem.fromJson(e as Map<String, dynamic>))
      .toList();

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

  static KrsResponse _parseKrs(dynamic json) =>
      KrsResponse.fromJson(json as Map<String, dynamic>);

  static KhsResponse _parseKhs(dynamic json) =>
      KhsResponse.fromJson(json as Map<String, dynamic>);

  static List<AcademicDocumentItem> _parseDocuments(dynamic json) => (json as List)
      .map((e) => AcademicDocumentItem.fromJson(e as Map<String, dynamic>))
      .toList();

  static List<AcademicDocumentCategory> _parseDocumentCategories(dynamic json) => (json as List)
      .map((e) => AcademicDocumentCategory.fromJson(e as Map<String, dynamic>))
      .toList();

  static ThesisResponse _parseThesis(dynamic json) {
    if (json is Map<String, dynamic>) {
      List<ThesisGuidanceItem> guidance = const [];
      ThesisSupervisors? supervisors;
      if (json['bimbingan_riwayat'] is List) {
        guidance = (json['bimbingan_riwayat'] as List)
            .whereType<Map<String, dynamic>>()
            .map((e) => ThesisGuidanceItem.fromJson(e))
            .toList();
      }
      if (json['supervisors'] is Map<String, dynamic>) {
        supervisors = ThesisSupervisors.fromJson(json['supervisors'] as Map<String, dynamic>);
      }
      return ThesisResponse.fromJson(json, guidance: guidance, supervisors: supervisors);
    }
    return const ThesisResponse();
  }

  static CourseProjectResponse _parseCourseProjects(dynamic json) =>
      CourseProjectResponse.fromJson(json);

  static AbsencePermitResponse _parseAbsencePermits(dynamic json) =>
      AbsencePermitResponse.fromJson(json);

  // Cache Readers
  StudentBiodata? getCachedBiodata() =>
      _readCache(ApiConstants.myUnpamCachedBiodataKey, _parseBiodata) ??
      _session.buildFallbackBiodataFromJwt();

  AcademicGradesResponse? getCachedGrades() =>
      _readCache(ApiConstants.myUnpamCachedGradesKey, _parseGrades);

  LectureScheduleResponse? getCachedSchedule() =>
      _readCache(ApiConstants.myUnpamCachedScheduleKey, _parseSchedule);

  List<SeminarCertificateItem>? getCachedCertificates() =>
      _readCache(ApiConstants.myUnpamCachedCertificatesKey, _parseCertificates);

  List<AttendanceCourseItem>? getCachedAttendanceCourses() =>
      _readCache(ApiConstants.myUnpamCachedAttendanceCoursesKey, _parseAttendanceCourses);

  KrsResponse? getCachedKrs({String? semesterId}) {
    final key = (semesterId != null && semesterId.trim().isNotEmpty)
        ? '${ApiConstants.myUnpamCachedKrsKey}_${semesterId.trim()}'
        : ApiConstants.myUnpamCachedKrsKey;
    return _readCache(key, _parseKrs);
  }

  KhsResponse? getCachedKhs({String? semesterId}) {
    final key = (semesterId != null && semesterId.trim().isNotEmpty)
        ? '${ApiConstants.myUnpamCachedKhsKey}_${semesterId.trim()}'
        : ApiConstants.myUnpamCachedKhsKey;
    return _readCache(key, _parseKhs);
  }

  List<SemesterItem> getCachedSemesters() {
    final cached = _storage.getCachedSemesters();
    if (cached == null) return const [];
    try {
      final decoded = jsonDecode(cached);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => SemesterItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      debugPrint('[AcademicPortalService] invalid semester cache: $e');
      return const [];
    }
  }

  List<AcademicDocumentItem>? getCachedDocuments() =>
      _readCache(ApiConstants.myUnpamCachedDokumenKey, _parseDocuments);

  List<AcademicDocumentCategory>? getCachedDocumentCategories() =>
      _readCache(ApiConstants.myUnpamCachedDokumenKategoriKey, _parseDocumentCategories);

  ThesisResponse? getCachedThesis() =>
      _readCache(ApiConstants.myUnpamCachedThesisKey, _parseThesis);

  CourseProjectResponse? getCachedCourseProjects() =>
      _readCache('${ApiConstants.myUnpamCachedCourseProjectsKey}_1', _parseCourseProjects) ??
      _readCache(ApiConstants.myUnpamCachedCourseProjectsKey, _parseCourseProjects);

  AbsencePermitResponse? getCachedAbsencePermits() =>
      _readCache('${ApiConstants.myUnpamCachedAbsencePermitsKey}_1', _parseAbsencePermits) ??
      _readCache(ApiConstants.myUnpamCachedAbsencePermitsKey, _parseAbsencePermits);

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
      final fallback = _session.buildFallbackBiodataFromJwt();
      if (fallback != null) return fallback;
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

  Future<List<SeminarCertificateItem>> fetchSeminarCertificates({bool forceRefresh = false}) =>
      _fetch(
        path: '/api/event/sertifikat',
        cacheKey: ApiConstants.myUnpamCachedCertificatesKey,
        parse: _parseCertificates,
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

  Future<KrsResponse> fetchKrs({
    String? semesterId,
    String? semesterName,
    bool forceRefresh = false,
  }) async {
    final normalizedSem = semesterId?.trim();
    if (normalizedSem == null || normalizedSem.isEmpty) {
      return _fetch(
        path: '/api/krs',
        cacheKey: ApiConstants.myUnpamCachedKrsKey,
        parse: _parseKrs,
        forceRefresh: forceRefresh,
      );
    }

    final cacheKey = '${ApiConstants.myUnpamCachedKrsKey}_$normalizedSem';
    if (!forceRefresh) {
      final cached = _readCache(cacheKey, _parseKrs);
      if (cached != null) return cached;
    }

    KrsResponse? matchedResponse;
    final attempts = <Future<dynamic> Function()>[
      () => _session.get('/api/krs', query: {'semester': normalizedSem}),
      () => _session.get(
            '/api/krs',
            query: {'id_semester_registrasi': normalizedSem},
          ),
      () => _session.get('/api/krs/$normalizedSem'),
    ];

    Object? lastError;
    for (final attempt in attempts) {
      try {
        final raw = await attempt();
        if (raw is Map) {
          final parsed = _parseKrs(Map<String, dynamic>.from(raw));
          final returnedSem =
              parsed.semester?.idSemesterRegistrasi.trim() ?? '';
          if (returnedSem == normalizedSem) {
            matchedResponse = parsed;
            break;
          }
        }
      } on SessionExpiredException {
        rethrow;
      } catch (e) {
        lastError = e;
      }
    }

    if (matchedResponse != null) {
      await _storage.saveCachedJson(
        cacheKey,
        jsonEncode(matchedResponse.toJson()),
      );
      return matchedResponse;
    }

    try {
      final grades = getCachedGrades() ??
          await fetchAcademicGrades(forceRefresh: false);
      final synthesized = KrsResponse.fromTranscriptSemester(
        grades: grades,
        semesterId: normalizedSem,
        semesterName: semesterName,
      );
      if (synthesized != null) {
        await _storage.saveCachedJson(
          cacheKey,
          jsonEncode(synthesized.toJson()),
        );
        return synthesized;
      }
    } on SessionExpiredException {
      rethrow;
    } catch (e) {
      debugPrint('[AcademicPortalService] KRS transcript fallback skipped: $e');
    }

    final cached = _readCache(cacheKey, _parseKrs);
    if (cached != null) return cached;

    if (lastError != null) throw lastError;
    return KrsResponse(
      semester: KrsSemester(
        idSemesterRegistrasi: normalizedSem,
        namaSemesterRegistrasi: (semesterName != null && semesterName.isNotEmpty)
            ? semesterName
            : KhsResponse.formatSemesterCode(normalizedSem),
      ),
      courses: const [],
    );
  }

  Future<List<SemesterItem>> fetchSemesters({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cached = getCachedSemesters();
      if (cached.isNotEmpty) return cached;
    }
    try {
      final raw = await _session.get('/api/semester');
      if (raw is List) {
        await _storage.saveCachedSemesters(jsonEncode(raw));
        return raw
            .whereType<Map>()
            .map((e) => SemesterItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      return getCachedSemesters();
    } on SessionExpiredException {
      rethrow;
    } catch (e) {
      debugPrint('[AcademicPortalService] fetchSemesters fallback cache: $e');
      final cached = getCachedSemesters();
      if (cached.isNotEmpty) return cached;
      rethrow;
    }
  }

  Future<KhsResponse> fetchKhs({
    String? semesterId,
    String? semesterName,
    bool forceRefresh = false,
  }) async {
    final normalizedSem = semesterId?.trim();
    if (normalizedSem == null || normalizedSem.isEmpty) {
      return _fetch(
        path: '/api/khs',
        cacheKey: ApiConstants.myUnpamCachedKhsKey,
        parse: _parseKhs,
        forceRefresh: forceRefresh,
      );
    }

    final cacheKey = '${ApiConstants.myUnpamCachedKhsKey}_$normalizedSem';
    if (!forceRefresh) {
      final cached = _readCache(cacheKey, _parseKhs);
      if (cached != null) return cached;
    }

    // 1. Coba endpoint resmi /api/khs?semester=<id>, lalu fallback parameter
    //    id_semester_registrasi atau path /api/khs/<id> jika server mengabaikan query.
    KhsResponse? matchedResponse;
    final attempts = <Future<dynamic> Function()>[
      () => _session.get('/api/khs', query: {'semester': normalizedSem}),
      () => _session.get(
            '/api/khs',
            query: {'id_semester_registrasi': normalizedSem},
          ),
      () => _session.get('/api/khs/$normalizedSem'),
    ];

    Object? lastError;
    for (final attempt in attempts) {
      try {
        final raw = await attempt();
        if (raw is Map) {
          final parsed = _parseKhs(Map<String, dynamic>.from(raw));
          final returnedSem =
              parsed.semester?.idSemesterRegistrasi.trim() ?? '';
          if (returnedSem == normalizedSem) {
            matchedResponse = parsed;
            break;
          }
        }
      } on SessionExpiredException {
        rethrow;
      } catch (e) {
        lastError = e;
      }
    }

    if (matchedResponse != null) {
      await _storage.saveCachedJson(
        cacheKey,
        jsonEncode(matchedResponse.toJson()),
      );
      return matchedResponse;
    }

    // 2. Fallback: rekonstruksi KHS semester lampau dari /api/rangkuman-nilai
    //    (fmasa == normalizedSem) agar nilai semester sebelumnya tetap tampil.
    try {
      final grades = getCachedGrades() ??
          await fetchAcademicGrades(forceRefresh: false);
      final synthesized = KhsResponse.fromTranscriptSemester(
        grades: grades,
        semesterId: normalizedSem,
        semesterName: semesterName,
      );
      if (synthesized != null) {
        await _storage.saveCachedJson(
          cacheKey,
          jsonEncode(synthesized.toJson()),
        );
        return synthesized;
      }
    } on SessionExpiredException {
      rethrow;
    } catch (e) {
      debugPrint('[AcademicPortalService] KHS transcript fallback skipped: $e');
    }

    final cached = _readCache(cacheKey, _parseKhs);
    if (cached != null) return cached;

    if (lastError != null) throw lastError;
    return KhsResponse(
      ips: 0,
      semester: KhsSemester(
        idSemesterRegistrasi: normalizedSem,
        namaSemesterRegistrasi: (semesterName != null && semesterName.isNotEmpty)
            ? semesterName
            : KhsResponse.formatSemesterCode(normalizedSem),
      ),
      courses: const [],
    );
  }

  Future<List<AcademicDocumentItem>> fetchDocuments({bool forceRefresh = false}) => _fetch(
        path: '/api/dokumen',
        cacheKey: ApiConstants.myUnpamCachedDokumenKey,
        parse: _parseDocuments,
        forceRefresh: forceRefresh,
      );

  List<CampusInfoItem>? getCachedCampusInfo() =>
      _readCache('myunpam_cached_campus_info', _parseCampusInfo);

  Future<List<CampusInfoItem>> fetchCampusInfo({bool forceRefresh = false}) => _fetch(
        path: '/api/informasi',
        cacheKey: 'myunpam_cached_campus_info',
        parse: _parseCampusInfo,
        forceRefresh: forceRefresh,
      );

  List<CampusInfoItem> _parseCampusInfo(dynamic json) {
    final list = json is List
        ? json
        : (json is Map && json['data'] is List ? json['data'] as List : const []);
    return list
        .whereType<Map<String, dynamic>>()
        .map(CampusInfoItem.fromJson)
        .toList();
  }

  Future<List<AcademicDocumentCategory>> fetchDocumentCategories({bool forceRefresh = false}) =>
      _fetch(
        path: '/api/dokumen/kategori',
        cacheKey: ApiConstants.myUnpamCachedDokumenKategoriKey,
        parse: _parseDocumentCategories,
        forceRefresh: forceRefresh,
      );

  Future<ThesisResponse> fetchThesis({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cached = _readCache(ApiConstants.myUnpamCachedThesisKey, _parseThesis);
      if (cached != null) return cached;
    }

    final rawThesis = await _session.get('/api/tugas-akhir/mahasiswa');
    final thesisMap = rawThesis is Map<String, dynamic> ? rawThesis : <String, dynamic>{};

    List<ThesisGuidanceItem> guidance = const [];
    ThesisSupervisors? supervisors;

    try {
      final rawGuidance = await _session.get('/api/tugas-akhir/bimbingan-riwayat');
      if (rawGuidance is List) {
        guidance = rawGuidance
            .whereType<Map<String, dynamic>>()
            .map((e) => ThesisGuidanceItem.fromJson(e))
            .toList();
      }
    } catch (e) {
      debugPrint('[AcademicPortalService] guidance history skipped: $e');
    }

    try {
      final rawSupervisors = await _session.get('/api/tugas-akhir/mahasiswa/pembimbing');
      if (rawSupervisors is Map<String, dynamic> && rawSupervisors['data_pembimbing'] is Map) {
        supervisors = ThesisSupervisors.fromJson(
            rawSupervisors['data_pembimbing'] as Map<String, dynamic>);
      }
    } catch (e) {
      debugPrint('[AcademicPortalService] supervisors skipped: $e');
    }

    final response = ThesisResponse.fromJson(
      thesisMap,
      guidance: guidance,
      supervisors: supervisors,
    );
    await _storage.saveCachedJson(ApiConstants.myUnpamCachedThesisKey, jsonEncode(response.toJson()));
    return response;
  }

  Future<CourseProjectResponse> fetchCourseProjects({
    bool forceRefresh = false,
    int page = 1,
  }) =>
      _fetch(
        path: '/api/penugasan-proyek',
        query: {'page': page.toString()},
        cacheKey: '${ApiConstants.myUnpamCachedCourseProjectsKey}_$page',
        parse: _parseCourseProjects,
        forceRefresh: forceRefresh,
      );

  Future<AbsencePermitResponse> fetchAbsencePermits({
    bool forceRefresh = false,
    int page = 1,
  }) =>
      _fetch(
        path: '/api/absen-jalan/pengajuan-izin',
        query: {'page': page.toString()},
        cacheKey: '${ApiConstants.myUnpamCachedAbsencePermitsKey}_$page',
        parse: _parseAbsencePermits,
        forceRefresh: forceRefresh,
      );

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

  /// `GET /api/krs/cetak?semester={id}` -> `KARTU RENCANA STUDI.PDF` (terverifikasi `DLL.har.json` [14]).
  Future<File> downloadKrsPdf({String? semesterId}) {
    final sem = semesterId?.trim();
    return downloadOfficialPdf(
      path: '/api/krs/cetak',
      query: (sem != null && sem.isNotEmpty) ? {'semester': sem} : null,
      fileName:
          'KRS_UNPAM_${(sem != null && sem.isNotEmpty) ? sem : 'AKTIF'}.pdf',
    );
  }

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

  /// `GET /api/absen-jalan/jenis-lampiran-pengajuan` -> `[{"id":1,"nama":"Izin"},{"id":2,"nama":"Sakit"}]`.
  Future<List<Map<String, String>>> fetchAttachmentTypes() async {
    const defaults = <Map<String, String>>[
      {'id': '1', 'nama': 'Izin'},
      {'id': '2', 'nama': 'Sakit'},
    ];
    try {
      final raw = await _session.get('/api/absen-jalan/jenis-lampiran-pengajuan');
      if (raw is List && raw.isNotEmpty) {
        final parsed = raw
            .whereType<Map>()
            .map((e) => {
                  'id': (e['id'] ?? '').toString().trim(),
                  'nama': (e['nama'] ?? '').toString().trim(),
                })
            .where((e) => e['id']!.isNotEmpty && e['nama']!.isNotEmpty)
            .toList();
        if (parsed.isNotEmpty) return parsed;
      }
    } catch (e) {
      debugPrint('[AcademicPortalService] fetchAttachmentTypes fallback: $e');
    }
    return defaults;
  }

  /// `POST /api/penugasan-proyek` (`multipart/form-data`, terverifikasi `DLL.har.json` [21]).
  Future<String> submitCourseProject({
    required String idMataKuliah,
    required String idJenisLampiran,
    required String catatanLampiran,
    String? filePath,
    String? fileName,
  }) async {
    final response = await _session.postMultipart(
      '/api/penugasan-proyek',
      buildFormData: () async {
        final map = <String, dynamic>{
          'id_mata_kuliah': idMataKuliah.trim(),
          'id_jenis_lampiran': idJenisLampiran.trim(),
          'catatan_lampiran': catatanLampiran.trim(),
        };
        if (filePath != null && filePath.trim().isNotEmpty) {
          final cleanPath = filePath.trim();
          final name = (fileName != null && fileName.trim().isNotEmpty)
              ? fileName.trim()
              : cleanPath.split(Platform.pathSeparator).last;
          map['file_lampiran'] = await MultipartFile.fromFile(
            cleanPath,
            filename: name,
          );
        }
        return FormData.fromMap(map);
      },
    );

    if (response is Map && response['message'] != null) {
      final msg = response['message'].toString().trim();
      if (msg.isNotEmpty) return msg;
    }
    return 'Pengajuan izin berhasil terkirim';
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
  /// Rekomendasi Topik Penelitian Dosen, Izin & Riwayat Perubahan Pembimbing).
  Future<ThesisExplorationBundle> fetchThesisExploration({int page = 1}) async {
    Future<List<ThesisTypeOption>> loadTypes() async {
      try {
        final raw = await _session.get('/api/tugas-akhir/jenis-tugas-akhir');
        if (raw is List) {
          return raw
              .whereType<Map>()
              .map((e) => ThesisTypeOption.fromJson(Map<String, dynamic>.from(e)))
              .where((t) => t.name.isNotEmpty)
              .toList();
        }
      } catch (e) {
        debugPrint('[AcademicPortalService] jenis-tugas-akhir: $e');
      }
      return const [];
    }

    Future<List<ThesisAdvisorOption>> loadAdvisors() async {
      try {
        final raw = await _session.get('/api/tugas-akhir/dosen-pembimbing');
        if (raw is List) {
          return raw
              .whereType<Map>()
              .map(
                (e) => ThesisAdvisorOption.fromJson(Map<String, dynamic>.from(e)),
              )
              .where((a) => a.name.isNotEmpty)
              .toList();
        }
      } catch (e) {
        debugPrint('[AcademicPortalService] dosen-pembimbing: $e');
      }
      return const [];
    }

    Future<ResearchRecommendationPage?> loadResearch() async {
      try {
        final raw = await _session.get(
          '/api/tugas-akhir/rekomendasi/pembimbing/penelitian',
          query: {'page': page},
        );
        if (raw is Map) {
          return ResearchRecommendationPage.fromJson(
            Map<String, dynamic>.from(raw),
          );
        }
      } catch (e) {
        debugPrint('[AcademicPortalService] rekomendasi/penelitian: $e');
      }
      return null;
    }

    Future<bool> loadPermission() async {
      try {
        final raw = await _session.get('/api/tugas-akhir/izin-perubahan');
        if (raw is List) return raw.isNotEmpty;
        if (raw is Map) return raw['allowed'] == true || raw['izin'] == true;
      } catch (e) {
        debugPrint('[AcademicPortalService] izin-perubahan: $e');
      }
      return false;
    }

    Future<List<AdvisorChangeRecord>> loadChanges() async {
      try {
        final raw = await _session.get(
          '/api/tugas-akhir/perubahan-pembimbing/mahasiswa',
          query: {'page': 1},
        );
        final list = raw is Map && raw['data'] is List
            ? raw['data'] as List
            : (raw is List ? raw : const []);
        return list
            .whereType<Map>()
            .map((e) => AdvisorChangeRecord.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      } catch (e) {
        debugPrint('[AcademicPortalService] perubahan-pembimbing: $e');
      }
      return const [];
    }

    final results = await Future.wait([
      loadTypes(),
      loadAdvisors(),
      loadResearch(),
      loadPermission(),
      loadChanges(),
    ]);

    return ThesisExplorationBundle(
      thesisTypes: results[0] as List<ThesisTypeOption>,
      advisors: results[1] as List<ThesisAdvisorOption>,
      researchPage: results[2] as ResearchRecommendationPage?,
      hasChangePermission: results[3] as bool,
      advisorChanges: results[4] as List<AdvisorChangeRecord>,
    );
  }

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
