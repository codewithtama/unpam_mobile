import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../../../../../core/constants/api_constants.dart';
import '../../../../../core/constants/mentari_scripts.dart';
import '../../../../../core/constants/my_unpam_scripts.dart';
import '../../../../../core/services/storage_service.dart';
import '../../../../../core/utils/portal_token_utils.dart';
import '../../../auth/presentation/providers/biometric_provider.dart';
import '../../../../../theme/app_theme.dart';
import '../../../auth/presentation/widgets/biometric_quick_prompt_sheet.dart';
import '../../../mentari/presentation/providers/mentari_provider.dart';
import '../../../schedule/presentation/providers/schedule_provider.dart';
import '../../data/my_unpam_session.dart';
import '../providers/academic_portal_provider.dart';
import 'login_tutorial_sheet.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
import 'package:unpam_mobile/core/utils/app_logger.dart';
/// Layar Login Resmi Satu UNPAM SSO (1-Kali Login 3-Tahap Otomatis sesuai `SSO.har.json`):
/// 1. Satu UNPAM (`/login` -> auto-fill Biometric -> OTP `/api/verify-otp` -> Dashboard)
/// 2. Handoff otomatis ke My UNPAM (`https://my.unpam.ac.id/api/loginsso` + auto-confirm `/domain-confirm`)
/// 3. Handoff otomatis ke Mentari LMS (`https://mentari.unpam.ac.id/api/loginsso` + auto-confirm `/domain-confirm`)
///
/// Menggunakan User-Agent asli Android System WebView agar cocok 100% dengan Sec-CH-UA/TLS,
/// serta memastikan kedua portal (My UNPAM & Mentari) benar-benar mendapatkan token segar masing-masing.
class SsoAuthModal extends StatefulWidget {
  final String? initialNim;

  const SsoAuthModal({super.key, this.initialNim});

  /// Pastikan dashboard Satu UNPAM hanya dianggap selesai setelah melewati `/login`, `/otp`,
  /// dan BUKAN halaman perantara `/domain-confirm` atau `/redirect`.
  static bool isPostOtpSatuDashboard(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    final isSatuHost = host.contains('satu.unpam.ac.id') ||
        host.contains('satu.sasmitagroup.org');
    if (!isSatuHost) return false;
    if (path.contains('login') ||
        path.contains('otp') ||
        path.contains('verify') ||
        path.contains('domain-confirm') ||
        path.contains('redirect') ||
        path.contains('sso')) {
      return false;
    }
    return true;
  }

  static Future<bool?> show(BuildContext context, {String? initialNim}) async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (ctx) => SsoAuthModal(initialNim: initialNim),
      ),
    );

    if (result == true && context.mounted) {
      try {
        final bioProv = context.read<BiometricProvider>();
        final session = context.read<MyUnpamSession>();
        final creds = session.rememberedCredentials;
        if (creds != null &&
            bioProv.isAvailable &&
            !bioProv.hasSavedCredentials &&
            !bioProv.isPromptDismissed) {
          await BiometricQuickPromptSheet.show(
            context,
            nim: creds.$1,
            password: creds.$2,
          );
        }
      } catch (e) {
        debugPrint('[SsoAuthModal] Biometric quick prompt skipped: $e');
      }
    }

    return result;
  }

  @override
  State<SsoAuthModal> createState() => _SsoAuthModalState();
}

class _SsoAuthModalState extends State<SsoAuthModal> {
  static const Duration _handoffFallbackGrace = Duration(seconds: 12);

  late final WebViewController _controller;
  late final MyUnpamSession _session;
  late final StorageService _storage;

  int _progress = 0;
  bool _isLoading = true;
  bool _finished = false;
  bool _satuDone = false;
  bool _myUnpamDone = false;
  bool _mentariDone = false;
  bool _startedMyUnpamHandoff = false;
  bool _startedMentariHandoff = false;
  bool _clearedStaleMyUnpamToken = false;
  bool _attemptedAutoBiometric = false;
  bool _prefilledInitialNim = false;
  DateTime? _handoffStartedAt;
  String? _loadError;
  bool _showGuideBanner = true;
  String _currentStepText = 'Masuk akun Satu UNPAM & selesaikan OTP Telegram.';
  Timer? _tokenPollTimer;

  @override
  void initState() {
    super.initState();
    _session = context.read<MyUnpamSession>();
    _storage = context.read<StorageService>();

    // JANGAN override setUserAgent: biarkan Android System WebView memakai UA asli
    // agar cocok 100% dengan Sec-CH-UA & navigator.userAgentData dan bebas loop Cloudflare.
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel(
        MyUnpamScripts.tokenChannel,
        onMessageReceived: (message) =>
            _handlePortalTokenMessage(message.message),
      )
      ..addJavaScriptChannel(
        MentariScripts.tokenChannel,
        onMessageReceived: (message) =>
            _handleMentariTokenMessage(message.message),
      )
      ..addJavaScriptChannel(
        MyUnpamScripts.statusChannel,
        onMessageReceived: (message) => _handleSsoStatus(message.message),
      )
      ..addJavaScriptChannel(
        MyUnpamScripts.credsChannel,
        onMessageReceived: (message) => _handleCapturedCreds(message.message),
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
          onPageStarted: (url) {
            if (!mounted) return;
            setState(() => _loadError = null);
            _updateStepDescription(url);
          },
          onPageFinished: (url) {
            _updateStepDescription(url);
            _onPageFinished(url);
          },
          onWebResourceError: (err) {
            if (!mounted || err.isForMainFrame != true) return;
            setState(() {
              _isLoading = false;
              _loadError =
                  'Halaman portal gagal dimuat (${err.description}). Periksa koneksi lalu tekan Muat Ulang.';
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

    _controller.loadRequest(Uri.parse('${ApiConstants.satuUnpamBaseUrl}/login'));

    _tokenPollTimer = Timer.periodic(
      const Duration(milliseconds: 1400),
      (_) => _pollWebViewForSession(),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final hidden =
          _storage.rawPreferences.getBool(hideLoginTutorialPrefKey) ?? false;
      if (!hidden) {
        showLoginTutorialDialog(context, prefs: _storage.rawPreferences);
      }
    });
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
      AppLogger.warn('SsoAuthModal', err);
    }
  }

  void _handleCapturedCreds(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final nim = (map['nim'] ?? '').toString().trim();
      final password = (map['password'] ?? '').toString();
      if (nim.isNotEmpty && password.isNotEmpty) {
        _session.rememberCredentials(nim, password);
      }
    } catch (err) {
      AppLogger.warn('SsoAuthModal', err);
    }
  }

  Future<void> _fillFromBiometricVault({
    bool autoSubmit = true,
    bool silentIfEmpty = false,
  }) async {
    final biometric = context.read<BiometricProvider>();
    Map<String, String>? creds;
    if (biometric.hasSavedCredentials) {
      creds = await biometric.getCredentialsForLogin();
    } else if (_session.rememberedCredentials != null) {
      final rem = _session.rememberedCredentials!;
      creds = {'nim': rem.$1, 'password': rem.$2};
    }
    if (!mounted) return;
    if (creds == null || (creds['nim'] ?? '').isEmpty) {
      if (!silentIfEmpty) {
        ThePamsToast.success(context, 'Verifikasi sidik jari dibatalkan atau belum ada akun tersimpan.');
      }
      return;
    }

    final nim = creds['nim'] ?? '';
    final pass = creds['password'] ?? '';
    _session.rememberCredentials(nim, pass);

    try {
      await _controller.runJavaScript(
        MyUnpamScripts.fillLogin(
          nim,
          pass,
          autoSubmit: autoSubmit,
        ),
      );
      if (mounted) {
        ThePamsToast.success(context, autoSubmit
                  ? 'NIM & Password terisi otomatis! Melanjutkan ke OTP Telegram...'
                  : 'NIM & Password terisi! Selesaikan verifikasi (jika ada) lalu tekan Masuk.');
      }
    } catch (e) {
      debugPrint('[SsoAuthModal] fillLogin error: $e');
    }
  }

  void _updateStepDescription(String url) {
    if (!mounted || _finished) return;
    final lower = url.toLowerCase();
    setState(() {
      if (lower.contains('mentari.unpam.ac.id')) {
        _currentStepText = 'Tahap 3/3: Menghubungkan sesi Mentari LMS...';
      } else if (lower.contains('my.unpam.ac.id')) {
        _currentStepText = 'Tahap 2/3: Menghubungkan sesi My UNPAM...';
      } else if (lower.contains('domain-confirm')) {
        _currentStepText = _startedMentariHandoff
            ? 'Tahap 3/3: Mengonfirmasi akses SSO Mentari LMS...'
            : 'Tahap 2/3: Mengonfirmasi akses SSO My UNPAM...';
      } else if (lower.contains('otp') || lower.contains('verify')) {
        _currentStepText =
            'Tahap 1/3: Masukkan 6 digit kode OTP dari Telegram Anda.';
      } else if (SsoAuthModal.isPostOtpSatuDashboard(url)) {
        _currentStepText =
            'Satu UNPAM berhasil! Menyambungkan My UNPAM & Mentari otomatis...';
      } else {
        _currentStepText =
            'Tahap 1/3: Masuk akun Satu UNPAM & selesaikan OTP Telegram.';
      }
    });
  }

  Future<void> _handleSsoStatus(String status) async {
    if (!mounted || _finished) return;
    if (status.startsWith('sso_verified:')) {
      final ticket = status.substring('sso_verified:'.length).trim();
      if (ticket.isNotEmpty) {
        await _storage.saveSatuUnpamSsoTicket(ticket);
      }
      if (!mounted || _finished) return;
      setState(() {
        _satuDone = true;
        _currentStepText =
            'OTP berhasil! Menyambungkan My UNPAM & Mentari otomatis...';
      });
      // Beri jeda singkat agar SPA Satu UNPAM selesai menyimpan cookie/token lokal sebelum redirect
      await Future.delayed(const Duration(milliseconds: 650));
      if (mounted && !_finished && !_myUnpamDone && !_startedMyUnpamHandoff) {
        await _triggerMyUnpamHandoff();
      }
      return;
    }

    setState(() {
      if (status == 'clicked_myunpam') {
        _currentStepText = 'Tahap 2/3: Membuka My UNPAM...';
      } else if (status == 'clicked_mentari') {
        _currentStepText = 'Tahap 3/3: Membuka Mentari LMS...';
      } else if (status == 'clicked_proceed') {
        _currentStepText = _startedMentariHandoff
            ? 'Tahap 3/3: Mengonfirmasi redirect ke Mentari LMS...'
            : 'Tahap 2/3: Mengonfirmasi redirect ke My UNPAM...';
      }
    });
  }

  Future<void> _onPageFinished(String url) async {
    await _captureRuntimeUserAgent();
    if (_finished || !mounted) return;
    final lower = url.toLowerCase();
    try {
      if (lower.contains('mentari.unpam.ac.id')) {
        await _controller.runJavaScript(MentariScripts.tokenSniffer);
      } else {
        await _controller.runJavaScript(MyUnpamScripts.tokenSniffer);
      }

      if (lower.contains('satu.unpam.ac.id') ||
          lower.contains('satu.sasmitagroup.org')) {
        // Selalu pasang shim window.open + auto-confirm /domain-confirm di Satu UNPAM
        await _controller.runJavaScript(
          MyUnpamScripts.satuUnpamNavigatorForTarget(target: 'confirm_only'),
        );

        if (lower.contains('/login')) {
          await _controller.runJavaScript(
            MyUnpamScripts.loginCredentialObserver,
          );
          if (!mounted) return;
          final bioProv = context.read<BiometricProvider>();
          if (!_attemptedAutoBiometric &&
              bioProv.hasSavedCredentials &&
              bioProv.isAutoLoginEnabled) {
            _attemptedAutoBiometric = true;
            unawaited(
              _fillFromBiometricVault(autoSubmit: true, silentIfEmpty: true),
            );
          } else if (!_prefilledInitialNim &&
              widget.initialNim != null &&
              widget.initialNim!.trim().isNotEmpty) {
            _prefilledInitialNim = true;
            await _controller.runJavaScript(
              MyUnpamScripts.fillLogin(
                widget.initialNim!.trim(),
                '',
                autoSubmit: false,
              ),
            );
          }
        }
      }

      await _pollWebViewForSession();
    } catch (e) {
      debugPrint('[SsoAuthModal] onPageFinished error: $e');
    }
  }

  Future<void> _triggerMyUnpamHandoff() async {
    if (_startedMyUnpamHandoff || _myUnpamDone || _finished || !mounted) return;
    _startedMyUnpamHandoff = true;
    _handoffStartedAt = DateTime.now();
    setState(() {
      _satuDone = true;
      _currentStepText = 'Tahap 2/3: Menghubungkan My UNPAM otomatis...';
    });
    await _controller.loadRequest(
      Uri.parse('${ApiConstants.myUnpamBaseUrl}/api/loginsso'),
    );
  }

  Future<void> _triggerMentariHandoff() async {
    if (_startedMentariHandoff || _mentariDone || _finished || !mounted) return;
    _startedMentariHandoff = true;
    _handoffStartedAt = DateTime.now();
    setState(() {
      _myUnpamDone = true;
      _currentStepText = 'Tahap 3/3: Menghubungkan Mentari LMS otomatis...';
    });
    await _controller.loadRequest(
      Uri.parse('${ApiConstants.mentariBaseUrl}/api/loginsso'),
    );
  }

  Future<void> _handlePortalTokenMessage(String message) async {
    if (_finished || !mounted) return;
    final url = (await _controller.currentUrl() ?? '').toLowerCase();
    if (url.contains('/login') ||
        url.contains('/otp') ||
        url.contains('challenges.cloudflare.com')) {
      return;
    }

    try {
      final payload = jsonDecode(message) as Map<String, dynamic>;
      final token = PortalTokenUtils.cleanToken(payload['token']?.toString());
      if (PortalTokenUtils.isPlaceholderOrInvalid(token) ||
          !PortalTokenUtils.isTokenFresh(token)) {
        return;
      }

      if (url.contains('my.unpam.ac.id') &&
          PortalTokenUtils.isValidMyUnpamToken(token)) {
        await _session.captureToken(
          jsonEncode({'host': 'my.unpam.ac.id', 'token': token}),
        );
        if (!mounted) return;
        setState(() {
          _satuDone = true;
          _myUnpamDone = true;
        });
        if (_mentariDone) {
          await _finishSessionSuccess();
        } else {
          await _triggerMentariHandoff();
        }
      } else if (SsoAuthModal.isPostOtpSatuDashboard(url) &&
          PortalTokenUtils.isValidSatuUnpamToken(token)) {
        await _storage.saveSatuUnpamToken(token);
        if (!mounted) return;
        setState(() => _satuDone = true);
        if (!_myUnpamDone) {
          await _triggerMyUnpamHandoff();
        } else if (!_mentariDone) {
          await _triggerMentariHandoff();
        }
      }
    } catch (err) {
      AppLogger.warn('SsoAuthModal', err);
    }
  }

  Future<void> _handleMentariTokenMessage(String message) async {
    if (_finished || !mounted) return;
    final url = (await _controller.currentUrl() ?? '').toLowerCase();
    if (url.contains('/login') || url.contains('challenges.cloudflare.com')) {
      return;
    }

    try {
      final payload = jsonDecode(message) as Map<String, dynamic>;
      final token = PortalTokenUtils.cleanToken(payload['token']?.toString());
      if (!PortalTokenUtils.isValidMentariToken(token) ||
          !PortalTokenUtils.isTokenFresh(token)) {
        return;
      }

      await _storage.saveMentariToken(token);
      if (!mounted) return;
      setState(() {
        _satuDone = true;
        _mentariDone = true;
      });
      if (_myUnpamDone) {
        await _finishSessionSuccess();
      } else if (!_startedMyUnpamHandoff) {
        await _triggerMyUnpamHandoff();
      }
    } catch (err) {
      AppLogger.warn('SsoAuthModal', err);
    }
  }

  Future<void> _pollWebViewForSession() async {
    if (_finished || !mounted) return;
    try {
      final url = (await _controller.currentUrl() ?? '').trim();
      final lower = url.toLowerCase();
      if (lower.isEmpty ||
          lower.contains('challenges.cloudflare.com') ||
          lower.contains('/login') ||
          lower.contains('/otp')) {
        return;
      }

      if (lower.contains('domain-confirm')) {
        await _controller.runJavaScript(
          MyUnpamScripts.satuUnpamNavigatorForTarget(target: 'confirm_only'),
        );
        if (mounted) setState(() {});
        return;
      }

      if (lower.contains('mentari.unpam.ac.id')) {
        final raw = await _controller.runJavaScriptReturningResult(
          MentariScripts.extractStoredJwtJs,
        );
        final token = PortalTokenUtils.cleanToken(_decodeJsString(raw));
        if (PortalTokenUtils.isValidMentariToken(token) &&
            PortalTokenUtils.isTokenFresh(token)) {
          await _storage.saveMentariToken(token);
          if (!mounted) return;
          setState(() {
            _satuDone = true;
            _mentariDone = true;
          });
          if (_myUnpamDone) {
            await _finishSessionSuccess();
          } else {
            await _triggerMyUnpamHandoff();
          }
        } else if (mounted) {
          setState(() {});
        }
        return;
      }

      if (lower.contains('my.unpam.ac.id')) {
        final raw = await _controller.runJavaScriptReturningResult(
          MyUnpamScripts.extractStoredJwtJs,
        );
        final token = PortalTokenUtils.cleanToken(_decodeJsString(raw));
        if (PortalTokenUtils.isValidMyUnpamToken(token) &&
            PortalTokenUtils.isTokenFresh(token)) {
          await _session.captureToken(
            jsonEncode({'host': 'my.unpam.ac.id', 'token': token}),
          );
          if (!mounted) return;
          setState(() {
            _satuDone = true;
            _myUnpamDone = true;
          });
          if (_mentariDone) {
            await _finishSessionSuccess();
          } else {
            await _triggerMentariHandoff();
          }
        } else if (!_clearedStaleMyUnpamToken &&
            token.isNotEmpty &&
            !lower.contains('loginsso')) {
          _clearedStaleMyUnpamToken = true;
          await _controller.runJavaScript(
            MyUnpamScripts.clearExpiredMyUnpamStorageJs,
          );
          await _controller.loadRequest(
            Uri.parse('${ApiConstants.myUnpamBaseUrl}/api/loginsso'),
          );
        } else if (mounted) {
          setState(() {});
        }
        return;
      }

      if (SsoAuthModal.isPostOtpSatuDashboard(url)) {
        final raw = await _controller.runJavaScriptReturningResult(
          MyUnpamScripts.extractStoredJwtJs,
        );
        final token = PortalTokenUtils.cleanToken(_decodeJsString(raw));
        if (PortalTokenUtils.isValidSatuUnpamToken(token) &&
            PortalTokenUtils.isTokenFresh(token)) {
          await _storage.saveSatuUnpamToken(token);
          if (!mounted) return;
          setState(() => _satuDone = true);
          if (!_myUnpamDone) {
            await _triggerMyUnpamHandoff();
          } else if (!_mentariDone) {
            await _triggerMentariHandoff();
          }
        }
      }
    } catch (err) {
      AppLogger.warn('SsoAuthModal', err);
    }
  }

  Future<void> _finishSessionSuccess() async {
    if (_finished || !mounted) return;
    _finished = true;
    _tokenPollTimer?.cancel();

    setState(() {
      _currentStepText = 'Satu UNPAM, My UNPAM & Mentari berhasil terhubung!';
    });

    await _captureRuntimeUserAgent();
    await _session.syncCookies();
    if (_myUnpamDone || _satuDone) {
      _session.markConnected();
    }

    if (mounted) {
      try {
        unawaited(context.read<AcademicPortalProvider>().refreshAll());
        unawaited(
          context.read<ScheduleProvider>().syncScheduleWithPortal(
                forceRefresh: true,
              ),
        );
        unawaited(
          context.read<MentariProvider>().fetchCourses(forceRefresh: true),
        );
      } catch (err) {
        AppLogger.warn('SsoAuthModal', err);
      }
    }

    await Future.delayed(const Duration(milliseconds: 350));
    if (mounted) Navigator.of(context).pop(true);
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

  String _contextualGuideText() {
    if (!_satuDone) {
      return '1) Login Satu UNPAM + OTP. Setelah masuk dashboard, lanjut klik My UNPAM & Mentari.';
    }
    if (!_myUnpamDone) {
      return '2) Jika belum berpindah otomatis, klik kartu My UNPAM di dashboard agar data akademik sinkron.';
    }
    if (!_mentariDone) {
      return '3) My UNPAM aktif! Sekarang klik kartu Mentari (jika belum otomatis) agar data LMS dapat diambil.';
    }
    return 'Ketiga portal sudah terhubung penuh. Menyinkronkan data...';
  }

  Widget _stepChip(String label, bool done, AppColorTokens colors) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
          size: 14,
          color: done ? AppTheme.successGreen : colors.textMuted,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: done ? FontWeight.w700 : FontWeight.w500,
            color: done ? AppTheme.successGreen : colors.textMuted,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final bioProv = context.watch<BiometricProvider>();
    final partialConnected = _myUnpamDone || _mentariDone;
    final handoffTimedOut = _handoffStartedAt != null &&
        DateTime.now().difference(_handoffStartedAt!) > _handoffFallbackGrace;
    final showFallbackFinishBar =
        partialConnected && handoffTimedOut && !_finished;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () =>
              Navigator.of(context).pop(_myUnpamDone && _mentariDone),
          tooltip: 'Tutup',
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Masuk Satu UNPAM (SSO)',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            Text(
              _currentStepText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Color(0xFFDCE4FC)),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Tutorial Login',
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: () =>
                showLoginTutorialDialog(context, prefs: _storage.rawPreferences),
          ),
          if (bioProv.hasSavedCredentials)
            IconButton(
              tooltip: 'Isi Otomatis NIM & Password (Biometric)',
              icon: const Icon(Icons.fingerprint_rounded),
              onPressed: () => _fillFromBiometricVault(autoSubmit: true),
            ),
          IconButton(
            tooltip: 'Muat Ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              setState(() => _loadError = null);
              _controller.reload();
            },
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: colors.surfaceAlt,
                border: Border(bottom: BorderSide(color: colors.border)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _stepChip('1. Satu UNPAM', _satuDone, colors),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 15,
                    color: colors.textMuted,
                  ),
                  _stepChip('2. My UNPAM', _myUnpamDone, colors),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 15,
                    color: colors.textMuted,
                  ),
                  _stepChip('3. Mentari', _mentariDone, colors),
                ],
              ),
            ),
            if (_showGuideBanner && !_finished)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
                decoration: BoxDecoration(
                  color: Color.lerp(
                    colors.surface,
                    context.appColors.accent,
                    0.08,
                  )!,
                  border: Border(bottom: BorderSide(color: colors.border)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: context.appColors.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _contextualGuideText(),
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.3,
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 32),
                      ),
                      onPressed: () => showLoginTutorialDialog(
                        context,
                        prefs: _storage.rawPreferences,
                      ),
                      child: const Text(
                        'Panduan',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      padding: EdgeInsets.zero,
                      tooltip: 'Tutup panduan singkat',
                      icon: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: colors.textMuted,
                      ),
                      onPressed: () => setState(() => _showGuideBanner = false),
                    ),
                  ],
                ),
              ),
            if (_isLoading)
              LinearProgressIndicator(
                value: _progress > 0 ? _progress / 100.0 : null,
                minHeight: 3,
                backgroundColor: colors.surfaceAlt,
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
                              _controller.reload();
                            },
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Muat Ulang'),
                          ),
                        ],
                      ),
                    ),
                  if (_finished)
                    Container(
                      color: colors.surface,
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
                            'Semua Portal Terhubung!',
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
            if (showFallbackFinishBar)
              Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _myUnpamDone && !_mentariDone
                            ? 'My UNPAM sudah aktif, koneksi Mentari sedang lambat. Anda bisa lanjutkan.'
                            : 'Mentari sudah aktif, koneksi My UNPAM sedang lambat. Anda bisa lanjutkan.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: _finishSessionSuccess,
                      icon: const Icon(Icons.check_rounded, size: 16),
                      label: const Text('Lanjutkan'),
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
