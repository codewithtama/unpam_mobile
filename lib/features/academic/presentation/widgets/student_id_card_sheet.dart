import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/unpam_app_logo.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/student_biodata_model.dart';
import '../providers/academic_portal_provider.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
class StudentIdCardSheet extends StatefulWidget {
  final StudentBiodata biodata;
  final Uint8List? photoBytes;
  final bool autoDownload;

  const StudentIdCardSheet({
    super.key,
    required this.biodata,
    this.photoBytes,
    this.autoDownload = false,
  });

  static Future<void> show(
    BuildContext context, {
    required StudentBiodata biodata,
    Uint8List? photoBytes,
    bool autoDownload = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StudentIdCardSheet(
        biodata: biodata,
        photoBytes: photoBytes,
        autoDownload: autoDownload,
      ),
    );
  }

  @override
  State<StudentIdCardSheet> createState() => _StudentIdCardSheetState();
}

class _StudentIdCardSheetState extends State<StudentIdCardSheet> {
  final GlobalKey _cardBoundaryKey = GlobalKey();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final portal = context.read<AcademicPortalProvider>();
      if (portal.studentPhotoBytes == null && !portal.isLoadingStudentPhoto) {
        portal.fetchStudentPhoto(forceRefresh: true);
      }
      if (widget.autoDownload) {
        _downloadIdCard();
      }
    });
  }

  Future<void> _downloadIdCard() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final boundary = _cardBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception('Kartu belum siap dirender.');
      }
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw Exception('Gagal mengonversi ID Card ke PNG.');
      }
      final bytes = byteData.buffer.asUint8List();
      final dir = await getApplicationDocumentsDirectory();
      final safeNim =
          widget.biodata.nim.replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '');
      final filePath =
          '${dir.path}/KTM_${safeNim.isEmpty ? 'UNPAM' : safeNim}.png';
      final file = File(filePath);
      await file.writeAsBytes(bytes, flush: true);

      if (!mounted) return;
      ThePamsToast.success(context, 'ID Card tersimpan di $filePath');
      await OpenFilex.open(filePath);
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal mengunduh ID Card: $e', assetPath: ThePamsLottieAssets.unduhPdf);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Consumer<AcademicPortalProvider>(
      builder: (ctx, portal, _) {
        final effectivePhoto = portal.studentPhotoBytes ?? widget.photoBytes;
        return Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.of(context).padding.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'ID Card Mahasiswa (KTM)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Muat ulang foto profil',
                    onPressed: portal.isLoadingStudentPhoto
                        ? null
                        : () => portal.fetchStudentPhoto(forceRefresh: true),
                    icon: portal.isLoadingStudentPhoto
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.refresh),
                          )
                        : Icon(Icons.refresh_rounded, color: colors.textMuted),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: colors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              InteractiveViewer(
                minScale: 0.85,
                maxScale: 3.0,
                child: RepaintBoundary(
                  key: _cardBoundaryKey,
                  child: StudentKtmCard(
                    biodata: widget.biodata,
                    photoBytes: effectivePhoto,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Cubit untuk memperbesar',
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryLight,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _isSaving ? null : _downloadIdCard,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: ThePamsMiniLoader(size: 18, assetPath: ThePamsLottieAssets.submit),
                        )
                      : const Icon(Icons.download_rounded, size: 20),
                  label: Text(
                    _isSaving ? 'Menyimpan...' : 'Download ID Card',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Desain KTM resmi Universitas Pamulang sesuai referensi fisik `assets/ktm.jpg`.
/// Menggunakan kanvas virtual tetap `340 × 214` (rasio ISO ID-1 `1.586:1`) di dalam
/// `FittedBox` sehingga proporsi elemen selalu presisi dan tidak pernah acak-acakan
/// di thumbnail kecil maupun saat diekspor PNG 3x.
class StudentKtmCard extends StatelessWidget {
  final StudentBiodata biodata;
  final Uint8List? photoBytes;
  final bool compact;

  const StudentKtmCard({
    super.key,
    required this.biodata,
    this.photoBytes,
    this.compact = false,
  });

  static const double _canvasWidth = 340.0;
  static const double _canvasHeight = 214.0;

  String _initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (parts.isEmpty) return 'UN';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final prodiRaw = (biodata.programStudi?.namaProdi ?? 'SISTEM INFORMASI')
        .trim()
        .toUpperCase();
    final jenjang = (biodata
                .programStudi?.jenjangPendidikan?.singkatanJenjangPendidikan ??
            '')
        .trim()
        .toUpperCase();
    final prodiLabel = (jenjang.isNotEmpty && !prodiRaw.contains(jenjang))
        ? '$prodiRaw $jenjang'
        : prodiRaw;
    final hasPhoto = photoBytes != null && photoBytes!.isNotEmpty;

    return AspectRatio(
      aspectRatio: _canvasWidth / _canvasHeight,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFF6F8FB),
          borderRadius: BorderRadius.circular(compact ? 8 : 15),
          border: Border.all(
            color: const Color(0xFFCBD5E1),
            width: compact ? 0.6 : 1.0,
          ),
          boxShadow: compact
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
        ),
        clipBehavior: Clip.antiAlias,
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: _canvasWidth,
            height: _canvasHeight,
            child: Stack(
              children: [
                // 1. Latar putih mutiara, watermark peta tipis, & gelombang biru-kuning resmi
                const Positioned.fill(
                  child: CustomPaint(
                    painter: _KtmBackgroundPainter(),
                  ),
                ),

                // 2. Kiri Atas: Logo Bulat UNPAM + UNIVERSITAS PAMULANG
                Positioned(
                  left: 16,
                  top: 16,
                  right: 112,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Image.asset(
                        UnpamAppLogo.wisuda,
                        width: 40,
                        height: 40,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        errorBuilder: (_, __, ___) => Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(
                            color: Color(0xFF0047AB),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.school_rounded,
                            color: Color(0xFFF2D61B),
                            size: 22,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'UNIVERSITAS',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Color(0xFF102A63),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.0,
                                height: 1.05,
                              ),
                            ),
                            Text(
                              'PAMULANG',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Color(0xFF102A63),
                                fontSize: 17.0,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.4,
                                height: 0.98,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 3. Kanan Atas: Pas Foto Resmi Mahasiswa (rasio 3:4)
                Positioned(
                  right: 18,
                  top: 14,
                  child: Container(
                    width: 68,
                    height: 86,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2ECF9),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: Colors.white, width: 1.4),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 5,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: hasPhoto
                        ? Image.memory(
                            photoBytes!,
                            fit: BoxFit.cover,
                            alignment: Alignment.topCenter,
                            gaplessPlayback: true,
                            errorBuilder: (_, __, ___) => _PhotoFallback(
                              initials: _initials(biodata.namaMahasiswa),
                            ),
                          )
                        : _PhotoFallback(
                            initials: _initials(biodata.namaMahasiswa),
                          ),
                  ),
                ),

                // 4. Kanan Tengah (Tepat di bawah Pas Foto, di atas gelombang): NIM -> Nama -> Prodi
                Positioned(
                  left: 116,
                  right: 18,
                  top: 106,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        biodata.nim.trim().isNotEmpty ? biodata.nim.trim() : '-',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        biodata.namaMahasiswa.trim().toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontSize: 12.2,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.2,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 1.5),
                      Text(
                        prodiLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: Color(0xFF1E293B),
                          fontSize: 10.2,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.25,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),

                // 5. Kiri Bawah (Di dalam area gelombang biru): Kotak QR Code
                Positioned(
                  left: 16,
                  bottom: 13,
                  child: Container(
                    padding: const EdgeInsets.all(3.5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: SizedBox(
                      width: 52,
                      height: 52,
                      child: CustomPaint(
                        painter: _QrMatrixPainter(seedText: biodata.nim),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoFallback extends StatelessWidget {
  final String initials;

  const _PhotoFallback({required this.initials});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFDBEAFE), Color(0xFFBFDBFE)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: const TextStyle(
          color: Color(0xFF0E3A8A),
          fontSize: 22,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Melukis latar belakang KTM UNPAM persis `assets/ktm.jpg`:
/// - Dasar putih mutiara halus
/// - Watermark peta dunia tipis di tengah
/// - Gelombang biru royal (`#0047AB`) kiri-bawah yang melengkung lembut ke kanan-bawah
/// - Pita kuning cerah (`#F2D61B`) & pita biru tipis paralel di sepanjang kurva gelombang
class _KtmBackgroundPainter extends CustomPainter {
  const _KtmBackgroundPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Dasar putih mutiara
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFBFCFE), Color(0xFFEDF2F8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // 2. Watermark peta tipis di tengah kartu (halus seperti cetakan fisik KTM)
    final mapPaint = Paint()..color = const Color(0xFF94A3B8).withValues(alpha: 0.13);
    canvas.drawOval(Rect.fromLTWH(w * 0.24, h * 0.34, w * 0.20, h * 0.18), mapPaint);
    canvas.drawOval(Rect.fromLTWH(w * 0.42, h * 0.30, w * 0.22, h * 0.22), mapPaint);
    canvas.drawOval(Rect.fromLTWH(w * 0.35, h * 0.50, w * 0.14, h * 0.18), mapPaint);
    canvas.drawOval(Rect.fromLTWH(w * 0.58, h * 0.48, w * 0.15, h * 0.15), mapPaint);

    // 3. Pita biru luar tipis (bingkai atas kurva kuning, persis ktm.jpg)
    final outerBlueCurve = Path()
      ..moveTo(0, h * 0.545)
      ..cubicTo(w * 0.25, h * 0.675, w * 0.54, h * 0.855, w * 0.76, h * 0.845)
      ..quadraticBezierTo(w * 0.90, h * 0.835, w, h * 0.755)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(outerBlueCurve, Paint()..color = const Color(0xFF0049B0));

    // 4. Pita kuning cerah di dalam tepi kurva biru
    final yellowBand = Path()
      ..moveTo(0, h * 0.568)
      ..cubicTo(w * 0.25, h * 0.698, w * 0.54, h * 0.878, w * 0.76, h * 0.868)
      ..quadraticBezierTo(w * 0.90, h * 0.858, w, h * 0.780)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(yellowBand, Paint()..color = const Color(0xFFF2D61B));

    // 5. Gelombang biru royal utama di bawah pita kuning (menampung QR code kiri bawah)
    final mainBlueWave = Path()
      ..moveTo(0, h * 0.598)
      ..cubicTo(w * 0.25, h * 0.728, w * 0.54, h * 0.908, w * 0.76, h * 0.898)
      ..quadraticBezierTo(w * 0.90, h * 0.888, w, h * 0.812)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      mainBlueWave,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF003B95), Color(0xFF0A58CA)],
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        ).createShader(Rect.fromLTWH(0, h * 0.55, w, h * 0.45)),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _QrMatrixPainter extends CustomPainter {
  final String seedText;

  _QrMatrixPainter({required this.seedText});

  @override
  void paint(Canvas canvas, Size size) {
    const n = 21;
    final cell = size.width / n;
    final bg = Paint()..color = Colors.white;
    final fg = Paint()..color = const Color(0xFF0F172A);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bg);

    void drawFinder(int r0, int c0) {
      for (var r = 0; r < 7; r++) {
        for (var c = 0; c < 7; c++) {
          final isBorder = r == 0 || r == 6 || c == 0 || c == 6;
          final isCenter = r >= 2 && r <= 4 && c >= 2 && c <= 4;
          if (isBorder || isCenter) {
            canvas.drawRect(
              Rect.fromLTWH((c0 + c) * cell, (r0 + r) * cell, cell, cell),
              fg,
            );
          }
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(0, n - 7);
    drawFinder(n - 7, 0);

    var hash = 2166136261;
    for (final code in seedText.codeUnits) {
      hash ^= code;
      hash = (hash * 16777619) & 0x7fffffff;
    }

    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        final inTopLeft = r < 8 && c < 8;
        final inTopRight = r < 8 && c >= n - 8;
        final inBottomLeft = r >= n - 8 && c < 8;
        if (inTopLeft || inTopRight || inBottomLeft) continue;
        if (r == 6 || c == 6) {
          if ((r + c) % 2 == 0) {
            canvas.drawRect(
              Rect.fromLTWH(c * cell, r * cell, cell, cell),
              fg,
            );
          }
          continue;
        }
        final bit = ((hash >> ((r * 7 + c) % 24)) ^ (r * 31 + c * 17)) & 1;
        if (bit == 1) {
          canvas.drawRect(
            Rect.fromLTWH(c * cell, r * cell, cell, cell),
            fg,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrMatrixPainter oldDelegate) =>
      oldDelegate.seedText != seedText;
}
