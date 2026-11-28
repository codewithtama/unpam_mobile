import 'package:flutter/material.dart';

/// Widget reusable untuk menampilkan logo resmi ekosistem Satu UNPAM
/// (`assets/logos/*.png`) dengan fallback aman ke [IconData].
class UnpamAppLogo extends StatelessWidget {
  final String? assetPath;
  final IconData fallbackIcon;
  final Color fallbackColor;
  final double size;
  final double? padding;
  final Color? containerColor;
  final double borderRadius;

  const UnpamAppLogo({
    super.key,
    required this.assetPath,
    required this.fallbackIcon,
    required this.fallbackColor,
    this.size = 44,
    this.padding,
    this.containerColor,
    this.borderRadius = 12,
  });

  static const String satuUnpam = 'assets/logos/satu_unpam.png';
  static const String myUnpam = 'assets/logos/myunpam.png';
  static const String mentari = 'assets/logos/mentari.png';
  static const String sispema = 'assets/logos/sispema.png';
  static const String siskerma = 'assets/logos/siskerma.png';
  static const String myLsp = 'assets/logos/mylsp.png';
  static const String myLb = 'assets/logos/mylb.png';
  static const String tracerStudy = 'assets/logos/tracer_study.png';
  static const String ems = 'assets/logos/ems.png';
  static const String wisuda = 'assets/logos/wisuda.png';
  static const String rencanaStudi = 'assets/logos/rencana_studi.png';
  static const String hasilStudi = 'assets/logos/hasil_studi.png';
  static const String kartuUjian = 'assets/logos/kartu_ujian.png';
  static const String keuangan = 'assets/logos/keuangan.png';
  static const String sertifikat = 'assets/logos/sertifikat.png';
  static const String pengaturanAi = 'assets/logos/pengaturan_ai.png';
  static const String jadwalKuliah = 'assets/logos/jadwal_kuliah.png';
  static const String rangkumanNilai = 'assets/logos/rangkuman_nilai.png';
  static const String presensi = 'assets/logos/presensi.png';
  static const String izinProyek = 'assets/logos/izin_proyek.png';
  static const String uaps = 'assets/logos/uaps.png';
  static const String dokumen = 'assets/logos/dokumen.png';
  static const String menuLainnya = 'assets/logos/menu_lainnya.png';
  static const String aiParafrase = 'assets/logos/ai_parafrase.png';

  static String? pathForCode(String code) {
    switch (code.trim().toLowerCase()) {
      case 'satu':
      case 'satu_unpam':
      case 'satuunpam':
        return satuUnpam;
      case 'myunpam':
      case 'my_unpam':
        return myUnpam;
      case 'elearning':
      case 'mentari':
        return mentari;
      case 'sispema':
        return sispema;
      case 'siskerma':
        return siskerma;
      case 'mylsp':
      case 'lsp':
        return myLsp;
      case 'mylb':
      case 'lb':
        return myLb;
      case 'tracer-study':
      case 'tracer_study':
      case 'tracerstudy':
      case 'alumni':
        return tracerStudy;
      case 'ems':
      case 'event':
        return ems;
      case 'wisuda':
        return wisuda;
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectivePadding = padding ?? (size * 0.14);
    final bg = containerColor ?? fallbackColor.withValues(alpha: 0.12);
    final path = assetPath;

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(effectivePadding),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: path != null && path.isNotEmpty
          ? Image.asset(
              path,
              fit: BoxFit.contain,
              cacheWidth: 192,
              filterQuality: FilterQuality.high,
              errorBuilder: (_, __, ___) => Icon(
                fallbackIcon,
                color: fallbackColor,
                size: size * 0.52,
              ),
            )
          : Icon(
              fallbackIcon,
              color: fallbackColor,
              size: size * 0.52,
            ),
    );
  }
}
