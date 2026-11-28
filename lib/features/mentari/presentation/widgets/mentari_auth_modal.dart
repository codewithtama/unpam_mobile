import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/constants/mentari_scripts.dart';
import '../../../../core/services/storage_service.dart';
import '../../../auth/presentation/providers/biometric_provider.dart';
import '../../../../theme/app_theme.dart';
import '../../../academic/data/my_unpam_session.dart';
import '../../../academic/presentation/providers/academic_portal_provider.dart';
import '../../../academic/presentation/providers/finance_provider.dart';
import '../../../academic/presentation/widgets/sso_auth_modal.dart';
import '../../../schedule/presentation/providers/schedule_provider.dart';
import '../../domain/models/mentari_course_model.dart';
import '../providers/mentari_provider.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
import 'package:unpam_mobile/core/utils/app_logger.dart';
/// Layar Login Mentari LMS — dialihkan ke pintu SSO Terpadu [SsoAuthModal]
/// agar 1 kali login otomatis menyinkronkan Satu UNPAM, My UNPAM, dan Mentari LMS sekaligus.
class MentariAuthModal extends StatefulWidget {
  const MentariAuthModal({super.key});

  static Future<bool?> show(BuildContext context) {
    return SsoAuthModal.show(context);
  }

  @override
  State<MentariAuthModal> createState() => _MentariAuthModalState();
}

class _MentariAuthModalState extends State<MentariAuthModal> {
  late final WebViewController _controller;
  late final StorageService _storage;

  static const String _probeChannel = 'MentariAuthProbeChannel';
  Completer<String>? _probeCompleter;
  int _progress = 0;
  bool _isLoading = true;
  bool _sessionCaptured = false;
  String? _loadError;
  String _statusText = 'Masuk menggunakan akun Mentari LMS Anda.';
  Timer? _tokenPollTimer;

  @override
  void initState() {
    super.initState();
    _storage = context.read<StorageService>();

    // JANGAN override setUserAgent: biarkan Android System WebView memakai UA asli
    // agar cocok 100% dengan Sec-CH-UA & navigator.userAgentData dan bebas loop Cloudflare.
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel(
        MentariScripts.tokenChannel,
        onMessageReceived: (m) => _onTokenChannelMessage(m.message),
      )
      ..addJavaScriptChannel(
        _probeChannel,
        onMessageReceived: (m) {
          final c = _probeCompleter;
          if (c != null && !c.isCompleted) {
            c.complete(m.message);
          }
        },
      )
      ..addJavaScriptChannel(
        MentariScripts.statusChannel,
        onMessageReceived: (_) {},
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (!mounted) return;
            setState(() {
              _progress = p;
              _isLoading = p < 100;
            });
          },
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() => _loadError = null);
          },
          onPageFinished: (url) => _onPageFinished(url),
          onWebResourceError: (err) {
            if (!mounted || err.isForMainFrame != true) return;
            setState(() {
              _isLoading = false;
              _loadError =
                  'Halaman Mentari LMS gagal dimuat (${err.description}). Periksa koneksi lalu tekan Muat Ulang.';
            });
          },
        ),
      );

    final platformCtrl = _controller.platform;
    final platformCookies = WebViewCookieManager().platform;
    if (platformCtrl is AndroidWebViewController &&
        platformCookies is AndroidWebViewCookieManager) {
      platformCookies.setAcceptThirdPartyCookies(platformCtrl, true);
    }

    _controller.loadRequest(Uri.parse('${ApiConstants.mentariBaseUrl}/login'));

    _tokenPollTimer = Timer.periodic(
      const Duration(milliseconds: 2200),
      (_) => _verifyAndCaptureSession(),
    );
  }

  @override
  void dispose() {
    _tokenPollTimer?.cancel();
    super.dispose();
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

  Future<void> _captureRuntimeUserAgent() async {
    try {
      final rawUa = await _controller.runJavaScriptReturningResult(
        'navigator.userAgent',
      );
      final ua = _decodeJsString(rawUa);
      if (ua.isNotEmpty) {
        await _storage.saveRuntimeUserAgent(ua);
      }
    } catch (err) {
      AppLogger.warn('MentariAuthModal', err);
    }
  }

  Future<void> _fillFromBiometricVault() async {
    final biometric = context.read<BiometricProvider>();
    final session = context.read<MyUnpamSession>();
    Map<String, String>? creds;
    if (biometric.hasSavedCredentials) {
      creds = await biometric.getCredentialsForLogin() ??
          await biometric.readStoredCredentials();
    } else if (session.rememberedCredentials != null) {
      final rem = session.rememberedCredentials!;
      creds = {'nim': rem.$1, 'password': rem.$2};
    }
    if (!mounted) return;
    if (creds == null || (creds['nim'] ?? '').isEmpty) {
      ThePamsToast.success(context, 'Belum ada NIM/Password tersimpan di Biometric Vault. Silakan ketik langsung di halaman login.');
      return;
    }
    try {
      await _controller.runJavaScript(
        MentariScripts.fillLogin(
          creds['nim'] ?? '',
          creds['password'] ?? '',
          autoSubmit: false,
        ),
      );
      if (mounted) {
        ThePamsToast.success(context, 'NIM & Password terisi! Selesaikan verifikasi (jika ada) lalu tekan Masuk.');
      }
    } catch (err) {
      AppLogger.warn('MentariAuthModal', err);
    }
  }

  Future<void> _onTokenChannelMessage(String message) async {
    if (_sessionCaptured) return;
    try {
      final payload = jsonDecode(message) as Map<String, dynamic>;
      final token = (payload['token'] ?? '').toString().trim();
      if (token.length > 20) {
        await _storage.saveMentariToken(token);
        await _verifyAndCaptureSession(token: token);
      }
    } catch (err) {
      AppLogger.warn('MentariAuthModal', err);
    }
  }

  Future<void> _onPageFinished(String url) async {
    await _captureRuntimeUserAgent();
    if (_sessionCaptured || !mounted) return;
    try {
      await _controller.runJavaScript(MentariScripts.tokenSniffer);
      await _verifyAndCaptureSession();
    } catch (err) {
      AppLogger.warn('MentariAuthModal', err);
    }
  }

  Future<void> _verifyAndCaptureSession({String? token}) async {
    if (_sessionCaptured || !mounted) return;

    try {
      final url = (await _controller.currentUrl() ?? '').toLowerCase();
      if (url.contains('challenges.cloudflare.com')) return;
    } catch (err) {
      AppLogger.warn('MentariAuthModal', err);
    }

    String cookieString = '';
    try {
      final webCookies = await WebViewCookieManager().getCookies(
        domain: Uri.parse(ApiConstants.mentariBaseUrl),
      );
      if (webCookies.isNotEmpty) {
        cookieString = webCookies.map((c) => '${c.name}=${c.value}').join('; ');
      }
    } catch (err) {
      AppLogger.warn('MentariAuthModal', err);
    }

    try {
      final probeCompleter = Completer<String>();
      _probeCompleter = probeCompleter;
      await _controller.runJavaScript('''
(async function(fallbackToken) {
  function send(obj) {
    try { window.$_probeChannel.postMessage(JSON.stringify(obj)); } catch (e) {}
  }
  try {
    var stored = ${MentariScripts.extractStoredJwtJs} || fallbackToken || '';
    var isLogin = location.pathname.toLowerCase().indexOf('/login') !== -1;
    if (!stored || stored.length <= 20) {
      send({ ok: false, status: 0, token: '' });
      return;
    }
    var headers = {
      'Accept': 'application/json, text/plain, */*',
      'Authorization': 'Bearer ' + stored
    };
    var res = await fetch('/api/user-course?page=1&limit=50', { headers: headers, credentials: 'include' });
    if (res.status === 200) {
      var body = await res.text();
      send({ ok: true, status: 200, body: body, token: stored });
      return;
    }
    send({ ok: !isLogin && stored.length > 20, status: res.status, token: stored });
  } catch (e) {
    send({ ok: false, error: String(e) });
  }
})(${jsonEncode(token ?? '')});
''');

      final probeStr = await probeCompleter.future.timeout(
        const Duration(seconds: 6),
        onTimeout: () => '{"ok":false}',
      );
      final probeData = jsonDecode(probeStr) as Map<String, dynamic>;

      if (probeData['ok'] == true) {
        final activeToken =
            (probeData['token'] ?? token ?? '').toString().trim();
        final bodyStr = (probeData['body'] ?? '').toString();

        List<MentariCourseModel> courses = [];
        if (bodyStr.isNotEmpty) {
          try {
            final raw = jsonDecode(bodyStr);
            List<dynamic>? list;
            if (raw is List) {
              list = raw;
            } else if (raw is Map && raw['data'] is List) {
              list = raw['data'] as List;
            }
            if (list != null && list.isNotEmpty) {
              courses = list
                  .whereType<Map<String, dynamic>>()
                  .map((e) => MentariCourseModel.fromJson(e))
                  .toList();
            }
          } catch (err) {
            AppLogger.warn('MentariAuthModal', err);
          }
        }

        await _saveSessionAndFinish(
          cookieString: cookieString,
          token: activeToken,
          courses: courses,
        );
      }
    } catch (err) {
      AppLogger.warn('MentariAuthModal', err);
    }
  }

  Future<void> _saveSessionAndFinish({
    required String cookieString,
    required String token,
    List<MentariCourseModel> courses = const [],
  }) async {
    if (_sessionCaptured || !mounted) return;
    _sessionCaptured = true;
    _tokenPollTimer?.cancel();

    await _captureRuntimeUserAgent();

    if (cookieString.isNotEmpty) {
      await _storage.saveMentariCookies(cookieString);
      await _storage.saveCookies(cookieString);
    }
    if (token.isNotEmpty) {
      await _storage.saveMentariToken(token);
    }
    if (courses.isNotEmpty) {
      await _storage.saveMentariCachedCourses(
        jsonEncode(courses.map((c) => c.toJson()).toList()),
      );
    }

    if (!mounted) return;
    setState(() {
      _statusText = courses.isNotEmpty
          ? '${courses.length} mata kuliah berhasil dimuat!'
          : 'Berhasil masuk ke akun Mentari!';
    });

    final mentariProvider = context.read<MentariProvider>();
    unawaited(mentariProvider.fetchCourses(forceRefresh: true));
    try {
      final portalSession = context.read<MyUnpamSession>();
      if (token.isNotEmpty) {
        portalSession.markConnected();
      }
      if (courses.isNotEmpty) {
        unawaited(
          context.read<ScheduleProvider>().syncFromMentariCourses(courses),
        );
      }
      unawaited(context.read<AcademicPortalProvider>().refreshAll());
      unawaited(context.read<FinanceProvider>().refresh());
      unawaited(
        context.read<ScheduleProvider>().syncScheduleWithPortal(
          forceRefresh: true,
        ),
      );
    } catch (err) {
      AppLogger.warn('MentariAuthModal', err);
    }

    await Future.delayed(const Duration(milliseconds: 350));
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Widget _buildWebView() {
    final gestureRecognizers = <Factory<OneSequenceGestureRecognizer>>{
      Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
    };
    final platformCtrl = _controller.platform;
    if (platformCtrl is AndroidWebViewController) {
      return WebViewWidget.fromPlatformCreationParams(
        params: AndroidWebViewWidgetCreationParams(
          controller: platformCtrl,
          displayWithHybridComposition: true,
          gestureRecognizers: gestureRecognizers,
        ),
      );
    }
    return WebViewWidget(
      controller: _controller,
      gestureRecognizers: gestureRecognizers,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final bioProv = context.watch<BiometricProvider>();

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(false),
          tooltip: 'Tutup',
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Masuk Akun Mentari LMS',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            Text(
              _statusText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          if (bioProv.hasSavedCredentials)
            IconButton(
              tooltip: 'Isi Otomatis NIM & Password (Biometric)',
              icon: const Icon(Icons.fingerprint_rounded),
              onPressed: _fillFromBiometricVault,
            ),
          IconButton(
            tooltip: 'Muat Ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              setState(() => _loadError = null);
              _controller.loadRequest(
                Uri.parse('${ApiConstants.mentariBaseUrl}/login'),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (_isLoading)
              LinearProgressIndicator(
                value: _progress > 0 ? _progress / 100.0 : null,
                minHeight: 3,
                backgroundColor: Colors.transparent,
                color: AppTheme.accentGold,
              ),
            Expanded(
              child: Stack(
                children: [
                  _buildWebView(),
                  if (_loadError != null)
                    Container(
                      color: colors.surface,
                      padding: const EdgeInsets.all(24),
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.wifi_off_rounded,
                            color: AppTheme.accentGold,
                            size: 44,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _loadError!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: () {
                              setState(() => _loadError = null);
                              _controller.loadRequest(
                                Uri.parse('${ApiConstants.mentariBaseUrl}/login'),
                              );
                            },
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Muat Ulang'),
                          ),
                        ],
                      ),
                    ),
                  if (_sessionCaptured)
                    Container(
                      color: colors.surface.withValues(alpha: 0.94),
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: AppTheme.successGreen,
                            size: 54,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Login Mentari Berhasil!',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
