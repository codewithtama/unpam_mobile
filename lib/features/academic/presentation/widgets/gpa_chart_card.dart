import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/academic_extra_models.dart';
import '../../domain/models/academic_grades_model.dart';

import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
class GpaChartCard extends StatelessWidget {
  final AcademicGradesResponse? grades;
  final AcademicHistoryBundle? academicHistory;
  final double? fallbackIpk;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback onRefresh;

  const GpaChartCard({
    super.key,
    required this.grades,
    this.academicHistory,
    this.fallbackIpk,
    required this.isLoading,
    this.errorMessage,
    required this.onRefresh,
  });

  /// Hitung daftar titik grafik (Semester, IPS, IPK kumulatif) secara akurat.
  /// Melewati semester berjalan yang belum memiliki nilai sama sekali agar garis
  /// IPS tidak anjlok palsu ke 0.00.
  static List<({int semester, double ips, double ipk})> buildPointsFromGrades(
    AcademicGradesResponse? g,
  ) {
    if (g == null) return const [];

    final grouped = g.groupedBySemester;
    final semesters = grouped.keys.where((s) => s > 0).toList()..sort();

    var cumulativeSks = 0;
    var cumulativePoints = 0.0;
    final points = <({int semester, double ips, double ipk})>[];

    for (final sem in semesters) {
      final courses = grouped[sem] ?? const [];
      var gradedSks = 0;
      var semPoints = 0.0;
      for (final c in courses) {
        final gp = c.totalGradePoint;
        if (gp > 0 && c.sks > 0) {
          gradedSks += c.sks;
          semPoints += gp;
        }
      }
      if (gradedSks == 0 || semPoints <= 0) {
        // Semester sedang berjalan / belum ada nilai yang dirilis
        continue;
      }
      final ips = (semPoints / gradedSks).clamp(0.0, 4.0);
      cumulativeSks += gradedSks;
      cumulativePoints += semPoints;
      final ipk = (cumulativePoints / cumulativeSks).clamp(0.0, 4.0);
      points.add((semester: sem, ips: ips, ipk: ipk));
    }

    // Fallback: jika daftar rangkuman kosong namun IPK ringkasan tersedia
    if (points.isEmpty && g.ipkValue > 0) {
      final clampedIpk = g.ipkValue.clamp(0.0, 4.0);
      points.add((semester: 1, ips: clampedIpk, ipk: clampedIpk));
    }

    return points;
  }

  /// Gabungkan titik grafik dari transkrip `/api/rangkuman-nilai`, riwayat resmi
  /// `/api/biodata/mahasiswa/akademik`, serta fallback IPK biodata berjalan.
  static List<({int semester, double ips, double ipk})> buildPoints(
    AcademicGradesResponse? g, {
    AcademicHistoryBundle? academicHistory,
    double? fallbackIpk,
  }) {
    final gradePoints = buildPointsFromGrades(g);
    final historyPoints = <({int semester, double ips, double ipk})>[];

    if (academicHistory != null && academicHistory.semesters.isNotEmpty) {
      double? parseScore(String? raw) {
        if (raw == null) return null;
        final normalized = raw.replaceAll(',', '.').trim();
        return double.tryParse(normalized);
      }

      final sorted = List<AcademicSemesterRecord>.from(academicHistory.semesters)
        ..sort((a, b) {
          final na = int.tryParse(a.semesterNumber) ?? 0;
          final nb = int.tryParse(b.semesterNumber) ?? 0;
          return na.compareTo(nb);
        });

      for (final rec in sorted) {
        final sem = int.tryParse(rec.semesterNumber) ?? (historyPoints.length + 1);
        if (sem <= 0) continue;
        final parsedIpk = parseScore(rec.ipk);
        final parsedIps = parseScore(rec.ips);
        if ((parsedIpk == null || parsedIpk <= 0) &&
            (parsedIps == null || parsedIps <= 0)) {
          continue;
        }
        final ipk = (parsedIpk ?? parsedIps ?? 0).clamp(0.0, 4.0);
        final ips = (parsedIps ?? parsedIpk ?? 0).clamp(0.0, 4.0);
        historyPoints.add((semester: sem, ips: ips, ipk: ipk));
      }
    }

    if (gradePoints.length >= historyPoints.length && gradePoints.isNotEmpty) {
      return gradePoints;
    }
    if (historyPoints.isNotEmpty) {
      return historyPoints;
    }
    if (fallbackIpk != null && fallbackIpk > 0) {
      final clamped = fallbackIpk.clamp(0.0, 4.0);
      return [(semester: 1, ips: clamped, ipk: clamped)];
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final points = buildPoints(
      grades,
      academicHistory: academicHistory,
      fallbackIpk: fallbackIpk,
    );
    final latestIpk = grades != null && grades!.ipkValue > 0
        ? grades!.ipkValue
        : (points.isNotEmpty
            ? points.last.ipk
            : (fallbackIpk != null && fallbackIpk! > 0 ? fallbackIpk : null));
    final latestIps = points.isNotEmpty ? points.last.ips : null;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colors.accentMuted,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.trending_up_rounded,
                  color: colors.accent,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Grafik IPK & IPS',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    Text(
                      points.isNotEmpty
                          ? '${points.length} semester bernilai'
                          : 'Perkembangan nilai per semester',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (isLoading)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: ThePamsMiniLoader(size: 18, assetPath: ThePamsLottieAssets.refresh),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _LegendItem(
                color: const Color(0xFF22C55E),
                label: latestIpk != null
                    ? 'IPK ${latestIpk.toStringAsFixed(2)}'
                    : 'IPK',
              ),
              const SizedBox(width: 24),
              _LegendItem(
                color: const Color(0xFF6366F1),
                label: latestIps != null
                    ? 'IPS ${latestIps.toStringAsFixed(2)}'
                    : 'IPS',
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (points.isEmpty)
            isLoading
                ? const GpaChartLoadingSkeleton()
                : SizedBox(
                    height: 150,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            errorMessage != null && errorMessage!.isNotEmpty
                                ? 'Gagal memuat data nilai. Pastikan sesi My UNPAM aktif.'
                                : 'Data nilai per semester belum tersedia.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: colors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: onRefresh,
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text(
                              'Muat Ulang Grafik',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
          else
            SizedBox(
              height: 190,
              width: double.infinity,
              child: CustomPaint(
                painter: _DualGpaChartPainter(
                  points: points,
                  gridColor: colors.border,
                  labelColor: colors.textMuted,
                  surfaceColor: colors.surface,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _DualGpaChartPainter extends CustomPainter {
  final List<({int semester, double ips, double ipk})> points;
  final Color gridColor;
  final Color labelColor;
  final Color surfaceColor;

  _DualGpaChartPainter({
    required this.points,
    required this.gridColor,
    required this.labelColor,
    required this.surfaceColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 36.0;
    const rightPad = 16.0;
    const topPad = 18.0;
    const bottomPad = 24.0;

    final chartW = math.max(10.0, size.width - leftPad - rightPad);
    final chartH = math.max(10.0, size.height - topPad - bottomPad);

    final gridPaint = Paint()
      ..color = Color.lerp(surfaceColor, gridColor, 0.65)!
      ..strokeWidth = 1;

    final textStyle = TextStyle(
      color: labelColor,
      fontSize: 10,
      fontWeight: FontWeight.w500,
    );

    // Draw horizontal gridlines 0.00..4.00
    for (var step = 0; step <= 4; step++) {
      final y = topPad + chartH * (1.0 - step / 4.0);
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(leftPad + chartW, y),
        gridPaint,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: step.toDouble().toStringAsFixed(2),
          style: textStyle,
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }

    Offset pointAt(int i, double value) {
      final dx = points.length == 1
          ? leftPad + chartW / 2
          : leftPad + (chartW * i / (points.length - 1));
      final dy = topPad + chartH * (1.0 - (value.clamp(0.0, 4.0) / 4.0));
      return Offset(dx, dy);
    }

    final ipkOffsets = [
      for (var i = 0; i < points.length; i++) pointAt(i, points[i].ipk),
    ];
    final ipsOffsets = [
      for (var i = 0; i < points.length; i++) pointAt(i, points[i].ips),
    ];

    void drawSeries(List<Offset> offsets, Color color) {
      if (offsets.isEmpty) return;
      if (offsets.length > 1) {
        final linePath = _smoothPath(offsets);
        final fillPath = Path.from(linePath)
          ..lineTo(offsets.last.dx, topPad + chartH)
          ..lineTo(offsets.first.dx, topPad + chartH)
          ..close();

        final fillPaint = Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(surfaceColor, color, 0.22)!,
              Color.lerp(surfaceColor, color, 0.02)!,
            ],
          ).createShader(Rect.fromLTWH(leftPad, topPad, chartW, chartH));
        canvas.drawPath(fillPath, fillPaint);

        final strokePaint = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(linePath, strokePaint);
      }

      for (final o in offsets) {
        canvas.drawCircle(o, 4.5, Paint()..color = color);
        canvas.drawCircle(o, 2.3, Paint()..color = surfaceColor);
      }
    }

    drawSeries(ipkOffsets, const Color(0xFF22C55E));
    drawSeries(ipsOffsets, const Color(0xFF6366F1));

    // Draw numeric IPS value above each point & X-axis semester labels
    for (var i = 0; i < points.length; i++) {
      final dx = points.length == 1
          ? leftPad + chartW / 2
          : leftPad + (chartW * i / (points.length - 1));
      final topY = math.min(ipkOffsets[i].dy, ipsOffsets[i].dy);
      final valTp = TextPainter(
        text: TextSpan(
          text: points[i].ips.toStringAsFixed(2),
          style: const TextStyle(
            color: Color(0xFF6366F1),
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      valTp.paint(
        canvas,
        Offset(
          (dx - valTp.width / 2).clamp(leftPad, size.width - valTp.width),
          math.max(0.0, topY - valTp.height - 4),
        ),
      );

      final tp = TextPainter(
        text: TextSpan(text: 'Smt ${points[i].semester}', style: textStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(
          (dx - tp.width / 2).clamp(leftPad - 4, size.width - tp.width),
          topPad + chartH + 6,
        ),
      );
    }
  }

  Path _smoothPath(List<Offset> pts) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    if (pts.length == 1) return path;
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      path.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }
    return path;
  }

  @override
  bool shouldRepaint(covariant _DualGpaChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.surfaceColor != surfaceColor;
  }
}

class GpaChartLoadingSkeleton extends StatelessWidget {
  const GpaChartLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    const heights = [42.0, 68.0, 56.0, 82.0];
    return SizedBox(
      height: 154,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              const ThePamsMiniLoader(
                size: 20,
                assetPath: ThePamsLottieAssets.aiThinking,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Memuat grafik IPK & IPS...',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ThePamsShimmer(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < heights.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          ShimmerSkeletonBox(
                            width: double.infinity,
                            height: heights[i],
                            borderRadius: 8,
                          ),
                          const SizedBox(height: 6),
                          const ShimmerSkeletonBox(
                            width: 28,
                            height: 10,
                            borderRadius: 4,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
