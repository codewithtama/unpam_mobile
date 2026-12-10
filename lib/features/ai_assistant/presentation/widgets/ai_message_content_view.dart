import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/widgets/the_pams_toast.dart';

class AiContentSegment {
  final bool isCodeBlock;
  final String text;
  final String language;

  const AiContentSegment({
    required this.isCodeBlock,
    required this.text,
    this.language = '',
  });
}

/// Merender isi jawaban AI dengan dukungan blok kode gelap bergaya IDE,
/// label bahasa, syntax highlighting ringan, scroll horizontal, dan tombol salin.
class AiMessageContentView extends StatelessWidget {
  final String content;
  final TextStyle baseTextStyle;
  final Color inlineCodeBackground;
  final Color inlineCodeColor;

  const AiMessageContentView({
    super.key,
    required this.content,
    required this.baseTextStyle,
    this.inlineCodeBackground = const Color(0xFFEFF2FD),
    this.inlineCodeColor = const Color(0xFF2845C7),
  });

  /// Memecah teks markdown menjadi segmen teks biasa dan segmen fenced code block.
  static List<AiContentSegment> parseSegments(String raw) {
    final segments = <AiContentSegment>[];
    final fenceRegex = RegExp(
      r'```([a-zA-Z0-9_+-]*)[ \t]*\r?\n([\s\S]*?)```',
      multiLine: true,
    );

    var cursor = 0;
    for (final match in fenceRegex.allMatches(raw)) {
      if (match.start > cursor) {
        final textPart = raw.substring(cursor, match.start).trim();
        if (textPart.isNotEmpty) {
          segments.add(AiContentSegment(isCodeBlock: false, text: textPart));
        }
      }
      final lang = (match.group(1) ?? '').trim();
      final code = (match.group(2) ?? '').replaceAll(RegExp(r'\s+$'), '');
      if (code.isNotEmpty) {
        segments.add(
          AiContentSegment(
            isCodeBlock: true,
            text: code,
            language: lang.isEmpty ? 'code' : lang.toLowerCase(),
          ),
        );
      }
      cursor = match.end;
    }

    if (cursor < raw.length) {
      final tail = raw.substring(cursor).trim();
      if (tail.isNotEmpty) {
        // Tangani blok kode yang belum sempat ditutup di akhir respons
        final unclosedMatch = RegExp(
          r'```([a-zA-Z0-9_+-]*)[ \t]*\r?\n([\s\S]+)$',
        ).firstMatch(tail);
        if (unclosedMatch != null) {
          final prefix = tail.substring(0, unclosedMatch.start).trim();
          if (prefix.isNotEmpty) {
            segments.add(AiContentSegment(isCodeBlock: false, text: prefix));
          }
          final lang = (unclosedMatch.group(1) ?? '').trim();
          final code = (unclosedMatch.group(2) ?? '').trimRight();
          segments.add(
            AiContentSegment(
              isCodeBlock: true,
              text: code,
              language: lang.isEmpty ? 'code' : lang.toLowerCase(),
            ),
          );
        } else {
          segments.add(AiContentSegment(isCodeBlock: false, text: tail));
        }
      }
    }

    if (segments.isEmpty && raw.trim().isNotEmpty) {
      segments.add(AiContentSegment(isCodeBlock: false, text: raw.trim()));
    }
    return segments;
  }

  @override
  Widget build(BuildContext context) {
    final segments = parseSegments(content);
    if (segments.isEmpty) {
      return SelectableText(content, style: baseTextStyle);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < segments.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          if (segments[i].isCodeBlock)
            _IdeCodeBlockCard(
              language: segments[i].language,
              code: segments[i].text,
            )
          else
            _buildRichTextSegment(segments[i].text),
        ],
      ],
    );
  }

  Widget _buildRichTextSegment(String text) {
    final spans = <InlineSpan>[];
    final tokenRegex = RegExp(r'(\*\*[^*\n]+\*\*|`[^`\n]+`)');
    var cursor = 0;

    for (final match in tokenRegex.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: text.substring(cursor, match.start),
            style: baseTextStyle,
          ),
        );
      }
      final token = match.group(0)!;
      if (token.startsWith('**') && token.endsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: baseTextStyle.copyWith(fontWeight: FontWeight.w700),
          ),
        );
      } else if (token.startsWith('`') && token.endsWith('`')) {
        spans.add(
          TextSpan(
            text: ' ${token.substring(1, token.length - 1)} ',
            style: baseTextStyle.copyWith(
              fontFamily: 'monospace',
              fontSize: (baseTextStyle.fontSize ?? 13.5) - 1,
              fontWeight: FontWeight.w600,
              color: inlineCodeColor,
              backgroundColor: inlineCodeBackground,
            ),
          ),
        );
      }
      cursor = match.end;
    }

    if (cursor < text.length) {
      spans.add(
        TextSpan(text: text.substring(cursor), style: baseTextStyle),
      );
    }

    return SelectableText.rich(TextSpan(children: spans));
  }
}

class _IdeCodeBlockCard extends StatelessWidget {
  final String language;
  final String code;

  const _IdeCodeBlockCard({
    required this.language,
    required this.code,
  });

  static final RegExp _syntaxRegex = RegExp(
    r'(//[^\n]*|#[^\n]*|/\*[\s\S]*?\*/|'
    r'"(?:\\.|[^"\\])*"|'
    r"'(?:\\.|[^'\\])*'|"
    r'\b(?:abstract|as|assert|async|await|bool|break|case|catch|class|const|'
    r'continue|def|default|delete|do|double|elif|else|enum|export|extends|'
    r'false|final|finally|float|for|from|function|if|implements|import|in|'
    r'int|interface|is|let|new|null|None|override|package|print|private|'
    r'protected|public|return|SELECT|FROM|WHERE|INSERT|INTO|VALUES|UPDATE|'
    r'SET|CREATE|TABLE|JOIN|ON|static|String|super|switch|this|throw|true|'
    r'True|False|try|typeof|var|void|while|with|yield)\b|'
    r'\b\d+(?:\.\d+)?\b)',
  );

  List<TextSpan> _highlightCode(String source) {
    const baseStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 12.5,
      height: 1.5,
      color: Color(0xFFE2E8F0),
    );
    final spans = <TextSpan>[];
    var cursor = 0;

    for (final match in _syntaxRegex.allMatches(source)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: source.substring(cursor, match.start),
            style: baseStyle,
          ),
        );
      }
      final token = match.group(0)!;
      Color tokenColor;
      if (token.startsWith('//') ||
          token.startsWith('#') ||
          token.startsWith('/*')) {
        tokenColor = const Color(0xFF64748B);
      } else if (token.startsWith('"') || token.startsWith("'")) {
        tokenColor = const Color(0xFF6EE7B7);
      } else if (RegExp(r'^\d').hasMatch(token)) {
        tokenColor = const Color(0xFFFBBF24);
      } else {
        tokenColor = const Color(0xFFC084FC);
      }
      spans.add(
        TextSpan(
          text: token,
          style: baseStyle.copyWith(color: tokenColor),
        ),
      );
      cursor = match.end;
    }

    if (cursor < source.length) {
      spans.add(
        TextSpan(text: source.substring(cursor), style: baseStyle),
      );
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFF1E293B),
              border: Border(
                bottom: BorderSide(color: Color(0xFF334155)),
              ),
            ),
            child: Row(
              children: [
                const _WindowDot(color: Color(0xFFEF4444)),
                const SizedBox(width: 5),
                const _WindowDot(color: Color(0xFFF59E0B)),
                const SizedBox(width: 5),
                const _WindowDot(color: Color(0xFF10B981)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    language,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF94A3B8),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ThePamsToast.success(context, 'Kode berhasil disalin!');
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.copy_rounded,
                          size: 13,
                          color: Color(0xFFCBD5E1),
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Salin',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFCBD5E1),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: SelectableText.rich(
              TextSpan(children: _highlightCode(code)),
            ),
          ),
        ],
      ),
    );
  }
}

class _WindowDot extends StatelessWidget {
  final Color color;

  const _WindowDot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: Color.lerp(Theme.of(context).colorScheme.surface, color, 0.85)!,
        shape: BoxShape.circle,
      ),
    );
  }
}
