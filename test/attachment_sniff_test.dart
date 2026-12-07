import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/features/mentari/data/mentari_service.dart';

void main() {
  group('sniffFileExtension', () {
    test('mengenali PDF', () {
      expect(MentariService.sniffFileExtension(utf8.encode('%PDF-1.7 abc')), '.pdf');
    });

    test('mengenali OOXML docx dan pptx', () {
      final docx = [0x50, 0x4B, 0x03, 0x04, ...utf8.encode('word/document.xml')];
      final pptx = [0x50, 0x4B, 0x03, 0x04, ...utf8.encode('ppt/slides/slide1.xml')];
      expect(MentariService.sniffFileExtension(docx), '.docx');
      expect(MentariService.sniffFileExtension(pptx), '.pptx');
    });

    test('JSON dan teks tidak dikenali sebagai berkas', () {
      expect(MentariService.sniffFileExtension(utf8.encode('{"url":"x"}')), isNull);
    });
  });

  group('extractAttachmentPayload', () {
    test('mengambil URL dari JSON bersarang', () {
      final r = MentariService.extractAttachmentPayload(
        '{"data":{"fileurl":"https://sakura.unpam.ac.id/x.pdf"}}',
      );
      expect(r.url, 'https://sakura.unpam.ac.id/x.pdf');
    });

    test('mendekode base64', () {
      final payload = base64Encode(utf8.encode('%PDF-1.4 ${'a' * 200}'));
      final r = MentariService.extractAttachmentPayload('{"content":"$payload"}');
      expect(r.bytes, isNotNull);
      expect(MentariService.sniffFileExtension(r.bytes!), '.pdf');
    });

    test('teks biasa tanpa URL menghasilkan kosong', () {
      final r = MentariService.extractAttachmentPayload('not found');
      expect(r.url, isNull);
      expect(r.bytes, isNull);
    });
  });

  group('buildAttachmentCandidateUrls', () {
    test('memprioritaskan mentari.unpam.ac.id/api/file lalu fallback sakura', () {
      final urls = MentariService.buildAttachmentCandidateUrls(
        'https://sakura.unpam.ac.id/api/file/4e8f807a-0eb0-4587-8ba8-44714cec2041',
      );
      expect(urls, [
        'https://mentari.unpam.ac.id/api/file/4e8f807a-0eb0-4587-8ba8-44714cec2041',
        'https://sakura.unpam.ac.id/api/file/4e8f807a-0eb0-4587-8ba8-44714cec2041',
      ]);
    });

    test('UUID polos diarahkan ke mentari lebih dulu lalu sakura', () {
      final urls = MentariService.buildAttachmentCandidateUrls(
        '4e8f807a-0eb0-4587-8ba8-44714cec2041',
      );
      expect(urls, [
        'https://mentari.unpam.ac.id/api/file/4e8f807a-0eb0-4587-8ba8-44714cec2041',
        'https://sakura.unpam.ac.id/api/file/4e8f807a-0eb0-4587-8ba8-44714cec2041',
      ]);
    });
  });
}
