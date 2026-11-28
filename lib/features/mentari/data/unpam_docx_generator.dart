import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

class UnpamDocxMeta {
  final String studentName;
  final String studentNim;
  final String classCode;
  final String taskTitle;
  final String prodiName;
  final String lecturerName;
  final String courseName;
  final String sectionName;

  const UnpamDocxMeta({
    required this.studentName,
    required this.studentNim,
    required this.classCode,
    required this.taskTitle,
    required this.prodiName,
    this.lecturerName = '',
    required this.courseName,
    required this.sectionName,
  });
}

class _ZipEntrySpec {
  final String name;
  final String content;
  const _ZipEntrySpec(this.name, this.content);
}

class _EncodedZipEntry {
  final Uint8List nameBytes;
  final Uint8List dataBytes;
  final int crc;
  int offset = 0;

  _EncodedZipEntry({
    required this.nameBytes,
    required this.dataBytes,
    required this.crc,
  });
}

/// Pure-Dart OOXML (.docx) generator lengkap dengan Halaman Cover Standar UNPAM.
class UnpamDocxGenerator {
  static final Uint32List _crcTable = _buildCrc32Table();

  static Uint32List _buildCrc32Table() {
    final table = Uint32List(256);
    for (var i = 0; i < 256; i++) {
      var c = i;
      for (var k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
      }
      table[i] = c & 0xffffffff;
    }
    return table;
  }

  static int _computeCrc32(Uint8List bytes) {
    var crc = 0xffffffff;
    for (var i = 0; i < bytes.length; i++) {
      crc = _crcTable[(crc ^ bytes[i]) & 0xff] ^ (crc >>> 8);
    }
    return (crc ^ 0xffffffff) & 0xffffffff;
  }

  static Uint8List _buildZipArchive(List<_ZipEntrySpec> files) {
    final entries = files.map((f) {
      final nameBytes = Uint8List.fromList(utf8.encode(f.name));
      final dataBytes = Uint8List.fromList(utf8.encode(f.content));
      return _EncodedZipEntry(
        nameBytes: nameBytes,
        dataBytes: dataBytes,
        crc: _computeCrc32(dataBytes),
      );
    }).toList();

    var localSize = 0;
    var centralSize = 0;
    for (final e in entries) {
      e.offset = localSize;
      localSize += 30 + e.nameBytes.length + e.dataBytes.length;
      centralSize += 46 + e.nameBytes.length;
    }

    final totalSize = localSize + centralSize + 22;
    final out = Uint8List(totalSize);
    final view = ByteData.sublistView(out);

    var cursor = 0;
    for (final e in entries) {
      view.setUint32(cursor, 0x04034b50, Endian.little);
      view.setUint16(cursor + 4, 20, Endian.little);
      view.setUint16(cursor + 6, 0x0800, Endian.little);
      view.setUint16(cursor + 8, 0, Endian.little);
      view.setUint16(cursor + 10, 0, Endian.little);
      view.setUint16(cursor + 12, 0x21, Endian.little);
      view.setUint32(cursor + 14, e.crc, Endian.little);
      view.setUint32(cursor + 18, e.dataBytes.length, Endian.little);
      view.setUint32(cursor + 22, e.dataBytes.length, Endian.little);
      view.setUint16(cursor + 26, e.nameBytes.length, Endian.little);
      view.setUint16(cursor + 28, 0, Endian.little);
      out.setRange(cursor + 30, cursor + 30 + e.nameBytes.length, e.nameBytes);
      out.setRange(
        cursor + 30 + e.nameBytes.length,
        cursor + 30 + e.nameBytes.length + e.dataBytes.length,
        e.dataBytes,
      );
      cursor += 30 + e.nameBytes.length + e.dataBytes.length;
    }

    final centralStart = cursor;
    for (final e in entries) {
      view.setUint32(cursor, 0x02014b50, Endian.little);
      view.setUint16(cursor + 4, 20, Endian.little);
      view.setUint16(cursor + 6, 20, Endian.little);
      view.setUint16(cursor + 8, 0x0800, Endian.little);
      view.setUint16(cursor + 10, 0, Endian.little);
      view.setUint16(cursor + 12, 0, Endian.little);
      view.setUint16(cursor + 14, 0x21, Endian.little);
      view.setUint32(cursor + 16, e.crc, Endian.little);
      view.setUint32(cursor + 20, e.dataBytes.length, Endian.little);
      view.setUint32(cursor + 24, e.dataBytes.length, Endian.little);
      view.setUint16(cursor + 28, e.nameBytes.length, Endian.little);
      view.setUint16(cursor + 30, 0, Endian.little);
      view.setUint16(cursor + 32, 0, Endian.little);
      view.setUint16(cursor + 34, 0, Endian.little);
      view.setUint16(cursor + 36, 0, Endian.little);
      view.setUint32(cursor + 38, 0, Endian.little);
      view.setUint32(cursor + 42, e.offset, Endian.little);
      out.setRange(cursor + 46, cursor + 46 + e.nameBytes.length, e.nameBytes);
      cursor += 46 + e.nameBytes.length;
    }

    view.setUint32(cursor, 0x06054b50, Endian.little);
    view.setUint16(cursor + 4, 0, Endian.little);
    view.setUint16(cursor + 6, 0, Endian.little);
    view.setUint16(cursor + 8, entries.length, Endian.little);
    view.setUint16(cursor + 10, entries.length, Endian.little);
    view.setUint32(cursor + 12, centralSize, Endian.little);
    view.setUint32(cursor + 16, centralStart, Endian.little);
    view.setUint16(cursor + 20, 0, Endian.little);

    return out;
  }

  static String _escapeXml(String input) {
    return input
        .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '')
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _buildRunsFromInlineFormatting(
    String text,
    int baseSizeHalfPt,
    bool forceBold,
  ) {
    final exp = RegExp(r'(\*\*[^*]+\*\*)');
    final segments = <String>[];
    var lastEnd = 0;
    for (final m in exp.allMatches(text)) {
      if (m.start > lastEnd) {
        segments.add(text.substring(lastEnd, m.start));
      }
      segments.add(m.group(0)!);
      lastEnd = m.end;
    }
    if (lastEnd < text.length) {
      segments.add(text.substring(lastEnd));
    }

    if (segments.isEmpty) {
      return '<w:r><w:rPr><w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman"/><w:sz w:val="$baseSizeHalfPt"/><w:szCs w:val="$baseSizeHalfPt"/></w:rPr><w:t></w:t></w:r>';
    }

    final buf = StringBuffer();
    for (final seg in segments) {
      if (seg.isEmpty) continue;
      final isBoldSeg =
          forceBold || (seg.startsWith('**') && seg.endsWith('**') && seg.length > 4);
      final clean = (seg.startsWith('**') && seg.endsWith('**') && seg.length > 4)
          ? seg.substring(2, seg.length - 2)
          : seg;
      final boldTag = isBoldSeg ? '<w:b/><w:bCs/>' : '';
      buf.write(
        '<w:r><w:rPr><w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman"/>$boldTag<w:sz w:val="$baseSizeHalfPt"/><w:szCs w:val="$baseSizeHalfPt"/></w:rPr><w:t xml:space="preserve">${_escapeXml(clean)}</w:t></w:r>',
      );
    }
    return buf.toString();
  }

  static String _makeParagraphXml(
    String text, {
    String align = 'both',
    int before = 0,
    int after = 140,
    int line = 360,
    int size = 24,
    bool bold = false,
    int firstLine = 0,
    int left = 0,
    int hanging = 360,
  }) {
    final firstLineXml =
        firstLine > 0 ? '<w:ind w:firstLine="$firstLine"/>' : '';
    final leftIndXml = left > 0
        ? '<w:ind w:left="$left" w:hanging="$hanging"/>'
        : firstLineXml;
    return '<w:p><w:pPr><w:spacing w:before="$before" w:after="$after" w:line="$line" w:lineRule="auto"/>$leftIndXml<w:jc w:val="$align"/></w:pPr>${_buildRunsFromInlineFormatting(text, size, bold)}</w:p>';
  }

  static String _makeCoverIdentityRowXml(String label, String value) {
    const cellPrLabel =
        '<w:tcPr><w:tcW w:w="2800" w:type="dxa"/><w:tcBorders><w:top w:val="none"/><w:left w:val="none"/><w:bottom w:val="none"/><w:right w:val="none"/></w:tcBorders></w:tcPr>';
    const cellPrSep =
        '<w:tcPr><w:tcW w:w="300" w:type="dxa"/><w:tcBorders><w:top w:val="none"/><w:left w:val="none"/><w:bottom w:val="none"/><w:right w:val="none"/></w:tcBorders></w:tcPr>';
    const cellPrVal =
        '<w:tcPr><w:tcW w:w="4500" w:type="dxa"/><w:tcBorders><w:top w:val="none"/><w:left w:val="none"/><w:bottom w:val="none"/><w:right w:val="none"/></w:tcBorders></w:tcPr>';
    const pOpen =
        '<w:p><w:pPr><w:spacing w:before="60" w:after="60" w:line="300" w:lineRule="auto"/><w:jc w:val="left"/></w:pPr>';
    final safeVal = value.trim().isEmpty ? '-' : value.trim();
    return '''<w:tr>
      <w:tc>$cellPrLabel$pOpen${_buildRunsFromInlineFormatting(label, 24, false)}</w:p></w:tc>
      <w:tc>$cellPrSep$pOpen${_buildRunsFromInlineFormatting(":", 24, false)}</w:p></w:tc>
      <w:tc>$cellPrVal$pOpen${_buildRunsFromInlineFormatting(safeVal, 24, true)}</w:p></w:tc>
    </w:tr>''';
  }

  static String _academicYearLabel() {
    final now = DateTime.now();
    final year = now.year;
    return now.month >= 8 ? '$year/${year + 1}' : '${year - 1}/$year';
  }

  static Uint8List buildDocxBytes({
    required UnpamDocxMeta meta,
    required String bodyText,
    String formatStyle = 'makalah',
  }) {
    final coverParts = [
      _makeParagraphXml(
        'TUGAS MANDIRI TERSTRUKTUR',
        align: 'center',
        size: 28,
        bold: true,
        before: 240,
        after: 120,
      ),
      _makeParagraphXml(
        meta.courseName.toUpperCase(),
        align: 'center',
        size: 26,
        bold: true,
        after: 80,
      ),
      _makeParagraphXml(
        meta.sectionName,
        align: 'center',
        size: 24,
        after: 480,
      ),
      _makeParagraphXml(
        meta.taskTitle,
        align: 'center',
        size: 26,
        bold: true,
        before: 240,
        after: 720,
      ),
      _makeParagraphXml(
        'Disusun Oleh:',
        align: 'center',
        size: 24,
        before: 240,
        after: 200,
      ),
    ];

    final identityRows = [
      _makeCoverIdentityRowXml('Nama Mahasiswa', meta.studentName),
      _makeCoverIdentityRowXml('NIM', meta.studentNim),
      _makeCoverIdentityRowXml('Kelas', meta.classCode),
      if (meta.lecturerName.trim().isNotEmpty)
        _makeCoverIdentityRowXml('Dosen Pengampu', meta.lecturerName.trim()),
    ];

    final identityTableXml = '''<w:tbl>
      <w:tblPr>
        <w:tblW w:w="7600" w:type="dxa"/>
        <w:jc w:val="center"/>
        <w:tblBorders>
          <w:top w:val="none"/><w:left w:val="none"/><w:bottom w:val="none"/><w:right w:val="none"/>
          <w:insideH w:val="none"/><w:insideV w:val="none"/>
        </w:tblBorders>
      </w:tblPr>
      ${identityRows.join('\n')}
    </w:tbl>''';

    final footerCoverParts = [
      _makeParagraphXml('', align: 'center', before: 960, after: 240),
      _makeParagraphXml(
        'PROGRAM STUDI ${meta.prodiName.toUpperCase()}',
        align: 'center',
        size: 24,
        bold: true,
        after: 80,
      ),
      _makeParagraphXml(
        'UNIVERSITAS PAMULANG',
        align: 'center',
        size: 26,
        bold: true,
        after: 80,
      ),
      _makeParagraphXml(
        'TANGERANG SELATAN',
        align: 'center',
        size: 24,
        bold: true,
        after: 80,
      ),
      _makeParagraphXml(
        'TAHUN AKADEMIK ${_academicYearLabel()}',
        align: 'center',
        size: 24,
        bold: true,
        after: 120,
      ),
      '<w:p><w:r><w:br w:type="page"/></w:r></w:p>',
    ];

    final contentParagraphs = <String>[
      _makeParagraphXml(
        meta.taskTitle.toUpperCase(),
        align: 'center',
        size: 26,
        bold: true,
        after: 280,
      ),
    ];

    final lines = bodyText.replaceAll('\r', '').split('\n');
    final indentFirstLine = formatStyle != 'soal';

    for (final rawLine in lines) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) continue;

      if (RegExp(r'^#{1,3}\s+').hasMatch(trimmed)) {
        final headingText = trimmed
            .replaceFirst(RegExp(r'^#{1,3}\s+'), '')
            .replaceAll('**', '')
            .trim();
        contentParagraphs.add(
          _makeParagraphXml(
            headingText.toUpperCase(),
            align: 'left',
            size: 24,
            bold: true,
            before: 240,
            after: 120,
          ),
        );
        continue;
      }

      if (RegExp(r'^([-*])\s+').hasMatch(trimmed)) {
        final itemText =
            trimmed.replaceFirst(RegExp(r'^([-*])\s+'), '').trim();
        contentParagraphs.add(
          _makeParagraphXml(
            '-  $itemText',
            align: 'both',
            size: 24,
            left: 540,
            hanging: 280,
            after: 100,
          ),
        );
        continue;
      }

      final numMatch = RegExp(r'^(\d+[.)])\s+(.*)$').firstMatch(trimmed);
      if (numMatch != null) {
        final numPrefix = numMatch.group(1)!;
        final rest = numMatch.group(2)!;
        final isHeader =
            rest.length < 85 && !RegExp(r'[.?!]$').hasMatch(rest);
        contentParagraphs.add(
          _makeParagraphXml(
            '$numPrefix $rest',
            align: isHeader ? 'left' : 'both',
            size: 24,
            bold: isHeader,
            left: isHeader ? 0 : 540,
            hanging: isHeader ? 0 : 360,
            before: isHeader ? 200 : 40,
            after: 110,
          ),
        );
        continue;
      }

      contentParagraphs.add(
        _makeParagraphXml(
          trimmed,
          align: 'both',
          size: 24,
          firstLine: indentFirstLine ? 720 : 0,
          after: 140,
        ),
      );
    }

    final documentXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    ${coverParts.join('\n')}
    $identityTableXml
    ${footerCoverParts.join('\n')}
    ${contentParagraphs.join('\n')}
    <w:sectPr>
      <w:pgSz w:w="11906" w:h="16838"/>
      <w:pgMar w:top="1418" w:right="1418" w:bottom="1418" w:left="1701" w:header="709" w:footer="709" w:gutter="0"/>
    </w:sectPr>
  </w:body>
</w:document>''';

    const contentTypesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
</Types>''';

    const rootRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';

    const docRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>''';

    const stylesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:docDefaults>
    <w:rPrDefault>
      <w:rPr>
        <w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:cs="Times New Roman"/>
        <w:sz w:val="24"/>
        <w:szCs w:val="24"/>
        <w:lang w:val="id-ID"/>
      </w:rPr>
    </w:rPrDefault>
  </w:docDefaults>
</w:styles>''';

    return _buildZipArchive(const [
      _ZipEntrySpec('[Content_Types].xml', contentTypesXml),
      _ZipEntrySpec('_rels/.rels', rootRelsXml),
      _ZipEntrySpec('word/_rels/document.xml.rels', docRelsXml),
      _ZipEntrySpec('word/styles.xml', stylesXml),
    ].followedBy([
      _ZipEntrySpec('word/document.xml', documentXml),
    ]).toList());
  }

  static Future<File> generateAndSaveDocx({
    required UnpamDocxMeta meta,
    required String bodyText,
    String formatStyle = 'makalah',
  }) async {
    final bytes = buildDocxBytes(
      meta: meta,
      bodyText: bodyText,
      formatStyle: formatStyle,
    );
    final dir = await getApplicationDocumentsDirectory();
    final safeCourse = meta.courseName
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final safeSec = meta.sectionName
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final safeNim = meta.studentNim.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '');
    final fileName =
        'Tugas_${safeCourse.isEmpty ? "Matkul" : safeCourse}_${safeSec.isEmpty ? "Pertemuan" : safeSec}_${safeNim.isEmpty ? "UNPAM" : safeNim}.docx';
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}
