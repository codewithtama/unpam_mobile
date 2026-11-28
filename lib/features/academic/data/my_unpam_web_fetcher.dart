import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/constants/my_unpam_scripts.dart';
import '../../../../core/utils/portal_token_utils.dart';
import 'my_unpam_session.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';
class MyUnpamWebFetcher {
  static const String channelName = 'MyUnpamFetchChannel';
  static const Duration _pageTimeout = Duration(seconds: 25);
  static const Duration _requestTimeout = Duration(seconds: 25);

  final MyUnpamSession _session;
  final ValueNotifier<WebViewController?> controller = ValueNotifier(null);
  final Map<String, Completer<Response<dynamic>>> _pending = {};
  final Map<String, Completer<Response<List<int>>>> _pendingBytes = {};
  Completer<void>? _pageReady;
  Timer? _idleDisposeTimer;
  int _sequence = 0;

  MyUnpamWebFetcher(this._session) {
    _session.addSignOutListener(reset);
  }

  void _touchIdleTimer() {
    _idleDisposeTimer?.cancel();
    _idleDisposeTimer = Timer(const Duration(seconds: 90), () {
      if (_pending.isEmpty && _pendingBytes.isEmpty && controller.value != null) {
        _pageReady = null;
        try {
          controller.value?.loadRequest(Uri.parse('about:blank'));
        } catch (err) {
          AppLogger.warn('MyUnpamWebFetcher', err);
        }
        controller.value = null;
      }
    });
  }

  Future<Response<dynamic>> get(
    String path,
    Map<String, dynamic>? query,
    String? token,
  ) async {
    final parsed = Uri.parse(path);
    final queryParams = <String, String>{
      ...parsed.queryParameters,
      if (query != null) ...query.map((k, v) => MapEntry(k, '$v')),
    };
    final uri = Uri(
      path: parsed.path,
      queryParameters: queryParams.isNotEmpty ? queryParams : null,
    );

    final validToken = (token != null &&
            PortalTokenUtils.isValidMyUnpamToken(token) &&
            PortalTokenUtils.isTokenFresh(token))
        ? PortalTokenUtils.cleanToken(token)
        : null;

    var response = await _fetch(uri.toString(), validToken);
    if (_isChallenge(response) || _isWrongHostOrNotFound(response)) {
      await _reloadPage();
      response = await _fetch(uri.toString(), validToken);
    }
    return response;
  }

  /// Mengambil response biner (foto profil, PDF) dari dalam WebView My UNPAM
  /// yang sudah lolos Cloudflare, lalu meneruskannya sebagai base64 -> bytes.
  Future<Response<List<int>>> getBytes(
    String path,
    Map<String, dynamic>? query,
    String? token,
  ) async {
    final parsed = Uri.parse(path);
    final queryParams = <String, String>{
      ...parsed.queryParameters,
      if (query != null) ...query.map((k, v) => MapEntry(k, '$v')),
    };
    final uri = Uri(
      path: parsed.path,
      queryParameters: queryParams.isNotEmpty ? queryParams : null,
    );

    final validToken = (token != null &&
            PortalTokenUtils.isValidMyUnpamToken(token) &&
            PortalTokenUtils.isTokenFresh(token))
        ? PortalTokenUtils.cleanToken(token)
        : null;

    var response = await _fetchBytes(uri.toString(), validToken);
    if (response.statusCode == 403 || response.statusCode == 404) {
      await _reloadPage();
      response = await _fetchBytes(uri.toString(), validToken);
    }
    return response;
  }

  Future<Response<List<int>>> _fetchBytes(String url, String? token) async {
    _touchIdleTimer();
    await _ensurePage();
    final webView = controller.value!;
    final id = 'bin_${DateTime.now().microsecondsSinceEpoch}_${_sequence++}';
    final completer = Completer<Response<List<int>>>();
    _pendingBytes[id] = completer;

    try {
      await webView.runJavaScript('''
(async function(id, url, token) {
  function send(payload) { window.$channelName.postMessage(JSON.stringify(payload)); }
  try {
    var host = (window.location && window.location.hostname ? window.location.hostname : '').toLowerCase();
    if (host !== 'my.unpam.ac.id') {
      send({ id: id, isBinary: true, status: 404, b64: '', contentType: '', token: '' });
      return;
    }
    var stored = ${MyUnpamScripts.extractStoredJwtJs};
    if ((!stored || stored.indexOf('eyJ') !== 0) && token && token.indexOf('eyJ') === 0) {
      try {
        localStorage.setItem('access_token', '__q_strn|' + token);
      } catch (e) {}
      stored = token;
    }
    var auth = (stored && stored.indexOf('eyJ') === 0) ? stored : token;
    var headers = { 'Accept': 'application/json, text/plain, */*' };
    if (auth) headers['Authorization'] = 'Bearer ' + auth;
    var res = await fetch(url, { headers: headers, credentials: 'include' });
    var ct = (res.headers && res.headers.get('content-type')) || '';
    var blob = await res.blob();
    var b64 = await new Promise(function(resolve, reject) {
      var reader = new FileReader();
      reader.onloadend = function() {
        var result = typeof reader.result === 'string' ? reader.result : '';
        var idx = result.indexOf(',');
        resolve(idx >= 0 ? result.slice(idx + 1) : '');
      };
      reader.onerror = function() { reject(reader.error || 'FileReader error'); };
      reader.readAsDataURL(blob);
    });
    send({
      id: id,
      isBinary: true,
      status: res.status,
      b64: b64,
      contentType: ct,
      token: auth || ''
    });
  } catch (e) {
    send({ id: id, isBinary: true, status: 0, error: String(e) });
  }
})(${jsonEncode(id)}, ${jsonEncode(url)}, ${jsonEncode(token ?? '')});
''');
    } catch (e) {
      _pendingBytes.remove(id);
      throw PortalRequestException('Gagal menjalankan permintaan biner My UNPAM: $e');
    }

    return completer.future.timeout(_requestTimeout, onTimeout: () {
      _pendingBytes.remove(id);
      throw const PortalRequestException(
        'Koneksi ke My UNPAM terlalu lama. Periksa jaringan Anda.',
      );
    });
  }

  Future<Response<dynamic>> _fetch(String url, String? token) async {
    _touchIdleTimer();
    await _ensurePage();
    final webView = controller.value!;
    final id = '${DateTime.now().microsecondsSinceEpoch}_${_sequence++}';
    final completer = Completer<Response<dynamic>>();
    _pending[id] = completer;

    try {
      await webView.runJavaScript('''
(async function(id, url, token) {
  function send(payload) { window.$channelName.postMessage(JSON.stringify(payload)); }
  try {
    var host = (window.location && window.location.hostname ? window.location.hostname : '').toLowerCase();
    if (host !== 'my.unpam.ac.id') {
      send({ id: id, status: 404, body: JSON.stringify({ message: 'WRONG_HOST:' + host }), token: '' });
      return;
    }
    var stored = ${MyUnpamScripts.extractStoredJwtJs};
    if ((!stored || stored.indexOf('eyJ') !== 0) && token && token.indexOf('eyJ') === 0) {
      try {
        localStorage.setItem('access_token', '__q_strn|' + token);
      } catch (e) {}
      stored = token;
    }
    var auth = (stored && stored.indexOf('eyJ') === 0) ? stored : token;
    var headers = { 'Accept': 'application/json, text/plain, */*' };
    if (auth) headers['Authorization'] = 'Bearer ' + auth;
    var res = await fetch(url, { headers: headers, credentials: 'include' });
    send({ id: id, status: res.status, body: await res.text(), token: auth || '' });
  } catch (e) {
    send({ id: id, status: 0, error: String(e) });
  }
})(${jsonEncode(id)}, ${jsonEncode(url)}, ${jsonEncode(token ?? '')});
''');
    } catch (e) {
      _pending.remove(id);
      throw PortalRequestException('Gagal menjalankan permintaan My UNPAM: $e');
    }

    return completer.future.timeout(_requestTimeout, onTimeout: () {
      _pending.remove(id);
      throw const PortalRequestException(
        'Koneksi ke My UNPAM terlalu lama. Periksa jaringan Anda.',
      );
    });
  }

  void _onMessage(String raw) {
    Map<String, dynamic> payload;
    try {
      payload = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final isBinary = payload['isBinary'] == true;
    if (isBinary) {
      final binCompleter = _pendingBytes.remove(payload['id']);
      if (binCompleter == null || binCompleter.isCompleted) return;

      final status = (payload['status'] as num?)?.toInt() ?? 0;
      if (status == 0) {
        binCompleter.completeError(
          const PortalRequestException(
            'Tidak dapat terhubung ke My UNPAM. Periksa koneksi internet Anda.',
          ),
        );
        return;
      }

      final token = (payload['token'] ?? '').toString();
      if (status == 200 && token.length > 20) {
        _session.captureToken(
          jsonEncode({'host': 'my.unpam.ac.id', 'token': token}),
        );
      }

      final b64 = (payload['b64'] ?? '').toString();
      final ct = (payload['contentType'] ?? '').toString();
      List<int> decodedBytes = const [];
      if (b64.isNotEmpty) {
        try {
          decodedBytes = base64Decode(b64);
        } catch (err) {
          AppLogger.warn('MyUnpamWebFetcher', err);
        }
      }
      binCompleter.complete(
        Response<List<int>>(
          requestOptions: RequestOptions(path: ApiConstants.myUnpamBaseUrl),
          statusCode: status,
          data: decodedBytes,
          headers: Headers.fromMap(
            ct.isNotEmpty ? {'content-type': [ct]} : const {},
          ),
        ),
      );
      return;
    }

    final completer = _pending.remove(payload['id']);
    if (completer == null || completer.isCompleted) return;

    final status = (payload['status'] as num?)?.toInt() ?? 0;
    if (status == 0) {
      completer.completeError(
        const PortalRequestException(
          'Tidak dapat terhubung ke My UNPAM. Periksa koneksi internet Anda.',
        ),
      );
      return;
    }

    final token = (payload['token'] ?? '').toString();
    if (status == 200 && token.length > 20) {
      _session.captureToken(
        jsonEncode({'host': 'my.unpam.ac.id', 'token': token}),
      );
    }

    final body = (payload['body'] ?? '').toString();
    dynamic data = body;
    try {
      data = jsonDecode(body);
    } catch (err) {
      AppLogger.warn('MyUnpamWebFetcher', err);
    }
    completer.complete(
      Response(
        requestOptions: RequestOptions(path: ApiConstants.myUnpamBaseUrl),
        statusCode: status,
        data: data,
      ),
    );
  }

  bool _isChallenge(Response<dynamic> response) {
    final body = response.data;
    if (body is String) {
      final lower = body.toLowerCase();
      if (lower.contains('challenges.cloudflare.com') ||
          lower.contains('<title>just a moment')) {
        return true;
      }
    }
    return response.statusCode == 403;
  }

  bool _isWrongHostOrNotFound(Response<dynamic> response) {
    if (response.statusCode != 404) return false;
    final body = response.data;
    final text = body is Map
        ? (body['message'] ?? '').toString()
        : (body?.toString() ?? '');
    final lower = text.toLowerCase();
    return lower.contains('wrong_host') || lower.contains('cannot get');
  }

  Future<void> _ensurePage() {
    final ready = _pageReady;
    if (ready != null) return ready.future;

    final completer = Completer<void>();
    _pageReady = completer;

    final webView = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        channelName,
        onMessageReceived: (m) => _onMessage(m.message),
      )
      ..addJavaScriptChannel(
        MyUnpamScripts.tokenChannel,
        onMessageReceived: (m) => _session.captureToken(m.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(onPageFinished: _onPageFinished),
      );

    final platformCtrl = webView.platform;
    final platformCookies = WebViewCookieManager().platform;
    if (platformCtrl is AndroidWebViewController &&
        platformCookies is AndroidWebViewCookieManager) {
      platformCookies.setAcceptThirdPartyCookies(platformCtrl, true);
    }

    controller.value = webView;
    webView.loadRequest(Uri.parse('${ApiConstants.myUnpamBaseUrl}/'));

    return completer.future.timeout(_pageTimeout, onTimeout: () {
      _pageReady = null;
      controller.value = null;
      throw const PortalRequestException(
        'Halaman My UNPAM tidak dapat dimuat. Coba lagi.',
      );
    });
  }

  Future<bool> _isPageOnCloudflareChallenge(WebViewController webView) async {
    try {
      final raw = await webView.runJavaScriptReturningResult('''
(function() {
  var title = (document.title || '').toLowerCase();
  var html = (document.documentElement && document.documentElement.innerHTML || '').toLowerCase();
  return title.indexOf('just a moment') !== -1 ||
      title.indexOf('attention required') !== -1 ||
      html.indexOf('challenges.cloudflare.com') !== -1 ||
      !!document.getElementById('challenge-running');
})()
''');
      return raw == true || raw.toString().toLowerCase() == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<void> _onPageFinished(String url) async {
    if (!url.toLowerCase().contains('my.unpam.ac.id')) return;
    final webView = controller.value;
    if (webView == null) return;

    // Jika halaman masih di Cloudflare "Just a moment...", tunggu hingga lolos
    // sebelum menyelesaikan _pageReady agar fetch() tidak langsung kena 403.
    if (await _isPageOnCloudflareChallenge(webView)) {
      for (var attempt = 0; attempt < 14; attempt++) {
        await Future.delayed(const Duration(milliseconds: 700));
        final active = controller.value;
        if (active == null || (_pageReady?.isCompleted ?? true)) return;
        if (!await _isPageOnCloudflareChallenge(active)) {
          break;
        }
      }
      if (_pageReady?.isCompleted ?? true) return;
    }

    try {
      final rawUa = await controller.value
          ?.runJavaScriptReturningResult('navigator.userAgent');
      final ua = rawUa?.toString().replaceAll('"', '').trim() ?? '';
      if (ua.isNotEmpty && ua != 'null') {
        await _session.storage.saveRuntimeUserAgent(ua);
      }

      final seedToken = _session.myUnpamAuthToken;
      if (seedToken != null &&
          PortalTokenUtils.isValidMyUnpamToken(seedToken) &&
          PortalTokenUtils.isTokenFresh(seedToken)) {
        await controller.value?.runJavaScript('''
(function(t) {
  try {
    var existing = ${MyUnpamScripts.extractStoredJwtJs};
    if (!existing || existing.indexOf('eyJ') !== 0) {
      localStorage.setItem('access_token', '__q_strn|' + t);
    }
  } catch (e) {}
})(${jsonEncode(seedToken)});
''');
      }
      await controller.value?.runJavaScript(MyUnpamScripts.tokenSniffer);
      unawaited(_session.syncCookies());
    } catch (err) {
      AppLogger.warn('MyUnpamWebFetcher', err);
    }
    final ready = _pageReady;
    if (ready != null && !ready.isCompleted) ready.complete();
  }

  Future<void> _reloadPage() async {
    final webView = controller.value;
    if (webView == null) return;
    final completer = Completer<void>();
    _pageReady = completer;
    await webView.loadRequest(Uri.parse('${ApiConstants.myUnpamBaseUrl}/'));
    await completer.future.timeout(_pageTimeout, onTimeout: () {});
    await Future.delayed(const Duration(seconds: 2));
  }

  void reset() {
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.completeError(const PortalRequestException('Sesi direset.'));
      }
    }
    _pending.clear();
    for (final c in _pendingBytes.values) {
      if (!c.isCompleted) {
        c.completeError(const PortalRequestException('Sesi direset.'));
      }
    }
    _pendingBytes.clear();
    _pageReady = null;
    controller.value = null;
  }
}
