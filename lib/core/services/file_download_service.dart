import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';
class FileDownloadResult {
  final bool isSuccess;
  final String? filePath;
  final String? fileName;
  final String? errorMessage;

  const FileDownloadResult({
    required this.isSuccess,
    this.filePath,
    this.fileName,
    this.errorMessage,
  });

  factory FileDownloadResult.success({
    required String filePath,
    required String fileName,
  }) {
    return FileDownloadResult(
      isSuccess: true,
      filePath: filePath,
      fileName: fileName,
    );
  }

  factory FileDownloadResult.failure(String message) {
    return FileDownloadResult(
      isSuccess: false,
      errorMessage: message,
    );
  }
}

class FileDownloadService {
  static final FileDownloadService _instance = FileDownloadService._internal();
  factory FileDownloadService() => _instance;
  FileDownloadService._internal();

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 60),
      followRedirects: true,
      maxRedirects: 10,
      validateStatus: (status) => status != null && status < 500,
    ),
  );

  /// Memeriksa apakah URL kemungkinan besar merupakan berkas dokumen/cetak akademik
  static bool isDocumentUrl(String rawUrl) {
    if (rawUrl.isEmpty) return false;
    final lower = rawUrl.toLowerCase().trim();

    // Data URI berkas PDF, stream biner, atau blob URL peramban
    if (lower.startsWith('data:application/pdf') ||
        lower.startsWith('data:application/octet-stream') ||
        lower.startsWith('data:binary/octet-stream') ||
        lower.startsWith('blob:')) {
      return true;
    }

    // Ekstensi berkas umum perkuliahan dalam path URL (bahkan jika ada query params)
    final uri = Uri.tryParse(rawUrl);
    final path = (uri?.path ?? rawUrl).toLowerCase();
    if (path.endsWith('.pdf') ||
        path.endsWith('.docx') ||
        path.endsWith('.doc') ||
        path.endsWith('.xlsx') ||
        path.endsWith('.xls') ||
        path.endsWith('.pptx') ||
        path.endsWith('.ppt') ||
        path.endsWith('.zip') ||
        path.endsWith('.rar')) {
      return true;
    }

    // Mengandung ekstensi dokumen langsung dalam URL atau parameter
    if (lower.contains('.pdf') ||
        lower.contains('.docx') ||
        lower.contains('.xlsx') ||
        lower.contains('.zip')) {
      return true;
    }

    // Pola unduhan sistem Mentari LMS (Moodle) & MyUnpam
    if (lower.contains('pluginfile.php') ||
        lower.contains('/mod/resource/view.php') ||
        lower.contains('forcedownload=1') ||
        lower.contains('export=pdf') ||
        lower.contains('format=pdf') ||
        lower.contains('type=pdf') ||
        lower.contains('download=pdf') ||
        lower.contains('output=pdf') ||
        lower.contains('view=pdf') ||
        lower.contains('as=pdf') ||
        lower.contains('cetak=pdf') ||
        lower.contains('cetak=1') ||
        lower.contains('print=1') ||
        lower.contains('export=1') ||
        lower.contains('download=1')) {
      return true;
    }

    // Pola cetak, ujian (UTS/UAS), dan dokumen akademik SIAKAD MyUnpam
    if (lower.contains('cetak_uts') ||
        lower.contains('cetak_uas') ||
        lower.contains('kartu_uts') ||
        lower.contains('kartu_uas') ||
        lower.contains('kartu_ujian') ||
        lower.contains('kartuujian') ||
        lower.contains('jadwal_ujian/cetak') ||
        lower.contains('cetak_krs') ||
        lower.contains('cetak_khs') ||
        lower.contains('cetak_transkrip') ||
        lower.contains('cetak_kartu') ||
        lower.contains('cetak_tagihan') ||
        lower.contains('cetak_kwitansi') ||
        lower.contains('cetak_spm') ||
        lower.contains('krs_cetak') ||
        lower.contains('khs_cetak') ||
        lower.contains('uts_cetak') ||
        lower.contains('uas_cetak') ||
        lower.contains('/krs/cetak') ||
        lower.contains('/khs/cetak') ||
        lower.contains('/uts/cetak') ||
        lower.contains('/uas/cetak') ||
        lower.contains('/ujian/cetak') ||
        lower.contains('/transkrip/cetak') ||
        lower.contains('/kartu/cetak') ||
        lower.contains('/cetak/') ||
        lower.contains('/print/') ||
        lower.contains('/download/')) {
      return true;
    }

    return false;
  }

  /// Mengambil semua cookies yang valid untuk domain URL dari WebViewCookieManager
  Future<String> getSessionCookiesForUrl(String url) async {
    try {
      final uri = Uri.tryParse(url);
      if (uri == null || !uri.hasScheme) return '';

      final cookieManager = WebViewCookieManager();
      final cookies = await cookieManager.getCookies(domain: uri);
      if (cookies.isEmpty) return '';

      return cookies.map((c) => '${c.name}=${c.value}').join('; ');
    } catch (e) {
      debugPrint('Error reading session cookies for URL: $e');
      return '';
    }
  }

  /// Mengunduh dan langsung membuka berkas dokumen (PDF, Cetak KRS/KHS, dsb.)
  Future<FileDownloadResult> downloadAndOpenFile({
    required String url,
    String? customFileName,
    String? explicitCookies,
    String? bearerToken,
    String? userAgent,
    String? referer,
    void Function(double progress)? onProgress,
  }) async {
    try {
      // 1. Penanganan Data URI (Base64)
      if (url.startsWith('data:')) {
        return await _saveAndOpenBase64DataUri(url, customFileName);
      }

      // Berkas skema blob: berada di memori browser dan tidak dapat diakses socket HTTP Dio
      if (url.startsWith('blob:')) {
        return FileDownloadResult.failure(
          'Berkas memori peramban (blob) tidak dapat diakses melalui HTTP soket luar.',
        );
      }

      final normalizedUrl = url.contains(' ') ? Uri.encodeFull(url.trim()) : url.trim();
      final uri = Uri.tryParse(normalizedUrl);
      if (uri == null || !uri.hasScheme) {
        return FileDownloadResult.failure('URL unduhan tidak valid.');
      }

      // 2. Kumpulkan cookies sesi aktif agar portal kampus tidak redirect ke login
      String cookies = explicitCookies ?? '';
      if (cookies.isEmpty) {
        cookies = await getSessionCookiesForUrl(normalizedUrl);
      }

      final headers = <String, dynamic>{
        'Accept': 'application/pdf,application/octet-stream,text/html,*/*',
      };

      if (bearerToken != null && bearerToken.trim().isNotEmpty) {
        final token = bearerToken.trim();
        headers['Authorization'] =
            token.toLowerCase().startsWith('bearer ') ? token : 'Bearer $token';
      }
      if (cookies.isNotEmpty) {
        headers['Cookie'] = cookies;
      }
      if (userAgent != null && userAgent.isNotEmpty) {
        headers['User-Agent'] = userAgent;
      }
      if (referer != null && referer.isNotEmpty) {
        headers['Referer'] = referer;
      }

      // 3. Unduh berkas melalui Dio dengan buffer bytes
      final response = await _dio.get<List<int>>(
        normalizedUrl,
        options: Options(
          headers: headers,
          responseType: ResponseType.bytes,
        ),
        onReceiveProgress: (received, total) {
          if (total > 0 && onProgress != null) {
            final progress = (received / total).clamp(0.0, 1.0);
            onProgress(progress);
          }
        },
      );

      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) {
        return FileDownloadResult.failure('Gagal mengunduh: Berkas yang diterima kosong.');
      }

      // 4. Verifikasi apakah respon dialihkan ke laman login HTML
      final contentType = response.headers.value('content-type') ?? '';
      final isPdfMagic = bytes.length >= 4 &&
          bytes[0] == 0x25 && // %
          bytes[1] == 0x50 && // P
          bytes[2] == 0x44 && // D
          bytes[3] == 0x46;   // F

      if (contentType.contains('text/html') && !isPdfMagic) {
        final htmlSample = utf8.decode(bytes.take(1024).toList(), allowMalformed: true).toLowerCase();
        if (htmlSample.contains('login') || htmlSample.contains('masuk')) {
          return FileDownloadResult.failure(
            'Sesi masuk telah berakhir. Silakan login ulang ke portal sebelum mengunduh berkas.',
          );
        }
      }

      // 5. Tentukan nama berkas yang bersih dan bermakna
      final fileName = _resolveFileName(
        url: url,
        contentDisposition: response.headers.value('content-disposition'),
        contentType: contentType,
        isPdf: isPdfMagic,
        customName: customFileName,
      );

      // 6. Simpan berkas ke direktori penyimpanan lokal aplikasi
      final savedFile = await _persistBytesToFile(bytes, fileName);

      // 7. Buka berkas dengan penampil dokumen bawaan sistem HP (PDF Viewer / WPS / Drive)
      final openResult = await OpenFilex.open(savedFile.path);

      if (openResult.type == ResultType.noAppToOpen) {
        return FileDownloadResult.success(
          filePath: savedFile.path,
          fileName: fileName,
        );
      }

      return FileDownloadResult.success(
        filePath: savedFile.path,
        fileName: fileName,
      );
    } catch (e) {
      debugPrint('File download error: $e');
      return FileDownloadResult.failure('Terjadi kesalahan saat mengunduh berkas: $e');
    }
  }

  /// Menangani berkas base64 (data:application/pdf;base64,...)
  Future<FileDownloadResult> saveAndOpenBase64DataUri(String dataUri, String? customName) async {
    return _saveAndOpenBase64DataUri(dataUri, customName);
  }

  Future<FileDownloadResult> _saveAndOpenBase64DataUri(String dataUri, String? customName) async {
    try {
      final commaIndex = dataUri.indexOf(',');
      if (commaIndex == -1) {
        return FileDownloadResult.failure('Format Data URI tidak valid.');
      }

      final meta = dataUri.substring(0, commaIndex);
      final rawBase64 = dataUri.substring(commaIndex + 1);
      final bytes = base64Decode(rawBase64.replaceAll(RegExp(r'\s+'), ''));

      final isPdf = meta.contains('pdf') ||
          (bytes.length >= 4 &&
              bytes[0] == 0x25 &&
              bytes[1] == 0x50 &&
              bytes[2] == 0x44 &&
              bytes[3] == 0x46);

      final ext = isPdf ? '.pdf' : '.bin';
      final base = customName?.trim().isNotEmpty == true
          ? customName!.trim()
          : 'Dokumen_ThePAMs_${DateTime.now().millisecondsSinceEpoch}';
      final fileName = base.endsWith(ext) ? base : '$base$ext';

      final savedFile = await persistBytesToFile(bytes, fileName);
      await OpenFilex.open(savedFile.path);

      return FileDownloadResult.success(
        filePath: savedFile.path,
        fileName: fileName,
      );
    } catch (e) {
      return FileDownloadResult.failure('Gagal memproses data berkas: $e');
    }
  }

  /// Mengekstrak atau menyusun nama berkas dokumen yang ramah pengguna
  String resolveFileName({
    required String url,
    String? contentDisposition,
    String? contentType,
    required bool isPdf,
    String? customName,
  }) {
    return _resolveFileName(
      url: url,
      contentDisposition: contentDisposition,
      contentType: contentType,
      isPdf: isPdf,
      customName: customName,
    );
  }

  String _resolveFileName({
    required String url,
    String? contentDisposition,
    String? contentType,
    required bool isPdf,
    String? customName,
  }) {
    if (customName != null && customName.trim().isNotEmpty) {
      final clean = _sanitizeFileName(customName.trim());
      if (clean.isNotEmpty) {
        return isPdf && !clean.toLowerCase().endsWith('.pdf') ? '$clean.pdf' : clean;
      }
    }

    // 1. Ekstrak dari Content-Disposition header
    if (contentDisposition != null && contentDisposition.isNotEmpty) {
      final utf8Match = RegExp(r"filename\*=UTF-8''([^;\r\n]+)", caseSensitive: false)
          .firstMatch(contentDisposition);
      if (utf8Match != null) {
        final decoded = Uri.decodeComponent(utf8Match.group(1) ?? '');
        final clean = _sanitizeFileName(decoded);
        if (clean.isNotEmpty) return clean;
      }

      final normalMatch = RegExp(r'filename="?([^";\r\n]+)"?', caseSensitive: false)
          .firstMatch(contentDisposition);
      if (normalMatch != null) {
        final clean = _sanitizeFileName(normalMatch.group(1) ?? '');
        if (clean.isNotEmpty) return clean;
      }
    }

    // 2. Ekstrak dari path URL
    try {
      final uri = Uri.parse(url);
      final pathSegments = uri.pathSegments;
      if (pathSegments.isNotEmpty) {
        final last = pathSegments.last;
        if (last.contains('.') && !last.endsWith('.php') && !last.endsWith('.html')) {
          final clean = _sanitizeFileName(last);
          if (clean.isNotEmpty) return clean;
        }
      }
    } catch (err) {
      AppLogger.warn('FileDownloadService', err);
    }

    // 3. Nama kontekstual berdasarkan kata kunci pada URL
    final lower = url.toLowerCase();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    String prefix = 'Dokumen_ThePAMs';

    if (lower.contains('uts')) {
      prefix = 'Kartu_UTS_ThePAMs';
    } else if (lower.contains('uas')) {
      prefix = 'Kartu_UAS_ThePAMs';
    } else if (lower.contains('krs')) {
      prefix = 'Cetak_KRS_ThePAMs';
    } else if (lower.contains('khs')) {
      prefix = 'Cetak_KHS_ThePAMs';
    } else if (lower.contains('transkrip')) {
      prefix = 'Transkrip_Nilai_ThePAMs';
    } else if (lower.contains('kartu') || lower.contains('ujian')) {
      prefix = 'Kartu_Ujian_ThePAMs';
    } else if (lower.contains('jadwal')) {
      prefix = 'Jadwal_Kuliah_ThePAMs';
    } else if (lower.contains('kwitansi') || lower.contains('tagihan')) {
      prefix = 'Kwitansi_Pembayaran_ThePAMs';
    } else if (lower.contains('modul') || lower.contains('resource')) {
      prefix = 'Modul_Kuliah_ThePAMs';
    }

    final ext = isPdf || contentType?.contains('pdf') == true ? '.pdf' : '.bin';
    return '${prefix}_$timestamp$ext';
  }

  /// Membersihkan karakter berbahaya pada nama berkas
  String _sanitizeFileName(String name) {
    return name
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), '_')
        .trim();
  }

  /// Menyalin berkas sumber ke direktori unduhan permanen perangkat
  Future<File> persistFileToStorage(File sourceFile, String fileName) async {
    Directory targetDir;
    try {
      final extDir = await getExternalStorageDirectory();
      if (extDir != null) {
        final downloadSubDir = Directory(p.join(extDir.path, 'Downloads'));
        if (!await downloadSubDir.exists()) {
          await downloadSubDir.create(recursive: true);
        }
        targetDir = downloadSubDir;
      } else {
        targetDir = await getApplicationDocumentsDirectory();
      }
    } catch (_) {
      targetDir = await getApplicationDocumentsDirectory();
    }

    final filePath = p.join(targetDir.path, fileName);
    final targetFile = File(filePath);
    if (await targetFile.exists()) {
      try {
        await targetFile.delete();
      } catch (err) {
        AppLogger.warn('FileDownloadService', err);
      }
    }
    return await sourceFile.copy(filePath);
  }

  /// Menyimpan byte ke direktori dokumen lokal perangkat
  Future<File> persistBytesToFile(List<int> bytes, String fileName) async {
    return _persistBytesToFile(bytes, fileName);
  }

  Future<File> _persistBytesToFile(List<int> bytes, String fileName) async {
    Directory targetDir;
    try {
      // Prioritaskan direktori Download eksternal jika tersedia di Android
      final extDir = await getExternalStorageDirectory();
      if (extDir != null) {
        final downloadSubDir = Directory(p.join(extDir.path, 'Downloads'));
        if (!await downloadSubDir.exists()) {
          await downloadSubDir.create(recursive: true);
        }
        targetDir = downloadSubDir;
      } else {
        targetDir = await getApplicationDocumentsDirectory();
      }
    } catch (_) {
      targetDir = await getApplicationDocumentsDirectory();
    }

    final filePath = p.join(targetDir.path, fileName);
    final file = File(filePath);
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}
