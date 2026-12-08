import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../../features/mentari/data/mentari_service.dart';
import '../../features/mentari/data/mentari_web_fetcher.dart';
import '../../theme/app_theme.dart';
import '../services/storage_service.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';
/// Exception khusus saat request REST API dihadang oleh Cloudflare Managed Challenge / Turnstile.
class CloudflareChallengeException implements Exception {
  final String targetUrl;
  final String message;

  const CloudflareChallengeException({
    required this.targetUrl,
    this.message = 'Pemeriksaan keamanan diperlukan sebelum melanjutkan.',
  });

  @override
  String toString() => message;
}

/// Layar penuh yang menampilkan portal kampus / kotak verifikasi keamanan resmi
/// agar pengguna dapat menyelesaikannya langsung di WebView yang terlihat.
/// Dilengkapi penanganan `onHttpError`, watchdog pemulihan layar putih kosong,
/// dan reset sesi `MentariWebFetcher` otomatis saat kembali ke aplikasi.
class CloudflareClearanceModal extends StatefulWidget {
  final String targetUrl;
  final String portalTitle;

  const CloudflareClearanceModal({
    super.key,
    required this.targetUrl,
    this.portalTitle = 'Portal Kampus UNPAM',
  });

  /// Deteksi apakah respons HTTP merupakan halaman tantangan Cloudflare Turnstile / WAF.
  static bool isCloudflareChallenge({
    int? statusCode,
    String? body,
    Map<String, dynamic>? headers,
  }) {
    if (headers != null) {
      for (final entry in headers.entries) {
        if (entry.key.toLowerCase() == 'cf-mitigated' &&
            entry.value.toString().toLowerCase().contains('challenge')) {
          return true;
        }
      }
    }

    if (statusCode != 403 && statusCode != 503 && statusCode != 429) {
      return false;
    }

    final lowerBody = (body ?? '').toLowerCase();
    return lowerBody.contains('just a moment') ||
        lowerBody.contains('tunggu sebentar') ||
        lowerBody.contains('challenges.cloudflare.com') ||
        lowerBody.contains('cf-turnstile') ||
        lowerBody.contains('cf_chl_opt') ||
        lowerBody.contains('attention required! | cloudflare') ||
        lowerBody.contains('ray id');
  }

  /// Normalisasi URL awal agar aman dimuat di WebView.
  static Uri resolveInitialUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null || !parsed.hasScheme) {
      return Uri.parse('https://mentari.unpam.ac.id/login');
    }
    return parsed;
  }

  /// Parse hasil `runJavaScriptReturningResult` dari WebView secara aman.
  /// Di Android `webview_flutter`, string JSON sering datang dalam bentuk
  /// double-encoded (`"{\"isChallenge\":false,\"bodyReady\":true}"`).
  static Map<String, dynamic>? parseClearancePayload(Object? raw) {
    if (raw == null) return null;
    dynamic decoded = raw;
    for (var i = 0; i < 3; i++) {
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
      if (decoded is String) {
        final trimmed = decoded.trim();
        if (trimmed.isEmpty || trimmed == 'null') return null;
        try {
          decoded = jsonDecode(trimmed);
          continue;
        } catch (_) {
          return null;
        }
      }
      break;
    }
    return null;
  }

  static Future<bool?> show(
    BuildContext context, {
    required String targetUrl,
    String portalTitle = 'Portal Kampus UNPAM',
  }) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (ctx) => CloudflareClearanceModal(
          targetUrl: targetUrl,
          portalTitle: portalTitle,
        ),
      ),
    );
  }

  /// Mengunduh berkas langsung melalui WebView (same-origin fetch + blob)
  /// agar melewati pemeriksaan TLS/Cloudflare yang menolak klien HTTP Dart.
  static Future<({Uint8List bytes, String? fileName})?> downloadViaWebView(
    BuildContext context, {
    required String targetUrl,
    String portalTitle = 'Mengunduh Lampiran...',
  }) {
    return Navigator.of(context).push<({Uint8List bytes, String? fileName})>(
      MaterialPageRoute<({Uint8List bytes, String? fileName})>(
        fullscreenDialog: true,
        builder: (ctx) => _WebViewDownloadModal(
          targetUrl: targetUrl,
          portalTitle: portalTitle,
        ),
      ),
    );
  }

  @override
  State<CloudflareClearanceModal> createState() =>
      _CloudflareClearanceModalState();
}

class _CloudflareClearanceModalState extends State<CloudflareClearanceModal> {
  late final WebViewController _controller;
  late Uri _currentTargetUri;
  Timer? _pollTimer;
  Timer? _blankWatchdog;
  Timer? _challengeWatchdog;
  bool _hasPromptedReset = false;
  int _progress = 0;
  bool _isLoading = true;
  bool _pageFinishedOnce = false;
  int _stableClearCount = 0;
  bool _isResettingIncognito = false;
  bool _isCleared = false;
  bool _showBlankRecovery = false;
  String? _loadError;
  String _statusMessage = 'Memuat halaman portal...';

  @override
  void initState() {
    super.initState();
    _currentTargetUri =
        CloudflareClearanceModal.resolveInitialUrl(widget.targetUrl);

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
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
            _blankWatchdog?.cancel();
            _stableClearCount = 0;
            setState(() {
              _loadError = null;
              _showBlankRecovery = false;
              _isLoading = true;
            });
          },
          onPageFinished: (_) {
            _pageFinishedOnce = true;
            _armBlankWatchdog();
            _checkClearance();
          },
          onHttpError: (error) {
            final code = error.response?.statusCode ?? 0;
            // 403/503/429 bisa jadi halaman Challenge resmi yang sedang tampil di WebView.
            // Laporkan error jaringan/server 5xx non-challenge agar tidak tampil putih diam.
            if (!mounted || code < 500 || code == 503) return;
            setState(() {
              _isLoading = false;
              _loadError =
                  'Server portal sedang bermasalah (HTTP $code). Silakan coba muat ulang beberapa saat lagi.';
              _statusMessage = 'Portal tidak merespons (HTTP $code).';
            });
          },
          onWebResourceError: (error) {
            if (!mounted || error.isForMainFrame != true) return;
            setState(() {
              _isLoading = false;
              _loadError =
                  'Halaman gagal dimuat (${error.description}). Pastikan koneksi internet aktif lalu tekan Muat Ulang.';
              _statusMessage = 'Gagal memuat halaman pemeriksaan keamanan.';
            });
          },
        ),
      );

    // Wajib di Android agar iframe verifikasi dapat merender kotak centang dan cookie sesi.
    final platformController = _controller.platform;
    final platformCookies = WebViewCookieManager().platform;
    if (platformController is AndroidWebViewController &&
        platformCookies is AndroidWebViewCookieManager) {
      platformCookies.setAcceptThirdPartyCookies(platformController, true);
    }

    _controller.loadRequest(_currentTargetUri);

    _pollTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      if (_pageFinishedOnce) {
        _checkClearance();
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _blankWatchdog?.cancel();
    _challengeWatchdog?.cancel();
    super.dispose();
  }

  void _armChallengeWatchdog() {
    if (_hasPromptedReset || _challengeWatchdog?.isActive == true) return;
    _challengeWatchdog = Timer(const Duration(seconds: 18), () {
      if (!mounted || _isCleared || _isResettingIncognito || _hasPromptedReset) {
        return;
      }
      _promptResetSessionDialog();
    });
  }

  Future<void> _promptResetSessionDialog() async {
    if (_hasPromptedReset || _isCleared || !mounted) return;
    _hasPromptedReset = true;
    final shouldReset = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.appColors;
        return AlertDialog(
          backgroundColor: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Row(
            children: [
              const Icon(Icons.restart_alt_rounded, color: AppTheme.accentGold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cloudflare Perlu Reset Sesi?',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'Verifikasi Cloudflare tampak macet pada sesi lama. Reset sesi portal & cookie sekarang untuk memuat ulang dalam mode bersih (login OTP ulang)?\n\nSemua API Key AI Anda tetap aman dan tidak terhapus.',
            style: TextStyle(
              fontSize: 13,
              color: colors.textMuted,
              height: 1.45,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Nanti Dulu'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Reset Sesi (API Key Aman)'),
            ),
          ],
        );
      },
    );
    if (shouldReset == true && mounted) {
      await _resetIncognitoSession();
    }
  }

  void _armBlankWatchdog() {
    _blankWatchdog?.cancel();
    _blankWatchdog = Timer(const Duration(seconds: 7), () {
      if (!mounted || _isCleared || _loadError != null) return;
      _checkIfStillBlank();
    });
  }

  Future<void> _checkIfStillBlank() async {
    if (!mounted || _isCleared) return;
    try {
      final result = await _controller.runJavaScriptReturningResult(_probeJs);
      final parsed = CloudflareClearanceModal.parseClearancePayload(result);
      final isChallenge = parsed?['isChallenge'] == true;
      final bodyReady = parsed?['bodyReady'] == true;
      if (!isChallenge && !bodyReady && mounted) {
        setState(() {
          _showBlankRecovery = true;
          _statusMessage = 'Halaman belum merender konten. Coba bersihkan cache.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _showBlankRecovery = true);
      }
    }
  }

  Future<void> _reloadPage({
    bool clearCache = false,
    Uri? overrideUri,
  }) async {
    _blankWatchdog?.cancel();
    if (overrideUri != null) {
      _currentTargetUri = overrideUri;
    }
    setState(() {
      _loadError = null;
      _showBlankRecovery = false;
      _isLoading = true;
      _progress = 0;
      _pageFinishedOnce = false;
      _statusMessage = clearCache
          ? 'Membersihkan cache & memuat ulang...'
          : 'Memuat ulang halaman portal...';
    });
    if (clearCache) {
      try {
        await _controller.clearCache();
      } catch (err) {
        AppLogger.warn('CloudflareClearanceModal', err);
      }
    }
    if (!mounted) return;
    await _controller.loadRequest(_currentTargetUri);
  }

  static const String _probeJs = r'''
(function() {
  var title = (document.title || '').toLowerCase();
  var html = (document.documentElement ? document.documentElement.innerHTML : '').toLowerCase();
  var isChallenge = title.indexOf('just a moment') !== -1 ||
      title.indexOf('tunggu sebentar') !== -1 ||
      title.indexOf('attention required') !== -1 ||
      html.indexOf('cf_chl_opt') !== -1 ||
      html.indexOf('cf-turnstile') !== -1 ||
      !!document.querySelector('#challenge-form, #cf-challenge-running, #turnstile-wrapper, iframe[src*="challenges.cloudflare.com"], iframe[src*="turnstile"]');
  var textLen = document.body ? (document.body.innerText || '').trim().length : 0;
  var elemCount = document.body ? document.querySelectorAll('input, button, a, form, h1, h2, h3, nav, main').length : 0;
  var bodyReady = !!document.body && (textLen > 12 || elemCount >= 3);
  return JSON.stringify({
    isChallenge: isChallenge,
    bodyReady: bodyReady,
    cookie: document.cookie || '',
    href: location.href || ''
  });
})()
''';

  bool _isLoginOrOtpUrl(String href) {
    final uri = Uri.tryParse(href);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    return host.startsWith('sso.') ||
        host.startsWith('login.') ||
        path.contains('/login') ||
        path.contains('/otp') ||
        path.contains('/auth');
  }

  Future<void> _resetIncognitoSession() async {
    if (_isCleared || _isResettingIncognito || !mounted) return;
    _challengeWatchdog?.cancel();
    setState(() {
      _isResettingIncognito = true;
      _pageFinishedOnce = false;
      _stableClearCount = 0;
      _loadError = null;
      _showBlankRecovery = false;
      _isLoading = true;
      _statusMessage = 'Membersihkan cookie & cache (Mode Incognito)...';
    });
    try {
      final storage = context.read<StorageService>();
      await storage.clearPortalDataKeepAiKeys();
      await WebViewCookieManager().clearCookies();
      await _controller.clearCache();
      await _controller.clearLocalStorage();
      if (mounted) {
        Provider.of<MentariWebFetcher?>(context, listen: false)?.resetSession();
      }
      await _controller.loadRequest(_currentTargetUri);
    } catch (err) {
      AppLogger.warn('CloudflareClearanceModal', err);
    } finally {
      if (mounted) {
        setState(() {
          _isResettingIncognito = false;
          _statusMessage =
              'Sesi dibersihkan. Selesaikan Cloudflare & login/OTP bila diminta.';
        });
      }
    }
  }

  Future<void> _checkClearance() async {
    if (_isCleared || _isResettingIncognito || !mounted) return;

    try {
      final result = await _controller.runJavaScriptReturningResult(_probeJs);
      final parsed = CloudflareClearanceModal.parseClearancePayload(result);
      if (parsed == null) return;

      final isChallenge = parsed['isChallenge'] == true;
      final bodyReady = parsed['bodyReady'] == true;
      final href = (parsed['href'] ?? '').toString();

      if (isChallenge) {
        _armChallengeWatchdog();
      } else {
        _challengeWatchdog?.cancel();
      }
      if (isChallenge && _showBlankRecovery && mounted) {
        setState(() => _showBlankRecovery = false);
      }

      if (isChallenge || !_pageFinishedOnce || _isLoading || !bodyReady) {
        _stableClearCount = 0;
        if (mounted) {
          setState(() {
            _statusMessage = isChallenge
                ? 'Silakan selesaikan pemeriksaan keamanan Cloudflare di layar ini.'
                : 'Menunggu halaman portal selesai dimuat...';
          });
        }
        return;
      }

      // Jangan auto-close saat pengguna berada di halaman login / OTP (mis. setelah Mode Incognito).
      if (_isLoginOrOtpUrl(href)) {
        _stableClearCount = 0;
        if (mounted) {
          setState(() {
            _statusMessage =
                'Silakan selesaikan login / OTP di layar ini sampai masuk ke portal.';
          });
        }
        return;
      }

      // Pastikan halaman stabil 2x pengecekan berturut-turut agar tidak menutup terlalu cepat saat redirect.
      _stableClearCount++;
      if (_stableClearCount >= 2) {
        await _persistClearanceAndClose();
      } else if (mounted) {
        setState(() {
          _statusMessage = 'Memastikan sesi portal stabil...';
        });
      }
    } catch (err) {
      AppLogger.warn('CloudflareClearanceModal', err);
    }
  }

  Future<void> _persistClearanceAndClose() async {
    if (_isCleared || !mounted) return;
    _isCleared = true;
    _pollTimer?.cancel();
    _blankWatchdog?.cancel();
    _challengeWatchdog?.cancel();

    try {
      final storage = context.read<StorageService>();
      try {
        final rawUa = await _controller.runJavaScriptReturningResult(
          'navigator.userAgent',
        );
        final parsedUa = rawUa.toString().replaceAll('"', '').trim();
        if (parsedUa.isNotEmpty && parsedUa != 'null') {
          await storage.saveRuntimeUserAgent(parsedUa);
        }
      } catch (err) {
        AppLogger.warn('CloudflareClearanceModal', err);
      }

      final uri = _currentTargetUri;
      final cookies = await WebViewCookieManager().getCookies(domain: uri);
      if (cookies.isNotEmpty) {
        final serialized = cookies.map((c) => '${c.name}=${c.value}').join('; ');
        if (uri.host.contains('mentari')) {
          await storage.saveMentariCookies(serialized);
        } else if (uri.host.contains('my.unpam')) {
          await storage.saveMyUnpamCookies(serialized);
        } else if (uri.host.contains('satu.unpam')) {
          await storage.saveSatuUnpamCookies(serialized);
        }
        await storage.saveCookies(serialized);
      }

      if (mounted && uri.host.contains('mentari')) {
        Provider.of<MentariWebFetcher?>(context, listen: false)?.resetSession();
      }
    } catch (err) {
      AppLogger.warn('CloudflareClearanceModal', err);
    }

    if (!mounted) return;
    setState(() {
      _statusMessage = 'Pemeriksaan keamanan berhasil! Kembali ke aplikasi...';
    });

    await Future.delayed(const Duration(milliseconds: 280));
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Widget _buildWebView() {
    final gestureRecognizers = <Factory<OneSequenceGestureRecognizer>>{
      Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
    };
    final platformController = _controller.platform;
    if (platformController is AndroidWebViewController) {
      return WebViewWidget.fromPlatformCreationParams(
        params: AndroidWebViewWidgetCreationParams(
          controller: platformController,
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
    final isMentari = _currentTargetUri.host.contains('mentari');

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
            Text(
              'Verifikasi Keamanan (${widget.portalTitle})',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              _statusMessage,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: Colors.white70,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _reloadPage(clearCache: true),
            tooltip: 'Bersihkan Cache & Muat Ulang',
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
                  if (_showBlankRecovery && _loadError == null && !_isCleared)
                    Container(
                      color: colors.surface.withValues(alpha: 0.96),
                      padding: const EdgeInsets.all(24),
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.hourglass_empty_rounded,
                            color: colors.accent,
                            size: 46,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Halaman Portal Masih Kosong',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Cache WebView mungkin usang atau server portal sedang lambat merespons. Coba bersihkan cache lalu muat ulang.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: colors.textMuted,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            alignment: WrapAlignment.center,
                            children: [
                              FilledButton.icon(
                                onPressed: () => _reloadPage(clearCache: true),
                                icon: const Icon(
                                  Icons.cleaning_services_rounded,
                                  size: 17,
                                ),
                                label: const Text('Bersihkan Cache & Muat Ulang'),
                              ),
                              if (isMentari &&
                                  !_currentTargetUri.path.contains('login'))
                                OutlinedButton.icon(
                                  onPressed: () => _reloadPage(
                                    clearCache: true,
                                    overrideUri: Uri.parse(
                                      'https://mentari.unpam.ac.id/login',
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.login_rounded,
                                    size: 17,
                                  ),
                                  label: const Text('Buka Halaman Login'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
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
                            onPressed: () => _reloadPage(clearCache: true),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Muat Ulang'),
                          ),
                        ],
                      ),
                    ),
                  if (_isCleared)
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
                            'Pemeriksaan Keamanan Selesai!',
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
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(top: BorderSide(color: colors.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Jika Cloudflare gagal/macet, tekan Incognito untuk reset sesi bersih.',
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed:
                        _isResettingIncognito ? null : _resetIncognitoSession,
                    icon: const Icon(Icons.privacy_tip_outlined, size: 15),
                    label: const Text('Incognito'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _persistClearanceAndClose,
                    icon: const Icon(Icons.check_rounded, size: 16),
                    label: const Text('Lanjutkan'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      visualDensity: VisualDensity.compact,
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


class _WebViewDownloadModal extends StatefulWidget {
  final String targetUrl;
  final String portalTitle;

  const _WebViewDownloadModal({
    required this.targetUrl,
    required this.portalTitle,
  });

  @override
  State<_WebViewDownloadModal> createState() => _WebViewDownloadModalState();
}

class _WebViewDownloadModalState extends State<_WebViewDownloadModal> {
  late final WebViewController _controller;
  Timer? _pollTimer;
  bool _fetchStarted = false;
  bool _done = false;
  String _status = 'Menghubungkan ke server lampiran...';

  late final Uri _targetUri;
  late final Uri _originUri;

  @override
  void initState() {
    super.initState();
    _targetUri = CloudflareClearanceModal.resolveInitialUrl(widget.targetUrl);
    _originUri = Uri(
      scheme: _targetUri.scheme,
      host: _targetUri.host,
      port: _targetUri.hasPort ? _targetUri.port : null,
      path: '/robots.txt',
    );
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel(
        'ThePamsDownload',
        onMessageReceived: (msg) => _onDownloadPayload(msg.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (req) {
            final next = Uri.tryParse(req.url);
            if (next != null && next.hasScheme) {
              final host = next.host.toLowerCase();
              final isCloudflare = host.contains('cloudflare.com');
              final isLoginRedirect =
                  next.path.toLowerCase().contains('/login') ||
                      host.startsWith('sso.') ||
                      host.startsWith('login.');
              if (!isCloudflare &&
                  (isLoginRedirect || host != _targetUri.host.toLowerCase())) {
                Future<void>.microtask(_runSameOriginFetch);
                return NavigationDecision.prevent;
              }
            }
            return NavigationDecision.navigate;
          },
          onPageFinished: (_) => _checkAndFetch(),
        ),
      );

    final platformController = _controller.platform;
    final platformCookies = WebViewCookieManager().platform;
    if (platformController is AndroidWebViewController &&
        platformCookies is AndroidWebViewCookieManager) {
      platformCookies.setAcceptThirdPartyCookies(platformController, true);
    }

    _controller.loadRequest(_originUri);

    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 900),
      (_) => _checkAndFetch(),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkAndFetch() async {
    if (_done || _fetchStarted || !mounted) return;
    try {
      final raw = await _controller.runJavaScriptReturningResult(
        _CloudflareClearanceModalState._probeJs,
      );
      final parsed = CloudflareClearanceModal.parseClearancePayload(raw);
      if (parsed == null) return;
      final isChallenge = parsed['isChallenge'] == true;
      if (isChallenge) {
        if (mounted) {
          setState(() => _status = 'Selesaikan verifikasi keamanan di layar ini.');
        }
        return;
      }
      final href = (parsed['href'] ?? '').toString();
      final currentOrigin = Uri.tryParse(href)?.origin ?? '';
      if (currentOrigin != _originUri.origin) return;

      await _runSameOriginFetch();
    } catch (err) {
      AppLogger.warn('WebViewDownloadModal', err);
    }
  }

  Future<void> _runSameOriginFetch() async {
    if (_done || _fetchStarted || !mounted) return;
    _fetchStarted = true;
    if (mounted) {
      setState(() => _status = 'Mengunduh berkas lampiran...');
    }
    try {
      final escapedUrl = jsonEncode(widget.targetUrl);
      await _controller.runJavaScript('''
        (async () => {
          try {
            const res = await fetch($escapedUrl, { credentials: 'include' });
            if (!res.ok) {
              ThePamsDownload.postMessage(JSON.stringify({ error: 'HTTP ' + res.status, status: res.status }));
              return;
            }
            const disp = res.headers.get('content-disposition') || '';
            const blob = await res.blob();
            const r = new FileReader();
            r.onload = () => ThePamsDownload.postMessage(JSON.stringify({
              ok: true,
              disp: disp,
              dataUrl: String(r.result || '')
            }));
            r.onerror = () => ThePamsDownload.postMessage(JSON.stringify({ error: 'Gagal membaca berkas.' }));
            r.readAsDataURL(blob);
          } catch (e) {
            ThePamsDownload.postMessage(JSON.stringify({ error: String(e) }));
          }
        })();
      ''');
    } catch (err) {
      _fetchStarted = false;
      AppLogger.warn('WebViewDownloadModal', err);
    }
  }

  Future<void> _onDownloadPayload(String raw) async {
    if (_done || !mounted) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      if (map['ok'] != true) {
        _fetchStarted = false;
        setState(() => _status = 'Gagal: ${map['error'] ?? 'Unknown error'}');
        return;
      }
      final dataUrl = (map['dataUrl'] ?? '').toString();
      final comma = dataUrl.indexOf(',');
      if (comma == -1) {
        _fetchStarted = false;
        setState(() => _status = 'Format data unduhan tidak valid.');
        return;
      }
      final bytes = base64Decode(dataUrl.substring(comma + 1));
      if (MentariService.sniffFileExtension(bytes) == null) {
        _fetchStarted = false;
        setState(() {
          _status = 'Respons belum berupa berkas valid. Selesaikan verifikasi di layar ini.';
        });
        return;
      }
      String? fileName;
      final disp = (map['disp'] ?? '').toString();
      final star = RegExp(r"filename\*=UTF-8''([^;]+)", caseSensitive: false)
          .firstMatch(disp);
      final plain = RegExp(r'filename="?([^";]+)"?', caseSensitive: false)
          .firstMatch(disp);
      if (star != null) {
        fileName = Uri.decodeComponent(star.group(1)!.trim());
      } else if (plain != null) {
        fileName = plain.group(1)!.trim();
      }
      _done = true;
      _pollTimer?.cancel();
      try {
        final storage = context.read<StorageService>();
        final rawUa =
            await _controller.runJavaScriptReturningResult('navigator.userAgent');
        final parsedUa = rawUa.toString().replaceAll('"', '').trim();
        if (parsedUa.isNotEmpty && parsedUa != 'null') {
          await storage.saveRuntimeUserAgent(parsedUa);
        }
      } catch (err) {
        AppLogger.warn('WebViewDownloadModal', err);
      }
      if (!mounted) return;
      Navigator.of(context).pop((bytes: Uint8List.fromList(bytes), fileName: fileName));
    } catch (err) {
      _fetchStarted = false;
      AppLogger.warn('WebViewDownloadModal', err);
    }
  }

  Widget _buildWebView() {
    final gestureRecognizers = <Factory<OneSequenceGestureRecognizer>>{
      Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
    };
    final platformController = _controller.platform;
    if (platformController is AndroidWebViewController) {
      return WebViewWidget.fromPlatformCreationParams(
        params: AndroidWebViewWidgetCreationParams(
          controller: platformController,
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
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: Text(widget.portalTitle),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(null),
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: colors.surfaceAlt,
            child: Text(
              _status,
              style: TextStyle(fontSize: 12.5, color: colors.textMuted),
            ),
          ),
          Expanded(child: _buildWebView()),
        ],
      ),
    );
  }
}
