import 'package:flutter/material.dart';

/// Breakpoint adaptif berbasis lebar jendela aplikasi (`LayoutBuilder` / `MediaQuery.sizeOf`).
/// Mengikuti pedoman Flutter Adaptive Layouts tanpa mengunci orientasi atau memeriksa tipe perangkat.
class AppBreakpoints {
  const AppBreakpoints._();

  /// Ponsel / jendela sempit (`< 600dp`).
  static const double compactMax = 600.0;

  /// Tablet kecil / foldable / split-screen (`600dp – 899dp`).
  static const double mediumMax = 900.0;

  /// Lebar maksimum konten baca pada layar sedang & besar.
  static const double mediumContentMaxWidth = 840.0;
  static const double expandedContentMaxWidth = 1120.0;

  static bool isCompact(double width) => width < compactMax;
  static bool isMedium(double width) => width >= compactMax && width < mediumMax;
  static bool isExpanded(double width) => width >= mediumMax;

  static double horizontalPaddingFor(double width) {
    if (width >= mediumMax) return 24.0;
    if (width >= compactMax) return 20.0;
    return 16.0;
  }

  static double maxContentWidthFor(double width) {
    if (width >= mediumMax) return expandedContentMaxWidth;
    if (width >= compactMax) return mediumContentMaxWidth;
    return double.infinity;
  }

  /// Jumlah kolom menu cepat adaptif: 5 di ponsel (sesuai referensi MAU),
  /// 6 di tablet sedang, 8 di layar lebar.
  static int quickMenuColumnsFor(double width) {
    if (width >= mediumMax) return 8;
    if (width >= compactMax) return 6;
    if (width < 330) return 4;
    return 5;
  }

  /// Jumlah kolom kartu daftar (Jadwal, Presensi, Kelas Mentari, Rekap Kuis).
  static int cardListColumnsFor(double width) {
    if (width >= 1040) return 3;
    if (width >= compactMax) return 2;
    return 1;
  }
}

/// Membatasi lebar konten di layar tablet/desktop agar kartu tidak melar berlebihan
/// sekaligus tetap terpusat dengan rapi.
class AdaptiveContentFrame extends StatelessWidget {
  final Widget child;
  final double? maxWidth;
  final EdgeInsetsGeometry? padding;

  const AdaptiveContentFrame({
    super.key,
    required this.child,
    this.maxWidth,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveMax =
            maxWidth ?? AppBreakpoints.maxContentWidthFor(constraints.maxWidth);
        Widget content = child;
        if (padding != null) {
          content = Padding(padding: padding!, child: content);
        }
        if (effectiveMax.isFinite && constraints.maxWidth > effectiveMax) {
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: effectiveMax),
              child: content,
            ),
          );
        }
        return content;
      },
    );
  }
}

/// Helper untuk membagi daftar widget menjadi baris multi-kolom adaptif tanpa
/// memaksa tinggi seragam (cocok untuk kartu jadwal / presensi / accordion dinamis).
class AdaptiveResponsiveRows extends StatelessWidget {
  final List<Widget> children;
  final double spacing;
  final double runSpacing;
  final int? forceColumns;

  const AdaptiveResponsiveRows({
    super.key,
    required this.children,
    this.spacing = 12,
    this.runSpacing = 12,
    this.forceColumns,
  });

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = forceColumns ??
            AppBreakpoints.cardListColumnsFor(constraints.maxWidth);
        if (cols <= 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                children[i],
                if (i < children.length - 1) SizedBox(height: runSpacing),
              ],
            ],
          );
        }

        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += cols) {
          final rowItems = <Widget>[];
          for (var c = 0; c < cols; c++) {
            final idx = i + c;
            if (idx < children.length) {
              rowItems.add(Expanded(child: children[idx]));
            } else {
              rowItems.add(const Expanded(child: SizedBox.shrink()));
            }
            if (c < cols - 1) {
              rowItems.add(SizedBox(width: spacing));
            }
          }
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: rowItems,
            ),
          );
          if (i + cols < children.length) {
            rows.add(SizedBox(height: runSpacing));
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }
}
