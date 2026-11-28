import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../theme/app_theme.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';
/// Preview langsung HTML / CSS / JS secara 100% offline dengan penangkap
/// `console.log` / `console.error` dan tombol layar penuh.
class HtmlLivePreviewCard extends StatefulWidget {
  final String htmlCode;
  final int runRevision;

  const HtmlLivePreviewCard({
    super.key,
    required this.htmlCode,
    required this.runRevision,
  });

  @override
  State<HtmlLivePreviewCard> createState() => _HtmlLivePreviewCardState();
}

class _HtmlLivePreviewCardState extends State<HtmlLivePreviewCard> {
  static const String _consoleChannel = 'ThePamsConsole';
  late final WebViewController _controller;
  final List<({String level, String message})> _logs = [];

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        _consoleChannel,
        onMessageReceived: (msg) {
          if (!mounted) return;
          try {
            final map = jsonDecode(msg.message) as Map<String, dynamic>;
            setState(() {
              _logs.add((
                level: (map['level'] ?? 'log').toString(),
                message: (map['text'] ?? '').toString(),
              ));
            });
          } catch (err) {
            AppLogger.warn('HtmlLivePreviewCard', err);
          }
        },
      );
    _loadHtml();
  }

  @override
  void didUpdateWidget(covariant HtmlLivePreviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.runRevision != widget.runRevision ||
        oldWidget.htmlCode != widget.htmlCode) {
      _loadHtml();
    }
  }

  String _injectConsoleBridge(String rawHtml) {
    const bridge = '''
<script>
(function(){
  function send(level, args) {
    try {
      var text = Array.prototype.slice.call(args).map(function(a){
        if (typeof a === 'object') { try { return JSON.stringify(a); } catch(e) { return String(a); } }
        return String(a);
      }).join(' ');
      window.$_consoleChannel.postMessage(JSON.stringify({ level: level, text: text }));
    } catch(e) {}
  }
  ['log','warn','error'].forEach(function(fn){
    var orig = console[fn];
    console[fn] = function(){ send(fn, arguments); if (orig) orig.apply(console, arguments); };
  });
  window.addEventListener('error', function(e){
    send('error', [e.message || 'Script error']);
  });
})();
</script>
''';
    final lower = rawHtml.toLowerCase();
    final headIdx = lower.indexOf('<head>');
    if (headIdx != -1) {
      return rawHtml.replaceRange(headIdx + 6, headIdx + 6, bridge);
    }
    return '$bridge\n$rawHtml';
  }

  void _loadHtml() {
    if (mounted) {
      setState(() => _logs.clear());
    }
    _controller.loadHtmlString(_injectConsoleBridge(widget.htmlCode));
  }

  void _openFullscreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: const Text('Pratinjau Web Penuh')),
          body: WebViewWidget(controller: _controller),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return LiquidGlassSurface(
      borderRadius: 16,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.web_rounded, size: 18, color: AppTheme.successGreen),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Live Web Preview',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: _openFullscreen,
                icon: const Icon(Icons.fullscreen_rounded, size: 17),
                label: const Text('Layar Penuh', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 280,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: WebViewWidget(
              controller: _controller,
              gestureRecognizers: const {
                Factory<VerticalDragGestureRecognizer>(
                  VerticalDragGestureRecognizer.new,
                ),
              },
            ),
          ),
          if (_logs.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'JS Console (${_logs.length})',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colors.textMuted,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 130),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surfaceAlt,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.border),
              ),
              child: Scrollbar(
                thumbVisibility: true,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: _logs.map((entry) {
                      final isErr = entry.level == 'error';
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: SelectableText(
                          '> ${entry.message}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: isErr ? AppTheme.dangerRed : colors.textPrimary,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
