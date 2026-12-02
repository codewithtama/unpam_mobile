import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/portal_token_utils.dart';
import '../domain/models/student_biodata_model.dart';

enum PortalSessionStatus { unknown, active, refreshing, expired }

enum RefreshOutcome { refreshed, loginRequired, failed }

typedef SessionRefresher = Future<RefreshOutcome> Function();

typedef PortalFetcher = Future<Response<dynamic>> Function(
  String path,
  Map<String, dynamic>? query,
  String? token,
);

typedef PortalBytesFetcher = Future<Response<List<int>>> Function(
  String path,
  Map<String, dynamic>? query,
  String? token,
);

class SessionExpiredException implements Exception {
  final String message;

  const SessionExpiredException([
    this.message =
        'Sesi Satu UNPAM & My UNPAM telah berakhir. Silakan hubungkan ulang akun Anda.',
  ]);

  @override
  String toString() => message;
}

class PortalRequestException implements Exception {
  final String message;

  const PortalRequestException(this.message);

  @override
  String toString() => message;
}

class MyUnpamSession extends ChangeNotifier {
  static const Duration failedRefreshCooldown = Duration(minutes: 5);

  final StorageService _storage;
  final Dio _dio;
  SessionRefresher? refresher;
  PortalFetcher? fetcher;
  PortalBytesFetcher? bytesFetcher;
  Completer<RefreshOutcome>? _pendingRefresh;
  DateTime? _lastFailedRefreshAt;
  PortalSessionStatus _status = PortalSessionStatus.unknown;
  (String, String)? _credentials;
  bool _lastBytesBlockedByCloudflare = false;
  bool _lastRefreshBlockedByCloudflare = false;
  final List<VoidCallback> _signOutListeners = [];

  bool get lastBytesBlockedByCloudflare => _lastBytesBlockedByCloudflare;
  bool get lastRefreshBlockedByCloudflare => _lastRefreshBlockedByCloudflare;

  void markRefresherBlockedByCloudflare(bool blocked) {
    _lastRefreshBlockedByCloudflare = blocked;
  }

  MyUnpamSession(this._storage, {Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: ApiConstants.myUnpamBaseUrl,
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 25),
                validateStatus: (status) => status != null && status < 500,
                headers: {
                  'Accept': 'application/json, text/plain, */*',
                  'Accept-Language': 'id-ID,id;q=0.9,en-US;q=0.8,en;q=0.7',
                  'User-Agent': _storage.getRuntimeUserAgent() ??
                      ApiConstants.webViewUserAgent,
                },
              ),
            );

  StorageService get storage => _storage;
  PortalSessionStatus get status => _status;

  /// Token otorisasi khusus `my.unpam.ac.id` (RS256). Tidak pernah dicampur
  /// dengan token HS256 Mentari maupun Satu UNPAM.
  String? get myUnpamAuthToken {
    final token = _storage.getMyUnpamToken();
    if (token == null || !PortalTokenUtils.isValidMyUnpamToken(token)) {
      return null;
    }
    return token;
  }

  /// Hanya digunakan untuk membaca klaim identitas tampilan profil sementara (`buildFallbackBiodataFromJwt`),
  /// tidak pernah dipakai sebagai header `Authorization` ke server My UNPAM.
  String? get activeSsoToken =>
      myUnpamAuthToken ??
      _storage.getSatuUnpamToken() ??
      _storage.getMentariToken();

  bool get hasToken =>
      myUnpamAuthToken != null ||
      _storage.getSatuUnpamToken() != null ||
      _storage.hasMentariToken;

  bool get needsLogin => _status == PortalSessionStatus.expired;

  bool get _hasAnySavedPortalSession =>
      myUnpamAuthToken != null ||
      _storage.getSatuUnpamToken() != null ||
      _storage.getSatuUnpamSsoTicket() != null ||
      _storage.getSatuUnpamCookies() != null ||
      _storage.getMyUnpamCookies() != null;

  bool get isRefreshing => _status == PortalSessionStatus.refreshing;

  void _setStatus(PortalSessionStatus next) {
    if (_status == next) return;
    _status = next;
    notifyListeners();
  }

  Map<String, dynamic> _buildCommonHeaders({
    String? token,
    String? cookies,
    String accept = 'application/json, text/plain, */*',
  }) {
    final headers = <String, dynamic>{
      'Accept': accept,
      'Referer': 'https://my.unpam.ac.id/',
    };
    final runtimeUa = _storage.getRuntimeUserAgent();
    if (runtimeUa != null && runtimeUa.isNotEmpty) {
      headers['User-Agent'] = runtimeUa;
    }
    if (token != null && token.trim().isNotEmpty) {
      final clean = PortalTokenUtils.cleanToken(token);
      if (clean.isNotEmpty) {
        headers['Authorization'] = 'Bearer $clean';
      }
    }
    if (cookies != null && cookies.trim().isNotEmpty) {
      headers['Cookie'] = cookies.trim();
    }
    return headers;
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    final stored = myUnpamAuthToken;
    if (stored == null ||
        !PortalTokenUtils.isTokenFresh(
          stored,
          leeway: const Duration(seconds: 30),
        )) {
      if (stored == null && !_hasAnySavedPortalSession) {
        _setStatus(PortalSessionStatus.expired);
        throw const SessionExpiredException(
          'Akun Satu UNPAM belum terhubung. Silakan hubungkan akun Anda.',
        );
      }
      final outcome = await refreshSession();
      if (outcome != RefreshOutcome.refreshed) throw _exceptionFor(outcome);
    }

    var response = await _send(path, query);
    if (_isAuthFailure(response)) {
      final sawCloudflare = _isCloudflareResponse(response);
      final outcome = await refreshSession();
      if (outcome != RefreshOutcome.refreshed) {
        if (outcome == RefreshOutcome.failed &&
            (sawCloudflare || _lastRefreshBlockedByCloudflare)) {
          _lastRefreshBlockedByCloudflare = true;
          throw const CloudflareChallengeException(
            targetUrl: ApiConstants.myUnpamBaseUrl,
            message:
                'My UNPAM meminta verifikasi keamanan Cloudflare. Ketuk "Verifikasi Cloudflare" untuk melanjutkan.',
          );
        }
        throw _exceptionFor(outcome);
      }
      response = await _send(path, query);
      if (_isCloudflareResponse(response)) {
        _lastRefreshBlockedByCloudflare = true;
        throw const CloudflareChallengeException(
          targetUrl: ApiConstants.myUnpamBaseUrl,
          message:
              'My UNPAM meminta verifikasi keamanan Cloudflare. Ketuk "Verifikasi Cloudflare" untuk melanjutkan.',
        );
      }
      if (_isAuthFailure(response)) {
        _setStatus(PortalSessionStatus.expired);
        throw const SessionExpiredException();
      }
    }

    if (response.statusCode == 200 && response.data != null) {
      _setStatus(PortalSessionStatus.active);
      return _decode(response.data);
    }
    throw PortalRequestException(_errorMessage(response));
  }

  bool _looksLikeHtmlBytes(List<int> bytes) {
    if (bytes.isEmpty) return true;
    final sampleLen = bytes.length < 160 ? bytes.length : 160;
    final head = utf8.decode(bytes.sublist(0, sampleLen), allowMalformed: true).trimLeft().toLowerCase();
    return head.startsWith('<!doctype html') ||
        head.startsWith('<html') ||
        head.contains('challenges.cloudflare.com') ||
        head.contains('<title>just a moment');
  }

  /// Mengambil response biner (seperti foto profil `/api/biodata/mahasiswa/foto`
  /// dan unduhan PDF) melalui jalur autentikasi & Cloudflare-safe yang sama dengan `get()`.
  /// Jika Dio langsung tertahan Cloudflare (403/HTML) atau 401, otomatis jatuh ke `bytesFetcher` (WebView).
  Future<Uint8List?> getBytes(String path, {Map<String, dynamic>? query}) async {
    final stored = myUnpamAuthToken;
    if (stored == null ||
        !PortalTokenUtils.isTokenFresh(
          stored,
          leeway: const Duration(seconds: 30),
        )) {
      if (stored == null && !_hasAnySavedPortalSession) {
        return null;
      }
      final outcome = await refreshSession();
      if (outcome != RefreshOutcome.refreshed && myUnpamAuthToken == null) {
        return null;
      }
    }

    var bytes = await _tryFetchBytesOnce(path, query);
    if (bytes != null) return bytes;

    final outcome = await refreshSession();
    if (outcome == RefreshOutcome.refreshed) {
      bytes = await _tryFetchBytesOnce(path, query);
      if (bytes != null) return bytes;
    }
    return null;
  }

  Future<Uint8List?> _tryFetchBytesOnce(
    String path,
    Map<String, dynamic>? query,
  ) async {
    var blockedByCloudflare = false;

    // 1. Jalur cepat: direct Dio
    final direct = await _sendBytes(path, query);
    final directData = direct?.data;
    if (direct != null &&
        direct.statusCode == 200 &&
        directData != null &&
        directData.isNotEmpty &&
        !_looksLikeHtmlBytes(directData)) {
      _lastBytesBlockedByCloudflare = false;
      _setStatus(PortalSessionStatus.active);
      return Uint8List.fromList(directData);
    }
    if (direct != null &&
        (direct.statusCode == 403 ||
            (directData != null && _looksLikeHtmlBytes(directData)))) {
      blockedByCloudflare = true;
    }

    // 2. Jalur cadangan: WebView binary fetch (lolos Cloudflare & cookie browser)
    final webBytesFetch = bytesFetcher;
    if (webBytesFetch != null) {
      try {
        final webRes = await webBytesFetch(path, query, myUnpamAuthToken);
        final webData = webRes.data;
        if (webRes.statusCode == 200 &&
            webData != null &&
            webData.isNotEmpty &&
            !_looksLikeHtmlBytes(webData)) {
          _lastBytesBlockedByCloudflare = false;
          _setStatus(PortalSessionStatus.active);
          return Uint8List.fromList(webData);
        }
        if (webRes.statusCode == 403 ||
            (webData != null && _looksLikeHtmlBytes(webData))) {
          blockedByCloudflare = true;
        }
      } catch (e) {
        debugPrint('[MyUnpamSession] bytesFetcher fallback error ($path): $e');
      }
    }
    _lastBytesBlockedByCloudflare = blockedByCloudflare;
    return null;
  }

  Future<Response<List<int>>?> _sendBytes(
    String path,
    Map<String, dynamic>? query,
  ) async {
    final token = myUnpamAuthToken;
    final cookies = _storage.getMyUnpamCookies() ??
        await _readWebViewCookies(ApiConstants.myUnpamBaseUrl);

    final headers = _buildCommonHeaders(
      token: token,
      cookies: cookies,
      accept: 'application/json, text/plain, */*',
    );

    try {
      return await _dio.get<List<int>>(
        path,
        queryParameters: query,
        options: Options(
          headers: headers,
          responseType: ResponseType.bytes,
        ),
      );
    } catch (e) {
      debugPrint('[MyUnpamSession] _sendBytes error ($path): $e');
      return null;
    }
  }

  /// Mengirim `POST multipart/form-data` (mis. `/api/penugasan-proyek`)
  /// melalui jalur autentikasi & Cloudflare-safe yang sama dengan `get()`.
  Future<dynamic> postMultipart(
    String path, {
    required Future<FormData> Function() buildFormData,
  }) async {
    final stored = myUnpamAuthToken;
    if (stored == null ||
        !PortalTokenUtils.isTokenFresh(
          stored,
          leeway: const Duration(seconds: 30),
        )) {
      if (stored == null && !_hasAnySavedPortalSession) {
        _setStatus(PortalSessionStatus.expired);
        throw const SessionExpiredException(
          'Akun Satu UNPAM belum terhubung. Silakan hubungkan akun Anda.',
        );
      }
      final outcome = await refreshSession();
      if (outcome != RefreshOutcome.refreshed && myUnpamAuthToken == null) {
        throw _exceptionFor(outcome);
      }
    }

    var response = await _sendMultipart(path, await buildFormData());
    if (_isAuthFailure(response)) {
      final outcome = await refreshSession();
      if (outcome != RefreshOutcome.refreshed) throw _exceptionFor(outcome);
      response = await _sendMultipart(path, await buildFormData());
      if (_isAuthFailure(response)) {
        _setStatus(PortalSessionStatus.expired);
        throw const SessionExpiredException();
      }
    }

    if (response.statusCode != null &&
        response.statusCode! >= 200 &&
        response.statusCode! < 300) {
      _setStatus(PortalSessionStatus.active);
      return _decode(response.data);
    }
    throw PortalRequestException(_errorMessage(response));
  }

  Future<Response<dynamic>> _sendMultipart(
    String path,
    FormData formData,
  ) async {
    final token = myUnpamAuthToken;
    final cookies = _storage.getMyUnpamCookies() ??
        await _readWebViewCookies(ApiConstants.myUnpamBaseUrl);

    final headers = _buildCommonHeaders(token: token, cookies: cookies);

    try {
      return await _dio.post<dynamic>(
        path,
        data: formData,
        options: Options(headers: headers),
      );
    } on DioException catch (e) {
      throw PortalRequestException(_networkMessage(e));
    }
  }

  Future<bool> validate() async {
    try {
      final response = await _send('/api/biodata/mahasiswa', null);
      final ok = response.statusCode == 200 && !_isAuthFailure(response);
      if (ok) _setStatus(PortalSessionStatus.active);
      return ok;
    } catch (e) {
      debugPrint('[MyUnpamSession] validate failed: $e');
      return false;
    }
  }

  Future<RefreshOutcome> refreshSession({bool force = false}) {
    final pending = _pendingRefresh;
    if (pending != null) return pending.future;

    if (!force &&
        _lastFailedRefreshAt != null &&
        DateTime.now().difference(_lastFailedRefreshAt!) <
            failedRefreshCooldown) {
      return Future.value(RefreshOutcome.failed);
    }

    final completer = Completer<RefreshOutcome>();
    _pendingRefresh = completer;
    _setStatus(PortalSessionStatus.refreshing);

    () async {
      var outcome = RefreshOutcome.loginRequired;
      try {
        final run = refresher;
        if (run != null) outcome = await run();
      } catch (e) {
        debugPrint('[MyUnpamSession] refresh error: $e');
        outcome = RefreshOutcome.failed;
      }
      if (outcome == RefreshOutcome.refreshed) {
        _lastFailedRefreshAt = null;
      } else if (outcome == RefreshOutcome.failed) {
        _lastFailedRefreshAt = DateTime.now();
      } else if (outcome == RefreshOutcome.loginRequired) {
        _lastFailedRefreshAt = null;
        // Hanya hapus sesi Satu UNPAM & My UNPAM jika server Satu UNPAM benar-benar meminta login ulang.
        // Sesi 90 hari Mentari tidak pernah dihapus di sini.
        await _storage.clearPortalSessions();
      }
      _setStatus(switch (outcome) {
        RefreshOutcome.refreshed => PortalSessionStatus.active,
        RefreshOutcome.loginRequired => PortalSessionStatus.expired,
        RefreshOutcome.failed => myUnpamAuthToken != null ||
                _storage.getSatuUnpamToken() != null
            ? PortalSessionStatus.unknown
            : PortalSessionStatus.expired,
      });
      _pendingRefresh = null;
      completer.complete(outcome);
    }();

    return completer.future;
  }

  /// Menyimpan token secara terisolasi sesuai domain asal tanpa kontaminasi silang.
  Future<String?> captureToken(String channelMessage) async {
    try {
      final payload = jsonDecode(channelMessage) as Map<String, dynamic>;
      final host = (payload['host'] ?? '').toString().toLowerCase();
      final token = PortalTokenUtils.cleanToken(payload['token']?.toString());
      if (token.length < 20 ||
          PortalTokenUtils.isPlaceholderOrInvalid(token) ||
          !isTokenFresh(token)) {
        return null;
      }

      if (host.contains('my.unpam.ac.id')) {
        if (!PortalTokenUtils.isValidMyUnpamToken(token)) return null;
        _lastFailedRefreshAt = null;
        if (_storage.getMyUnpamToken() != token) {
          await _storage.saveMyUnpamToken(token);
        }
        return host;
      }

      if (host.contains('satu.unpam.ac.id') ||
          host.contains('satu.sasmitagroup.org')) {
        if (!PortalTokenUtils.isValidSatuUnpamToken(token)) return null;
        if (_storage.getSatuUnpamToken() != token) {
          await _storage.saveSatuUnpamToken(token);
        }
        return host;
      }

      if (host.contains('mentari.unpam.ac.id')) {
        if (!PortalTokenUtils.isValidMentariToken(token)) return null;
        if (_storage.getMentariToken() != token) {
          await _storage.saveMentariToken(token);
        }
        return host;
      }

      return null;
    } catch (e) {
      debugPrint('[MyUnpamSession] captureToken parse error: $e');
      return null;
    }
  }

  Future<void> syncCookies() async {
    final myCookies = await _readWebViewCookies(ApiConstants.myUnpamBaseUrl);
    if (myCookies != null) await _storage.saveMyUnpamCookies(myCookies);
    final satuCookies = await _readWebViewCookies(ApiConstants.satuUnpamBaseUrl);
    if (satuCookies != null) await _storage.saveSatuUnpamCookies(satuCookies);
    final mentariCookies =
        await _readWebViewCookies(ApiConstants.mentariBaseUrl);
    if (mentariCookies != null) {
      await _storage.saveMentariCookies(mentariCookies);
      await _storage.saveCookies(mentariCookies);
    }
  }

  void markConnected() {
    _lastFailedRefreshAt = null;
    _lastRefreshBlockedByCloudflare = false;
    _lastBytesBlockedByCloudflare = false;
    _setStatus(PortalSessionStatus.active);
  }

  (String, String)? get rememberedCredentials => _credentials;

  void rememberCredentials(String nim, String password) {
    if (nim.trim().isEmpty || password.isEmpty) return;
    _credentials = (nim.trim(), password);
  }

  static Map<String, dynamic>? decodeJwtPayload(String? token) =>
      PortalTokenUtils.decodePayload(token);

  static String resolveProdiName(String? idProdi) {
    return switch (idProdi?.trim()) {
      '57201' => 'Sistem Informasi',
      '55201' => 'Teknik Informatika',
      '61201' => 'Manajemen',
      '62201' => 'Akuntansi',
      '74201' => 'Ilmu Hukum',
      '20201' => 'Teknik Elektro',
      '21201' => 'Teknik Mesin',
      '26201' => 'Teknik Industri',
      _ => 'Program Studi',
    };
  }

  /// Membangun fallback `StudentBiodata` langsung dari klaim JWT yang tersedia
  /// (mendukung klaim RS256 My UNPAM `id_user`/`nama_user` maupun HS256 Mentari/Satu `username`/`fullname`).
  StudentBiodata? buildFallbackBiodataFromJwt() {
    String nim = '';
    String fullName = '';
    String prodiCode = '';

    for (final candidate in [
      myUnpamAuthToken,
      _storage.getSatuUnpamToken(),
      _storage.getMentariToken(),
    ]) {
      final payload = decodeJwtPayload(candidate);
      if (payload == null) continue;

      if (nim.isEmpty) {
        nim = (payload['id_user'] ?? payload['username'] ?? payload['nim'] ?? '')
            .toString()
            .trim();
      }
      if (fullName.isEmpty) {
        fullName = (payload['nama_user'] ??
                payload['fullname'] ??
                payload['nama_mahasiswa'] ??
                payload['name'] ??
                '')
            .toString()
            .trim();
      }
      if (prodiCode.isEmpty) {
        final rawProdi = payload['prodi'];
        if (rawProdi is List && rawProdi.isNotEmpty) {
          prodiCode = rawProdi.first.toString().trim();
        } else if (rawProdi is String && rawProdi.trim().isNotEmpty) {
          prodiCode = rawProdi.trim();
        }
      }
    }

    if (nim.isEmpty && fullName.isEmpty) return null;

    return StudentBiodata(
      nim: nim,
      namaMahasiswa: fullName.isNotEmpty ? fullName : 'MAHASISWA UNPAM',
      statusMahasiswa: StudentStatus(
        idStatusMahasiswa: 'A',
        namaStatusMahasiswa: 'Aktif',
      ),
      programStudi: prodiCode.isNotEmpty
          ? StudentProgramStudi(
              idProdi: prodiCode,
              namaProdi: resolveProdiName(prodiCode),
              jenjangPendidikan: StudentJenjangPendidikan(
                idJenjangPendidikan: 'S1',
                namaJenjangPendidikan: 'Sarjana',
                singkatanJenjangPendidikan: 'S1',
              ),
            )
          : null,
    );
  }

  static bool isTokenFresh(String token, {DateTime? now}) {
    final cleaned = token.trim();
    if (cleaned.isEmpty) return false;
    final payload = PortalTokenUtils.decodePayload(cleaned);
    if (payload == null) return true;
    final exp = payload['exp'];
    if (exp is! num) return true;
    final expiry = DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000);
    return expiry.isAfter(now ?? DateTime.now());
  }

  void addSignOutListener(VoidCallback listener) =>
      _signOutListeners.add(listener);

  Future<void> signOut() async {
    _credentials = null;
    _lastFailedRefreshAt = null;
    await _storage.clearPortalSessions();
    await _storage.clearPortalCache();
    try {
      await WebViewCookieManager().clearCookies();
    } catch (e) {
      debugPrint('[MyUnpamSession] clearCookies warning: $e');
    }
    for (final listener in List.of(_signOutListeners)) {
      listener();
    }
    _setStatus(PortalSessionStatus.expired);
  }

  Future<Response<dynamic>> _send(
    String path,
    Map<String, dynamic>? query,
  ) async {
    final token = myUnpamAuthToken;
    final webFetch = fetcher;

    // 1. Jalur cepat: kirim langsung via Dio jika token My UNPAM tersedia (~150-300ms).
    if (token != null && token.isNotEmpty) {
      final headers = _buildCommonHeaders(
        token: token,
        cookies: _storage.getMyUnpamCookies(),
      );
      try {
        final directRes = await _dio.get<dynamic>(
          path,
          queryParameters: query,
          options: Options(headers: headers),
        );
        if (directRes.statusCode == 200 && !_isAuthFailure(directRes)) {
          return directRes;
        }
        if (webFetch == null ||
            (directRes.statusCode != 403 &&
                directRes.statusCode != 401 &&
                !_isAuthFailure(directRes))) {
          return directRes;
        }
        debugPrint(
          '[MyUnpamSession] Direct Dio returned HTTP ${directRes.statusCode} for $path, trying WebFetcher fallback',
        );
      } on DioException catch (e) {
        if (webFetch == null) {
          throw PortalRequestException(_networkMessage(e));
        }
        debugPrint(
          '[MyUnpamSession] Direct Dio failed ($path), trying WebFetcher fallback: $e',
        );
      }
    }

    // 2. Jalur cadangan: WebFetcher (sesi browser My UNPAM) bila Cloudflare/cookie diperlukan.
    if (webFetch != null) {
      try {
        final webRes = await webFetch(path, query, token);
        if (!_isWebFetchWrongHost(webRes)) {
          return webRes;
        }
        debugPrint(
          '[MyUnpamSession] web fetch hit wrong host/404 for $path, falling back to direct Dio',
        );
      } on PortalRequestException catch (e) {
        debugPrint('[MyUnpamSession] web fetch failed, falling back to Dio: $e');
      }
    }

    final fallbackCookies =
        await _readWebViewCookies(ApiConstants.myUnpamBaseUrl) ??
            _storage.getMyUnpamCookies();
    final headers = _buildCommonHeaders(
      token: myUnpamAuthToken ?? token,
      cookies: fallbackCookies,
    );

    try {
      return await _dio.get<dynamic>(
        path,
        queryParameters: query,
        options: Options(headers: headers),
      );
    } on DioException catch (e) {
      throw PortalRequestException(_networkMessage(e));
    }
  }

  Future<String?> _readWebViewCookies(String baseUrl) async {
    try {
      final cookies =
          await WebViewCookieManager().getCookies(domain: Uri.parse(baseUrl));
      if (cookies.isEmpty) return null;
      return cookies.map((c) => '${c.name}=${c.value}').join('; ');
    } catch (_) {
      return null;
    }
  }

  bool _isCloudflareResponse(Response<dynamic> response) {
    final bodyStr = response.data is String ? response.data as String : '';
    return CloudflareClearanceModal.isCloudflareChallenge(
      statusCode: response.statusCode,
      body: bodyStr,
      headers: response.headers.map,
    );
  }

  bool _isAuthFailure(Response<dynamic> response) {
    final code = response.statusCode;
    if (code == 401 || code == 403 || code == 419) return true;
    final body = response.data;
    if (body is String) {
      final lower = body.toLowerCase();
      return lower.contains('challenges.cloudflare.com') ||
          lower.contains('<title>just a moment') ||
          lower.contains('satu.unpam.ac.id') ||
          lower.contains('<!doctype html') ||
          lower.contains('<html');
    }
    return false;
  }

  dynamic _decode(dynamic data) {
    if (data == null) return null;
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) return null;
      if (trimmed.startsWith('<html') ||
          trimmed.startsWith('<!DOCTYPE') ||
          trimmed.startsWith('<!doctype')) {
        throw const SessionExpiredException(
          'Sesi berakhir atau server mengembalikan halaman web. Silakan hubungkan akun.',
        );
      }
      try {
        return jsonDecode(data);
      } catch (_) {
        throw const PortalRequestException(
          'Format data dari server tidak valid.',
        );
      }
    }
    return data;
  }

  bool _isWebFetchWrongHost(Response<dynamic> response) {
    if (response.statusCode != 404) return false;
    final body = response.data;
    final text = body is Map
        ? (body['message'] ?? '').toString()
        : (body?.toString() ?? '');
    final lower = text.toLowerCase();
    return lower.contains('wrong_host') || lower.contains('cannot get');
  }

  String _errorMessage(Response<dynamic> response) {
    final data = response.data;
    if (data is Map && data['message'] != null) {
      final msg = data['message'].toString();
      final lower = msg.toLowerCase();
      if (lower.contains('cannot get') || lower.contains('wrong_host')) {
        return 'Layanan sedang tidak dapat diakses di server kampus. Silakan segarkan atau masuk ulang ke akun Satu UNPAM.';
      }
      return msg;
    }
    return 'Gagal memuat data dari server (HTTP ${response.statusCode}).';
  }

  String _networkMessage(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return 'Koneksi ke My UNPAM terlalu lama. Periksa jaringan Anda.';
      case DioExceptionType.connectionError:
        return 'Tidak dapat terhubung ke My UNPAM. Periksa koneksi internet Anda.';
      default:
        return 'Terjadi kesalahan jaringan saat menghubungi My UNPAM.';
    }
  }

  Exception _exceptionFor(RefreshOutcome outcome) {
    if (outcome == RefreshOutcome.failed) {
      if (_lastRefreshBlockedByCloudflare) {
        return const CloudflareChallengeException(
          targetUrl: ApiConstants.myUnpamBaseUrl,
          message:
              'My UNPAM meminta verifikasi keamanan Cloudflare. Ketuk "Verifikasi Cloudflare" untuk melanjutkan.',
        );
      }
      return const PortalRequestException(
        'Gagal menyegarkan sesi My UNPAM. Periksa koneksi lalu coba lagi.',
      );
    }
    return const SessionExpiredException();
  }
}
