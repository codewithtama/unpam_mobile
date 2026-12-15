import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/constants/mentari_scripts.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/portal_token_utils.dart';
import '../domain/models/mentari_course_model.dart';
import '../domain/models/mentari_interactive_models.dart';
import '../domain/models/mentari_module_model.dart';
import '../domain/models/mentari_section_model.dart';
import 'mentari_service.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';
class MentariWebFetcher {
  static const String channelName = MentariScripts.fetchChannel;
  static const Duration _pageTimeout = Duration(seconds: 25);
  static const Duration _requestTimeout = Duration(seconds: 25);

  final StorageService _storage;
  final ValueNotifier<WebViewController?> controller = ValueNotifier(null);
  final Map<String, Completer<Response<dynamic>>> _pending = {};
  Completer<void>? _pageReady;
  Timer? _idleDisposeTimer;
  int _sequence = 0;

  MentariWebFetcher(this._storage);

  void _touchIdleTimer() {
    _idleDisposeTimer?.cancel();
    _idleDisposeTimer = Timer(const Duration(seconds: 90), () {
      if (_pending.isEmpty && controller.value != null) {
        resetSession();
      }
    });
  }

  /// Bersihkan sesi WebView background agar membebaskan RAM Chromium (~100-150 MB)
  /// saat idle atau setelah verifikasi Cloudflare baru.
  void resetSession() {
    _idleDisposeTimer?.cancel();
    _idleDisposeTimer = null;
    _pageReady = null;
    try {
      controller.value?.loadRequest(Uri.parse('about:blank'));
    } catch (err) {
      AppLogger.warn('MentariWebFetcher', err);
    }
    controller.value = null;
  }

  String? get _effectiveToken {
    final token = _storage.getMentariToken();
    if (token == null ||
        !PortalTokenUtils.isValidMentariToken(token) ||
        !PortalTokenUtils.isTokenFresh(token)) {
      return null;
    }
    return token;
  }

  Future<Response<dynamic>> get(
    String path,
    Map<String, dynamic>? query, {
    String? token,
  }) async {
    final parsed = Uri.parse(path);
    final queryParams = <String, String>{
      ...parsed.queryParameters,
      if (query != null) ...query.map((k, v) => MapEntry(k, '$v')),
    };
    final uri = Uri(
      path: parsed.path,
      queryParameters: queryParams.isNotEmpty ? queryParams : null,
    );
    return _fetch(
      uri.toString(),
      method: 'GET',
      token: token ?? _effectiveToken,
    );
  }

  Future<Response<dynamic>> post(
    String path,
    Map<String, dynamic> body, {
    String? token,
  }) async {
    return _fetch(
      path,
      method: 'POST',
      body: body,
      token: token ?? _effectiveToken,
    );
  }

  Future<Response<dynamic>> put(
    String path,
    Map<String, dynamic> body, {
    String? token,
  }) async {
    return _fetch(
      path,
      method: 'PUT',
      body: body,
      token: token ?? _effectiveToken,
    );
  }

  Future<Response<dynamic>> patch(
    String path,
    Map<String, dynamic> body, {
    String? token,
  }) async {
    return _fetch(
      path,
      method: 'PATCH',
      body: body,
      token: token ?? _effectiveToken,
    );
  }

  Future<Response<dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    return _fetch(
      path,
      method: 'DELETE',
      body: body,
      token: token ?? _effectiveToken,
    );
  }

  Future<Response<dynamic>> _fetch(
    String url, {
    String method = 'GET',
    Map<String, dynamic>? body,
    String? token,
  }) async {
    _touchIdleTimer();
    await _ensurePage();
    final webView = controller.value!;
    final id = '${DateTime.now().microsecondsSinceEpoch}_${_sequence++}';
    final completer = Completer<Response<dynamic>>();
    _pending[id] = completer;

    final encodedBody = body != null ? jsonEncode(body) : '';

    try {
      await webView.runJavaScript('''
(async function(id, url, method, rawBody, token) {
  function send(payload) { window.$channelName.postMessage(JSON.stringify(payload)); }
  try {
    var stored = ${MentariScripts.extractStoredJwtJs};
    if ((!stored || stored.length <= 20) && token && token.length > 20) {
      try {
        localStorage.setItem('access', JSON.stringify([{ token: token }]));
        localStorage.setItem('access_token', token);
      } catch (e) {}
      stored = token;
    }
    var auth = (stored && stored.length > 20) ? stored : token;
    var headers = { 'Accept': 'application/json, text/plain, */*' };
    if (auth && auth.length > 20) {
      headers['Authorization'] = 'Bearer ' + auth;
    }
    var opts = { method: method, headers: headers, credentials: 'include' };
    if (method !== 'GET' && rawBody) {
      headers['Content-Type'] = 'application/json';
      opts.body = rawBody;
    }
    var res = await fetch(url, opts);
    var text = await res.text();
    send({ id: id, status: res.status, body: text, token: auth || '' });
  } catch (e) {
    send({ id: id, status: 0, error: String(e) });
  }
})(${jsonEncode(id)}, ${jsonEncode(url)}, ${jsonEncode(method)}, ${jsonEncode(encodedBody)}, ${jsonEncode(token ?? '')});
''');
    } catch (e) {
      _pending.remove(id);
      throw MentariAuthException('Gagal menjalankan permintaan Mentari LMS: $e');
    }

    return completer.future.timeout(_requestTimeout, onTimeout: () {
      _pending.remove(id);
      throw const MentariAuthException('Koneksi ke Mentari LMS terlalu lama. Silakan periksa jaringan.');
    });
  }

  void _onMessage(String raw) {
    Map<String, dynamic> payload;
    try {
      payload = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final completer = _pending.remove(payload['id']);
    if (completer == null || completer.isCompleted) return;

    final status = (payload['status'] as num?)?.toInt() ?? 0;
    if (status == 0) {
      completer.completeError(
        const MentariAuthException('Tidak dapat terhubung ke Mentari LMS. Periksa koneksi internet.'),
      );
      return;
    }

    final token = (payload['token'] ?? '').toString().trim();
    if (status == 200 && token.length > 20) {
      _storage.saveMentariToken(token);
    }

    final body = (payload['body'] ?? '').toString();
    if (CloudflareClearanceModal.isCloudflareChallenge(statusCode: status, body: body)) {
      completer.completeError(
        const CloudflareChallengeException(
          targetUrl: ApiConstants.mentariBaseUrl,
          message: 'Mentari LMS membutuhkan verifikasi Cloudflare Turnstile.',
        ),
      );
      return;
    }

    dynamic data = body;
    try {
      data = jsonDecode(body);
    } catch (err) {
      AppLogger.warn('MentariWebFetcher', err);
    }

    completer.complete(Response(
      requestOptions: RequestOptions(path: ApiConstants.mentariBaseUrl),
      statusCode: status,
      data: data,
    ));
  }

  Future<void> _onTokenReceived(String raw) async {
    try {
      final payload = jsonDecode(raw) as Map<String, dynamic>;
      final token = (payload['token'] ?? '').toString().trim();
      if (token.length > 20) {
        await _storage.saveMentariToken(token);
      }
    } catch (err) {
      AppLogger.warn('MentariWebFetcher', err);
    }
  }

  Future<void> _ensurePage() {
    final ready = _pageReady;
    if (ready != null) return ready.future;

    final completer = Completer<void>();
    _pageReady = completer;

    final webView = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(channelName, onMessageReceived: (m) => _onMessage(m.message))
      ..addJavaScriptChannel(MentariScripts.tokenChannel, onMessageReceived: (m) => _onTokenReceived(m.message))
      ..setNavigationDelegate(NavigationDelegate(onPageFinished: _onPageFinished));

    final platformCtrl = webView.platform;
    final platformCookies = WebViewCookieManager().platform;
    if (platformCtrl is AndroidWebViewController &&
        platformCookies is AndroidWebViewCookieManager) {
      platformCookies.setAcceptThirdPartyCookies(platformCtrl, true);
    }

    controller.value = webView;
    webView.loadRequest(Uri.parse('${ApiConstants.mentariBaseUrl}/'));

    return completer.future.timeout(_pageTimeout, onTimeout: () {
      _pageReady = null;
      controller.value = null;
      throw const MentariAuthException('Halaman Mentari LMS tidak dapat dimuat.');
    });
  }

  Future<void> _onPageFinished(String url) async {
    if (!url.toLowerCase().contains('mentari.unpam.ac.id')) return;
    try {
      final rawUa = await controller.value
          ?.runJavaScriptReturningResult('navigator.userAgent');
      final ua = rawUa?.toString().replaceAll('"', '').trim() ?? '';
      if (ua.isNotEmpty && ua != 'null') {
        await _storage.saveRuntimeUserAgent(ua);
      }

      final seedToken = _effectiveToken;
      if (seedToken != null && seedToken.length > 20) {
        await controller.value?.runJavaScript('''
(function(t) {
  try {
    var existing = ${MentariScripts.extractStoredJwtJs};
    if (!existing || existing.length <= 20) {
      localStorage.setItem('access', JSON.stringify([{ token: t }]));
      localStorage.setItem('access_token', t);
    }
  } catch (e) {}
})(${jsonEncode(seedToken)});
''');
      }
      await controller.value?.runJavaScript(MentariScripts.tokenSniffer);
    } catch (err) {
      AppLogger.warn('MentariWebFetcher', err);
    }
    final ready = _pageReady;
    if (ready != null && !ready.isCompleted) ready.complete();
  }

  Future<List<MentariCourseModel>> fetchCoursesDirectly() async {
    try {
      final res = await get('/api/user-course?page=1&limit=100', null);
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data;
        List<dynamic>? list;
        if (raw is List) {
          list = raw;
        } else if (raw is Map && raw['data'] is List) {
          list = raw['data'] as List;
        } else if (raw is Map && raw['courses'] is List) {
          list = raw['courses'] as List;
        } else if (raw is Map && raw['results'] is List) {
          list = raw['results'] as List;
        }

        if (list != null && list.isNotEmpty) {
          final courses = list
              .whereType<Map<String, dynamic>>()
              .map((e) => MentariCourseModel.fromJson(e))
              .toList();
          if (courses.isNotEmpty) return courses;
        }
      }
    } on CloudflareChallengeException {
      rethrow;
    } catch (e) {
      debugPrint('[MentariWebFetcher] API user-course error: $e');
    }

    try {
      final webView = controller.value;
      if (webView != null) {
        final rawResult = await webView.runJavaScriptReturningResult(MentariScripts.scrapeCoursesFromDom);
        var str = rawResult.toString();
        if (str.startsWith('"') && str.endsWith('"')) {
          str = jsonDecode(str);
        }
        final list = jsonDecode(str);
        if (list is List && list.isNotEmpty) {
          final courses = list
              .whereType<Map<String, dynamic>>()
              .map((e) => MentariCourseModel.fromJson(e))
              .toList();
          if (courses.isNotEmpty) return courses;
        }
      }
    } catch (e) {
      debugPrint('[MentariWebFetcher] DOM scrape fallback error: $e');
    }

    return const [];
  }

  Future<List<MentariSectionModel>> fetchCourseSectionsDirectly(String courseCodeOrId) async {
    final bundle = await fetchCourseDetailBundleDirectly(courseCodeOrId);
    return bundle.$1;
  }

  /// Mengambil daftar 21 pertemuan beserta daftar peserta kelas (`peserta`) dari `/api/user-course/{token}`
  Future<(List<MentariSectionModel>, List<MentariParticipantModel>)> fetchCourseDetailBundleDirectly(
    String courseCodeOrId,
  ) async {
    try {
      final res = await get('/api/user-course/$courseCodeOrId', null);
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data;
        List<dynamic>? sectionList;
        List<dynamic>? participantList;

        if (raw is Map) {
          if (raw['data'] is List) {
            sectionList = raw['data'] as List;
          } else if (raw['section'] is List) {
            sectionList = raw['section'] as List;
          }
          if (raw['peserta'] is List) {
            participantList = raw['peserta'] as List;
          }
        } else if (raw is List) {
          sectionList = raw;
        }

        final sections = (sectionList ?? const [])
            .whereType<Map<String, dynamic>>()
            .map((s) => MentariSectionModel.fromJson(s))
            .toList();

        final participants = (participantList ?? const [])
            .whereType<Map<String, dynamic>>()
            .map((p) => MentariParticipantModel.fromJson(p))
            .toList();

        if (sections.isNotEmpty || participants.isNotEmpty) {
          return (sections, participants);
        }
      }
    } on CloudflareChallengeException {
      rethrow;
    } catch (e) {
      debugPrint('[MentariWebFetcher] API fetch detail bundle error: $e');
    }
    return (const <MentariSectionModel>[], const <MentariParticipantModel>[]);
  }

  /// Cek status & nilai kuis mahasiswa via GET /api/quiz/peserta/{subSectionId}
  Future<({bool isFinished, double? grade})> fetchQuizStatusDirectly(
    String subSectionId,
  ) async {
    if (subSectionId.isEmpty) return (isFinished: false, grade: null);
    try {
      final res = await get('/api/quiz/peserta/$subSectionId', null);
      if (res.statusCode == 200 && res.data is Map) {
        final quiz = (res.data as Map)['quiz'];
        if (quiz is Map) {
          final endAt = quiz['end_at'];
          final grade = (quiz['grade'] as num?)?.toDouble();
          return (
            isFinished: endAt != null && endAt.toString().isNotEmpty,
            grade: grade,
          );
        }
      }
    } on CloudflareChallengeException {
      rethrow;
    } catch (e) {
      debugPrint('[MentariWebFetcher] fetchQuizStatusDirectly error: $e');
    }
    return (isFinished: false, grade: null);
  }

  /// Ambil data lengkap Rekapitulasi Kuis (peserta sudah/belum + nilai + durasi) via WebView bridge.
  Future<MentariQuizRecapModel?> fetchQuizRecapDirectly(
    String subSectionId, {
    String fallbackTitle = 'Kuis',
    String fallbackSection = '',
  }) async {
    if (subSectionId.isEmpty) return null;
    try {
      final res = await get('/api/quiz/peserta/$subSectionId', null);
      if (res.statusCode == 200 && res.data is Map) {
        return MentariQuizRecapModel.fromJson(
          Map<String, dynamic>.from(res.data as Map),
          fallbackTitle: fallbackTitle,
          fallbackSection: fallbackSection,
        );
      }
    } on CloudflareChallengeException {
      rethrow;
    } catch (e) {
      debugPrint('[MentariWebFetcher] fetchQuizRecapDirectly error: $e');
    }
    return null;
  }

  /// Ambil soal kuis aktif (atau mulai kuis baru) menggunakan endpoint asli Mentari:
  /// 1) GET /api/quiz/soal/{id}
  /// 2) Jika 404 -> PUT /api/quiz/start/{id} {"id_trx_course_sub_section": id, "reset": true}
  /// 3) GET /api/quiz/soal/{id} lagi untuk mengambil daftar soal & time_left
  Future<MentariQuizSessionBundle> fetchOrStartQuizDirectly(
    String subSectionId,
  ) async {
    if (subSectionId.isEmpty) {
      return const MentariQuizSessionBundle(
        blockMessage: 'ID kuis tidak valid. Silakan muat ulang mata kuliah.',
      );
    }

    final statusInfo = await fetchQuizStatusDirectly(subSectionId);
    if (statusInfo.isFinished) {
      return MentariQuizSessionBundle(
        isAlreadyFinished: true,
        existingGrade: statusInfo.grade,
      );
    }

    Response<dynamic> soalRes = await get('/api/quiz/soal/$subSectionId', null);
    if (soalRes.statusCode == 404) {
      final startRes = await put(
        '/api/quiz/start/$subSectionId',
        {
          'id_trx_course_sub_section': subSectionId,
          'reset': true,
        },
      );
      if (startRes.statusCode != 200 && startRes.statusCode != 201) {
        final msg = (startRes.data is Map && startRes.data['message'] != null)
            ? startRes.data['message'].toString()
            : 'Kuis belum dapat dimulai (HTTP ${startRes.statusCode}).';
        return MentariQuizSessionBundle(blockMessage: msg);
      }
      soalRes = await get('/api/quiz/soal/$subSectionId', null);
    }

    if (soalRes.statusCode == 200 && soalRes.data is Map) {
      final raw = soalRes.data as Map;
      final duration = (raw['duration'] as num?)?.toInt() ?? 5;
      final rawTimeLeft = (raw['time_left'] as num?)?.toInt();
      final timeLeft =
          (rawTimeLeft != null && rawTimeLeft >= 0) ? rawTimeLeft : duration * 60;
      final qList = raw['data'] is List ? raw['data'] as List : const [];

      final parsed = <MentariQuizQuestionModel>[];
      for (var i = 0; i < qList.length; i++) {
        final item = qList[i];
        if (item is Map<String, dynamic>) {
          parsed.add(MentariQuizQuestionModel.fromJson(item, index: i));
        }
      }
      parsed.sort((a, b) => a.number.compareTo(b.number));

      return MentariQuizSessionBundle(
        questions: parsed,
        timeLeftSeconds: timeLeft,
        durationMinutes: duration,
      );
    }

    final msg = (soalRes.data is Map && soalRes.data['message'] != null)
        ? soalRes.data['message'].toString()
        : 'Gagal memuat soal kuis dari Mentari (HTTP ${soalRes.statusCode}).';
    return MentariQuizSessionBundle(blockMessage: msg);
  }

  /// Simpan jawaban per soal secara real-time via PUT /api/quiz/jawab
  Future<bool> saveQuizAnswerDirectly({
    required String quizUserSoalId,
    String? optionId,
    String? essayAnswer,
  }) async {
    if (quizUserSoalId.isEmpty) return false;
    final res = await put(
      '/api/quiz/jawab',
      {
        'id_trx_quiz_user_soal': quizUserSoalId,
        'id_jawaban': optionId,
        'jawaban': essayAnswer,
      },
    );
    return res.statusCode == 200 || res.statusCode == 201;
  }

  /// Finalisasi & submit kuis via PUT /api/quiz/end
  Future<bool> finishQuizDirectly(String subSectionId) async {
    if (subSectionId.isEmpty) return false;
    final res = await put(
      '/api/quiz/end',
      {'id_trx_course_sub_section': subSectionId},
    );
    return res.statusCode == 200 || res.statusCode == 201;
  }

  /// Ambil topik dosen & seluruh balasan forum via endpoint asli Mentari:
  /// 1) GET /api/forum/topic/{subSectionId}
  /// 2) GET /api/forum/reply/{topicId}
  Future<MentariForumThreadBundle?> fetchForumThreadDirectly(
    String subSectionId, {
    String? selectedTopicId,
  }) async {
    if (subSectionId.isEmpty) return null;
    final topicRes = await get('/api/forum/topic/$subSectionId', null);
    if (topicRes.statusCode != 200 || topicRes.data is! Map) return null;

    final rawTopic = topicRes.data as Map;
    final rawTopics = rawTopic['topics'] is List ? rawTopic['topics'] as List : const [];
    final topicMaps = rawTopics
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    if (topicMaps.isEmpty) {
      return MentariForumThreadBundle(
        topicId: '',
        topicTitle: (rawTopic['judul'] ?? 'Forum Diskusi').toString(),
        topicContent: MentariQuizQuestionModel.stripHtml(
          (rawTopic['konten'] ?? '').toString(),
        ),
        replies: const [],
      );
    }

    final parsedTopics = <MentariForumTopicSummary>[
      for (int i = 0; i < topicMaps.length; i++)
        MentariForumTopicSummary.fromJson(topicMaps[i], index: i),
    ];

    final wantedId = selectedTopicId?.trim() ?? '';
    Map<String, dynamic> activeTopic = topicMaps.first;
    if (wantedId.isNotEmpty) {
      for (final t in topicMaps) {
        if ((t['id'] ?? '').toString().trim() == wantedId) {
          activeTopic = t;
          break;
        }
      }
    }

    final topicId = (activeTopic['id'] ?? '').toString();
    var topicTitle = (activeTopic['judul'] ?? 'Topik Diskusi').toString();
    final rawTopicHtml = (activeTopic['konten'] ?? '').toString();
    var topicContent = MentariQuizQuestionModel.stripHtml(rawTopicHtml);
    var lecturerName = 'Dosen Pengampu';
    DateTime? topicDate =
        DateTime.tryParse((activeTopic['createdAt'] ?? '').toString())?.toLocal();
    final topicAttachments = <String>[
      ...MentariQuizQuestionModel.extractImageUrls(rawTopicHtml),
    ];
    final replies = <MentariForumPostModel>[];

    if (topicId.isNotEmpty) {
      final replyRes = await get('/api/forum/reply/$topicId', null);
      if (replyRes.statusCode == 200 && replyRes.data is Map) {
        final rMap = replyRes.data as Map;
        if (rMap['dosen'] is Map) {
          final d = rMap['dosen'] as Map;
          lecturerName =
              (d['nama_gelar'] ?? d['nama_dosen'] ?? lecturerName).toString();
        }
        if (rMap['judul'] != null && rMap['judul'].toString().isNotEmpty) {
          topicTitle = rMap['judul'].toString();
        }
        if (rMap['konten'] != null && rMap['konten'].toString().isNotEmpty) {
          final replyHtml = rMap['konten'].toString();
          topicContent = MentariQuizQuestionModel.stripHtml(replyHtml);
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
              final url = MentariModuleModel.resolveSakuraUrl(f) ?? f.trim();
              topicAttachments.add(url);
            } else if (f is Map) {
              final rawUrl = (f['url'] ?? f['file'] ?? f['path'] ?? '').toString();
              final url = MentariModuleModel.resolveSakuraUrl(rawUrl);
              if (url != null && url.isNotEmpty) topicAttachments.add(url);
            }
          }
        }
        if (rMap['data'] is List) {
          for (final item in MentariService.flattenForumReplyMaps(
            rMap['data'] as List,
          )) {
            replies.add(MentariForumPostModel.fromJson(item));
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
      topics: List.unmodifiable(parsedTopics),
    );
  }

  /// Sunting balasan forum milik sendiri langsung via sesi browser Mentari
  /// (endpoint resmi `suntingdanhapus.har.json` entry [4]: `PATCH /api/forum/reply`)
  Future<bool> editForumReplyDirectly({
    required String postId,
    required String topicId,
    required String content,
    String? topicTitle,
  }) async {
    if (postId.trim().isEmpty || content.trim().isEmpty) return false;
    final payload = MentariService.buildEditReplyPayload(
      postId: postId,
      content: content,
      topicTitle: topicTitle,
    );
    try {
      final res = await patch('/api/forum/reply', payload);
      if (res.statusCode == 200 ||
          res.statusCode == 201 ||
          res.statusCode == 204) {
        return true;
      }
    } on CloudflareChallengeException {
      rethrow;
    } catch (err) {
      AppLogger.warn('MentariWebFetcher', err);
    }

    for (final ep in ['/api/forum/reply/${postId.trim()}', '/api/forum/reply']) {
      try {
        final res = await put(ep, payload);
        if (res.statusCode == 200 ||
            res.statusCode == 201 ||
            res.statusCode == 204) {
          return true;
        }
      } on CloudflareChallengeException {
        rethrow;
      } catch (err) {
        AppLogger.warn('MentariWebFetcher', err);
      }
    }
    return false;
  }

  /// Hapus balasan forum milik sendiri langsung via sesi browser Mentari
  /// (endpoint resmi `suntingdanhapus.har.json` entry [1]: `POST /api/forum/delete-reply/{postId}`)
  Future<bool> deleteForumReplyDirectly({required String postId}) async {
    if (postId.trim().isEmpty) return false;
    final cleanId = postId.trim();
    try {
      final res = await post(
        MentariService.deleteReplyPath(cleanId),
        const <String, dynamic>{},
      );
      if (res.statusCode == 200 ||
          res.statusCode == 201 ||
          res.statusCode == 204) {
        return true;
      }
    } on CloudflareChallengeException {
      rethrow;
    } catch (err) {
      AppLogger.warn('MentariWebFetcher', err);
    }

    for (final ep in ['/api/forum/reply/$cleanId', '/api/forum/post/$cleanId']) {
      try {
        final res = await delete(ep);
        if (res.statusCode == 200 ||
            res.statusCode == 201 ||
            res.statusCode == 204) {
          return true;
        }
      } on CloudflareChallengeException {
        rethrow;
      } catch (err) {
        AppLogger.warn('MentariWebFetcher', err);
      }
    }
    return false;
  }

  /// Konversi teks biasa menjadi paragraf HTML `<p>...</p>` seperti `plainTextToHtmlParagraphs` di discus.js
  static String plainTextToHtmlParagraphs(String text) {
    final clean = text
        .replaceAll('\r\n', '\n')
        .replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*'), (m) => m.group(1) ?? '')
        .replaceAll(RegExp(r'^\s*#{1,6}\s+', multiLine: true), '')
        .trim();
    if (clean.isEmpty) return '<p></p>';
    // Jika sudah berbentuk tag HTML <p>, kembalikan langsung
    if (clean.startsWith('<p>') && clean.endsWith('</p>')) return clean;

    final paragraphs = clean
        .split(RegExp(r'\n{2,}'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    if (paragraphs.isEmpty) return '<p></p>';

    String escapeHtml(String s) {
      return s
          .replaceAll('&', '&amp;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;')
          .replaceAll('"', '&quot;')
          .replaceAll("'", '&#39;');
    }

    return paragraphs
        .map((p) => '<p>${escapeHtml(p).replaceAll('\n', '<br>')}</p>')
        .join('');
  }

  /// Unggah satu berkas ke `POST /api/file` (field `upload`) dari konteks WebView Mentari
  /// agar otomatis membawa cookie Cloudflare + sesi aktif, mengembalikan `/api/file/<uuid>`.
  Future<String?> uploadForumFileDirectly(File file) async {
    if (!file.existsSync()) return null;
    try {
      await _ensurePage();
      final webView = controller.value;
      if (webView == null) return null;

      final bytes = await file.readAsBytes();
      final name = p.basename(file.path);
      final mime = MentariService.mimeTypeForExtension(name);
      final b64 = base64Encode(bytes);

      final id = 'up_${DateTime.now().microsecondsSinceEpoch}_${_sequence++}';
      final completer = Completer<Response<dynamic>>();
      _pending[id] = completer;

      await webView.runJavaScript('''
(async function(id, fileName, mime, b64, token) {
  function send(p) { window.$channelName.postMessage(JSON.stringify(p)); }
  try {
    var stored = ${MentariScripts.extractStoredJwtJs};
    var auth = (stored && stored.length > 20) ? stored : token;
    var bin = atob(b64);
    var len = bin.length;
    var arr = new Uint8Array(len);
    for (var i = 0; i < len; i++) arr[i] = bin.charCodeAt(i);
    var fileObj = new File([arr], fileName, { type: mime || 'application/octet-stream' });
    var fd = new FormData();
    fd.append('upload', fileObj);
    var headers = { 'Accept': 'application/json, text/plain, */*' };
    if (auth && auth.length > 20) headers['Authorization'] = 'Bearer ' + auth;
    var res = await fetch('/api/file', {
      method: 'POST',
      headers: headers,
      credentials: 'include',
      body: fd
    });
    var txt = await res.text();
    send({ id: id, status: res.status, body: txt, token: auth || '' });
  } catch (e) {
    send({ id: id, status: 400, body: String(e) });
  }
})(${jsonEncode(id)}, ${jsonEncode(name)}, ${jsonEncode(mime)}, ${jsonEncode(b64)}, ${jsonEncode(_effectiveToken ?? '')});
''');

      final res = await completer.future.timeout(
        const Duration(seconds: 40),
        onTimeout: () {
          _pending.remove(id);
          return Response(
            requestOptions: RequestOptions(path: '/api/file'),
            statusCode: 408,
          );
        },
      );
      debugPrint(
        '[MentariWebFetcher] POST /api/file ($name) -> HTTP ${res.statusCode}',
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return MentariService.extractUploadedFilePath(res.data);
      }
    } catch (e) {
      debugPrint('[MentariWebFetcher] uploadForumFileDirectly error: $e');
    }
    return null;
  }

  /// Kirim balasan diskusi forum langsung ke server Mentari
  /// (REST JSON + FormData + Headless CKEditor 5 dengan JavaScriptChannel async & verifikasi jaringan).
  Future<bool> postForumReplyDirectly({
    required String subSectionId,
    required String topicId,
    required String topicTitle,
    required String content,
    String? courseCode,
    String? parentPostId,
    int replyLevel = 1,
    List<String> attachmentPaths = const [],
  }) async {
    if (subSectionId.isEmpty || content.trim().isEmpty) return false;

    final encodedAttachments = <Map<String, String>>[];
    for (final rawPath in attachmentPaths) {
      final f = File(rawPath.trim());
      if (!f.existsSync()) continue;
      final bytes = await f.readAsBytes();
      final name = p.basename(f.path);
      encodedAttachments.add({
        'name': name,
        'mime': MentariService.mimeTypeForExtension(name),
        'b64': base64Encode(bytes),
      });
    }

    // 1. Jika topicId kosong, ambil otomatis dari GET /api/forum/topic/{subSectionId}
    var resolvedTopicId = topicId.trim();
    var resolvedTopicTitle = topicTitle.trim();
    if (resolvedTopicId.isEmpty) {
      try {
        final topicRes = await get('/api/forum/topic/$subSectionId', null);
        if (topicRes.statusCode == 200 && topicRes.data is Map) {
          final rawTopic = topicRes.data as Map;
          final topics =
              rawTopic['topics'] is List ? rawTopic['topics'] as List : const [];
          if (topics.isNotEmpty && topics.first is Map) {
            final firstTopic = topics.first as Map;
            resolvedTopicId = (firstTopic['id'] ?? '').toString().trim();
            if (resolvedTopicTitle.isEmpty) {
              resolvedTopicTitle =
                  (firstTopic['judul'] ?? 'Topik Diskusi').toString().trim();
            }
          }
        }
      } catch (err) {
        AppLogger.warn('MentariWebFetcher', err);
      }
    }

    final cleanTitle = resolvedTopicTitle.startsWith('RE ')
        ? resolvedTopicTitle
        : 'RE ${resolvedTopicTitle.isEmpty ? "Diskusi" : resolvedTopicTitle}';
    final htmlContent = plainTextToHtmlParagraphs(content);
    final effectiveTopicId =
        resolvedTopicId.isNotEmpty ? resolvedTopicId : subSectionId;
    final cleanParentId = parentPostId?.trim() ?? '';
    final isNestedReply = cleanParentId.isNotEmpty && cleanParentId != effectiveTopicId;
    final effectiveParentId = isNestedReply ? cleanParentId : effectiveTopicId;
    final effectiveReplyLevel = isNestedReply ? (replyLevel >= 2 ? replyLevel : 2) : replyLevel;

    // Payload resmi sesuai HAR V2: POST /api/forum/reply -> HTTP 201 {"message":"Reply created"}
    final officialPayload = <String, dynamic>{
      'id_topic': effectiveTopicId,
      'id_post': effectiveParentId,
      'konten': content.trim(),
      'judul': cleanTitle,
    };

    if (encodedAttachments.isEmpty) {
      try {
        final officialRes = await post('/api/forum/reply', officialPayload);
        debugPrint(
          '[MentariWebFetcher] Official JSON POST /api/forum/reply -> HTTP ${officialRes.statusCode}',
        );
        if (officialRes.statusCode == 200 || officialRes.statusCode == 201) {
          return true;
        }
      } catch (err) {
        AppLogger.warn('MentariWebFetcher', err);
      }
    }

    // Fallback payload alternatif jika format endpoint berbeda pada versi tertentu
    final cleanPayload = <String, dynamic>{
      'id_trx_course_sub_section': subSectionId,
      'id_parent': effectiveParentId,
      'id_topic': effectiveTopicId,
      'id_post': effectiveParentId,
      'reply_level': effectiveReplyLevel,
      'post_type': 'REPLY',
      'judul': cleanTitle,
      'konten': encodedAttachments.isEmpty ? htmlContent : content.trim(),
      'files': const <dynamic>[],
    };

    final endpoints = <String>[
      '/api/forum/reply',
      if (resolvedTopicId.isNotEmpty) '/api/forum/reply/$resolvedTopicId',
      '/api/forum/post',
      if (resolvedTopicId.isNotEmpty) '/api/forum/post/$resolvedTopicId',
    ];

    // 2. Coba kirim via JSON POST melalui sesi WebView (khusus teks tanpa lampiran)
    if (encodedAttachments.isEmpty) {
      for (final endpoint in endpoints) {
        try {
          final res = await post(endpoint, cleanPayload);
          debugPrint(
            '[MentariWebFetcher] JSON POST $endpoint -> HTTP ${res.statusCode}',
          );
          if (res.statusCode == 200 || res.statusCode == 201) {
            return true;
          }
        } catch (err) {
          AppLogger.warn('MentariWebFetcher', err);
        }
      }
    }

    // 3. Coba kirim via Multipart FormData di dalam browser context (mendukung lampiran file)
    try {
      await _ensurePage();
      final webView = controller.value;
      if (webView != null) {
        final id =
            'form_${DateTime.now().microsecondsSinceEpoch}_${_sequence++}';
        final completer = Completer<Response<dynamic>>();
        _pending[id] = completer;

        final formPayload = encodedAttachments.isNotEmpty
            ? officialPayload
            : cleanPayload;

        await webView.runJavaScript('''
(async function(id, endpoints, payload, attachments, token) {
  function send(p) { window.$channelName.postMessage(JSON.stringify(p)); }
  function b64ToFile(att) {
    var bin = atob(att.b64);
    var len = bin.length;
    var arr = new Uint8Array(len);
    for (var j = 0; j < len; j++) arr[j] = bin.charCodeAt(j);
    return new File([arr], att.name, { type: att.mime || 'application/octet-stream' });
  }
  try {
    var stored = ${MentariScripts.extractStoredJwtJs};
    var auth = (stored && stored.length > 20) ? stored : token;
    var fieldKeys = attachments.length > 0
      ? (attachments.length === 1 ? ['files', 'files[]', 'file'] : ['files', 'files[]'])
      : ['files'];
    for (var i = 0; i < endpoints.length; i++) {
      for (var kIdx = 0; kIdx < fieldKeys.length; kIdx++) {
        var fd = new FormData();
        Object.keys(payload).forEach(function(k) {
          if (k !== 'files') fd.append(k, String(payload[k]));
        });
        for (var aIdx = 0; aIdx < attachments.length; aIdx++) {
          fd.append(fieldKeys[kIdx], b64ToFile(attachments[aIdx]));
        }
        var headers = { 'Accept': 'application/json, text/plain, */*' };
        if (auth && auth.length > 20) headers['Authorization'] = 'Bearer ' + auth;
        var res = await fetch(endpoints[i], {
          method: 'POST',
          headers: headers,
          credentials: 'include',
          body: fd
        });
        if (res.status === 200 || res.status === 201) {
          var txt = await res.text();
          send({ id: id, status: res.status, body: txt, token: auth || '' });
          return;
        }
      }
    }
    send({ id: id, status: 400, body: 'FORMDATA_FAILED', token: auth || '' });
  } catch (e) {
    send({ id: id, status: 400, body: String(e) });
  }
})(${jsonEncode(id)}, ${jsonEncode(endpoints)}, ${jsonEncode(formPayload)}, ${jsonEncode(encodedAttachments)}, ${jsonEncode(_effectiveToken ?? '')});
''');

        final formRes = await completer.future.timeout(
          const Duration(seconds: 15),
          onTimeout: () {
            _pending.remove(id);
            return Response(
              requestOptions: RequestOptions(path: '/api/forum/reply'),
              statusCode: 408,
            );
          },
        );
        if (formRes.statusCode == 200 || formRes.statusCode == 201) {
          return true;
        }
      }
    } catch (err) {
      AppLogger.warn('MentariWebFetcher', err);
    }

    // 4. Headless CKEditor 5 Auto-Fill & Submit memakai JavaScriptChannel (benar-benar menunggu async selesai + verifikasi respons jaringan 200/201)
    try {
      await _ensurePage();
      final webView = controller.value;
      if (webView != null) {
        final candidateUrls = <String>[
          if (courseCode != null &&
              courseCode.isNotEmpty &&
              resolvedTopicId.isNotEmpty)
            '${ApiConstants.mentariBaseUrl}/u-courses/$courseCode/forum/$subSectionId/topics/$resolvedTopicId',
          if (courseCode != null && courseCode.isNotEmpty)
            '${ApiConstants.mentariBaseUrl}/u-courses/$courseCode/forum/$subSectionId',
        ];

        for (final targetUrl in candidateUrls) {
          await webView.loadRequest(Uri.parse(targetUrl));
          // Tunggu halaman selesai dimuat & React terhidrasi
          await Future<void>.delayed(const Duration(milliseconds: 2500));

          final id =
              'ck_${DateTime.now().microsecondsSinceEpoch}_${_sequence++}';
          final completer = Completer<Response<dynamic>>();
          _pending[id] = completer;

          await webView.runJavaScript('''
(async function(id, htmlText, plainText, seedToken) {
  function send(status, body) {
    try {
      window.$channelName.postMessage(JSON.stringify({ id: id, status: status, body: String(body || '') }));
    } catch (e) {}
  }
  function sleep(ms) { return new Promise(function(r) { setTimeout(r, ms); }); }

  try {
    // Pastikan token sesi ada di localStorage sebelum interaksi
    if (seedToken && seedToken.length > 20) {
      try {
        var existing = ${MentariScripts.extractStoredJwtJs};
        if (!existing || existing.length <= 20) {
          localStorage.setItem('access', JSON.stringify([{ token: seedToken }]));
          localStorage.setItem('access_token', seedToken);
        }
      } catch (e) {}
    }

    // Pasang pemantau fetch & XHR untuk memastikan server Mentari benar-benar menerima POST/PUT balasan
    var networkConfirmed = false;
    var networkStatus = 0;
    var origFetch = window.fetch;
    if (origFetch && !window.__pamsForumFetchHooked) {
      window.__pamsForumFetchHooked = true;
      window.fetch = async function(input, init) {
        var res = await origFetch.apply(this, arguments);
        try {
          var url = typeof input === 'string' ? input : (input && input.url ? input.url : '');
          var method = (init && init.method ? init.method : 'GET').toUpperCase();
          if (method !== 'GET' && url.toLowerCase().indexOf('/api/forum') !== -1) {
            networkStatus = res.status;
            if (res.status >= 200 && res.status < 300) {
              networkConfirmed = true;
            }
          }
        } catch (e) {}
        return res;
      };
    }

    var origXhrOpen = XMLHttpRequest.prototype.open;
    var origXhrSend = XMLHttpRequest.prototype.send;
    if (origXhrOpen && !window.__pamsForumXhrHooked) {
      window.__pamsForumXhrHooked = true;
      XMLHttpRequest.prototype.open = function(m, u) {
        this.__pamsMethod = (m || 'GET').toUpperCase();
        this.__pamsUrl = String(u || '');
        return origXhrOpen.apply(this, arguments);
      };
      XMLHttpRequest.prototype.send = function() {
        this.addEventListener('load', function() {
          try {
            if (this.__pamsMethod !== 'GET' && this.__pamsUrl.toLowerCase().indexOf('/api/forum') !== -1) {
              networkStatus = this.status;
              if (this.status >= 200 && this.status < 300) {
                networkConfirmed = true;
              }
            }
          } catch (e) {}
        });
        return origXhrSend.apply(this, arguments);
      };
    }

    // 1. Jika masih di daftar topik (belum di /topics/), klik link topik pertama
    for (var tTry = 0; tTry < 12; tTry++) {
      if (location.pathname.indexOf('/topics/') !== -1) break;
      var topicLink = document.querySelector('a[href*="/topics/"]');
      if (topicLink) {
        topicLink.click();
        await sleep(1800);
        break;
      }
      await sleep(300);
    }

    // 2. Tunggu editor CKEditor 5 atau tombol Balas (.MuiButton-containedSuccess) muncul di DOM
    var ckEditable = null;
    var replyTriggerBtn = null;
    for (var w = 0; w < 24; w++) {
      ckEditable = document.querySelector(".ck-editor__editable[contenteditable='true'], [contenteditable='true']");
      if (ckEditable) break;
      replyTriggerBtn = document.querySelector('.MuiStack-root .MuiButton-root.MuiButton-containedSuccess, button.MuiButton-containedSuccess');
      if (!replyTriggerBtn) {
        var allBtns = document.querySelectorAll('button');
        for (var i = 0; i < allBtns.length; i++) {
          var bt = (allBtns[i].innerText || allBtns[i].textContent || '').trim().toLowerCase();
          if (bt === 'balas' || bt === 'tanggapi' || bt === 'reply' || bt.indexOf('balas') !== -1) {
            replyTriggerBtn = allBtns[i];
            break;
          }
        }
      }
      if (replyTriggerBtn) {
        replyTriggerBtn.click();
        await sleep(700);
        for (var ew = 0; ew < 15; ew++) {
          ckEditable = document.querySelector(".ck-editor__editable[contenteditable='true'], [contenteditable='true']");
          if (ckEditable) break;
          await sleep(250);
        }
        if (ckEditable) break;
      }
      await sleep(350);
    }

    // 3. Isi CKEditor 5 / textarea
    var filled = false;
    var editorRoot = null;
    if (ckEditable) {
      editorRoot = ckEditable.closest('form, .MuiDialog-root, .MuiModal-root, .MuiPaper-root, .MuiBox-root') || document;
      ckEditable.focus();
      var instance = ckEditable.ckeditorInstance;
      if (!instance && ckEditable.closest('.ck-editor')) {
        var edEl = ckEditable.closest('.ck-editor').querySelector('.ck-editor__editable');
        if (edEl && edEl.ckeditorInstance) instance = edEl.ckeditorInstance;
      }
      if (instance && typeof instance.setData === 'function') {
        instance.setData(htmlText);
        filled = true;
      } else {
        ckEditable.innerHTML = htmlText;
        ckEditable.dispatchEvent(new InputEvent('input', { bubbles: true, data: plainText }));
        ckEditable.dispatchEvent(new Event('change', { bubbles: true }));
        filled = true;
      }
    } else {
      var ta = document.querySelector('textarea:not([disabled]):not([readonly])');
      if (ta) {
        editorRoot = ta.closest('form, .MuiDialog-root, .MuiModal-root, .MuiPaper-root') || document;
        ta.focus();
        var setter = Object.getOwnPropertyDescriptor(window.HTMLTextAreaElement.prototype, 'value');
        if (setter && setter.set) setter.set.call(ta, plainText);
        else ta.value = plainText;
        ta.dispatchEvent(new Event('input', { bubbles: true }));
        ta.dispatchEvent(new Event('change', { bubbles: true }));
        filled = true;
      }
    }

    if (!filled) {
      send(404, 'NO_EDITOR');
      return;
    }

    // Beri jeda agar state React / form validator mengaktifkan tombol Kirim
    await sleep(700);

    // 4. Cari tombol Kirim / Simpan / Post / Submit (hindari tombol disabled & tombol trigger Balas sebelumnya)
    var searchContainers = [editorRoot, document];
    var submitBtn = null;
    for (var cIdx = 0; cIdx < searchContainers.length && !submitBtn; cIdx++) {
      var root = searchContainers[cIdx];
      if (!root) continue;
      var btns = root.querySelectorAll('button[type="submit"], button.MuiButton-containedPrimary, button.MuiButton-contained, button');
      for (var j = 0; j < btns.length; j++) {
        var b = btns[j];
        if (b === replyTriggerBtn || b.disabled) continue;
        var lbl = (b.innerText || b.textContent || '').trim().toLowerCase();
        if (lbl === 'kirim' || lbl.indexOf('kirim') !== -1 || lbl === 'simpan' || lbl.indexOf('simpan') !== -1 || lbl === 'submit' || lbl === 'post') {
          submitBtn = b;
          break;
        }
      }
    }

    if (!submitBtn) {
      send(404, 'NO_SUBMIT_BTN');
      return;
    }

    submitBtn.click();

    // 5. Tunggu konfirmasi jaringan 200/201 dari server Mentari (maks 8 detik)
    for (var s = 0; s < 32; s++) {
      await sleep(250);
      if (networkConfirmed) {
        send(200, 'NETWORK_CONFIRMED_' + networkStatus);
        return;
      }
    }

    // Cek apakah editor sudah tertutup/kosong (tanda submit sukses di SPA Mentari)
    var stillOpen = document.querySelector(".ck-editor__editable[contenteditable='true']");
    var editorEmpty = !stillOpen || (stillOpen.innerText || '').trim().length === 0;
    if (editorEmpty && (networkStatus === 0 || (networkStatus >= 200 && networkStatus < 300))) {
      send(200, 'EDITOR_CLEARED');
      return;
    }

    send(400, 'NOT_CONFIRMED_STATUS_' + networkStatus);
  } catch (err) {
    send(500, 'ERR:' + String(err));
  }
})(${jsonEncode(id)}, ${jsonEncode(htmlContent)}, ${jsonEncode(content.trim())}, ${jsonEncode(_effectiveToken ?? '')});
''');

          final ckRes = await completer.future.timeout(
            const Duration(seconds: 26),
            onTimeout: () {
              _pending.remove(id);
              return Response(
                requestOptions: RequestOptions(path: targetUrl),
                statusCode: 408,
                data: 'TIMEOUT',
              );
            },
          );
          debugPrint(
            '[MentariWebFetcher] CKEditor submit ($targetUrl) -> HTTP ${ckRes.statusCode} (${ckRes.data})',
          );
          if (ckRes.statusCode == 200 || ckRes.statusCode == 201) {
            return true;
          }
        }
      }
    } catch (e) {
      debugPrint('[MentariWebFetcher] CKEditor headless submit error: $e');
    }

    return false;
  }

  /// Muat daftar butir kuesioner asli dari API Mentari (`GET /api/kuesioner/{kode_course}/{kode_section}`)
  /// atau halaman kuesioner Mentari (`/u-courses/{kode_course}/kuesioner/{kode_section}`)
  Future<MentariQuestionnaireBundle?> fetchQuestionnaireDirectly(
    String subSectionId, {
    String? courseCode,
    String? kodeSection,
  }) async {
    final cleanCourse = courseCode?.trim() ?? '';
    final cleanSection = kodeSection?.trim() ?? '';
    if (subSectionId.isEmpty && (cleanCourse.isEmpty || cleanSection.isEmpty)) {
      return null;
    }

    final endpoints = <String>[
      if (cleanCourse.isNotEmpty && cleanSection.isNotEmpty)
        '/api/kuesioner/$cleanCourse/$cleanSection',
      if (subSectionId.isNotEmpty) '/api/kuesioner/$subSectionId',
      if (subSectionId.isNotEmpty) '/api/quesioner/$subSectionId',
    ];

    for (final endpoint in endpoints) {
      try {
        final res = await get(endpoint, null);
        if (res.statusCode == 200 && res.data != null) {
          final raw = res.data;
          List<dynamic>? list;
          bool done = false;
          if (raw is List) {
            list = raw;
          } else if (raw is Map) {
            done = raw['completion'] == true ||
                raw['is_done'] == true ||
                raw['status'] == 'FINISHED';
            if (raw['kuesioner'] is List) {
              list = raw['kuesioner'] as List;
            } else if (raw['data'] is List) {
              list = raw['data'] as List;
            } else if (raw['soal'] is List) {
              list = raw['soal'] as List;
            }
          }
          if (list != null && list.isNotEmpty) {
            final items = <MentariQuestionnaireItemModel>[];
            for (var i = 0; i < list.length; i++) {
              final e = list[i];
              if (e is Map<String, dynamic>) {
                items.add(MentariQuestionnaireItemModel.fromJson(e, index: i));
              }
            }
            if (items.isNotEmpty) {
              final allAnswered = items.every((it) => it.isAnswered);
              return MentariQuestionnaireBundle(
                items: items,
                isCompleted: done || allAnswered,
              );
            }
          }
        }
      } catch (err) {
        AppLogger.warn('MentariWebFetcher', err);
      }
    }

    // Fallback: baca butir pertanyaan asli dari halaman kuesioner Mentari
    final sectionRouteSegment =
        cleanSection.isNotEmpty ? cleanSection : subSectionId;
    if (cleanCourse.isNotEmpty && sectionRouteSegment.isNotEmpty) {
      try {
        await _ensurePage();
        final webView = controller.value;
        if (webView != null) {
          final targetUrl =
              '${ApiConstants.mentariBaseUrl}/u-courses/$cleanCourse/kuesioner/$sectionRouteSegment';
          await webView.loadRequest(Uri.parse(targetUrl));
          await Future<void>.delayed(const Duration(milliseconds: 2200));

          final id =
              'qload_${DateTime.now().microsecondsSinceEpoch}_${_sequence++}';
          final completer = Completer<Response<dynamic>>();
          _pending[id] = completer;

          await webView.runJavaScript('''
(async function(id) {
  function send(status, body) {
    try { window.$channelName.postMessage(JSON.stringify({ id: id, status: status, body: body })); } catch (e) {}
  }
  function sleep(ms) { return new Promise(function(r) { setTimeout(r, ms); }); }
  try {
    var items = [];
    for (var w = 0; w < 14; w++) {
      var rows = document.querySelectorAll('table tbody tr, .MuiFormControl-root');
      if (rows.length > 0) {
        rows.forEach(function(row, idx) {
          var hasRadio = !!row.querySelector('input[type="radio"]');
          if (!hasRadio) return;
          var textEl = row.querySelector('td:nth-child(2), td:first-child, legend, .MuiFormLabel-root, p');
          var txt = (textEl ? textEl.innerText : row.innerText || '').trim().replace(/\\s+/g, ' ');
          if (txt.length >= 6) {
            var firstRadio = row.querySelector('input[type="radio"]');
            items.push({
              id: (firstRadio && firstRadio.name) ? firstRadio.name : ('q_' + (items.length + 1)),
              nomor: items.length + 1,
              pertanyaan: txt
            });
          }
        });
        if (items.length > 0) break;
      }
      await sleep(300);
    }
    send(200, JSON.stringify({ data: items }));
  } catch (e) {
    send(500, JSON.stringify({ data: [] }));
  }
})(${jsonEncode(id)});
''');

          final res = await completer.future.timeout(
            const Duration(seconds: 12),
            onTimeout: () {
              _pending.remove(id);
              return Response(
                requestOptions: RequestOptions(path: targetUrl),
                statusCode: 408,
              );
            },
          );
          if (res.statusCode == 200 && res.data is Map && res.data['data'] is List) {
            final rawList = res.data['data'] as List;
            final items = <MentariQuestionnaireItemModel>[];
            for (var i = 0; i < rawList.length; i++) {
              final e = rawList[i];
              if (e is Map<String, dynamic>) {
                items.add(MentariQuestionnaireItemModel.fromJson(e, index: i));
              }
            }
            if (items.isNotEmpty) {
              return MentariQuestionnaireBundle(items: items);
            }
          }
        }
      } catch (err) {
        AppLogger.warn('MentariWebFetcher', err);
      }
    }

    return null;
  }

  /// Submit kuesioner pertemuan via endpoint resmi Mentari (`POST /api/kuesioner/submit`)
  /// + fallback Headless SPA Auto-Click dengan konfirmasi jaringan 200/201
  Future<bool> submitQuestionnaireDirectly({
    required String subSectionId,
    String? courseCode,
    String? kodeSection,
    required Map<String, String> answers,
    String feedbackNote = '',
  }) async {
    final cleanCourse = courseCode?.trim() ?? '';
    final cleanSection = kodeSection?.trim() ?? '';
    if (subSectionId.isEmpty && (cleanCourse.isEmpty || cleanSection.isEmpty)) {
      return false;
    }

    // 1. Jalur resmi HAR V2: POST /api/kuesioner/submit -> HTTP 201 {"message":"Kuesioner berhasil disubmit"}
    if (cleanCourse.isNotEmpty && cleanSection.isNotEmpty) {
      final officialPayload = <String, dynamic>{
        'kode_section': cleanSection,
        'kode_course': cleanCourse,
        'kuesioner': answers.entries
            .map((e) => {
                  'id_kuesioner': e.key,
                  'jawaban': int.tryParse(e.value) ?? 1,
                })
            .toList(),
      };
      try {
        final officialRes = await post('/api/kuesioner/submit', officialPayload);
        debugPrint(
          '[MentariWebFetcher] Official POST /api/kuesioner/submit -> HTTP ${officialRes.statusCode}',
        );
        if (officialRes.statusCode == 200 || officialRes.statusCode == 201) {
          return true;
        }
      } catch (err) {
        AppLogger.warn('MentariWebFetcher', err);
      }
    }

    // 2. Fallback: Headless SPA Automation via JavaScriptChannel dengan konfirmasi respons jaringan 200/201
    final sectionRouteSegment =
        cleanSection.isNotEmpty ? cleanSection : subSectionId;
    try {
      await _ensurePage();
      final webView = controller.value;
      if (webView != null &&
          cleanCourse.isNotEmpty &&
          sectionRouteSegment.isNotEmpty) {
        final targetUrl =
            '${ApiConstants.mentariBaseUrl}/u-courses/$cleanCourse/kuesioner/$sectionRouteSegment';
        await webView.loadRequest(Uri.parse(targetUrl));
        await Future<void>.delayed(const Duration(milliseconds: 2200));

        final id =
            'qsub_${DateTime.now().microsecondsSinceEpoch}_${_sequence++}';
        final completer = Completer<Response<dynamic>>();
        _pending[id] = completer;

        await webView.runJavaScript('''
(async function(id) {
  function send(status, body) {
    try { window.$channelName.postMessage(JSON.stringify({ id: id, status: status, body: String(body || '') })); } catch (e) {}
  }
  function sleep(ms) { return new Promise(function(r) { setTimeout(r, ms); }); }
  try {
    var netOk = false;
    var origFetch = window.fetch;
    if (origFetch && !window.__pamsQuestFetchHooked) {
      window.__pamsQuestFetchHooked = true;
      window.fetch = async function(input, init) {
        var res = await origFetch.apply(this, arguments);
        try {
          var m = (init && init.method ? init.method : 'GET').toUpperCase();
          if (m !== 'GET' && res.status >= 200 && res.status < 300) netOk = true;
        } catch (e) {}
        return res;
      };
    }

    var count = 0;
    for (var w = 0; w < 14; w++) {
      var radios = document.querySelectorAll('input[type="radio"]');
      if (radios.length > 0) {
        var groups = {};
        for (var i = 0; i < radios.length; i++) {
          var r = radios[i];
          var name = r.name || ('g_' + i);
          if (r.value === '1' || !groups[name]) groups[name] = r;
        }
        Object.keys(groups).forEach(function(k) {
          var el = groups[k];
          el.checked = true;
          el.click();
          el.dispatchEvent(new Event('change', { bubbles: true }));
          count++;
        });
        break;
      }
      await sleep(300);
    }

    if (count === 0) {
      send(404, 'NO_RADIOS');
      return;
    }

    await sleep(500);
    var buttons = document.querySelectorAll('button');
    var clicked = false;
    for (var j = 0; j < buttons.length; j++) {
      var b = buttons[j];
      if (b.disabled) continue;
      var txt = (b.innerText || b.textContent || '').toLowerCase();
      if (txt.indexOf('submit') !== -1 || txt.indexOf('kirim') !== -1 || txt.indexOf('simpan') !== -1) {
        b.click();
        clicked = true;
        break;
      }
    }
    if (!clicked) {
      send(404, 'NO_SUBMIT_BTN');
      return;
    }

    for (var s = 0; s < 24; s++) {
      await sleep(250);
      if (netOk) {
        send(200, 'CONFIRMED_' + count);
        return;
      }
    }
    send(400, 'NOT_CONFIRMED');
  } catch (e) {
    send(500, 'ERR:' + e);
  }
})(${jsonEncode(id)});
''');

        final res = await completer.future.timeout(
          const Duration(seconds: 20),
          onTimeout: () {
            _pending.remove(id);
            return Response(
              requestOptions: RequestOptions(path: targetUrl),
              statusCode: 408,
            );
          },
        );
        if (res.statusCode == 200 || res.statusCode == 201) {
          return true;
        }
      }
    } catch (e) {
      debugPrint('[MentariWebFetcher] SPA questionnaire submit error: $e');
    }
    return false;
  }

  /// Submit penugasan terstruktur ke Mentari LMS
  Future<bool> submitAssignmentDirectly({
    required String subSectionId,
    String? title,
    required String content,
    List<String> fileIds = const [],
    String? fileLink,
    String? fileName,
    String? existingSubmissionId,
  }) async {
    if (subSectionId.isEmpty) return false;
    final cleanTitle =
        (title != null && title.trim().isNotEmpty) ? title.trim() : 'Hasil Jawaban Tugas';

    // Jalur utama resmi: POST / PATCH /api/assigment
    final officialPayload = <String, dynamic>{
      if (existingSubmissionId != null && existingSubmissionId.trim().isNotEmpty)
        'id': existingSubmissionId.trim(),
      'id_trx_course_sub_section': subSectionId,
      'judul': cleanTitle,
      'konten': content.trim(),
      'files': fileIds,
      if (fileLink != null && fileLink.trim().isNotEmpty)
        'link': fileLink.trim(),
    };

    final preferPatch =
        existingSubmissionId != null && existingSubmissionId.trim().isNotEmpty;
    try {
      final firstRes = preferPatch
          ? await patch('/api/assigment', officialPayload)
          : await post('/api/assigment', officialPayload);
      if (firstRes.statusCode == 200 || firstRes.statusCode == 201) {
        return true;
      }
      final secondRes = preferPatch
          ? await post('/api/assigment', officialPayload)
          : await patch('/api/assigment', officialPayload);
      if (secondRes.statusCode == 200 || secondRes.statusCode == 201) {
        return true;
      }
    } catch (err) {
      AppLogger.warn('MentariWebFetcher', err);
      if (!preferPatch) {
        try {
          final patchRes = await patch('/api/assigment', officialPayload);
          if (patchRes.statusCode == 200 || patchRes.statusCode == 201) {
            return true;
          }
        } catch (patchErr) {
          AppLogger.warn('MentariWebFetcher', patchErr);
        }
      }
    }

    final legacyPayload = <String, dynamic>{
      'id_trx_course_sub_section': subSectionId,
      'id_sub_section': subSectionId,
      'judul': cleanTitle,
      'konten': content.trim(),
      'jawaban': content.trim(),
      if (fileIds.isNotEmpty) 'files': fileIds,
      if (fileLink != null && fileLink.trim().isNotEmpty)
        'link': fileLink.trim(),
      if (fileName != null && fileName.trim().isNotEmpty)
        'file_name': fileName.trim(),
    };

    for (final endpoint in [
      '/api/assignment',
      '/api/assignment/$subSectionId',
      '/api/tugas',
    ]) {
      try {
        final postRes = await post(endpoint, legacyPayload);
        if (postRes.statusCode == 200 || postRes.statusCode == 201) {
          return true;
        }
      } catch (err) {
        AppLogger.warn('MentariWebFetcher', err);
      }
    }
    return false;
  }

  void reset() {
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.completeError(const MentariAuthException('Sesi Mentari direset.'));
      }
    }
    _pending.clear();
    _pageReady = null;
    controller.value = null;
  }
}
