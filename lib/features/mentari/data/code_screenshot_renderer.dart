import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// Pilihan bahasa / tampilan untuk fitur Ubah Kode & Teks Menjadi Screenshot Gambar.
class CodeLanguageOption {
  final String id;
  final String label;

  const CodeLanguageOption(this.id, this.label);

  static const List<CodeLanguageOption> presets = [
    CodeLanguageOption('auto', 'Otomatis'),
    CodeLanguageOption('cpp', 'C++'),
    CodeLanguageOption('python', 'Python'),
    CodeLanguageOption('java', 'Java'),
    CodeLanguageOption('javascript', 'JS'),
    CodeLanguageOption('php', 'PHP'),
    CodeLanguageOption('dart', 'Dart'),
    CodeLanguageOption('html', 'HTML/CSS'),
    CodeLanguageOption('sql', 'SQL'),
    CodeLanguageOption('plaintext', 'Output'),
  ];

  static String displayLabelFor(String id) {
    for (final opt in presets) {
      if (opt.id == id) return opt.label;
    }
    return id.toUpperCase();
  }
}

/// Mesin renderer PNG bergaya editor gelap macOS (tanpa dependency eksternal)
/// menggunakan `dart:ui` Canvas agar kode sumber maupun output terminal tampil tajam
/// sebagai gambar screenshot di Forum Diskusi Mentari.
class CodeScreenshotRenderer {
  CodeScreenshotRenderer._();

  static const Set<String> _keywords = {
    'int', 'long', 'double', 'float', 'char', 'bool', 'boolean', 'void',
    'string', 'var', 'final', 'const', 'let', 'static', 'public', 'private',
    'protected', 'class', 'struct', 'enum', 'extends', 'implements', 'import',
    'package', 'using', 'namespace', 'std', 'return', 'if', 'else', 'elif',
    'switch', 'case', 'default', 'break', 'continue', 'for', 'while', 'do',
    'try', 'catch', 'finally', 'throw', 'new', 'null', 'nullptr', 'true',
    'false', 'def', 'from', 'as', 'in', 'not', 'and', 'or', 'pass', 'with',
    'lambda', 'async', 'await', 'function', 'echo', 'print', 'println',
    'select', 'where', 'insert', 'into', 'values', 'update', 'set', 'delete',
    'create', 'table', 'join', 'left', 'right', 'inner', 'order', 'group',
    'by', 'limit', 'having', 'distinct', 'vector', 'cout', 'cin', 'endl',
  };

  /// Mendeteksi bahasa pemrograman secara otomatis dari isi teks/kode.
  static String detectLanguage(String code) {
    final trimmed = code.trim();
    if (trimmed.isEmpty) return 'plaintext';
    final lower = trimmed.toLowerCase();

    if (trimmed.contains('#include') ||
        trimmed.contains('std::') ||
        trimmed.contains('cout <<') ||
        trimmed.contains('using namespace')) {
      return 'cpp';
    }
    if (trimmed.contains('<?php') ||
        RegExp(r'\$[a-zA-Z_]\w*\s*=').hasMatch(trimmed)) {
      return 'php';
    }
    if (trimmed.contains('public static void main') ||
        trimmed.contains('System.out.print') ||
        RegExp(r'\bpublic\s+class\s+\w+').hasMatch(trimmed)) {
      return 'java';
    }
    if (RegExp(r'\b(Widget|StatelessWidget|StatefulWidget|BuildContext)\b')
            .hasMatch(trimmed) ||
        (trimmed.contains('void main()') && trimmed.contains('print('))) {
      return 'dart';
    }
    if (RegExp(r'^\s*(def|from|import)\s+\w+', multiLine: true)
            .hasMatch(trimmed) &&
        !trimmed.contains(';')) {
      return 'python';
    }
    if (trimmed.contains('console.log') ||
        RegExp(r'\b(const|let|function)\s+\w+').hasMatch(trimmed)) {
      return 'javascript';
    }
    if (RegExp(r'<(html|head|body|div|p|span|table|form|script)\b',
            caseSensitive: false)
        .hasMatch(trimmed)) {
      return 'html';
    }
    if (RegExp(r'\b(select|insert\s+into|create\s+table|update\s+\w+\s+set)\b')
            .hasMatch(lower) &&
        RegExp(r'\b(from|values|where|table)\b').hasMatch(lower)) {
      return 'sql';
    }
    return 'plaintext';
  }

  static List<TextSpan> _highlightLine(
    String line, {
    required bool isPlaintext,
    required TextStyle baseStyle,
  }) {
    if (isPlaintext || line.isEmpty) {
      return [TextSpan(text: line.isEmpty ? ' ' : line, style: baseStyle)];
    }

    // Komentar satu baris penuh (// atau # untuk Python/PHP, selain #include)
    final trimLeft = line.trimLeft();
    if (trimLeft.startsWith('//') ||
        (trimLeft.startsWith('#') && !trimLeft.startsWith('#include') && !trimLeft.startsWith('#define'))) {
      return [
        TextSpan(
          text: line,
          style: baseStyle.copyWith(
            color: const Color(0xFF7D8590),
            fontStyle: FontStyle.italic,
          ),
        ),
      ];
    }

    // Preprocessor C/C++ (#include <...>)
    if (trimLeft.startsWith('#include') || trimLeft.startsWith('#define')) {
      return [
        TextSpan(
          text: line,
          style: baseStyle.copyWith(color: const Color(0xFFFF7B72)),
        ),
      ];
    }

    final spans = <TextSpan>[];
    final tokenRegex = RegExp(
      r'("//.*$|//.*$|"[^"\\]*(?:\\.[^"\\]*)*"|'
      r"'[^'\\]*(?:\\.[^'\\]*)*'"
      r'|\b\d+(?:\.\d+)?\b|\b[A-Za-z_]\w*\b)',
    );

    var cursor = 0;
    for (final match in tokenRegex.allMatches(line)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: line.substring(cursor, match.start),
            style: baseStyle,
          ),
        );
      }
      final token = match.group(0)!;
      Color color = baseStyle.color ?? const Color(0xFFE6EDF3);
      FontStyle? fontStyle;

      if (token.startsWith('//')) {
        color = const Color(0xFF7D8590);
        fontStyle = FontStyle.italic;
      } else if (token.startsWith('"') || token.startsWith("'")) {
        color = const Color(0xFFA5D6FF);
      } else if (RegExp(r'^\d').hasMatch(token)) {
        color = const Color(0xFF79C0FF);
      } else if (_keywords.contains(token.toLowerCase())) {
        color = const Color(0xFFFF7B72);
      } else if (token.length > 1 &&
          token[0] == token[0].toUpperCase() &&
          RegExp(r'^[A-Z]').hasMatch(token)) {
        color = const Color(0xFFFFA657);
      }

      spans.add(
        TextSpan(
          text: token,
          style: baseStyle.copyWith(color: color, fontStyle: fontStyle),
        ),
      );
      cursor = match.end;
    }

    if (cursor < line.length) {
      spans.add(TextSpan(text: line.substring(cursor), style: baseStyle));
    }
    return spans;
  }

  /// Merender teks kode atau output terminal menjadi byte PNG beresolusi tinggi (2.0x).
  static Future<Uint8List> renderToPngBytes({
    required String code,
    String language = 'auto',
    double canvasWidth = 760,
    double pixelRatio = 2.0,
  }) async {
    final normalizedCode = code.replaceAll('\r\n', '\n').trimRight();
    final resolvedLang =
        language == 'auto' ? detectLanguage(normalizedCode) : language;
    final isPlaintext = resolvedLang == 'plaintext';
    final langBadge = CodeLanguageOption.displayLabelFor(resolvedLang);

    final rawLines = normalizedCode.isEmpty
        ? <String>[' ']
        : normalizedCode.split('\n');
    // Batasi maksimum 140 baris agar ukuran gambar tetap ringan & tajam
    final lines =
        rawLines.length > 140 ? [...rawLines.take(140), '...'] : rawLines;

    const outerPad = 24.0;
    const headerHeight = 44.0;
    const bodyPadV = 18.0;
    const bodyPadH = 18.0;
    final gutterWidth = isPlaintext ? 0.0 : 42.0;
    final cardWidth = canvasWidth - (outerPad * 2);
    final codeMaxWidth =
        math.max(200.0, cardWidth - (bodyPadH * 2) - gutterWidth);

    const baseCodeStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 13.5,
      height: 1.48,
      color: Color(0xFFE6EDF3),
    );
    const lineNumStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 12,
      height: 1.48,
      color: Color(0xFF6E7681),
    );

    // Hitung tinggi tiap baris secara akurat setelah word-wrap
    final painters = <TextPainter>[];
    var totalCodeHeight = 0.0;
    for (final line in lines) {
      final tp = TextPainter(
        text: TextSpan(
          children: _highlightLine(
            line,
            isPlaintext: isPlaintext,
            baseStyle: baseCodeStyle,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: codeMaxWidth);
      painters.add(tp);
      totalCodeHeight += math.max(20.0, tp.height);
    }

    final cardHeight = headerHeight + (bodyPadV * 2) + totalCodeHeight;
    final totalHeight = cardHeight + (outerPad * 2);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(pixelRatio, pixelRatio);

    // 1. Latar luar soft dark-slate
    final bgPaint = Paint()..color = const Color(0xFF0D1117);
    canvas.drawRect(Rect.fromLTWH(0, 0, canvasWidth, totalHeight), bgPaint);

    // 2. Kartu jendela editor macOS
    final cardRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(outerPad, outerPad, cardWidth, cardHeight),
      const Radius.circular(14),
    );
    canvas.drawRRect(
      cardRect,
      Paint()..color = const Color(0xFF161B22),
    );
    canvas.drawRRect(
      cardRect,
      Paint()
        ..color = const Color(0xFF30363D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // 3. Header bar (3 titik macOS + badge bahasa)
    final headerRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(outerPad, outerPad, cardWidth, headerHeight),
      topLeft: const Radius.circular(14),
      topRight: const Radius.circular(14),
    );
    canvas.drawRRect(
      headerRect,
      Paint()..color = const Color(0xFF1F242D),
    );
    canvas.drawLine(
      const Offset(outerPad, outerPad + headerHeight),
      Offset(outerPad + cardWidth, outerPad + headerHeight),
      Paint()
        ..color = const Color(0xFF30363D)
        ..strokeWidth = 1,
    );

    const dotY = outerPad + (headerHeight / 2);
    canvas.drawCircle(
      const Offset(outerPad + 20, dotY),
      5.5,
      Paint()..color = const Color(0xFFFF5F56),
    );
    canvas.drawCircle(
      const Offset(outerPad + 38, dotY),
      5.5,
      Paint()..color = const Color(0xFFFFBD2E),
    );
    canvas.drawCircle(
      const Offset(outerPad + 56, dotY),
      5.5,
      Paint()..color = const Color(0xFF27C93F),
    );

    final badgeTp = TextPainter(
      text: TextSpan(
        text: isPlaintext ? 'Terminal Output' : langBadge,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: Color(0xFF8B949E),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    badgeTp.paint(
      canvas,
      Offset(
        outerPad + cardWidth - badgeTp.width - 16,
        dotY - (badgeTp.height / 2),
      ),
    );

    // 4. Render nomor baris + isi kode/output
    var y = outerPad + headerHeight + bodyPadV;
    for (var i = 0; i < painters.length; i++) {
      if (!isPlaintext) {
        final numTp = TextPainter(
          text: TextSpan(text: '${i + 1}', style: lineNumStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        numTp.paint(
          canvas,
          Offset(outerPad + bodyPadH + gutterWidth - numTp.width - 12, y + 1),
        );
      }
      painters[i].paint(
        canvas,
        Offset(outerPad + bodyPadH + gutterWidth, y),
      );
      y += math.max(20.0, painters[i].height);
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (canvasWidth * pixelRatio).ceil(),
      (totalHeight * pixelRatio).ceil(),
    );
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData == null) {
      throw Exception('Gagal merender gambar kode.');
    }
    return byteData.buffer.asUint8List();
  }

  /// Merender kode/teks ke file PNG sementara yang siap dilampirkan ke Forum Mentari.
  static Future<File> renderToPngFile({
    required String code,
    String language = 'auto',
  }) async {
    final bytes = await renderToPngBytes(code: code, language: language);
    final resolvedLang = language == 'auto' ? detectLanguage(code) : language;
    final dir = await getTemporaryDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final prefix = resolvedLang == 'plaintext' ? 'output' : 'kode_$resolvedLang';
    final file = File('${dir.path}/${prefix}_$ts.png');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}
