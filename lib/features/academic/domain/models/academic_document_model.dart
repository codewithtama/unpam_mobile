import 'package:flutter/foundation.dart';

@immutable
class AcademicDocumentCategory {
  final String idKategori;
  final String namaKategori;

  const AcademicDocumentCategory({
    required this.idKategori,
    required this.namaKategori,
  });

  factory AcademicDocumentCategory.fromJson(Map<String, dynamic> json) {
    return AcademicDocumentCategory(
      idKategori: json['id_dokumen_kategori']?.toString() ?? '',
      namaKategori: (json['nama_dokumen_kategori'] as String?)?.trim() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id_dokumen_kategori': idKategori,
        'nama_dokumen_kategori': namaKategori,
      };
  }

@immutable
class AcademicDocumentItem {
  final String idDokumen;
  final String namaDokumen;
  final String url;
  final String idDokumenKategori;
  final String typeUrl;

  const AcademicDocumentItem({
    required this.idDokumen,
    required this.namaDokumen,
    required this.url,
    required this.idDokumenKategori,
    required this.typeUrl,
  });

  /// Endpoint `/api/surat/...` pada My UNPAM ditandai `type_url == "1"` dan
  /// memerlukan Bearer Token / Cookie sesi agar dapat diunduh sebagai PDF.
  bool get requiresAuth =>
      typeUrl.trim() == '1' || url.toLowerCase().contains('my.unpam.ac.id/api/');

  bool get isGoogleDrive =>
      url.toLowerCase().contains('drive.google.com') ||
      url.toLowerCase().contains('docs.google.com');

  String get normalizedUrl =>
      url.contains(' ') ? Uri.encodeFull(url.trim()) : url.trim();

  String get fileExtension {
    final uri = Uri.tryParse(normalizedUrl);
    final path = (uri?.path ?? normalizedUrl.split('?').first).toLowerCase();
    final lastSegment = path.split('/').last;
    final dot = lastSegment.lastIndexOf('.');
    if (dot != -1 && dot < lastSegment.length - 1) {
      final ext = lastSegment.substring(dot + 1);
      if (ext.length <= 5 && RegExp(r'^[a-z0-9]+$').hasMatch(ext)) {
        return ext;
      }
    }
    if (requiresAuth) return 'pdf';
    if (isGoogleDrive) return 'drive';
    final rawType = typeUrl.trim().toLowerCase();
    if (rawType.isNotEmpty && rawType != '0' && rawType != '1') {
      return rawType;
    }
    return 'link';
  }

  String get displayBadge {
    if (requiresAuth) return 'SURAT PDF';
    if (isGoogleDrive) return 'GOOGLE DRIVE';
    final ext = fileExtension;
    if (ext == 'link') return 'TAUTAN';
    return ext.toUpperCase();
  }

  bool get isPdf => fileExtension == 'pdf';

  factory AcademicDocumentItem.fromJson(Map<String, dynamic> json) {
    return AcademicDocumentItem(
      idDokumen: json['id_dokumen']?.toString() ?? '',
      namaDokumen: (json['nama_dokumen'] as String?)?.trim() ?? '',
      url: (json['url'] as String?)?.trim() ?? '',
      idDokumenKategori: json['id_dokumen_kategori']?.toString() ?? '',
      typeUrl: (json['type_url'] as String?)?.trim() ?? '0',
    );
  }

  Map<String, dynamic> toJson() => {
        'id_dokumen': idDokumen,
        'nama_dokumen': namaDokumen,
        'url': url,
        'id_dokumen_kategori': idDokumenKategori,
        'type_url': typeUrl,
      };
}
