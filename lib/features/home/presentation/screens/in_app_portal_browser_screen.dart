import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../../../../core/constants/mentari_scripts.dart';
import '../../../../core/constants/my_unpam_scripts.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../theme/app_theme.dart';
import '../../../academic/data/my_unpam_session.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
import 'package:unpam_mobile/core/utils/app_logger.dart';
@immutable
class CapturedApiLog {
  final DateTime timestamp;
  final String method;
  final String url;
  final int status;
  final String requestBody;
  final String responsePreview;

  const CapturedApiLog({
    required this.timestamp,
    required this.method,
    required this.url,
    required this.status,
    required this.requestBody,
    required this.responsePreview,
  });

  Map<String, dynamic> toJson() => {
        'ts': timestamp.toIso8601String(),
        'method': method,
        'url': url,
        'status': status,
        if (requestBody.isNotEmpty) 'requestBody': requestBody,
        if (responsePreview.isNotEmpty) 'responsePreview': responsePreview,
      };
}

/// Dedicated in-app browser for Satu UNPAM web portals, with an optional
/// API Network Sniffer mode to capture real Mentari Quiz/Forum endpoints.
class InAppPortalBrowserScreen extends StatefulWidget {
  final String title;
  final String initialUrl;
  final bool enableApiSniffer;

  const InAppPortalBrowserScreen({
    super.key,
    required this.title,
    required this.initialUrl,
    this.enableApiSniffer = false,
  });

  @override
  State<InAppPortalBrowserScreen> createState() =>
      _InAppPortalBrowserScreenState();
}

class _InAppPortalBrowserScreenState extends State<InAppPortalBrowserScreen> {
  static const String _snifferChannel = 'ThePamsApiSniffer';

  late final WebViewController _controller;
  late bool _snifferActive;
  double _progress = 0;
  String _currentUrl = '';
  final List<CapturedApiLog> _logs = [];

  static const String _snifferJs = r'''
(function() {
  if (window.__thePamsApiSnifferAttached) return;
  window.__thePamsApiSnifferAttached = true;

  function shouldLog(url) {
    if (!url || typeof url !== 'string') return false;
    var lower = url.toLowerCase();
    if (/\.(png|jpg|jpeg|svg|woff2?|css|ico|gif|webp|js)(\?|$)/i.test(lower)) return false;
    return lower.indexOf('/api/') !== -1 ||
      lower.indexOf('quiz') !== -1 ||
      lower.indexOf('forum') !== -1 ||
      lower.indexOf('soal') !== -1 ||
      lower.indexOf('diskusi') !== -1 ||
      lower.indexOf('tugas') !== -1 ||
      lower.indexOf('assign') !== -1 ||
      lower.indexOf('attempt') !== -1;
  }

  function sanitizeBody(raw) {
    if (!raw) return '';
    var s = typeof raw === 'string' ? raw : '';
    if (s.toLowerCase().indexOf('password') !== -1) return '<REDACTED_CREDENTIALS>';
    return s.slice(0, 1200);
  }

  function emit(entry) {
    try {
      if (window.ThePamsApiSniffer) {
        window.ThePamsApiSniffer.postMessage(JSON.stringify(entry));
      }
    } catch (e) {}
  }

  var origFetch = window.fetch;
  window.fetch = function(input, init) {
    var url = typeof input === 'string' ? input : (input && input.url ? input.url : '');
    var method = (init && init.method) || (input && input.method) || 'GET';
    var reqBody = sanitizeBody(init && init.body ? String(init.body) : '');
    return origFetch.apply(this, arguments).then(function(res) {
      if (shouldLog(url)) {
        try {
          res.clone().text().then(function(txt) {
            emit({
              method: method.toUpperCase(),
              url: url,
              status: res.status,
              requestBody: reqBody,
              responsePreview: (txt || '').slice(0, 1800)
            });
          }).catch(function() {});
        } catch (e) {}
      }
      return res;
    });
  };

  var origOpen = XMLHttpRequest.prototype.open;
  var origSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open = function(method, url) {
    this.__tpMethod = method ? String(method).toUpperCase() : 'GET';
    this.__tpUrl = url ? String(url) : '';
    return origOpen.apply(this, arguments);
  };
  XMLHttpRequest.prototype.send = function(body) {
    var self = this;
    var reqBody = sanitizeBody(body ? String(body) : '');
    this.addEventListener('loadend', function() {
      if (shouldLog(self.__tpUrl)) {
        emit({
          method: self.__tpMethod || 'GET',
          url: self.__tpUrl || '',
          status: self.status || 0,
          requestBody: reqBody,
          responsePreview: String(self.responseText || '').slice(0, 1800)
        });
      }
    });
    return origSend.apply(this, arguments);
  };
})();
''';

  @override
  void initState() {
    super.initState();
    _snifferActive = widget.enableApiSniffer;
    _currentUrl = widget.initialUrl;

    // Gunakan User-Agent asli Android System WebView agar cookie Cloudflare cf_clearance tetap sinkron,
    // serta tangkap token baru bila pengguna mengakses portal My UNPAM / Mentari di dalam browser ini.
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        _snifferChannel,
        onMessageReceived: (msg) => _handleSniffedMessage(msg.message),
      )
      ..addJavaScriptChannel(
        MyUnpamScripts.tokenChannel,
        onMessageReceived: (msg) => _syncCapturedToken(msg.message),
      )
      ..addJavaScriptChannel(
        MentariScripts.tokenChannel,
        onMessageReceived: (msg) => _syncCapturedMentariToken(msg.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p / 100.0);
          },
          onPageStarted: (url) {
            if (mounted) setState(() => _currentUrl = url);
          },
          onPageFinished: (url) async {
            if (mounted) setState(() => _currentUrl = url);
            await _syncPortalSessionFromPage(url);
            if (_snifferActive) {
              await _injectSniffer();
            }
          },
        ),
      );

    final platformCtrl = _controller.platform;
    final platformCookies = WebViewCookieManager().platform;
    if (platformCtrl is AndroidWebViewController &&
        platformCookies is AndroidWebViewCookieManager) {
      platformCookies.setAcceptThirdPartyCookies(platformCtrl, true);
    }

    _controller.loadRequest(Uri.parse(widget.initialUrl));
  }

  Future<void> _syncCapturedToken(String message) async {
    if (!mounted) return;
    final session = context.read<MyUnpamSession>();
    try {
      await session.captureToken(message);
      await session.syncCookies();
    } catch (err) {
      AppLogger.warn('InAppPortalBrowserScreen', err);
    }
  }

  Future<void> _syncCapturedMentariToken(String message) async {
    if (!mounted) return;
    final storage = context.read<StorageService>();
    final session = context.read<MyUnpamSession>();
    try {
      final payload = jsonDecode(message) as Map<String, dynamic>;
      final token = (payload['token'] ?? '').toString().trim();
      if (token.isNotEmpty) {
        await storage.saveMentariToken(token);
        await session.syncCookies();
      }
    } catch (err) {
      AppLogger.warn('InAppPortalBrowserScreen', err);
    }
  }

  Future<void> _syncPortalSessionFromPage(String url) async {
    if (!mounted) return;
    final storage = context.read<StorageService>();
    final lower = url.toLowerCase();
    try {
      final rawUa = await _controller.runJavaScriptReturningResult(
        'navigator.userAgent',
      );
      final ua = rawUa.toString().replaceAll('"', '').trim();
      if (ua.isNotEmpty && ua != 'null') {
        await storage.saveRuntimeUserAgent(ua);
      }

      if (lower.contains('mentari.unpam.ac.id')) {
        await _controller.runJavaScript(MentariScripts.tokenSniffer);
      } else if (lower.contains('unpam.ac.id')) {
        await _controller.runJavaScript(MyUnpamScripts.tokenSniffer);
      }
    } catch (err) {
      AppLogger.warn('InAppPortalBrowserScreen', err);
    }
  }

  Future<void> _injectSniffer() async {
    try {
      await _controller.runJavaScript(_snifferJs);
    } catch (e) {
      debugPrint('[InAppPortalBrowser] Failed injecting API sniffer: $e');
    }
  }

  void _handleSniffedMessage(String raw) {
    if (!mounted) return;
    try {
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) return;
      final log = CapturedApiLog(
        timestamp: DateTime.now(),
        method: (map['method'] ?? 'GET').toString(),
        url: (map['url'] ?? '').toString(),
        status: (map['status'] as num?)?.toInt() ?? 0,
        requestBody: (map['requestBody'] ?? '').toString(),
        responsePreview: (map['responsePreview'] ?? '').toString(),
      );
      setState(() {
        _logs.insert(0, log);
        if (_logs.length > 60) {
          _logs.removeLast();
        }
      });
    } catch (e) {
      debugPrint('[InAppPortalBrowser] Sniffer parse error: $e');
    }
  }

  Future<void> _copyAllLogs() async {
    final jsonStr = const JsonEncoder.withIndent('  ')
        .convert(_logs.map((e) => e.toJson()).toList());
    await Clipboard.setData(ClipboardData(text: jsonStr));
    if (!mounted) return;
    ThePamsToast.success(context, '${_logs.length} log API berhasil disalin ke clipboard!');
  }

  void _showSnifferSheet() {
    final colors = context.appColors;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.35,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  const Icon(Icons.radar_rounded, color: AppTheme.accentGold),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Mentari API Sniffer (${_logs.length})',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          'Buka 1 Pretest/Posttest & 1 Forum di web, lalu salin log-nya.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_logs.isNotEmpty)
                    IconButton(
                      tooltip: 'Hapus log',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () {
                        setState(() => _logs.clear());
                        Navigator.pop(ctx);
                      },
                    ),
                ],
              ),
            ),
            if (_logs.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _copyAllLogs,
                    icon: const Icon(Icons.copy_all_rounded, size: 18),
                    label: const Text('Salin Semua Endpoint JSON'),
                  ),
                ),
              ),
            Expanded(
              child: _logs.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Belum ada API terekam.\nLogin lalu klik mata kuliah → buka Pretest/Posttest atau Forum Diskusi.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.textMuted),
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      itemCount: _logs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final item = _logs[index];
                        final isOk = item.status >= 200 && item.status < 300;
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colors.surfaceAlt,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: colors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isOk
                                          ? AppTheme.successGreen
                                          : AppTheme.dangerRed,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '${item.method} ${item.status}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      item.url,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: colors.textPrimary,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              if (item.requestBody.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'REQ: ${item.requestBody}',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                              if (item.responsePreview.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'RES: ${item.responsePreview}',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final host = Uri.tryParse(_currentUrl)?.host ?? '';
    return Scaffold(
      body: Column(
        children: [
          CampusCurvedHeader(
            title: widget.title,
            subtitle: host.isNotEmpty ? host : 'Portal Web Resmi UNPAM',
            showBackButton: true,
            actions: [
              if (widget.enableApiSniffer && _snifferActive)
                TextButton.icon(
                  onPressed: _showSnifferSheet,
                  icon: const Icon(
                    Icons.radar_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                  label: Text(
                    'API (${_logs.length})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              IconButton(
                tooltip: 'Muat ulang',
                icon: const Icon(
                  Icons.refresh_rounded,
                  size: 20,
                  color: Colors.white,
                ),
                onPressed: () => _controller.reload(),
              ),
              IconButton(
                tooltip: 'Buka di Browser Luar',
                icon: const Icon(
                  Icons.open_in_new_rounded,
                  size: 20,
                  color: Colors.white,
                ),
                onPressed: () async {
                  final uri = Uri.tryParse(_currentUrl);
                  if (uri != null && await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
              ),
            ],
          ),
          if (_progress > 0 && _progress < 1)
            LinearProgressIndicator(
              value: _progress,
              minHeight: 2.5,
              color: context.appColors.accent,
            ),
          Expanded(child: WebViewWidget(controller: _controller)),
        ],
      ),
    );
  }
}
