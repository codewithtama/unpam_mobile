import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../data/network_lab_templates.dart';

class NetworkLabDiagramPreview extends StatefulWidget {
  const NetworkLabDiagramPreview({
    super.key,
    required this.spec,
    required this.onDownloadSvg,
    required this.onDownloadDrawio,
    this.exporting = false,
  });

  final Map<String, dynamic> spec;
  final VoidCallback onDownloadSvg;
  final VoidCallback onDownloadDrawio;
  final bool exporting;

  @override
  State<NetworkLabDiagramPreview> createState() =>
      _NetworkLabDiagramPreviewState();
}

class _NetworkLabDiagramPreviewState extends State<NetworkLabDiagramPreview> {
  final TransformationController _transformController =
      TransformationController();

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final rawDevices = widget.spec['devices'];
    final devices = rawDevices is List
        ? rawDevices
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];
    final rawLinks = widget.spec['links'];
    final links = rawLinks is List
        ? rawLinks
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];

    final validation = NetworkLabTemplates.validateSpecLocally(widget.spec);
    final positions = <String, Offset>{};
    for (var i = 0; i < devices.length; i++) {
      final d = devices[i];
      final name = d['name']?.toString() ?? 'D$i';
      final x = (d['x'] as num?)?.toDouble() ?? (140 + (i % 3) * 260);
      final y = (d['y'] as num?)?.toDouble() ?? (100 + (i ~/ 3) * 160);
      positions[name] = Offset(x.clamp(80.0, 820.0), y.clamp(70.0, 540.0));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () =>
                  _transformController.value = Matrix4.identity(),
              icon: const Icon(Icons.center_focus_strong_rounded, size: 18),
              label: const Text('Reset Zoom'),
            ),
            FilledButton.tonalIcon(
              onPressed: widget.exporting ? null : widget.onDownloadSvg,
              icon: const Icon(Icons.image_outlined, size: 18),
              label: const Text('Download SVG'),
            ),
            FilledButton.tonalIcon(
              onPressed: widget.exporting ? null : widget.onDownloadDrawio,
              icon: const Icon(Icons.schema_outlined, size: 18),
              label: const Text('Download Draw.io'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          height: 380,
          decoration: BoxDecoration(
            color: colors.surfaceAlt,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InteractiveViewer(
            transformationController: _transformController,
            constrained: false,
            boundaryMargin: const EdgeInsets.all(80),
            minScale: 0.4,
            maxScale: 3.0,
            child: SizedBox(
              width: 900,
              height: 620,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _LinkPainter(
                        links: links,
                        positions: positions,
                        lineColor: colors.accent,
                      ),
                    ),
                  ),
                  for (var i = 0; i < devices.length; i++)
                    Builder(
                      builder: (context) {
                        final d = devices[i];
                        final name = d['name']?.toString() ?? 'D$i';
                        final pos = positions[name] ?? const Offset(120, 120);
                        final info = NetworkLabTemplates.infoFor(
                            d['type']?.toString() ?? '');
                        final hasErr =
                            (validation.deviceErrors[name]?.isNotEmpty ?? false);
                        final ip = (d['ip'] ?? '').toString().trim();
                        final vlan = d['vlan'];
                        return Positioned(
                          left: pos.dx - 70,
                          top: pos.dy - 36,
                          child: Container(
                            width: 140,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: hasErr
                                  ? colors.dangerMuted
                                  : colors.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: hasErr
                                    ? AppTheme.dangerRed
                                    : colors.accent,
                                width: hasErr ? 1.8 : 1.2,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(info.icon,
                                    size: 20,
                                    color: hasErr
                                        ? AppTheme.dangerRed
                                        : colors.accent),
                                const SizedBox(height: 3),
                                Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                if (ip.isNotEmpty)
                                  Text(
                                    ip,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontFamily: 'monospace',
                                      color: colors.textMuted,
                                    ),
                                  ),
                                if (vlan != null)
                                  Text(
                                    'VLAN $vlan',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: colors.accent,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Cubit untuk zoom & geser untuk melihat seluruh topologi.',
          style: TextStyle(fontSize: 11.5, color: colors.textMuted),
        ),
      ],
    );
  }
}

class _LinkPainter extends CustomPainter {
  const _LinkPainter({
    required this.links,
    required this.positions,
    required this.lineColor,
  });

  final List<Map<String, dynamic>> links;
  final Map<String, Offset> positions;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    for (final l in links) {
      final p1 = positions[l['a']?.toString()];
      final p2 = positions[l['b']?.toString()];
      if (p1 == null || p2 == null) continue;
      canvas.drawLine(p1, p2, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _LinkPainter oldDelegate) => true;
}
