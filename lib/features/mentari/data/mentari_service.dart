import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;
import 'package:webview_flutter/webview_flutter.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/portal_token_utils.dart';
import '../domain/models/mentari_course_model.dart';
import '../domain/models/mentari_interactive_models.dart';
import '../domain/models/mentari_section_model.dart';
import '../domain/models/mentari_module_model.dart';
import 'mentari_web_fetcher.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';
class MentariAuthException implements Exception {
  final String message;
  const MentariAuthException([
    this.message = 'Sesi Mentari LMS belum terhubung atau telah kedaluwarsa. Silakan login ke Mentari.',
  ]);
  @override
  String toString() => message;
}

class MentariService {
  final StorageService _storage;
  final Dio _dio;
  MentariWebFetcher? webFetcher;
  Future<bool> Function({bool force})? silentSsoRefresher;

  MentariService(
    this._storage, {
    Dio? dio,
    this.webFetcher,
    this.silentSsoRefresher,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: ApiConstants.mentariBaseUrl,
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 25),
                validateStatus: (status) => status != null && status < 500,
                headers: {
                  'Accept': 'application/json, text/html, */*',
                  'User-Agent': _storage.getRuntimeUserAgent() ??
                      ApiConstants.webViewUserAgent,
                },
              ),
            );

  String? get activeBearerToken => _validMentariToken;

  String? get _validMentariToken {
    final token = _storage.getMentariToken();
    if (token == null ||
        !PortalTokenUtils.isValidMentariToken(token) ||
        !PortalTokenUtils.isTokenFresh(token)) {
      return null;
    }
    return token;
  }

  bool get hasActiveSession {
    final sesskey = _storage.getMentariSesskey();
    final cookies = _storage.getMentariCookies();
    final cached = _storage.getMentariCachedCourses();
    return _validMentariToken != null ||
        (sesskey != null && sesskey.isNotEmpty) ||
        (cookies != null && cookies.isNotEmpty) ||
        (cached != null && cached.isNotEmpty);
  }

  Future<bool> _trySilentSsoHandoff({bool force = false}) async {
    final refresher = silentSsoRefresher;
    if (refresher == null) return false;
    try {
      return await refresher(force: force);
    } catch (e) {
      debugPrint('[MentariService] silentSsoRefresher error: $e');
      return false;
    }
  }

  Future<Map<String, String>> _buildHeaders() async {
    final headers = <String, String>{};
    var cookies = _storage.getMentariCookies() ?? _storage.getCookies();

    if (cookies == null || cookies.isEmpty) {
      try {
        final webCookies = await WebViewCookieManager().getCookies(
          domain: Uri.parse(ApiConstants.mentariBaseUrl),
        );
        if (webCookies.isNotEmpty) {
          cookies = webCookies.map((c) => '${c.name}=${c.value}').join('; ');
          await _storage.saveMentariCookies(cookies);
        }
      } catch (err) {
        AppLogger.warn('MentariService', err);
      }
    }

    if (cookies != null && cookies.isNotEmpty) {
      headers['Cookie'] = cookies;
    }

    // Hanya gunakan JWT khusus Mentari LMS (HS256, masa aktif 90 hari).
    // Jangan pernah mengirim JWT RS256 My UNPAM ke server Mentari karena pasti ditolak 401/403.
    final token = _validMentariToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    final runtimeUa = _storage.getRuntimeUserAgent();
    if (runtimeUa != null && runtimeUa.isNotEmpty) {
      headers['User-Agent'] = runtimeUa;
    }

    return headers;
  }

  void _tryExtractAndSaveSesskey(String html) {
    if (html.isEmpty) return;

    final m1 = RegExp(r'"sesskey":\s*"([a-zA-Z0-9]+)"').firstMatch(html);
    if (m1 != null) {
      final key = m1.group(1);
      if (key != null && key.isNotEmpty) {
        _storage.saveMentariSesskey(key);
        return;
      }
    }

    final m2 = RegExp(r'name=[\x22\x27]sesskey[\x22\x27]\s+value=[\x22\x27]([a-zA-Z0-9]+)[\x22\x27]').firstMatch(html);
    if (m2 != null) {
      final key = m2.group(1);
      if (key != null && key.isNotEmpty) {
        _storage.saveMentariSesskey(key);
        return;
      }
    }

    final m3 = RegExp(r'logout\.php\?sesskey=([a-zA-Z0-9]+)').firstMatch(html);
    if (m3 != null) {
      final key = m3.group(1);
      if (key != null && key.isNotEmpty) {
        _storage.saveMentariSesskey(key);
        return;
      }
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 1. Fetch Enrolled Courses
  // ──────────────────────────────────────────────────────────────────────────

  Future<List<MentariCourseModel>> fetchEnrolledCourses({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cachedJson = _storage.getMentariCachedCourses();
      if (cachedJson != null && cachedJson.isNotEmpty) {
        try {
          final list = jsonDecode(cachedJson) as List<dynamic>;
          final parsed = list
              .whereType<Map<String, dynamic>>()
              .map((e) => MentariCourseModel.fromJson(e))
              .toList();
          if (parsed.isNotEmpty) return parsed;
        } catch (e) {
          debugPrint('[MentariService] Cache parse error: $e');
        }
      }
    }

    if (_validMentariToken == null) {
      await _trySilentSsoHandoff();
    }

    var headers = await _buildHeaders();

    // ── Strategi 1 (Utama / Dio-First): Direct Mentari REST API (/api/user-course) ──
    // Menghemat 80–150 MB RAM karena tidak menyalakan Headless Chromium WebView saat normal.
    try {
      var res = await _dio.get<dynamic>(
        '/api/user-course?page=1&limit=100',
        options: Options(headers: headers),
      );

      if (res.statusCode == 401 && await _trySilentSsoHandoff(force: true)) {
        headers = await _buildHeaders();
        res = await _dio.get<dynamic>(
          '/api/user-course?page=1&limit=100',
          options: Options(headers: headers),
        );
      }

      if (res.statusCode == 200 && res.data != null) {
        final rawData = res.data is String ? jsonDecode(res.data) : res.data;
        List<dynamic>? list;
        if (rawData is List) {
          list = rawData;
        } else if (rawData is Map && rawData['data'] is List) {
          list = rawData['data'] as List;
        } else if (rawData is Map && rawData['courses'] is List) {
          list = rawData['courses'] as List;
        }

        if (list != null && list.isNotEmpty) {
          final courses = list
              .whereType<Map<String, dynamic>>()
              .map((e) => MentariCourseModel.fromJson(e))
              .toList();
          if (courses.isNotEmpty) {
            await _storage.saveMentariCachedCourses(
              jsonEncode(courses.map((c) => c.toJson()).toList()),
            );
            return courses;
          }
        }
      }
    } catch (e) {
      debugPrint('[MentariService] REST /api/user-course error: $e');
    }

    // ── Strategi 2: Moodle AJAX Service ──
    var sesskey = _storage.getMentariSesskey();
    if (sesskey == null || sesskey.isEmpty) {
      try {
        final homeRes = await _dio.get('/', options: Options(headers: headers));
        if (homeRes.statusCode == 200 && homeRes.data is String) {
          _tryExtractAndSaveSesskey(homeRes.data as String);
          sesskey = _storage.getMentariSesskey();
        }
      } catch (err) {
        AppLogger.warn('MentariService', err);
      }
    }

    if (sesskey != null && sesskey.isNotEmpty) {
      try {
        final payload = [
          {
            'index': 0,
            'methodname': 'core_course_get_enrolled_courses_by_timeline_classification',
            'args': {
              'offset': 0,
              'limit': 50,
              'classification': 'all',
              'sort': 'fullname',
            },
          }
        ];

        final res = await _dio.post(
          '/lib/ajax/service.php?sesskey=$sesskey&info=core_course_get_enrolled_courses_by_timeline_classification',
          data: jsonEncode(payload),
          options: Options(
            headers: headers,
            contentType: 'application/json',
          ),
        );

        if (res.statusCode == 200 && res.data != null) {
          final rawData = res.data is String ? jsonDecode(res.data) : res.data;
          if (rawData is List && rawData.isNotEmpty) {
            final first = rawData.first;
            if (first is Map && first['data'] is Map && first['data']['courses'] is List) {
              final rawCourses = first['data']['courses'] as List;
              final courses = rawCourses
                  .whereType<Map<String, dynamic>>()
                  .map((e) => MentariCourseModel.fromJson(e))
                  .toList();
              if (courses.isNotEmpty) {
                await _storage.saveMentariCachedCourses(
                  jsonEncode(courses.map((c) => c.toJson()).toList()),
                );
                return courses;
              }
            }
          }
        }
      } catch (e) {
        debugPrint('[MentariService] AJAX fetch courses error: $e');
      }
    }

    // ── Strategi 3: Scrape Dashboard HTML ──
    try {
      final res = await _dio.get('/my/', options: Options(headers: headers));
      if (res.statusCode == 200 && res.data is String) {
        final html = res.data as String;
        _tryExtractAndSaveSesskey(html);
        final courses = _parseCoursesFromHtml(html);
        if (courses.isNotEmpty) {
          await _storage.saveMentariCachedCourses(
            jsonEncode(courses.map((c) => c.toJson()).toList()),
          );
          return courses;
        }
      }
    } catch (e) {
      debugPrint('[MentariService] Scrape dashboard error: $e');
    }

    // ── Strategi 4 (Fallback): Headless WebFetcher hanya jika Dio gagal / terkena Cloudflare ──
    if (webFetcher != null) {
      try {
        final fetchedCourses = await webFetcher!.fetchCoursesDirectly();
        if (fetchedCourses.isNotEmpty) {
          await _storage.saveMentariCachedCourses(
            jsonEncode(fetchedCourses.map((c) => c.toJson()).toList()),
          );
          return fetchedCourses;
        }
      } on CloudflareChallengeException {
        rethrow;
      } catch (e) {
        debugPrint('[MentariService] WebFetcher fallback fetch courses error: $e');
      }
    }

    final cachedJson = _storage.getMentariCachedCourses();
    if (cachedJson != null && cachedJson.isNotEmpty) {
      final list = jsonDecode(cachedJson) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map((e) => MentariCourseModel.fromJson(e))
          .toList();
    }

    throw const MentariAuthException();
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 2. Fetch Course Details (Pertemuan 1-21 & Peserta Kelas)
  // ──────────────────────────────────────────────────────────────────────────

  Future<List<MentariSectionModel>> fetchCourseSections(
    int courseId, {
    String? courseCode,
    bool forceRefresh = false,
  }) async {
    final bundle = await fetchCourseDetailBundle(
      courseId,
      courseCode: courseCode,
      forceRefresh: forceRefresh,
    );
    return bundle.$1;
  }

  Future<(List<MentariSectionModel>, List<MentariParticipantModel>)> fetchCourseDetailBundle(
    int courseId, {
    String? courseCode,
    bool forceRefresh = false,
  }) async {
    final participantCacheKey = 'mentari_participants_$courseId';

    if (!forceRefresh) {
      final cachedJson = _storage.getMentariCachedCourseDetail(courseId);
      if (cachedJson != null && cachedJson.isNotEmpty) {
        try {
          final list = jsonDecode(cachedJson) as List<dynamic>;
          final parsed = list
              .whereType<Map<String, dynamic>>()
              .map((e) => MentariSectionModel.fromJson(e))
              .toList();
          final cachedParticipantsRaw = _storage.getCachedJson(participantCacheKey);
          final parsedParticipants = <MentariParticipantModel>[];
          if (cachedParticipantsRaw != null && cachedParticipantsRaw.isNotEmpty) {
            final pList = jsonDecode(cachedParticipantsRaw) as List<dynamic>;
            parsedParticipants.addAll(
              pList.whereType<Map<String, dynamic>>().map(MentariParticipantModel.fromJson),
            );
          }
          if (parsed.isNotEmpty) return (parsed, parsedParticipants);
        } catch (e) {
          debugPrint('[MentariService] Cache course detail parse error: $e');
        }
      }
    }

    final identifier = (courseCode != null && courseCode.isNotEmpty) ? courseCode : '$courseId';

    final headers = await _buildHeaders();

    // ── Strategi 1 (Utama / Dio-First): Direct Mentari REST API (/api/user-course/$identifier) ──
    try {
      final res = await _dio.get(
        '/api/user-course/$identifier',
        options: Options(headers: headers),
      );

      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data is String ? jsonDecode(res.data) : res.data;
        List<dynamic>? list;
        List<dynamic>? pList;
        if (raw is Map) {
          if (raw['data'] is List) {
            list = raw['data'] as List;
          } else if (raw['section'] is List) {
            list = raw['section'] as List;
          }
          if (raw['peserta'] is List) {
            pList = raw['peserta'] as List;
          }
        } else if (raw is List) {
          list = raw;
        }

        if (list != null && list.isNotEmpty) {
          final sections = list
              .whereType<Map<String, dynamic>>()
              .map((s) => MentariSectionModel.fromJson(s))
              .toList();
          final participants = (pList ?? const [])
              .whereType<Map<String, dynamic>>()
              .map((p) => MentariParticipantModel.fromJson(p))
              .toList();
          if (sections.isNotEmpty) {
            await _storage.saveMentariCachedCourseDetail(
              courseId,
              jsonEncode(sections.map((s) => s.toJson()).toList()),
            );
            if (participants.isNotEmpty) {
              await _storage.saveCachedJson(
                participantCacheKey,
                jsonEncode(participants.map((p) => p.toJson()).toList()),
              );
            }
            return (sections, participants);
          }
        }
      }
    } catch (e) {
      debugPrint('[MentariService] REST /api/user-course/$identifier error: $e');
    }

    for (final path in ['/u-courses/$identifier', '/course/view.php?id=$courseId']) {
      try {
        final res = await _dio.get(path, options: Options(headers: headers));
        if (res.statusCode == 200 && res.data is String) {
          final html = res.data as String;
          _tryExtractAndSaveSesskey(html);
          final sections = parseSectionsFromHtml(html);
          if (sections.isNotEmpty) {
            await _storage.saveMentariCachedCourseDetail(
              courseId,
              jsonEncode(sections.map((s) => s.toJson()).toList()),
            );
            return (sections, const <MentariParticipantModel>[]);
          }
        }
      } catch (e) {
        debugPrint('[MentariService] Scrape course detail ($path) error: $e');
      }
    }

    // ── Strategi 3 (Fallback): Headless WebFetcher hanya jika Dio gagal / terkena Cloudflare ──
    if (webFetcher != null) {
      try {
        final bundle =
            await webFetcher!.fetchCourseDetailBundleDirectly(identifier);
        if (bundle.$1.isNotEmpty) {
          await _storage.saveMentariCachedCourseDetail(
            courseId,
            jsonEncode(bundle.$1.map((s) => s.toJson()).toList()),
          );
          if (bundle.$2.isNotEmpty) {
            await _storage.saveCachedJson(
              participantCacheKey,
              jsonEncode(bundle.$2.map((p) => p.toJson()).toList()),
            );
          }
          return bundle;
        }
      } on CloudflareChallengeException {
        rethrow;
      } catch (e) {
        debugPrint('[MentariService] WebFetcher fallback fetch detail error: $e');
      }
    }

    final cachedJson = _storage.getMentariCachedCourseDetail(courseId);
    if (cachedJson != null && cachedJson.isNotEmpty) {
      final list = jsonDecode(cachedJson) as List<dynamic>;
      final sections = list
          .whereType<Map<String, dynamic>>()
          .map((e) => MentariSectionModel.fromJson(e))
          .toList();
      return (sections, const <MentariParticipantModel>[]);
    }

    return (const <MentariSectionModel>[], const <MentariParticipantModel>[]);
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 3. Native Interactive Modules (100% Real Mentari REST API — Direct Dio + Session Bridge)
  // ──────────────────────────────────────────────────────────────────────────

  /// Mendecode URI `data:image/<type>;base64,<payload>` untuk dipakai langsung oleh Vision AI.
  static ({Uint8List bytes, String mimeType})? decodeDataImageUri(String uri) {
    final trimmed = uri.trim();
    if (!trimmed.toLowerCase().startsWith('data:image/')) return null;
    final commaIdx = trimmed.indexOf(',');
    if (commaIdx == -1) return null;
    final meta = trimmed.substring(5, commaIdx).toLowerCase();
    if (!meta.contains(';base64')) return null;
    final semiIdx = meta.indexOf(';');
    final mimeType = semiIdx > 0 ? meta.substring(0, semiIdx).trim() : 'image/png';
    final b64 = trimmed.substring(commaIdx + 1).replaceAll(RegExp(r'\s+'), '');
    try {
      final bytes = base64Decode(b64);
      if (bytes.isEmpty || bytes.length > 6 * 1024 * 1024) return null;
      return (bytes: Uint8List.fromList(bytes), mimeType: mimeType);
    } catch (_) {
      return null;
    }
  }

  /// Cek apakah sebuah URL / path mengarah ke berkas gambar.
  static bool isProbableImageUrl(String url) {
    final lower = url.trim().toLowerCase();
    if (lower.startsWith('data:image/')) return true;
    final noQuery = lower.split('?').first.split('#').first;
    return noQuery.endsWith('.png') ||
        noQuery.endsWith('.jpg') ||
        noQuery.endsWith('.jpeg') ||
        noQuery.endsWith('.webp') ||
        noQuery.endsWith('.gif') ||
        lower.contains('/api/file/');
  }

  /// Mengunduh bytes gambar dari sesi Mentari (atau decode data-URI) untuk Vision AI.
  Future<({Uint8List bytes, String mimeType})?> fetchImageBytesForAi(
    String rawUrl,
  ) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final inline = decodeDataImageUri(trimmed);
    if (inline != null) return inline;
    try {
      final dl = await downloadAttachment(trimmed);
      final bytes = dl.bytes;
      if (bytes.isEmpty || bytes.length > 6 * 1024 * 1024) return null;
      final ext = (sniffFileExtension(bytes) ?? dl.extension).toLowerCase();
      final lower = trimmed.toLowerCase();
      String? mime;
      if (ext == 'png' || (ext.isEmpty && lower.contains('.png'))) {
        mime = 'image/png';
      } else if (ext == 'jpg' ||
          ext == 'jpeg' ||
          (ext.isEmpty && (lower.contains('.jpg') || lower.contains('.jpeg')))) {
        mime = 'image/jpeg';
      } else if (ext == 'webp' || (ext.isEmpty && lower.contains('.webp'))) {
        mime = 'image/webp';
      } else if (ext == 'gif' || (ext.isEmpty && lower.contains('.gif'))) {
        mime = 'image/gif';
      }
      if (mime == null) return null;
      return (bytes: bytes, mimeType: mime);
    } catch (err) {
      AppLogger.warn('MentariService', err);
      return null;
    }
  }

  MentariQuizSessionBundle _hydrateCachedAnswers(
    MentariQuizSessionBundle bundle,
  ) {
    if (bundle.questions.isEmpty) return bundle;
    final hydrated = bundle.questions.map((q) {
      final cachedOptText = _storage.getCachedQuizAnswer(q.questionText);
      if (cachedOptText != null && cachedOptText.isNotEmpty) {
        final normCached = cachedOptText.trim().toLowerCase();
        for (final opt in q.options) {
          if (opt.text.trim().toLowerCase() == normCached) {
            return q.copyWith(
              aiRecommendedOptionId: opt.id,
              selectedOptionId: q.selectedOptionId ?? opt.id,
              aiSourceLabel: 'Dari kuis sebelumnya',
              aiConfidence: 99,
              aiExplanation:
                  'Menggunakan jawaban benar yang tersimpan dari kuis sebelumnya.',
            );
          }
        }
      }
      return q;
    }).toList();

    return MentariQuizSessionBundle(
      questions: hydrated,
      timeLeftSeconds: bundle.timeLeftSeconds,
      durationMinutes: bundle.durationMinutes,
      existingGrade: bundle.existingGrade,
      isAlreadyFinished: bundle.isAlreadyFinished,
      blockMessage: bundle.blockMessage,
    );
  }

  Future<({bool isFinished, double? grade})> _fetchQuizStatusViaDio(
    String subSectionId,
    Map<String, String> headers,
  ) async {
    try {
      final res = await _dio.get(
        '/api/quiz/peserta/$subSectionId',
        options: Options(headers: headers),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data is String ? jsonDecode(res.data) : res.data;
        if (raw is Map && raw['quiz'] is Map) {
          final quiz = raw['quiz'] as Map;
          final endAt = quiz['end_at'];
          final grade = (quiz['grade'] as num?)?.toDouble();
          return (
            isFinished: endAt != null && endAt.toString().isNotEmpty,
            grade: grade,
          );
        }
      }
    } catch (err) {
      AppLogger.warn('MentariService', err);
    }
    return (isFinished: false, grade: null);
  }

  /// Mengambil rekapitulasi peserta kuis (Sudah/Belum mengerjakan, nilai & durasi)
  /// dari endpoint resmi `GET /api/quiz/peserta/{subSectionId}`.
  Future<MentariQuizRecapModel> fetchQuizRecap(
    MentariModuleModel module, {
    String fallbackSection = '',
  }) async {
    final subSectionId = module.rawId;
    if (subSectionId.isEmpty) {
      throw const MentariAuthException('ID kuis tidak valid.');
    }

    try {
      final headers = await _buildHeaders();
      if (headers.containsKey('Authorization') ||
          headers.containsKey('Cookie')) {
        final res = await _dio.get(
          '/api/quiz/peserta/$subSectionId',
          options: Options(headers: headers),
        );
        if (res.statusCode == 200 && res.data != null) {
          final raw = res.data is String ? jsonDecode(res.data) : res.data;
          if (raw is Map) {
            return MentariQuizRecapModel.fromJson(
              Map<String, dynamic>.from(raw),
              fallbackTitle: module.name,
              fallbackSection: fallbackSection,
            );
          }
        }
      }
    } catch (e) {
      debugPrint('[MentariService] Direct Dio fetchQuizRecap fallback: $e');
    }

    if (webFetcher != null) {
      final recap = await webFetcher!.fetchQuizRecapDirectly(
        subSectionId,
        fallbackTitle: module.name,
        fallbackSection: fallbackSection,
      );
      if (recap != null) return recap;
    }

    throw const MentariAuthException(
      'Gagal memuat rekapitulasi kuis. Pastikan sesi Mentari aktif lalu coba lagi.',
    );
  }

  Future<MentariQuizSessionBundle> loadQuizSession(
    MentariModuleModel module,
  ) async {
    final subSectionId = module.rawId;
    if (subSectionId.isEmpty) {
      return const MentariQuizSessionBundle(
        blockMessage: 'ID kuis tidak valid. Silakan muat ulang mata kuliah.',
      );
    }

    // 1. Direct Native Dio REST Client
    try {
      final headers = await _buildHeaders();
      if (headers.containsKey('Authorization') ||
          headers.containsKey('Cookie')) {
        final statusInfo = await _fetchQuizStatusViaDio(subSectionId, headers);
        if (statusInfo.isFinished) {
          return MentariQuizSessionBundle(
            isAlreadyFinished: true,
            existingGrade: statusInfo.grade,
          );
        }

        var soalRes = await _dio.get(
          '/api/quiz/soal/$subSectionId',
          options: Options(headers: headers),
        );
        if (soalRes.statusCode == 404) {
          final startRes = await _dio.put(
            '/api/quiz/start/$subSectionId',
            data: jsonEncode({
              'id_trx_course_sub_section': subSectionId,
              'reset': true,
            }),
            options: Options(
              headers: headers,
              contentType: 'application/json',
            ),
          );
          if (startRes.statusCode == 200 || startRes.statusCode == 201) {
            soalRes = await _dio.get(
              '/api/quiz/soal/$subSectionId',
              options: Options(headers: headers),
            );
          }
        }

        if (soalRes.statusCode == 200 && soalRes.data != null) {
          final raw =
              soalRes.data is String ? jsonDecode(soalRes.data) : soalRes.data;
          if (raw is Map) {
            final duration = (raw['duration'] as num?)?.toInt() ?? 5;
            final rawTimeLeft = (raw['time_left'] as num?)?.toInt();
            final timeLeft = (rawTimeLeft != null && rawTimeLeft >= 0)
                ? rawTimeLeft
                : duration * 60;
            final qList = raw['data'] is List ? raw['data'] as List : const [];
            final parsed = <MentariQuizQuestionModel>[];
            for (var i = 0; i < qList.length; i++) {
              final item = qList[i];
              if (item is Map<String, dynamic>) {
                parsed.add(MentariQuizQuestionModel.fromJson(item, index: i));
              }
            }
            parsed.sort((a, b) => a.number.compareTo(b.number));
            if (parsed.isNotEmpty) {
              return _hydrateCachedAnswers(
                MentariQuizSessionBundle(
                  questions: parsed,
                  timeLeftSeconds: timeLeft,
                  durationMinutes: duration,
                ),
              );
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[MentariService] Direct Dio loadQuizSession fallback: $e');
    }

    // 2. Fallback via Background Session Bridge
    if (webFetcher == null) {
      throw const MentariAuthException('Sesi Mentari LMS belum siap.');
    }
    final bundle = await webFetcher!.fetchOrStartQuizDirectly(subSectionId);
    return _hydrateCachedAnswers(bundle);
  }

  /// Memastikan respons mutasi kuis (`PUT /api/quiz/jawab` / `/end`) benar-benar
  /// diterima oleh server Mentari (tidak berisi flag error terselubung di HTTP 200).
  static bool isQuizMutationAccepted(dynamic data) {
    if (data == null) return true;
    dynamic parsed = data;
    if (parsed is String) {
      final trimmed = parsed.trim();
      if (trimmed.isEmpty) return true;
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        try {
          parsed = jsonDecode(trimmed);
        } catch (_) {
          return true;
        }
      } else {
        return true;
      }
    }
    if (parsed is Map) {
      if (parsed['success'] == false || parsed['status'] == false) {
        return false;
      }
      final err = parsed['error'];
      if (err != null && err.toString().trim().isNotEmpty && err != false) {
        return false;
      }
    }
    return true;
  }

  Future<bool> saveSingleQuizAnswer({
    required String quizUserSoalId,
    String? optionId,
    String? essayAnswer,
    String? questionText,
    String? optionText,
  }) async {
    if (quizUserSoalId.isEmpty) return false;

    // Jangan simpan ke memori jawaban sebelum nilai akhir kuis diketahui
    // agar jawaban yang salah tidak terbawa ke Posttest.

    // 1. Direct Native Dio REST Client
    try {
      final headers = await _buildHeaders();
      if (headers.containsKey('Authorization') ||
          headers.containsKey('Cookie')) {
        final res = await _dio.put(
          '/api/quiz/jawab',
          data: jsonEncode({
            'id_trx_quiz_user_soal': quizUserSoalId,
            'id_jawaban': optionId,
            'jawaban': essayAnswer,
          }),
          options: Options(
            headers: headers,
            contentType: 'application/json',
          ),
        );
        if ((res.statusCode == 200 || res.statusCode == 201) &&
            isQuizMutationAccepted(res.data)) {
          return true;
        }
      }
    } catch (e) {
      debugPrint('[MentariService] Direct Dio saveSingleQuizAnswer error: $e');
    }

    if (webFetcher == null) return false;
    return webFetcher!.saveQuizAnswerDirectly(
      quizUserSoalId: quizUserSoalId,
      optionId: optionId,
      essayAnswer: essayAnswer,
    );
  }

  Future<void> _syncQuizCacheWithGrade(
    double? grade,
    List<MentariQuizQuestionModel>? submittedQuestions,
  ) async {
    if (grade == null || submittedQuestions == null || submittedQuestions.isEmpty) {
      return;
    }
    for (final q in submittedQuestions) {
      if (grade >= 80) {
        final selectedId = q.selectedOptionId;
        if (selectedId == null || selectedId.isEmpty) continue;
        for (final opt in q.options) {
          if (opt.id == selectedId && opt.text.trim().isNotEmpty) {
            await _storage.saveCachedQuizAnswer(
              questionText: q.questionText,
              optionText: opt.text.trim(),
            );
            break;
          }
        }
      } else {
        // Nilai rendah (< 80): hapus jawaban soal ini dari memori agar jawaban salah
        // tidak dipakai ulang saat Posttest.
        await _storage.removeCachedQuizAnswer(q.questionText);
      }
    }
  }

  /// Memverifikasi ke `GET /api/quiz/soal/{id}` bahwa jawaban benar-benar sudah
  /// tersimpan di server Mentari sebelum memanggil `PUT /api/quiz/end`.
  Future<Set<String>> _findUnrecordedQuizQuestionIds(
    String subSectionId,
    Map<String, String> answers,
    Map<String, String> headers,
  ) async {
    if (!headers.containsKey('Authorization') && !headers.containsKey('Cookie')) {
      return const {};
    }
    try {
      final res = await _dio.get(
        '/api/quiz/soal/$subSectionId',
        options: Options(headers: headers),
      );
      if (res.statusCode != 200 || res.data == null) return const {};
      final raw = res.data is String ? jsonDecode(res.data) : res.data;
      if (raw is! Map || raw['data'] is! List) return const {};
      final recordedById = <String, String>{};
      for (final item in raw['data'] as List) {
        if (item is! Map) continue;
        final qId = (item['id'] ?? '').toString().trim();
        final ansId = (item['id_jawaban'] ?? '').toString().trim();
        if (qId.isNotEmpty && ansId.isNotEmpty) {
          recordedById[qId] = ansId;
        }
      }
      final missing = <String>{};
      for (final entry in answers.entries) {
        if (recordedById[entry.key] != entry.value) {
          missing.add(entry.key);
        }
      }
      return missing;
    } catch (err) {
      AppLogger.warn('MentariService', err);
      return const {};
    }
  }

  /// Kirim semua jawaban yang belum tersimpan lalu finalisasi kuis via PUT /api/quiz/end
  /// dan ambil nilai asli dari GET /api/quiz/peserta/{id}.
  Future<double?> submitQuizAndFetchGrade(
    MentariModuleModel module,
    Map<String, String> answers, {
    List<MentariQuizQuestionModel>? submittedQuestions,
  }) async {
    if (module.rawId.isEmpty) {
      throw const MentariAuthException('ID Kuis Mentari tidak valid.');
    }
    if (answers.isEmpty) {
      throw const MentariAuthException(
        'Belum ada jawaban terpilih. Submit dibatalkan agar nilai tidak menjadi 0.',
      );
    }

    for (final entry in answers.entries) {
      final ok = await saveSingleQuizAnswer(
        quizUserSoalId: entry.key,
        optionId: entry.value,
      );
      if (!ok) {
        throw const MentariAuthException(
          'Gagal menyimpan salah satu jawaban ke server Mentari. Coba lagi.',
        );
      }
    }

    final headers = await _buildHeaders();
    final missingIds = await _findUnrecordedQuizQuestionIds(
      module.rawId,
      answers,
      headers,
    );
    if (missingIds.isNotEmpty) {
      for (final qId in missingIds) {
        await saveSingleQuizAnswer(
          quizUserSoalId: qId,
          optionId: answers[qId],
        );
      }
      final stillMissing = await _findUnrecordedQuizQuestionIds(
        module.rawId,
        answers,
        headers,
      );
      if (stillMissing.isNotEmpty) {
        throw MentariAuthException(
          'Server Mentari belum mencatat ${stillMissing.length} jawaban Anda. Submit dibatalkan agar nilai tidak menjadi 0. Periksa sesi/koneksi lalu coba kirim lagi.',
        );
      }
    }

    bool ended = false;
    try {
      if (headers.containsKey('Authorization') ||
          headers.containsKey('Cookie')) {
        final endRes = await _dio.put(
          '/api/quiz/end',
          data: jsonEncode({'id_trx_course_sub_section': module.rawId}),
          options: Options(
            headers: headers,
            contentType: 'application/json',
          ),
        );
        if ((endRes.statusCode == 200 || endRes.statusCode == 201) &&
            isQuizMutationAccepted(endRes.data)) {
          ended = true;
          var status = await _fetchQuizStatusViaDio(module.rawId, headers);
          if (status.grade == null) {
            await Future<void>.delayed(const Duration(milliseconds: 500));
            status = await _fetchQuizStatusViaDio(module.rawId, headers);
          }
          if (status.grade != null) {
            await _syncQuizCacheWithGrade(status.grade, submittedQuestions);
            return status.grade;
          }
        }
      }
    } catch (err) {
      AppLogger.warn('MentariService', err);
    }

    if (!ended && webFetcher != null) {
      ended = await webFetcher!.finishQuizDirectly(module.rawId);
    }
    if (!ended) {
      throw const MentariAuthException(
        'Gagal memfinalisasi submit kuis di server Mentari. Coba lagi.',
      );
    }

    if (webFetcher != null) {
      var status = await webFetcher!.fetchQuizStatusDirectly(module.rawId);
      if (status.grade == null) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        status = await webFetcher!.fetchQuizStatusDirectly(module.rawId);
      }
      await _syncQuizCacheWithGrade(status.grade, submittedQuestions);
      return status.grade;
    }
    return null;
  }

  /// Helper murni untuk mem-parse seluruh topik & memilih topik aktif.
  static ({
    List<MentariForumTopicSummary> topics,
    Map<String, dynamic>? activeTopicMap,
  }) parseForumTopics(
    dynamic rawTopicsList, {
    String? selectedTopicId,
  }) {
    if (rawTopicsList is! List) {
      return (topics: const [], activeTopicMap: null);
    }
    final topicMaps = rawTopicsList
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    if (topicMaps.isEmpty) {
      return (topics: const [], activeTopicMap: null);
    }
    final parsed = <MentariForumTopicSummary>[
      for (int i = 0; i < topicMaps.length; i++)
        MentariForumTopicSummary.fromJson(topicMaps[i], index: i),
    ];
    final wanted = selectedTopicId?.trim() ?? '';
    Map<String, dynamic> active = topicMaps.first;
    if (wanted.isNotEmpty) {
      for (final t in topicMaps) {
        if ((t['id'] ?? '').toString().trim() == wanted) {
          active = t;
          break;
        }
      }
    }
    return (topics: List.unmodifiable(parsed), activeTopicMap: active);
  }

  static List<Map<String, dynamic>> flattenForumReplyMaps(
    List<dynamic> rawData,
  ) {
    final result = <Map<String, dynamic>>[];
    void walk(List<dynamic> items, {String parentId = ''}) {
      for (final raw in items) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        if (parentId.isNotEmpty &&
            (item['id_parent'] ??
                    item['parent_id'] ??
                    item['reply_to_id'] ??
                    '')
                .toString()
                .trim()
                .isEmpty) {
          item['parent_id'] = parentId;
        }
        result.add(item);
        final itemId = (item['id'] ?? '').toString().trim();
        for (final nestedKey in const [
          'replies',
          'children',
          'child',
          'balasan',
        ]) {
          final nested = item[nestedKey];
          if (nested is List && nested.isNotEmpty) {
            walk(nested, parentId: itemId);
          }
        }
      }
    }

    walk(rawData);
    return result;
  }

  Future<MentariForumThreadBundle> loadForumThread(
    MentariModuleModel module, {
    String? selectedTopicId,
  }) async {
    final subSectionId = module.rawId;
    if (subSectionId.isEmpty) {
      return MentariForumThreadBundle(
        topicId: '${module.id}',
        topicTitle: module.name,
        topicContent: MentariQuizQuestionModel.stripHtml(
          module.description ?? 'Topik Forum Diskusi Perkuliahan',
        ),
        replies: const [],
      );
    }

    // 1. Direct Dio REST Client
    try {
      final headers = await _buildHeaders();
      if (headers.containsKey('Authorization') ||
          headers.containsKey('Cookie')) {
        final topicRes = await _dio.get(
          '/api/forum/topic/$subSectionId',
          options: Options(headers: headers),
        );
        if (topicRes.statusCode == 200 && topicRes.data != null) {
          final rawTopic = topicRes.data is String
              ? jsonDecode(topicRes.data)
              : topicRes.data;
          if (rawTopic is Map) {
            final parsedTopics = parseForumTopics(
              rawTopic['topics'],
              selectedTopicId: selectedTopicId,
            );
            final activeTopic = parsedTopics.activeTopicMap;
            if (activeTopic != null) {
              final topicId = (activeTopic['id'] ?? '').toString();
              var topicTitle =
                  (activeTopic['judul'] ?? 'Topik Diskusi').toString();
              final rawTopicHtml = (activeTopic['konten'] ?? '').toString();
              var topicContent = MentariQuizQuestionModel.stripHtml(
                rawTopicHtml,
              );
              var lecturerName = 'Dosen Pengampu';
              final topicDate = DateTime.tryParse(
                (activeTopic['createdAt'] ?? '').toString(),
              )?.toLocal();
              final topicAttachments = <String>[
                ...MentariQuizQuestionModel.extractImageUrls(rawTopicHtml),
              ];
              final replies = <MentariForumPostModel>[];

              if (topicId.isNotEmpty) {
                final replyRes = await _dio.get(
                  '/api/forum/reply/$topicId',
                  options: Options(headers: headers),
                );
                final replyBodyStr =
                    replyRes.data is String ? replyRes.data as String : '';
                if (CloudflareClearanceModal.isCloudflareChallenge(
                      statusCode: replyRes.statusCode,
                      headers: replyRes.headers.map,
                      body: replyBodyStr,
                    ) ||
                    replyRes.statusCode != 200 ||
                    replyRes.data == null) {
                  throw StateError(
                    'Dio forum reply status ${replyRes.statusCode}',
                  );
                }
                final rMap = replyRes.data is String
                    ? jsonDecode(replyRes.data)
                    : replyRes.data;
                if (rMap is! Map) {
                  throw const FormatException('Invalid forum reply payload');
                }
                {
                  {
                    if (rMap['dosen'] is Map) {
                      final d = rMap['dosen'] as Map;
                      lecturerName = (d['nama_gelar'] ??
                              d['nama_dosen'] ??
                              lecturerName)
                          .toString();
                    }
                    if (rMap['judul'] != null &&
                        rMap['judul'].toString().isNotEmpty) {
                      topicTitle = rMap['judul'].toString();
                    }
                    if (rMap['konten'] != null &&
                        rMap['konten'].toString().isNotEmpty) {
                      final replyHtml = rMap['konten'].toString();
                      topicContent = MentariQuizQuestionModel.stripHtml(
                        replyHtml,
                      );
                      for (final imgUrl
                          in MentariQuizQuestionModel.extractImageUrls(replyHtml)) {
                        if (!topicAttachments.contains(imgUrl)) {
                          topicAttachments.add(imgUrl);
                        }
                      }
                    }
                    if (rMap['files'] is List) {
                      for (final f in rMap['files'] as List) {
                        if (f is String && f.trim().isNotEmpty) {
                          final url = MentariModuleModel.resolveSakuraUrl(f) ??
                              f.trim();
                          topicAttachments.add(url);
                        } else if (f is Map) {
                          final rawUrl =
                              (f['url'] ?? f['file'] ?? f['path'] ?? '')
                                  .toString();
                          final url =
                              MentariModuleModel.resolveSakuraUrl(rawUrl);
                          if (url != null && url.isNotEmpty) {
                            topicAttachments.add(url);
                          }
                        }
                      }
                    }
                    if (rMap['data'] is List) {
                      for (final item in flattenForumReplyMaps(
                        rMap['data'] as List,
                      )) {
                        replies.add(MentariForumPostModel.fromJson(item));
                      }
                    }
                  }
                }
              }

              return MentariForumThreadBundle(
                topicId: topicId,
                topicTitle: topicTitle,
                topicContent: topicContent,
                lecturerName: lecturerName,
                topicCreatedAt: topicDate,
                topicAttachmentUrls: topicAttachments,
                replies: replies,
                topics: parsedTopics.topics,
              );
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[MentariService] Direct Dio loadForumThread fallback: $e');
    }

    if (webFetcher != null) {
      try {
        final thread = await webFetcher!.fetchForumThreadDirectly(
          subSectionId,
          selectedTopicId: selectedTopicId,
        );
        if (thread != null) {
          return thread;
        }
      } catch (e) {
        debugPrint('[MentariService] webFetcher loadForumThread fallback: $e');
      }
    }

    return MentariForumThreadBundle(
      topicId: subSectionId,
      topicTitle: module.name,
      topicContent: MentariQuizQuestionModel.stripHtml(
        module.description ??
            'Diskusikan konsep utama dan studi kasus pada pertemuan ini.',
      ),
      replies: const [],
    );
  }

  static const int maxForumAttachments = 3;
  static const int maxForumAttachmentBytes = 10 * 1024 * 1024; // 10 MB
  static const int maxDocumentPdfBytes = 12 * 1024 * 1024; // 12 MB

  /// Mengunduh bytes dokumen PDF soal/modul Mentari untuk diekstrak oleh AI.
  Future<Uint8List> fetchDocumentBytes(
    String url, {
    int maxBytes = maxDocumentPdfBytes,
  }) async {
    final resolved = MentariModuleModel.resolveSakuraUrl(url) ?? url.trim();
    if (resolved.isEmpty) {
      throw StateError('URL dokumen PDF tidak tersedia.');
    }
    final headers = await _buildHeaders();
    final res = await _dio.get<List<int>>(
      resolved,
      options: Options(
        headers: headers,
        responseType: ResponseType.bytes,
        followRedirects: true,
        receiveTimeout: const Duration(seconds: 35),
      ),
    );
    if (res.statusCode != 200 || res.data == null || res.data!.isEmpty) {
      throw StateError(
        'Gagal mengunduh dokumen PDF (HTTP ${res.statusCode ?? '-'}).',
      );
    }
    final bytes = Uint8List.fromList(res.data!);
    if (bytes.length > maxBytes) {
      throw StateError(
        'Ukuran PDF (${formatFileSize(bytes.length)}) melebihi batas ${formatFileSize(maxBytes)}.',
      );
    }
    final isPdfMagic = bytes.length >= 4 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46; // %PDF
    if (!isPdfMagic) {
      throw StateError(
        'Respons server bukan file PDF valid (mungkin sesi Mentari kedaluwarsa atau terhalang Cloudflare).',
      );
    }
    return bytes;
  }

  /// Mengunduh lampiran Mentari (format apa pun) memakai cookie + User-Agent sesi.
  Future<({Uint8List bytes, String? fileName})> _fetchAttachmentRaw(
    String url,
  ) async {
    final resolved = MentariModuleModel.resolveSakuraUrl(url) ?? url.trim();
    if (resolved.isEmpty) {
      throw StateError('Tautan lampiran tidak tersedia.');
    }
    final headers = await _buildHeaders();
    headers['Accept'] = '*/*';
    final bearer = activeBearerToken;
    if (!headers.containsKey('Authorization') && bearer != null && bearer.trim().isNotEmpty) {
      final tk = bearer.trim();
      headers['Authorization'] = tk.toLowerCase().startsWith('bearer ') ? tk : 'Bearer $tk';
    }
    headers['Referer'] = '${ApiConstants.mentariBaseUrl}/';
    // Untuk domain selain mentari (mis. sakura.unpam.ac.id), gunakan hanya cookie domain tujuan
    // agar cf_clearance milik mentari tidak menimpa cf_clearance domain tujuan.
    final resolvedUri = Uri.tryParse(resolved);
    if (resolvedUri != null &&
        resolvedUri.hasScheme &&
        resolvedUri.host != Uri.parse(ApiConstants.mentariBaseUrl).host) {
      headers.remove('Cookie');
      try {
        final targetCookies =
            await WebViewCookieManager().getCookies(domain: resolvedUri);
        if (targetCookies.isNotEmpty) {
          headers['Cookie'] =
              targetCookies.map((c) => '${c.name}=${c.value}').join('; ');
        }
      } catch (err) {
        AppLogger.warn('MentariService', err);
      }
    }
    var res = await _dio.get<List<int>>(
      resolved,
      options: Options(
        headers: headers,
        responseType: ResponseType.bytes,
        followRedirects: true,
        validateStatus: (_) => true,
        receiveTimeout: const Duration(seconds: 90),
      ),
    );
    if ((res.statusCode ?? 0) == 403 && headers.containsKey('Authorization')) {
      final retryHeaders = Map<String, String>.from(headers)
        ..remove('Authorization');
      res = await _dio.get<List<int>>(
        resolved,
        options: Options(
          headers: retryHeaders,
          responseType: ResponseType.bytes,
          followRedirects: true,
          validateStatus: (_) => true,
          receiveTimeout: const Duration(seconds: 90),
        ),
      );
    }
    final status = res.statusCode ?? 0;
    final data = res.data;
    if (status == 403 || status == 503) {
      final bodyText = data == null
          ? ''
          : utf8
              .decode(data.take(1024).toList(), allowMalformed: true)
              .toLowerCase();
      final cfHeader =
          (res.headers.value('cf-mitigated') ?? '').toLowerCase() == 'challenge';
      if (cfHeader ||
          bodyText.contains('just a moment') ||
          bodyText.contains('cf-browser-verification') ||
          bodyText.contains('cloudflare')) {
        throw CloudflareChallengeException(
          message: 'Cloudflare meminta verifikasi untuk mengunduh lampiran.',
          targetUrl: resolved,
        );
      }
      final snippet = bodyText.replaceAll(RegExp(r'\s+'), ' ').trim();
      final cut = snippet.length > 100 ? snippet.substring(0, 100) : snippet;
      throw StateError(
        cut.isEmpty
            ? 'Gagal mengunduh lampiran (HTTP $status).'
            : 'Gagal mengunduh lampiran (HTTP $status): $cut',
      );
    }
    if (status != 200 || data == null || data.isEmpty) {
      throw StateError('Gagal mengunduh lampiran (HTTP $status).');
    }
    final bytes = Uint8List.fromList(data);
    final contentType = res.headers.value('content-type') ?? '';
    final head = utf8
        .decode(bytes.take(256).toList(), allowMalformed: true)
        .trimLeft()
        .toLowerCase();
    final looksHtml = contentType.contains('text/html') ||
        head.startsWith('<!doctype html') ||
        head.startsWith('<html');
    if (looksHtml) {
      throw StateError(
        'Server membalas halaman web, bukan berkas. Sesi Mentari mungkin kedaluwarsa atau terhalang Cloudflare. Buka ulang Mentari lalu coba lagi.',
      );
    }
    String? name;
    final disposition = res.headers.value('content-disposition') ?? '';
    final star = RegExp(r"filename\*=UTF-8''([^;]+)", caseSensitive: false)
        .firstMatch(disposition);
    final plain = RegExp(r'filename="?([^";]+)"?', caseSensitive: false)
        .firstMatch(disposition);
    if (star != null) {
      name = Uri.decodeComponent(star.group(1)!.trim());
    } else if (plain != null) {
      name = plain.group(1)!.trim();
    }
    return (bytes: bytes, fileName: name);
  }

  /// Mengenali tipe berkas dari magic bytes. Mengembalikan ekstensi berawalan
  /// titik, atau null bila isi bukan berkas biner yang dikenal.
  static String? sniffFileExtension(List<int> b) {
    bool starts(List<int> sig) {
      if (b.length < sig.length) return false;
      for (var i = 0; i < sig.length; i++) {
        if (b[i] != sig[i]) return false;
      }
      return true;
    }

    if (starts(const [0x25, 0x50, 0x44, 0x46])) return '.pdf';
    if (starts(const [0x50, 0x4B, 0x03, 0x04])) {
      final head = latin1.decode(b.take(4096).toList(), allowInvalid: true);
      if (head.contains('word/')) return '.docx';
      if (head.contains('ppt/')) return '.pptx';
      if (head.contains('xl/')) return '.xlsx';
      return '.zip';
    }
    if (starts(const [0xD0, 0xCF, 0x11, 0xE0])) return '.doc';
    if (starts(const [0x52, 0x61, 0x72, 0x21])) return '.rar';
    if (starts(const [0x89, 0x50, 0x4E, 0x47])) return '.png';
    if (starts(const [0xFF, 0xD8, 0xFF])) return '.jpg';
    return null;
  }

  /// Mencari URL lanjutan atau data base64 di dalam respons JSON/teks.
  static ({String? url, Uint8List? bytes}) extractAttachmentPayload(
    String text,
  ) {
    final trimmed = text.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return (url: trimmed, bytes: null);
    }
    Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      return (url: null, bytes: null);
    }
    const urlKeys = {
      'url', 'fileurl', 'file_url', 'link', 'path', 'download_url', 'downloadurl',
    };
    const dataKeys = {'data', 'content', 'base64', 'file', 'filedata'};
    String? foundUrl;
    Uint8List? foundBytes;

    void walk(Object? node, int depth) {
      if (depth > 4 || (foundUrl != null && foundBytes != null)) return;
      if (node is Map) {
        node.forEach((k, v) {
          final key = k.toString().toLowerCase();
          if (v is String) {
            final val = v.trim();
            if (foundUrl == null &&
                urlKeys.contains(key) &&
                val.isNotEmpty &&
                val != 'null') {
              foundUrl = val;
            } else if (foundBytes == null &&
                dataKeys.contains(key) &&
                val.length > 100 &&
                !val.startsWith('http')) {
              try {
                final raw = val.contains(',') && val.startsWith('data:')
                    ? val.substring(val.indexOf(',') + 1)
                    : val;
                foundBytes = Uint8List.fromList(
                  base64Decode(raw.replaceAll(RegExp(r'\s+'), '')),
                );
              } catch (_) {}
            }
          } else {
            walk(v, depth + 1);
          }
        });
      } else if (node is List) {
        for (final item in node) {
          walk(item, depth + 1);
        }
      }
    }

    walk(decoded, 0);
    return (url: foundUrl, bytes: foundBytes);
  }

  /// Menyusun urutan URL kandidat untuk lampiran `/api/file/<uuid>`.
  /// Lampiran unggahan Mentari berada di `mentari.unpam.ac.id/api/file/<uuid>`,
  /// dengan fallback ke `sakura.unpam.ac.id/api/file/<uuid>` bila 404.
  static List<String> buildAttachmentCandidateUrls(String rawUrl) {
    final resolved =
        MentariModuleModel.resolveSakuraUrl(rawUrl) ?? rawUrl.trim();
    if (resolved.isEmpty) return const [];
    const sakuraPrefix = '${ApiConstants.sakuraFileBaseUrl}/';
    const mentariPrefix = '${ApiConstants.mentariBaseUrl}/api/file/';
    if (resolved.startsWith(sakuraPrefix)) {
      final tail = resolved.substring(sakuraPrefix.length);
      return ['$mentariPrefix$tail', resolved];
    }
    if (resolved.startsWith(mentariPrefix)) {
      final tail = resolved.substring(mentariPrefix.length);
      return [resolved, '$sakuraPrefix$tail'];
    }
    return [resolved];
  }

  /// Mengunduh lampiran Mentari, memvalidasi isinya, dan mengikuti respons
  /// JSON dari endpoint API hingga mendapat berkas sebenarnya.
  Future<({Uint8List bytes, String? fileName, String extension})>
      downloadAttachment(String url) async {
    final candidates = buildAttachmentCandidateUrls(url);
    if (candidates.isEmpty) {
      throw StateError('Tautan lampiran tidak tersedia.');
    }
    ({Uint8List bytes, String? fileName})? raw;
    Object? lastError;
    for (var i = 0; i < candidates.length; i++) {
      try {
        raw = await _fetchAttachmentRaw(candidates[i]);
        break;
      } on StateError catch (e) {
        lastError = e;
        if (i + 1 < candidates.length && e.message.contains('HTTP 404')) {
          continue;
        }
        rethrow;
      }
    }
    if (raw == null) {
      throw lastError ?? StateError('Gagal mengunduh lampiran.');
    }
    String lastSnippet = '';
    for (var hop = 0; hop < 3; hop++) {
      final ext = sniffFileExtension(raw!.bytes);
      if (ext != null) {
        return (bytes: raw.bytes, fileName: raw.fileName, extension: ext);
      }
      final text = utf8.decode(raw.bytes.take(200000).toList(), allowMalformed: true);
      lastSnippet = text.trim();
      final payload = extractAttachmentPayload(text);
      final inline = payload.bytes;
      if (inline != null) {
        final inlineExt = sniffFileExtension(inline);
        if (inlineExt != null) {
          return (bytes: inline, fileName: raw.fileName, extension: inlineExt);
        }
      }
      final next = payload.url;
      if (next == null) break;
      raw = await _fetchAttachmentRaw(next);
    }
    final cut = lastSnippet.length > 120 ? lastSnippet.substring(0, 120) : lastSnippet;
    throw StateError(
      'Isi lampiran bukan berkas yang dikenal. Respons server: "$cut"',
    );
  }

  static String mimeTypeForExtension(String fileName) {
    final ext = p.extension(fileName).toLowerCase().replaceFirst('.', '');
    switch (ext) {
      case 'pdf':
        return 'application/pdf';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'xls':
        return 'application/vnd.ms-excel';
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case 'ppt':
        return 'application/vnd.ms-powerpoint';
      case 'pptx':
        return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
      case 'zip':
        return 'application/zip';
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'webp':
        return 'image/webp';
      case 'txt':
        return 'text/plain';
      default:
        return 'application/octet-stream';
    }
  }

  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static String? validateForumAttachment({
    required int currentCount,
    required int fileSizeBytes,
  }) {
    if (currentCount >= maxForumAttachments) {
      return 'Maksimal $maxForumAttachments lampiran per komentar.';
    }
    if (fileSizeBytes <= 0) {
      return 'Berkas kosong atau tidak dapat dibaca.';
    }
    if (fileSizeBytes > maxForumAttachmentBytes) {
      return 'Ukuran berkas melebihi batas maksimal 10 MB.';
    }
    return null;
  }

  static String _escapeHtml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');
  }

  /// Ekstrak path `/api/file/<uuid>` dari respons `POST /api/file` Mentari
  /// sesuai kontrak `uploadfile.har.json` (entry [4] -> entry [2]).
  static String? extractUploadedFilePath(dynamic rawResponse) {
    dynamic data = rawResponse;
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) return null;
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        try {
          data = jsonDecode(trimmed);
        } catch (err) {
          AppLogger.warn('MentariService', err);
        }
      } else {
        return _normalizeMentariFilePath(trimmed);
      }
    }

    if (data is Map) {
      for (final key in const ['url', 'path', 'file', 'file_url', 'link']) {
        final v = data[key]?.toString().trim() ?? '';
        if (v.isNotEmpty) return _normalizeMentariFilePath(v);
      }
      final directId = (data['id'] ?? data['uuid'] ?? data['file_id'])
              ?.toString()
              .trim() ??
          '';
      if (directId.isNotEmpty) return _normalizeMentariFilePath(directId);
      if (data['data'] != null) {
        return extractUploadedFilePath(data['data']);
      }
    }
    return null;
  }

  static String _normalizeMentariFilePath(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('https://mentari.unpam.ac.id/api/file/')) {
      return trimmed.substring('https://mentari.unpam.ac.id'.length);
    }
    if (trimmed.startsWith('/api/file/')) return trimmed;
    if (trimmed.startsWith('api/file/')) return '/$trimmed';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return '/api/file/$trimmed';
  }

  static bool _isInlineImageFileName(String fileName) {
    final lower = fileName.trim().toLowerCase();
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  /// Susun HTML `konten` balasan forum dengan tautan berkas terunggah.
  /// Saat [embedImagesInline] aktif, berkas gambar (PNG/JPG/WEBP/GIF) disisipkan
  /// sebagai `<img>` agar tampil langsung sebagai gambar di Forum Mentari.
  static String buildForumContentWithAttachments({
    required String plainText,
    required List<({String filePath, String fileName})> uploadedFiles,
    bool embedImagesInline = false,
  }) {
    final buf = StringBuffer();
    final trimmed = plainText.trim();
    if (trimmed.isNotEmpty) {
      final paragraphs = trimmed
          .split(RegExp(r'\n{2,}'))
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty);
      for (final para in paragraphs) {
        buf.write('<p>${_escapeHtml(para).replaceAll('\n', '<br>')}</p>');
      }
    }
    for (final file in uploadedFiles) {
      final safeHref = _escapeHtml(file.filePath);
      final safeName = _escapeHtml(file.fileName);
      if (embedImagesInline && _isInlineImageFileName(file.fileName)) {
        buf.write(
          '<p><img src="$safeHref" alt="$safeName" style="max-width:100%;border-radius:10px;" /></p>',
        );
      } else {
        buf.write('<p><a href="$safeHref">$safeName</a></p>');
      }
    }
    return buf.toString();
  }

  /// Langkah 1 upload lampiran forum: `POST /api/file` (`multipart/form-data`, field `upload`).
  Future<({String filePath, String fileName})> uploadForumFile(
    File file,
  ) async {
    final name = p.basename(file.path);
    final mime = mimeTypeForExtension(name);
    final headers = await _buildHeaders();

    if (headers.containsKey('Authorization') || headers.containsKey('Cookie')) {
      try {
        final formData = FormData.fromMap({
          'upload': await MultipartFile.fromFile(
            file.path,
            filename: name,
            contentType: DioMediaType.parse(mime),
          ),
        });
        final uploadHeaders = Map<String, dynamic>.from(headers)
          ..remove('Content-Type')
          ..remove('content-type');
        final res = await _dio.post(
          '/api/file',
          data: formData,
          options: Options(
            headers: uploadHeaders,
            sendTimeout: const Duration(seconds: 60),
            receiveTimeout: const Duration(seconds: 60),
          ),
        );
        debugPrint(
          '[MentariService] Official Dio POST /api/file ($name) -> HTTP ${res.statusCode}',
        );
        if (res.statusCode == 200 || res.statusCode == 201) {
          final uploadedPath = extractUploadedFilePath(res.data);
          if (uploadedPath != null && uploadedPath.isNotEmpty) {
            return (filePath: uploadedPath, fileName: name);
          }
        } else if (res.statusCode == 400 || res.statusCode == 415) {
          throw MentariAuthException(
            'Format berkas "$name" tidak didukung oleh Mentari (gunakan PDF, DOCX, PPTX, XLSX, atau gambar PNG/JPG).',
          );
        }
      } on MentariAuthException {
        rethrow;
      } catch (e) {
        debugPrint('[MentariService] Dio POST /api/file error: $e');
      }
    }

    if (webFetcher != null) {
      final webPath = await webFetcher!.uploadForumFileDirectly(file);
      if (webPath != null && webPath.isNotEmpty) {
        return (filePath: webPath, fileName: name);
      }
    }

    throw MentariAuthException(
      'Gagal mengunggah berkas "$name" ke Mentari (/api/file). Pastikan format berkas didukung dan sesi Mentari aktif.',
    );
  }

  Future<MentariForumPostModel> submitForumReply(
    MentariModuleModel module, {
    required String topicId,
    required String topicTitle,
    required String authorName,
    required String authorNim,
    required String content,
    String? courseCode,
    String? parentPostId,
    int replyLevel = 1,
    List<String> attachmentPaths = const [],
  }) async {
    final subSectionId =
        module.rawId.isNotEmpty ? module.rawId : '${module.id}';
    var resolvedTopicId = topicId.trim();
    var resolvedTopicTitle = topicTitle.trim();

    final validFiles = <File>[];
    for (final rawPath in attachmentPaths) {
      final cleanPath = rawPath.trim();
      if (cleanPath.isEmpty) continue;
      final file = File(cleanPath);
      if (!file.existsSync()) continue;
      final size = file.lengthSync();
      final err = validateForumAttachment(
        currentCount: validFiles.length,
        fileSizeBytes: size,
      );
      if (err != null) {
        throw MentariAuthException(err);
      }
      validFiles.add(file);
    }

    // 1. Jika ada lampiran, unggah dulu via POST /api/file (field `upload`) -> dapat `/api/file/<uuid>`
    final uploadedFiles = <({String filePath, String fileName})>[];
    for (final file in validFiles) {
      uploadedFiles.add(await uploadForumFile(file));
    }

    final headers = await _buildHeaders();

    // 2. Jika topicId kosong, ambil dulu dari GET /api/forum/topic/{subSectionId}
    if (resolvedTopicId.isEmpty &&
        (headers.containsKey('Authorization') ||
            headers.containsKey('Cookie'))) {
      try {
        final topicRes = await _dio.get(
          '/api/forum/topic/$subSectionId',
          options: Options(headers: headers),
        );
        if (topicRes.statusCode == 200 && topicRes.data != null) {
          final rawTopic = topicRes.data is String
              ? jsonDecode(topicRes.data)
              : topicRes.data;
          if (rawTopic is Map && rawTopic['topics'] is List) {
            final topics = rawTopic['topics'] as List;
            if (topics.isNotEmpty && topics.first is Map) {
              final firstTopic = topics.first as Map;
              resolvedTopicId = (firstTopic['id'] ?? '').toString().trim();
              if (resolvedTopicTitle.isEmpty) {
                resolvedTopicTitle =
                    (firstTopic['judul'] ?? 'Topik Diskusi').toString().trim();
              }
            }
          }
        }
      } catch (err) {
        AppLogger.warn('MentariService', err);
      }
    }

    final cleanTitle = resolvedTopicTitle.startsWith('RE ')
        ? resolvedTopicTitle
        : 'RE ${resolvedTopicTitle.isEmpty ? "Diskusi" : resolvedTopicTitle}';
    final effectiveTopicId =
        resolvedTopicId.isNotEmpty ? resolvedTopicId : subSectionId;
    final cleanParentId = parentPostId?.trim() ?? '';
    final isNestedReply =
        cleanParentId.isNotEmpty && cleanParentId != effectiveTopicId;
    final effectiveParentId = isNestedReply ? cleanParentId : effectiveTopicId;
    final effectiveReplyLevel =
        isNestedReply ? (replyLevel >= 2 ? replyLevel : 2) : replyLevel;

    // Jika ada file terunggah, sisipkan <img> untuk gambar atau <a> untuk dokumen ke `konten`
    final finalKonten = uploadedFiles.isNotEmpty
        ? buildForumContentWithAttachments(
            plainText: content,
            uploadedFiles: uploadedFiles,
            embedImagesInline: true,
          )
        : content.trim();

    // Payload resmi HAR V2 & uploadfile.har.json: POST /api/forum/reply (JSON) -> HTTP 201
    final officialPayload = <String, dynamic>{
      'id_topic': effectiveTopicId,
      'id_post': effectiveParentId,
      'konten': finalKonten,
      'judul': cleanTitle,
    };

    bool ok = false;

    // 3. Jalur utama resmi: Dio JSON POST /api/forum/reply
    if (headers.containsKey('Authorization') || headers.containsKey('Cookie')) {
      try {
        final res = await _dio.post(
          '/api/forum/reply',
          data: jsonEncode(officialPayload),
          options: Options(
            headers: headers,
            contentType: 'application/json',
          ),
        );
        debugPrint(
          '[MentariService] Official Dio POST /api/forum/reply -> HTTP ${res.statusCode}',
        );
        if (res.statusCode == 200 || res.statusCode == 201) {
          ok = true;
        }
      } catch (e) {
        debugPrint(
          '[MentariService] Official Dio POST /api/forum/reply error: $e',
        );
      }
    }

    // 4. Jika jalur langsung belum diterima, kirim melalui halaman Mentari di latar belakang
    if (!ok && webFetcher != null) {
      try {
        ok = await webFetcher!.postForumReplyDirectly(
          subSectionId: subSectionId,
          topicId: resolvedTopicId,
          topicTitle: resolvedTopicTitle,
          content: finalKonten,
          courseCode: courseCode,
          parentPostId: effectiveParentId,
          replyLevel: effectiveReplyLevel,
        );
      } catch (e) {
        debugPrint('[MentariService] webFetcher postForumReplyDirectly: $e');
      }
    }

    // 4. Jujur kepada pengguna: JANGAN pernah simpan lokal palsu jika Mentari belum menerima balasan!
    if (!ok) {
      throw const MentariAuthException(
        'Komentar belum berhasil masuk ke Mentari. Silakan periksa koneksi internet atau masuk ulang ke akun Mentari lalu coba kirim lagi.',
      );
    }

    return MentariForumPostModel(
      id: 'post_${DateTime.now().millisecondsSinceEpoch}',
      authorName: authorName.isNotEmpty ? authorName : 'Mahasiswa UNPAM',
      authorNim: authorNim,
      content: content.trim(),
      createdAt: DateTime.now(),
      parentId: effectiveParentId,
      topicId: effectiveTopicId,
      subSectionId: subSectionId,
      replyLevel: effectiveReplyLevel,
    );
  }

  /// Susun payload resmi `PATCH /api/forum/reply` sesuai `suntingdanhapus.har.json` entry [4].
  static Map<String, dynamic> buildEditReplyPayload({
    required String postId,
    required String content,
    String? topicTitle,
  }) {
    final rawTitle = topicTitle?.trim() ?? '';
    final cleanTitle = rawTitle.isEmpty
        ? 'RE Diskusi'
        : (rawTitle.startsWith('RE ') ? rawTitle : 'RE $rawTitle');
    return <String, dynamic>{
      'id': postId.trim(),
      'konten': content.trim(),
      'judul': cleanTitle,
    };
  }

  /// Path resmi `POST /api/forum/delete-reply/{postId}` sesuai `suntingdanhapus.har.json` entry [1].
  static String deleteReplyPath(String postId) =>
      '/api/forum/delete-reply/${postId.trim()}';

  /// Sunting balasan diskusi forum milik sendiri di server Mentari (Dio-First + WebFetcher fallback)
  Future<void> editForumReply(
    MentariModuleModel module, {
    required String postId,
    required String topicId,
    required String content,
    String? topicTitle,
  }) async {
    final cleanId = postId.trim();
    final cleanContent = content.trim();
    if (cleanId.isEmpty || cleanContent.isEmpty) {
      throw const MentariAuthException('ID balasan atau isi komentar tidak valid.');
    }

    final headers = await _buildHeaders();
    final officialPayload = buildEditReplyPayload(
      postId: cleanId,
      content: cleanContent,
      topicTitle: topicTitle,
    );

    bool ok = false;
    if (headers.containsKey('Authorization') || headers.containsKey('Cookie')) {
      for (final attempt in [
        ('PATCH', '/api/forum/reply'),
        ('PUT', '/api/forum/reply/$cleanId'),
        ('PATCH', '/api/forum/reply/$cleanId'),
      ]) {
        try {
          final res = await _dio.request<dynamic>(
            attempt.$2,
            data: jsonEncode(officialPayload),
            options: Options(
              method: attempt.$1,
              headers: headers,
              contentType: 'application/json',
            ),
          );
          debugPrint(
            '[MentariService] ${attempt.$1} ${attempt.$2} -> HTTP ${res.statusCode}',
          );
          if (res.statusCode == 200 ||
              res.statusCode == 201 ||
              res.statusCode == 204) {
            ok = true;
            break;
          }
        } catch (e) {
          debugPrint('[MentariService] ${attempt.$1} ${attempt.$2} error: $e');
        }
      }
    }

    if (!ok && webFetcher != null) {
      try {
        ok = await webFetcher!.editForumReplyDirectly(
          postId: cleanId,
          topicId: topicId,
          content: cleanContent,
          topicTitle: topicTitle,
        );
      } catch (e) {
        debugPrint('[MentariService] webFetcher editForumReplyDirectly: $e');
      }
    }

    if (!ok) {
      throw const MentariAuthException(
        'Gagal menyunting komentar di Mentari. Pastikan komentar masih dalam batas waktu edit atau coba masuk ulang.',
      );
    }
  }

  /// Hapus balasan diskusi forum milik sendiri di server Mentari (Dio-First + WebFetcher fallback)
  Future<void> deleteForumReply(
    MentariModuleModel module, {
    required String postId,
  }) async {
    final cleanId = postId.trim();
    if (cleanId.isEmpty) {
      throw const MentariAuthException('ID balasan tidak valid.');
    }

    final headers = await _buildHeaders();
    bool ok = false;
    if (headers.containsKey('Authorization') || headers.containsKey('Cookie')) {
      for (final attempt in [
        ('POST', deleteReplyPath(cleanId)),
        ('DELETE', '/api/forum/reply/$cleanId'),
      ]) {
        try {
          final res = await _dio.request<dynamic>(
            attempt.$2,
            options: Options(
              method: attempt.$1,
              headers: headers,
            ),
          );
          debugPrint(
            '[MentariService] ${attempt.$1} ${attempt.$2} -> HTTP ${res.statusCode}',
          );
          if (res.statusCode == 200 ||
              res.statusCode == 201 ||
              res.statusCode == 204) {
            ok = true;
            break;
          }
        } catch (e) {
          debugPrint('[MentariService] ${attempt.$1} ${attempt.$2} error: $e');
        }
      }
    }

    if (!ok && webFetcher != null) {
      try {
        ok = await webFetcher!.deleteForumReplyDirectly(postId: cleanId);
      } catch (e) {
        debugPrint('[MentariService] webFetcher deleteForumReplyDirectly: $e');
      }
    }

    if (!ok) {
      throw const MentariAuthException(
        'Gagal menghapus komentar di Mentari. Pastikan koneksi stabil atau masuk ulang ke akun Mentari.',
      );
    }
  }

  /// Mengecek apakah `FORUM_DISKUSI` pada pertemuan ini sudah diisi topik diskusi oleh dosen
  /// (`GET /api/forum/topic/{subSectionId}` -> `topics.where(t.id_trx_course_sub_section == subSectionId).isNotEmpty`)
  /// Persis `loadAllTopicsAsync` di `token.js` & `taskSnapshot.js`.
  Future<List<Map<String, dynamic>>> fetchRawForumTopics(
    String subSectionId, {
    bool allowWebFallback = true,
  }) async {
    if (subSectionId.isEmpty) return const [];
    try {
      final headers = await _buildHeaders();
      if (headers.containsKey('Authorization') ||
          headers.containsKey('Cookie')) {
        final res = await _dio.get(
          '/api/forum/topic/$subSectionId',
          options: Options(headers: headers),
        );
        final bodyStr = res.data is String ? res.data as String : '';
        if (CloudflareClearanceModal.isCloudflareChallenge(
          statusCode: res.statusCode,
          body: bodyStr,
          headers: res.headers.map,
        )) {
          throw const CloudflareChallengeException(
            targetUrl: ApiConstants.mentariBaseUrl,
            message: 'Mentari LMS meminta pemeriksaan keamanan.',
          );
        }
        if (res.statusCode == 200 && res.data != null) {
          final raw = res.data is String ? jsonDecode(res.data) : res.data;
          if (raw is Map && raw['topics'] is List) {
            return (raw['topics'] as List)
                .whereType<Map<String, dynamic>>()
                .where((t) =>
                    (t['id_trx_course_sub_section'] ?? subSectionId)
                        .toString() ==
                    subSectionId)
                .toList();
          }
        }
      }
    } on CloudflareChallengeException {
      if (!allowWebFallback || webFetcher == null) {
        rethrow;
      }
    } catch (err) {
      AppLogger.warn('MentariService', err);
    }

    if (allowWebFallback && webFetcher != null) {
      try {
        final res = await webFetcher!.get('/api/forum/topic/$subSectionId', null);
        if (res.statusCode == 200 && res.data is Map) {
          final raw = res.data as Map;
          if (raw['topics'] is List) {
            return (raw['topics'] as List)
                .whereType<Map<String, dynamic>>()
                .where((t) =>
                    (t['id_trx_course_sub_section'] ?? subSectionId)
                        .toString() ==
                    subSectionId)
                .toList();
          }
        }
      } on CloudflareChallengeException {
        rethrow;
      } catch (err) {
        AppLogger.warn('MentariService', err);
      }
    }
    return const [];
  }

  /// Mengambil daftar pengumuman dari server The PAMs (`https://dimasalfapratama.cloud/api/notice`) seperti `notice.js`
  Future<List<ThePamsNoticeModel>> fetchThePamsNotices({
    String? nim,
    String? fullname,
  }) async {
    try {
      final headers = <String, String>{
        'Accept': 'application/json',
      };
      if (nim != null && nim.isNotEmpty) {
        headers['X-User-Info'] = Uri.encodeComponent(
          jsonEncode({'nim': nim, 'username': fullname ?? 'Mahasiswa UNPAM'}),
        );
      }
      final res = await Dio().get<dynamic>(
        'https://dimasalfapratama.cloud/api/notice',
        options: Options(
          headers: headers,
          sendTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data is String ? jsonDecode(res.data) : res.data;
        if (raw is Map && raw['ok'] == true && raw['notices'] is List) {
          return (raw['notices'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ThePamsNoticeModel.fromJson)
              .toList();
        }
      }
    } catch (err) {
      AppLogger.warn('MentariService', err);
    }
    return const [];
  }

  /// Normalisasi kode section resmi Mentari (`PERTEMUAN_18`, `UTS`, `UAS`, `GENERAL`)
  static String resolveKodeSection({
    String? kodeSection,
    required String sectionTitle,
  }) {
    final direct = kodeSection?.trim().toUpperCase() ?? '';
    if (direct.isNotEmpty) return direct;
    final lower = sectionTitle.trim().toLowerCase();
    if (lower.contains('uts')) return 'UTS';
    if (lower.contains('uas')) return 'UAS';
    final match = RegExp(r'(?:pertemuan|sesi|minggu)\s*(\d+)', caseSensitive: false)
        .firstMatch(sectionTitle);
    if (match != null) {
      return 'PERTEMUAN_${match.group(1)}';
    }
    return '';
  }

  Future<MentariQuestionnaireBundle> loadQuestionnaire(
    MentariModuleModel module, {
    required String sectionTitle,
    required String courseTitle,
    String? courseCode,
    String? kodeSection,
  }) async {
    final subSectionId = module.rawId;
    final cleanCourse = courseCode?.trim() ?? '';
    final resolvedKodeSection = resolveKodeSection(
      kodeSection: kodeSection,
      sectionTitle: sectionTitle,
    );

    final endpoints = <String>[
      if (cleanCourse.isNotEmpty && resolvedKodeSection.isNotEmpty)
        '/api/kuesioner/$cleanCourse/$resolvedKodeSection',
      if (subSectionId.isNotEmpty) '/api/kuesioner/$subSectionId',
    ];

    if (endpoints.isNotEmpty) {
      try {
        final headers = await _buildHeaders();
        for (final endpoint in endpoints) {
          final Response<dynamic> res;
          try {
            res = await _dio.get(
              endpoint,
              options: Options(
                headers: headers,
                receiveTimeout: const Duration(seconds: 15),
              ),
            );
          } catch (err) {
            AppLogger.warn('MentariService', err);
            continue;
          }
          if (res.statusCode == 200 && res.data != null) {
            final raw = res.data is String ? jsonDecode(res.data) : res.data;
            List<dynamic>? list;
            if (raw is List) {
              list = raw;
            } else if (raw is Map && raw['kuesioner'] is List) {
              list = raw['kuesioner'] as List;
            } else if (raw is Map && raw['data'] is List) {
              list = raw['data'] as List;
            }
            if (list != null && list.isNotEmpty) {
              final items = <MentariQuestionnaireItemModel>[];
              for (var i = 0; i < list.length; i++) {
                final item = list[i];
                if (item is Map<String, dynamic>) {
                  items.add(
                    MentariQuestionnaireItemModel.fromJson(item, index: i),
                  );
                }
              }
              if (items.isNotEmpty) {
                final allAnswered = items.every((it) => it.isAnswered);
                return MentariQuestionnaireBundle(
                  items: items,
                  isCompleted: module.isCompleted || allAnswered,
                );
              }
            }
          }
        }
      } catch (err) {
        AppLogger.warn('MentariService', err);
      }

      if (webFetcher != null) {
        final fetched = await webFetcher!.fetchQuestionnaireDirectly(
          subSectionId,
          courseCode: cleanCourse.isNotEmpty ? cleanCourse : null,
          kodeSection: resolvedKodeSection.isNotEmpty ? resolvedKodeSection : null,
        );
        if (fetched != null && fetched.items.isNotEmpty) {
          return fetched;
        }
      }
    }

    return MentariQuestionnaireBundle(
      items: const [],
      isCompleted: module.isCompleted,
    );
  }

  static bool _isTimeoutError(DioException e) =>
      e.type == DioExceptionType.sendTimeout ||
      e.type == DioExceptionType.receiveTimeout ||
      e.type == DioExceptionType.connectionTimeout;

  Future<bool> _isQuestionnaireAnsweredOnServer(
    MentariModuleModel module, {
    required String sectionTitle,
    required String courseCode,
    required String kodeSection,
  }) async {
    try {
      final bundle = await loadQuestionnaire(
        module,
        sectionTitle: sectionTitle,
        courseTitle: '',
        courseCode: courseCode,
        kodeSection: kodeSection,
      );
      return bundle.items.isNotEmpty &&
          bundle.items.every((it) => it.isAnswered);
    } catch (err) {
      AppLogger.warn('MentariService', err);
      return false;
    }
  }

  Future<bool> submitQuestionnaire(
    MentariModuleModel module, {
    String? courseCode,
    String? kodeSection,
    String sectionTitle = '',
    required Map<String, String> answers,
    String feedbackNote = '',
  }) async {
    final subSectionId = module.rawId;
    final cleanCourse = courseCode?.trim() ?? '';
    final resolvedKodeSection = resolveKodeSection(
      kodeSection: kodeSection,
      sectionTitle: sectionTitle,
    );

    // 1. Jalur resmi HAR V2: POST /api/kuesioner/submit -> HTTP 201 {"message":"Kuesioner berhasil disubmit"}
    if (cleanCourse.isNotEmpty && resolvedKodeSection.isNotEmpty) {
      final officialPayload = <String, dynamic>{
        'kode_section': resolvedKodeSection,
        'kode_course': cleanCourse,
        'kuesioner': answers.entries
            .map((e) => {
                  'id_kuesioner': e.key,
                  'jawaban': int.tryParse(e.value) ?? 1,
                })
            .toList(),
      };
      try {
        final headers = await _buildHeaders();
        final postRes = await _dio.post(
          '/api/kuesioner/submit',
          data: jsonEncode(officialPayload),
          options: Options(
            headers: headers,
            contentType: 'application/json',
            sendTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 20),
          ),
        );
        debugPrint(
          '[MentariService] Official Dio POST /api/kuesioner/submit -> HTTP ${postRes.statusCode}',
        );
        if (postRes.statusCode == 200 || postRes.statusCode == 201) {
          return true;
        }
      } catch (e) {
        debugPrint('[MentariService] Official POST /api/kuesioner/submit error: $e');
        if (e is DioException && _isTimeoutError(e)) {
          // Server mungkin sudah menerima jawaban; cek sebelum fallback agar tidak submit ganda.
          if (await _isQuestionnaireAnsweredOnServer(
            module,
            sectionTitle: sectionTitle,
            courseCode: cleanCourse,
            kodeSection: resolvedKodeSection,
          )) {
            return true;
          }
        }
      }
    }

    // 2. Fallback melalui WebFetcher (sesi browser Mentari)
    if (webFetcher != null &&
        (subSectionId.isNotEmpty ||
            (cleanCourse.isNotEmpty && resolvedKodeSection.isNotEmpty))) {
      final ok = await webFetcher!.submitQuestionnaireDirectly(
        subSectionId: subSectionId,
        courseCode: cleanCourse.isNotEmpty ? cleanCourse : null,
        kodeSection: resolvedKodeSection.isNotEmpty ? resolvedKodeSection : null,
        answers: answers,
        feedbackNote: feedbackNote,
      ).timeout(const Duration(seconds: 25), onTimeout: () => false);
      if (ok) return true;
    }

    throw const MentariAuthException(
      'Kuesioner belum berhasil dikirim ke Mentari. Silakan periksa koneksi atau masuk ulang ke akun Mentari lalu coba lagi.',
    );
  }

  static String _wrapAssignmentHtml(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('<')) return trimmed;
    final escaped = trimmed
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('\n', '<br>');
    return '<p>$escaped</p>';
  }

  Future<MentariAssignmentDetailModel?> fetchAssignmentDetail(
    String subSectionId,
  ) async {
    final cleanId = subSectionId.trim();
    if (cleanId.isEmpty) return null;

    try {
      final headers = await _buildHeaders();
      final res = await _dio.get(
        '/api/assignment/$cleanId',
        options: Options(headers: headers),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data is String ? jsonDecode(res.data) : res.data;
        if (raw is Map<String, dynamic>) {
          return MentariAssignmentDetailModel.fromJson(raw);
        }
        if (raw is Map) {
          return MentariAssignmentDetailModel.fromJson(
            Map<String, dynamic>.from(raw),
          );
        }
      }
    } catch (err) {
      AppLogger.warn('MentariService', err);
    }

    if (webFetcher != null) {
      try {
        final res = await webFetcher!.get('/api/assignment/$cleanId', null);
        if (res.statusCode == 200 && res.data != null) {
          final raw = res.data is String ? jsonDecode(res.data) : res.data;
          if (raw is Map<String, dynamic>) {
            return MentariAssignmentDetailModel.fromJson(raw);
          }
          if (raw is Map) {
            return MentariAssignmentDetailModel.fromJson(
              Map<String, dynamic>.from(raw),
            );
          }
        }
      } catch (err) {
        AppLogger.warn('MentariService', err);
      }
    }
    return null;
  }

  Future<bool> submitAssignment(
    MentariModuleModel module, {
    required String content,
    String? title,
    List<String> fileIds = const [],
    String? fileLink,
    String? fileName,
    String? existingSubmissionId,
  }) async {
    final hasText = content.trim().isNotEmpty;
    final hasFiles = fileIds.any((id) => id.trim().isNotEmpty);
    final hasLink = fileLink != null && fileLink.trim().isNotEmpty;
    if (!hasText && !hasFiles && !hasLink) {
      throw const MentariAuthException(
        'Jawaban, lampiran file, atau tautan tidak boleh kosong semua.',
      );
    }

    final subSectionId = module.rawId;
    final cleanTitle = (title != null && title.trim().isNotEmpty)
        ? title.trim()
        : 'Jawaban ${module.name}';
    final htmlContent = _wrapAssignmentHtml(content);

    // Payload resmi Mentari UNPAM (POST / PATCH /api/assigment)
    final officialPayload = <String, dynamic>{
      if (existingSubmissionId != null && existingSubmissionId.trim().isNotEmpty)
        'id': existingSubmissionId.trim(),
      'id_trx_course_sub_section': subSectionId,
      'judul': cleanTitle,
      'konten': htmlContent,
      'files': fileIds,
      if (fileLink != null && fileLink.trim().isNotEmpty)
        'link': fileLink.trim(),
    };

    final legacyPayload = <String, dynamic>{
      'id_trx_course_sub_section': subSectionId,
      'id_sub_section': subSectionId,
      'judul': cleanTitle,
      'konten': htmlContent,
      'jawaban': content.trim(),
      if (fileIds.isNotEmpty) 'files': fileIds,
      if (fileLink != null && fileLink.trim().isNotEmpty)
        'link': fileLink.trim(),
      if (fileName != null && fileName.trim().isNotEmpty)
        'file_name': fileName.trim(),
    };

    if (subSectionId.isNotEmpty) {
      try {
        final headers = await _buildHeaders();
        final preferPatch = existingSubmissionId != null &&
            existingSubmissionId.trim().isNotEmpty;
        // 1. Jalur utama resmi: PATCH (jika update) atau POST /api/assigment
        try {
          final primaryRes = preferPatch
              ? await _dio.patch(
                  '/api/assigment',
                  data: jsonEncode(officialPayload),
                  options: Options(
                    headers: headers,
                    contentType: 'application/json',
                  ),
                )
              : await _dio.post(
                  '/api/assigment',
                  data: jsonEncode(officialPayload),
                  options: Options(
                    headers: headers,
                    contentType: 'application/json',
                  ),
                );
          if (primaryRes.statusCode == 200 || primaryRes.statusCode == 201) {
            return true;
          }
        } on DioException catch (e) {
          final code = e.response?.statusCode ?? 0;
          if (!preferPatch && (code == 400 || code == 409 || code == 422)) {
            final patchRes = await _dio.patch(
              '/api/assigment',
              data: jsonEncode(officialPayload),
              options: Options(
                headers: headers,
                contentType: 'application/json',
              ),
            );
            if (patchRes.statusCode == 200 || patchRes.statusCode == 201) {
              return true;
            }
          } else {
            rethrow;
          }
        }

        // 2. Fallback endpoint alternatif jika server berubah
        for (final endpoint in [
          '/api/assignment',
          '/api/assignment/$subSectionId',
          '/api/tugas',
        ]) {
          final postRes = await _dio.post(
            endpoint,
            data: jsonEncode(legacyPayload),
            options: Options(
              headers: headers,
              contentType: 'application/json',
            ),
          );
          if (postRes.statusCode == 200 || postRes.statusCode == 201) {
            return true;
          }
        }
      } catch (err) {
        AppLogger.warn('MentariService', err);
      }

      if (webFetcher != null) {
        final ok = await webFetcher!.submitAssignmentDirectly(
          subSectionId: subSectionId,
          title: cleanTitle,
          content: htmlContent,
          fileIds: fileIds,
          fileLink: fileLink,
          fileName: fileName,
          existingSubmissionId: existingSubmissionId,
        );
        if (ok) return true;
      }
    }

    throw const MentariAuthException(
      'Tugas belum berhasil dikirim ke Mentari. Silakan periksa koneksi atau masuk ulang ke akun Mentari lalu coba lagi.',
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 4. HTML Parsers
  // ──────────────────────────────────────────────────────────────────────────

  List<MentariCourseModel> _parseCoursesFromHtml(String html) {
    final doc = html_parser.parse(html);
    final results = <MentariCourseModel>[];
    final seenIds = <int>{};

    final links = doc.querySelectorAll('a[href*="/course/view.php?id="], a[href*="/u-courses/"]');
    for (final a in links) {
      final href = a.attributes['href'] ?? '';
      int? id;
      String? code;

      final mId = RegExp(r'[?&]id=(\d+)').firstMatch(href);
      if (mId != null) {
        id = int.tryParse(mId.group(1) ?? '');
      } else {
        final mCode = RegExp(r'/u-courses/([^/?#]+)').firstMatch(href);
        if (mCode != null) {
          code = mCode.group(1);
          id = code.hashCode.abs();
        }
      }

      if (id == null || id <= 1 || seenIds.contains(id)) continue;

      var title = a.text.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (title.isEmpty || title.length < 4) {
        final card = a.parent?.parent;
        title = card?.querySelector('.coursename, h3, h4, h5, .multiline')?.text.trim() ?? '';
      }
      if (title.isEmpty ||
          title.toLowerCase() == 'view' ||
          title.toLowerCase() == 'masuk') {
        continue;
      }

      seenIds.add(id);
      results.add(
        MentariCourseModel(
          id: id,
          courseCode: code,
          fullName: title,
          shortName: code ?? 'MK-$id',
          idNumber: code ?? '',
        ),
      );
    }

    return results;
  }

  static List<MentariSectionModel> parseSectionsFromHtml(String html) {
    final doc = html_parser.parse(html);
    final sections = <MentariSectionModel>[];

    var sectionNodes = doc.querySelectorAll('li.section.main, .section.course-section');
    if (sectionNodes.isEmpty) {
      sectionNodes = doc
          .querySelectorAll('div[id^="PERTEMUAN_"], div#GENERAL')
          .where((node) => !(node.attributes['id']?.endsWith('-course-index') ?? false))
          .toList();
    }

    var index = 0;
    for (final secNode in sectionNodes) {
      final rawId = secNode.attributes['id'] ?? 'section-$index';
      int secNum = index;

      final numMatch = RegExp(r'PERTEMUAN_(\d+)|section-(\d+)', caseSensitive: false).firstMatch(rawId);
      if (numMatch != null) {
        secNum = int.tryParse(numMatch.group(1) ?? numMatch.group(2) ?? '$index') ?? index;
      }

      var secTitle = secNode
              .querySelector('.sectionname, .op-accordion-summary h6, h3.sectionname, h4')
              ?.text
              .trim() ??
          '';
      if (secTitle.isEmpty) {
        secTitle = secNum == 0 ? 'Informasi Umum' : 'Pertemuan $secNum';
      }

      final summary = secNode.querySelector('.summary, .content-section-description')?.text.trim() ?? '';
      final modules = <MentariModuleModel>[];

      final activityNodes = secNode.querySelectorAll('li.activity, .activity-item, a[href*="/mod/"]');
      var modIdx = 0;
      final seenUrls = <String>{};

      for (final act in activityNodes) {
        final anchor = act.localName == 'a' ? act : act.querySelector('a[href]');
        final url = anchor?.attributes['href'] ?? '';
        if (url.isNotEmpty && seenUrls.contains(url)) continue;
        if (url.isNotEmpty) seenUrls.add(url);

        var modName = act
                .querySelector('.instancename, .activityname, .op-activity-title')
                ?.text
                .trim() ??
            anchor?.text.trim() ??
            '';
        modName = modName.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (modName.isEmpty) continue;

        var modTypeStr = 'other';
        final classAttr = act.attributes['class'] ?? '';
        if (url.contains('/mod/quiz/') || classAttr.contains('modtype_quiz') || modName.toLowerCase().contains('test')) {
          modTypeStr = 'quiz';
        } else if (url.contains('/mod/forum/') || classAttr.contains('modtype_forum') || modName.toLowerCase().contains('forum')) {
          modTypeStr = 'forum';
        } else if (url.contains('/mod/assign/') || classAttr.contains('modtype_assign') || modName.toLowerCase().contains('tugas')) {
          modTypeStr = 'assign';
        } else if (url.contains('/mod/resource/') || url.contains('pluginfile.php') || classAttr.contains('modtype_resource')) {
          modTypeStr = 'resource';
        } else if (url.contains('/mod/attendance/') || modName.toLowerCase().contains('presensi')) {
          modTypeStr = 'attendance';
        } else if (url.contains('/mod/url/')) {
          modTypeStr = 'url';
        }

        final isDone = act.querySelector('.completion-complete, [data-completionstate="1"]') != null;

        modules.add(
          MentariModuleModel(
            id: (secNum * 100) + modIdx,
            rawId: '${(secNum * 100) + modIdx}',
            name: modName,
            type: MentariModuleModel.parseModuleType(modTypeStr),
            url: url,
            fileUrl: modTypeStr == 'resource' ? url : null,
            isCompleted: isDone,
          ),
        );
        modIdx++;
      }

      sections.add(
        MentariSectionModel(
          id: secNum,
          name: secTitle,
          sectionNumber: secNum,
          summary: summary,
          modules: modules,
        ),
      );
      index++;
    }

    return sections;
  }
}
