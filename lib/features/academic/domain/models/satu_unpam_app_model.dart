import 'package:flutter/material.dart';
import '../../../../core/widgets/unpam_app_logo.dart';

@immutable
class SatuUnpamAppItem {
  final String id;
  final String code;
  final String name;
  final String fullname;
  final String description;
  final String domain;
  final String link;
  final List<String> tags;
  final int sort;
  final bool status;
  final bool sandbox;

  const SatuUnpamAppItem({
    required this.id,
    required this.code,
    required this.name,
    required this.fullname,
    required this.description,
    required this.domain,
    required this.link,
    required this.tags,
    required this.sort,
    this.status = true,
    this.sandbox = false,
  });

  String? get assetLogoPath => UnpamAppLogo.pathForCode(code);

  bool get isNativeIntegrated {
    final c = code.trim().toLowerCase();
    return c == 'myunpam' || c == 'elearning' || c == 'mentari';
  }

  IconData get fallbackIcon {
    switch (code.trim().toLowerCase()) {
      case 'myunpam':
        return Icons.school_rounded;
      case 'elearning':
      case 'mentari':
        return Icons.wb_sunny_rounded;
      case 'sispema':
        return Icons.emoji_events_rounded;
      case 'siskerma':
        return Icons.handshake_rounded;
      case 'mylsp':
        return Icons.verified_rounded;
      case 'mylb':
        return Icons.translate_rounded;
      case 'tracer-study':
        return Icons.groups_rounded;
      case 'ems':
        return Icons.event_available_rounded;
      case 'wisuda':
        return Icons.workspace_premium_rounded;
      default:
        return Icons.apps_rounded;
    }
  }

  Color get accentColor {
    switch (code.trim().toLowerCase()) {
      case 'myunpam':
        return const Color(0xFF1E3A8A);
      case 'elearning':
      case 'mentari':
        return const Color(0xFFEA580C);
      case 'sispema':
        return const Color(0xFF0F766E);
      case 'siskerma':
        return const Color(0xFF2563EB);
      case 'mylsp':
        return const Color(0xFFDC2626);
      case 'mylb':
        return const Color(0xFF15803D);
      case 'tracer-study':
        return const Color(0xFF0284C7);
      case 'ems':
        return const Color(0xFF4F46E5);
      case 'wisuda':
        return const Color(0xFFD97706);
      default:
        return const Color(0xFF2563EB);
    }
  }

  static const List<String> categories = [
    'Semua',
    'Akademik',
    'Prestasi',
    'Kerjasama',
    'Kurikulum',
    'Penelitian',
    'Keuangan',
    'SDM',
  ];

  bool matchesCategory(String category) {
    final c = category.trim().toLowerCase();
    if (c.isEmpty || c == 'semua') return true;
    final joinedTags = tags.map((t) => t.toLowerCase()).toList();
    final descLower = '$name $fullname $description'.toLowerCase();
    return joinedTags.any((t) => t.contains(c)) || descLower.contains(c);
  }

  bool matchesQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (name.toLowerCase().contains(q) ||
        fullname.toLowerCase().contains(q) ||
        description.toLowerCase().contains(q) ||
        domain.toLowerCase().contains(q) ||
        code.toLowerCase().contains(q)) {
      return true;
    }
    return tags.any((t) => t.toLowerCase().contains(q));
  }

  factory SatuUnpamAppItem.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'];
    final parsedTags = rawTags is List
        ? rawTags
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    return SatuUnpamAppItem(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString().trim() ?? '',
      name: json['name']?.toString().trim() ?? '',
      fullname: json['fullname']?.toString().trim() ?? '',
      description: json['description']?.toString().trim() ?? '',
      domain: json['domain']?.toString().trim() ?? '',
      link: json['link']?.toString().trim() ?? '',
      tags: List.unmodifiable(parsedTags),
      sort: json['sort'] is int
          ? json['sort'] as int
          : int.tryParse(json['sort']?.toString() ?? '') ?? 99,
      status: json['status'] is bool ? json['status'] as bool : true,
      sandbox: json['sandbox'] is bool ? json['sandbox'] as bool : false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'name': name,
        'fullname': fullname,
        'description': description,
        'domain': domain,
        'link': link,
        'tags': tags,
        'sort': sort,
        'status': status,
        'sandbox': sandbox,
      };

  /// Daftar fallback resmi hasil verifikasi `GET https://satu.unpam.ac.id/api/apps`
  /// pada `SSO.har.json` agar aplikasi tetap tampil instan saat offline.
  static const List<SatuUnpamAppItem> defaultApps = [
    SatuUnpamAppItem(
      id: '4b8c4da4-9e7f-4757-8982-fa917a3ab88c',
      code: 'myunpam',
      name: 'MY UNPAM',
      fullname: 'MY UNPAM',
      description: 'Sistem informasi akademik mahasiswa Universitas Pamulang',
      domain: 'my.unpam.ac.id',
      link: 'https://my.unpam.ac.id/api/loginsso',
      tags: ['unpam', 'sia', 'akademik', 'keuangan', 'presensi'],
      sort: 1,
    ),
    SatuUnpamAppItem(
      id: '3315c9c0-d9bd-4967-af5f-32b66999bf51',
      code: 'elearning',
      name: 'MENTARI',
      fullname: 'MANAJEMEN TERPADU PEMBELAJARAN DARING',
      description: 'Manajemen terpadu pembelajaran daring',
      domain: 'mentari.unpam.ac.id',
      link: 'https://mentari.unpam.ac.id/api/loginsso',
      tags: ['mentari', 'elearning', 'learning', 'akademik'],
      sort: 3,
    ),
    SatuUnpamAppItem(
      id: 'b43680dc-4215-477b-b1ef-d7ee34025151',
      code: 'sispema',
      name: 'SISPEMA',
      fullname: 'SISTEM PEMERINGKATAN MAHASISWA UNTUK PRESTASI AKADEMIK',
      description: 'Sistem pemeringkatan mahasiswa untuk prestasi akademik',
      domain: 'sispema.unpam.ac.id',
      link: 'https://sispema.unpam.ac.id/api/loginsso',
      tags: ['sispema', 'akademik', 'prestasi', 'beasiswa', 'penelitian'],
      sort: 5,
    ),
    SatuUnpamAppItem(
      id: '30715859-e7a9-43a3-b7d0-cfadd4a86266',
      code: 'siskerma',
      name: 'SISKERMA',
      fullname: 'SISTEM KERJASAMA',
      description: 'Sistem kerjasama',
      domain: 'siskerma.unpam.ac.id',
      link: 'https://siskerma.unpam.ac.id/api/loginsso',
      tags: ['siskerma', 'kerjasama', 'ia', 'mou'],
      sort: 7,
    ),
    SatuUnpamAppItem(
      id: 'b06c2855-f1fc-4e85-a56f-43cdc1376ea8',
      code: 'mylsp',
      name: 'MY LSP',
      fullname: 'SISTEM SERTIFIKASI UNPAM',
      description: 'Sistem sertifikasi UNPAM',
      domain: 'mylsp.unpam.ac.id',
      link: 'https://mylsp.unpam.ac.id/api/loginsso',
      tags: ['sakura', 'kurikulum', 'kkni', 'sertifikasi'],
      sort: 9,
    ),
    SatuUnpamAppItem(
      id: '35c5cdcd-7546-4032-8965-65cefc05eb12',
      code: 'mylb',
      name: 'MY LB',
      fullname: 'SISTEM LEMBAGA BAHASA UNPAM',
      description: 'Sistem lembaga bahasa UNPAM',
      domain: 'mylb.unpam.ac.id',
      link: 'https://mylb.unpam.ac.id/api/loginsso',
      tags: ['sakura', 'kurikulum', 'kkni', 'bahasa'],
      sort: 10,
    ),
    SatuUnpamAppItem(
      id: 'e36af231-2760-4fa7-94f5-c72b981a8b97',
      code: 'tracer-study',
      name: 'TRACER STUDY',
      fullname: 'TRACER STUDY UNIVERSITAS PAMULANG',
      description: 'Tracer study Universitas Pamulang',
      domain: 'alumni.unpam.ac.id',
      link: 'https://alumni.unpam.ac.id/api/auth/loginsso',
      tags: ['alumni', 'tracer-study', 'tracer', 'akademik'],
      sort: 12,
    ),
    SatuUnpamAppItem(
      id: '7c2e2f8a-0000-4000-8000-000000000008',
      code: 'ems',
      name: 'EMS',
      fullname: 'EVENT MANAGEMENT SYSTEM',
      description: 'Event management system, seminar & PKKMB',
      domain: 'event.unpam.ac.id',
      link: 'https://event.unpam.ac.id/api/loginsso',
      tags: ['event', 'seminar', 'pkkmb', 'workshop'],
      sort: 14,
    ),
    SatuUnpamAppItem(
      id: '7c2e2f8a-0000-4000-8000-000000000009',
      code: 'wisuda',
      name: 'WISUDA',
      fullname: 'PORTAL WISUDA UNPAM',
      description: 'Aplikasi manajemen dan pendaftaran wisuda',
      domain: 'wisuda.unpam.ac.id',
      link: 'https://wisuda.unpam.ac.id/api/loginsso',
      tags: ['unpam', 'wisuda', 'lulusan', 'akademik'],
      sort: 16,
    ),
  ];
}
