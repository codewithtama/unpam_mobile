import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/constants/mentari_scripts.dart';
import '../../../../core/constants/my_unpam_scripts.dart';
import '../../../../core/utils/portal_token_utils.dart';
import 'my_unpam_session.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';
enum _HandoffTarget { myUnpam, mentari }

/// Mesin Silent SSO Headless terpadu untuk memperbarui token My UNPAM (6 jam)
/// dan menyinkronkan token Mentari LMS (90 hari) secara otomatis di background
/// selama sesi induk Satu UNPAM (7 hari) masih aktif.
class MyUnpamRefresher {
  static const Duration _myUnpamTimeout = Duration(seconds: 18);
  static const Duration _mentariTimeout = Duration(seconds: 22);
  static const Duration _stageGrace = Duration(seconds: 9);

  final MyUnpamSession _session;
  final ValueNotifier<WebViewController?> controller = ValueNotifier(null);

  Completer<RefreshOutcome>? _myUnpamCompleter;
  Completer<bool>? _mentariCompleter;
  Future<void>? _activeLock;

  _HandoffTarget _target = _HandoffTarget.myUnpam;
  Timer? _ticker;
  Timer? _deadline;
  DateTime _stageStartedAt = DateTime.now();
  bool _triedSatuUnpam = false;
  bool _clearedExpiredLocalToken = false;
  bool _validating = false;
  bool _isNavigating = false;
  bool _sawCloudflare = false;
  int _loginTicks = 0;
  String _lastHost = '';

  MyUnpamRefresher(this._session);

  /// Memperbarui sesi My UNPAM secara senyap lewat `https://my.unpam.ac.id/api/loginsso`.
  Future<RefreshOutcome> run() {
    final running = _myUnpamCompleter;
    if (running != null) return running.future;

    final completer = Completer<RefreshOutcome>();
    _myUnpamCompleter = completer;

    _enqueueExclusive(() async {
      final outcome = await _executeHandoff(_HandoffTarget.myUnpam);
      if (!completer.isCompleted) completer.complete(outcome);
      _myUnpamCompleter = null;
    });

    return completer.future;
  }

  /// Menyinkronkan sesi Mentari LMS secara senyap lewat `https://mentari.unpam.ac.id/api/loginsso`
  /// apabila sesi Satu UNPAM tersedia tetapi token Mentari kosong atau kedaluwarsa.
  Future<bool> syncMentariViaSso({bool force = false}) {
    if (!force) {
      final existing = _session.storage.getMentariToken();
      if (PortalTokenUtils.isValidMentariToken(existing) &&
          PortalTokenUtils.isTokenFresh(
            existing,
            leeway: const Duration(minutes: 5),
          )) {
        return Future.value(true);
      }
    }

    final hasSatuContext = _session.storage.getSatuUnpamToken() != null ||
        _session.storage.getSatuUnpamSsoTicket() != null ||
        _session.storage.getSatuUnpamCookies() != null ||
        _session.myUnpamAuthToken != null;
    if (!hasSatuContext) {
      return Future.value(false);
    }

    final running = _mentariCompleter;
    if (running != null) return running.future;

    final completer = Completer<bool>();
    _mentariCompleter = completer;

    _enqueueExclusive(() async {
      final outcome = await _executeHandoff(_HandoffTarget.mentari);
      if (!completer.isCompleted) {
        completer.complete(outcome == RefreshOutcome.refreshed);
      }
      _mentariCompleter = null;
    });

    return completer.future;
  }

  void _enqueueExclusive(Future<void> Function() task) {
    final previous = _activeLock ?? Future<void>.value();
    final current = previous.catchError((_) {}).then((_) => task());
    _activeLock = current;
  }

  Future<RefreshOutcome> _executeHandoff(_HandoffTarget target) {
    final stepCompleter = Completer<RefreshOutcome>();
    _target = target;
    _triedSatuUnpam = false;
    _clearedExpiredLocalToken = false;
    _validating = false;
    _loginTicks = 0;
    _lastHost = '';
    _isNavigating = true;
    _sawCloudflare = false;
    _session.markRefresherBlockedByCloudflare(false);

    final webView = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        MyUnpamScripts.tokenChannel,
        onMessageReceived: (m) => _onPortalToken(m.message, stepCompleter),
      )
      ..addJavaScriptChannel(
        MentariScripts.tokenChannel,
        onMessageReceived: (m) => _onMentariToken(m.message, stepCompleter),
      )
      ..addJavaScriptChannel(
        MyUnpamScripts.statusChannel,
        onMessageReceived: (_) {},
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) => _isNavigating = true,
          onPageFinished: (url) => _onPageFinished(url, stepCompleter),
        ),
      );

    final platformCtrl = webView.platform;
    final platformCookies = WebViewCookieManager().platform;
    if (platformCtrl is AndroidWebViewController &&
        platformCookies is AndroidWebViewCookieManager) {
      platformCookies.setAcceptThirdPartyCookies(platformCtrl, true);
    }

    controller.value = webView;

    final initialUrl = target == _HandoffTarget.myUnpam
        ? '${ApiConstants.myUnpamBaseUrl}/api/loginsso'
        : '${ApiConstants.mentariBaseUrl}/api/loginsso';
    _loadUrl(initialUrl);

    final timeout = target == _HandoffTarget.myUnpam
        ? _myUnpamTimeout
        : _mentariTimeout;
    _ticker = Timer.periodic(
      const Duration(milliseconds: 1600),
      (_) => _tick(stepCompleter),
    );
    _deadline = Timer(
      timeout,
      () => _finishStep(stepCompleter, RefreshOutcome.failed),
    );

    return stepCompleter.future;
  }

  void _loadUrl(String url) {
    _isNavigating = true;
    _stageStartedAt = DateTime.now();
    _loginTicks = 0;
    controller.value?.loadRequest(Uri.parse(url));
  }

  String _decodeJsString(Object? raw) {
    if (raw == null) return '';
    dynamic val = raw;
    for (var i = 0; i < 2; i++) {
      if (val is String) {
        final t = val.trim();
        if (t.isEmpty || t == 'null') return '';
        if (t.startsWith('"') && t.endsWith('"')) {
          try {
            val = jsonDecode(t);
            continue;
          } catch (_) {
            return t.substring(1, t.length - 1).trim();
          }
        }
        return t;
      }
      break;
    }
    return val.toString().trim();
  }

  Future<void> _captureRuntimeUa(WebViewController webView) async {
    try {
      final rawUa =
          await webView.runJavaScriptReturningResult('navigator.userAgent');
      final ua = _decodeJsString(rawUa);
      if (ua.isNotEmpty) {
        await _session.storage.saveRuntimeUserAgent(ua);
      }
    } catch (err) {
      AppLogger.warn('MyUnpamRefresher', err);
    }
  }

  Future<void> _onPageFinished(
    String url,
    Completer<RefreshOutcome> stepCompleter,
  ) async {
    _isNavigating = false;
    final webView = controller.value;
    if (webView == null || stepCompleter.isCompleted) return;

    await _captureRuntimeUa(webView);
    final lower = url.toLowerCase();

    try {
      if (lower.contains('mentari.unpam.ac.id')) {
        await webView.runJavaScript(MentariScripts.tokenSniffer);
        if (_target == _HandoffTarget.mentari) {
          await _tryExtractMentariToken(webView, stepCompleter);
        }
        return;
      }

      await webView.runJavaScript(MyUnpamScripts.tokenSniffer);

      if (lower.contains('my.unpam.ac.id')) {
        if (_target == _HandoffTarget.myUnpam) {
          await _tryExtractMyUnpamToken(webView, stepCompleter);
        }
      } else if (lower.contains('satu.unpam.ac.id') ||
          lower.contains('satu.sasmitagroup.org')) {
        await webView.runJavaScript(
          MyUnpamScripts.satuUnpamNavigatorForTarget(
            target: _target == _HandoffTarget.mentari ? 'mentari' : 'myunpam',
          ),
        );
        final creds = _session.rememberedCredentials;
        if (creds != null && lower.contains('/login')) {
          await webView.runJavaScript(
            MyUnpamScripts.fillLogin(creds.$1, creds.$2),
          );
        }
      }
    } catch (e) {
      debugPrint('[MyUnpamRefresher] onPageFinished error: $e');
    }
  }

  Future<void> _tryExtractMyUnpamToken(
    WebViewController webView,
    Completer<RefreshOutcome> stepCompleter,
  ) async {
    if (stepCompleter.isCompleted) return;
    try {
      final raw = await webView.runJavaScriptReturningResult(
        MyUnpamScripts.extractStoredJwtJs,
      );
      final tokenStr = PortalTokenUtils.cleanToken(_decodeJsString(raw));
      if (PortalTokenUtils.isValidMyUnpamToken(tokenStr) &&
          PortalTokenUtils.isTokenFresh(
            tokenStr,
            leeway: const Duration(seconds: 30),
          )) {
        final host = await _session.captureToken(
          jsonEncode({'host': 'my.unpam.ac.id', 'token': tokenStr}),
        );
        if (host != null && host.contains('my.unpam.ac.id')) {
          await _validateMyUnpamAndFinish(stepCompleter);
        }
      } else if (!_clearedExpiredLocalToken && tokenStr.isNotEmpty) {
        // Hapus JWT kedaluwarsa di localStorage My UNPAM lalu ulangi /api/loginsso sekali.
        _clearedExpiredLocalToken = true;
        await webView.runJavaScript(MyUnpamScripts.clearExpiredMyUnpamStorageJs);
        _loadUrl('${ApiConstants.myUnpamBaseUrl}/api/loginsso');
      }
    } catch (err) {
      AppLogger.warn('MyUnpamRefresher', err);
    }
  }

  Future<void> _tryExtractMentariToken(
    WebViewController webView,
    Completer<RefreshOutcome> stepCompleter,
  ) async {
    if (stepCompleter.isCompleted) return;
    try {
      final raw = await webView.runJavaScriptReturningResult(
        MentariScripts.extractStoredJwtJs,
      );
      final tokenStr = PortalTokenUtils.cleanToken(_decodeJsString(raw));
      if (PortalTokenUtils.isValidMentariToken(tokenStr) &&
          PortalTokenUtils.isTokenFresh(
            tokenStr,
            leeway: const Duration(minutes: 1),
          )) {
        await _session.storage.saveMentariToken(tokenStr);
        await _session.syncCookies();
        _finishStep(stepCompleter, RefreshOutcome.refreshed);
      }
    } catch (err) {
      AppLogger.warn('MyUnpamRefresher', err);
    }
  }

  Future<void> _onPortalToken(
    String message,
    Completer<RefreshOutcome> stepCompleter,
  ) async {
    if (stepCompleter.isCompleted) return;
    final host = await _session.captureToken(message);
    if (_target == _HandoffTarget.myUnpam &&
        host != null &&
        host.contains('my.unpam.ac.id')) {
      await _validateMyUnpamAndFinish(stepCompleter);
    }
  }

  Future<void> _onMentariToken(
    String message,
    Completer<RefreshOutcome> stepCompleter,
  ) async {
    if (stepCompleter.isCompleted) return;
    try {
      final payload = jsonDecode(message) as Map<String, dynamic>;
      final token = PortalTokenUtils.cleanToken(payload['token']?.toString());
      if (PortalTokenUtils.isValidMentariToken(token) &&
          PortalTokenUtils.isTokenFresh(token)) {
        await _session.storage.saveMentariToken(token);
        if (_target == _HandoffTarget.mentari) {
          await _session.syncCookies();
          _finishStep(stepCompleter, RefreshOutcome.refreshed);
        }
      }
    } catch (err) {
      AppLogger.warn('MyUnpamRefresher', err);
    }
  }

  Future<void> _validateMyUnpamAndFinish(
    Completer<RefreshOutcome> stepCompleter,
  ) async {
    if (_validating || stepCompleter.isCompleted) return;
    _validating = true;
    try {
      await _session.syncCookies();
      if (await _session.validate()) {
        _finishStep(stepCompleter, RefreshOutcome.refreshed);
      }
    } finally {
      _validating = false;
    }
  }

  Future<void> _tick(Completer<RefreshOutcome> stepCompleter) async {
    if (_isNavigating || stepCompleter.isCompleted) return;
    final webView = controller.value;
    if (webView == null) return;

    Map<String, dynamic>? state;
    try {
      state = _decodeState(
        await webView.runJavaScriptReturningResult(MyUnpamScripts.pageState),
      );
    } catch (_) {
      return;
    }
    if (state == null || state['ready'] != true) return;

    // Jika tertahan di Cloudflare challenge pada mode headless, jangan hapus token user!
    if (state['isCloudflare'] == true) {
      _sawCloudflare = true;
      return;
    }

    final host = (state['host'] ?? '').toString().toLowerCase();
    final onMyUnpam = host.contains('my.unpam.ac.id');
    final onMentari = host.contains('mentari.unpam.ac.id');
    final onSatuUnpam = host.contains('satu.unpam.ac.id') ||
        host.contains('satu.sasmitagroup.org');

    if (host != _lastHost) {
      _lastHost = host;
      _stageStartedAt = DateTime.now();
      _loginTicks = 0;
    }

    if (_target == _HandoffTarget.myUnpam && onMyUnpam) {
      await _tryExtractMyUnpamToken(webView, stepCompleter);
      if (stepCompleter.isCompleted) return;
    } else if (_target == _HandoffTarget.mentari && onMentari) {
      await _tryExtractMentariToken(webView, stepCompleter);
      if (stepCompleter.isCompleted) return;
    }

    if (onSatuUnpam && state['isDomainConfirm'] == true) {
      try {
        await webView.runJavaScript(
          MyUnpamScripts.satuUnpamNavigatorForTarget(
            target: _target == _HandoffTarget.mentari ? 'mentari' : 'myunpam',
          ),
        );
      } catch (err) {
        AppLogger.warn('MyUnpamRefresher', err);
      }
      return;
    }

    if (state['isLogin'] == true) {
      _loginTicks++;
      if (onSatuUnpam) {
        final hasCreds = _session.rememberedCredentials != null;
        final isOtp = state['isOtp'] == true;
        final maxTicks = isOtp ? 2 : (hasCreds ? 6 : 4);
        if (_loginTicks >= maxTicks) {
          _finishStep(stepCompleter, RefreshOutcome.loginRequired);
        }
        return;
      }

      if ((onMyUnpam || onMentari) && !_triedSatuUnpam) {
        _triedSatuUnpam = true;
        _loadUrl(
          _target == _HandoffTarget.mentari
              ? '${ApiConstants.mentariBaseUrl}/api/loginsso'
              : '${ApiConstants.satuUnpamBaseUrl}/',
        );
        return;
      }
      if (_loginTicks >= 4) {
        _finishStep(stepCompleter, RefreshOutcome.loginRequired);
      }
      return;
    }

    _loginTicks = 0;
    if (_target == _HandoffTarget.myUnpam && onMyUnpam) {
      await _validateMyUnpamAndFinish(stepCompleter);
      if (stepCompleter.isCompleted) return;
    }

    if (DateTime.now().difference(_stageStartedAt) > _stageGrace) {
      if (!onSatuUnpam && !_triedSatuUnpam) {
        _triedSatuUnpam = true;
        _loadUrl('${ApiConstants.satuUnpamBaseUrl}/');
      } else {
        _finishStep(stepCompleter, RefreshOutcome.failed);
      }
    }
  }

  Map<String, dynamic>? _decodeState(Object raw) {
    dynamic value = raw;
    for (var i = 0; i < 2 && value is String; i++) {
      try {
        value = jsonDecode(value);
      } catch (_) {
        return null;
      }
    }
    return value is Map<String, dynamic> ? value : null;
  }

  void _finishStep(
    Completer<RefreshOutcome> stepCompleter,
    RefreshOutcome outcome,
  ) {
    if (stepCompleter.isCompleted) return;
    _ticker?.cancel();
    _deadline?.cancel();
    if (outcome == RefreshOutcome.failed && _sawCloudflare) {
      _session.markRefresherBlockedByCloudflare(true);
    } else if (outcome == RefreshOutcome.refreshed) {
      _session.markRefresherBlockedByCloudflare(false);
    }
    try {
      controller.value?.loadRequest(Uri.parse('about:blank'));
    } catch (err) {
      AppLogger.warn('MyUnpamRefresher', err);
    }
    controller.value = null;
    stepCompleter.complete(outcome);
  }
}

class MyUnpamRefreshHost extends StatelessWidget {
  final List<ValueListenable<WebViewController?>> controllers;
  final Widget child;

  const MyUnpamRefreshHost({
    super.key,
    required this.controllers,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        child,
        for (final listenable in controllers)
          ValueListenableBuilder<WebViewController?>(
            valueListenable: listenable,
            builder: (context, webView, _) {
              if (webView == null) return const SizedBox.shrink();
              return Positioned(
                left: 0,
                top: 0,
                width: 1,
                height: 1,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: WebViewWidget(controller: webView),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
