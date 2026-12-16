import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../data/network_lab_service.dart';

class NetworkLabToolsSheet extends StatefulWidget {
  const NetworkLabToolsSheet({
    super.key,
    required this.baseUrl,
    required this.token,
    required this.currentSpec,
    required this.onResult,
  });

  final String baseUrl;
  final String token;
  final Map<String, dynamic> currentSpec;
  final ValueChanged<Map<String, dynamic>> onResult;

  @override
  State<NetworkLabToolsSheet> createState() => _NetworkLabToolsSheetState();
}

class _NetworkLabToolsSheetState extends State<NetworkLabToolsSheet> {
  bool _busy = false;
  String? _error;

  NetworkLabService get _svc => NetworkLabService(
        baseUrl: widget.baseUrl,
        token: widget.token,
      );

  Future<void> _runTool(Future<Map<String, dynamic>> Function() fn) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await fn();
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onResult(res);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Gagal: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _promptFailureSim() async {
    final devs = (widget.currentSpec['devices'] as List?)
            ?.whereType<Map>()
            .map((e) => e['name']?.toString() ?? '')
            .where((n) => n.isNotEmpty)
            .toList() ??
        const <String>[];
    if (devs.isEmpty) {
      setState(() => _error = 'Tambahkan perangkat terlebih dahulu.');
      return;
    }
    var selected = devs.first;
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Simulasi Kegagalan Perangkat'),
          content: DropdownButtonFormField<String>(
            initialValue: selected,
            items: [
              for (final d in devs) DropdownMenuItem(value: d, child: Text(d)),
            ],
            onChanged: (v) {
              if (v != null) setDlg(() => selected = v);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(selected),
              child: const Text('Simulasikan'),
            ),
          ],
        ),
      ),
    );
    if (chosen != null) {
      await _runTool(() => _svc.simulateFailure(widget.currentSpec, chosen));
    }
  }

  Future<void> _promptSubnetPlan() async {
    final baseCtrl = TextEditingController(text: '192.168.0.0/22');
    final reqCtrl = TextEditingController(text: 'Staff:60,Mahasiswa:120,Server:14');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Subnet / VLSM Planner'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: baseCtrl,
              decoration: const InputDecoration(labelText: 'Base Network (CIDR)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: reqCtrl,
              decoration: const InputDecoration(
                labelText: 'Kebutuhan Host (Nama:Jumlah, ...)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hitung VLSM'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final reqs = <Map<String, dynamic>>[];
    for (final part in reqCtrl.text.split(',')) {
      final kv = part.split(':');
      if (kv.length == 2) {
        final hosts = int.tryParse(kv[1].trim());
        if (hosts != null && hosts > 0) {
          reqs.add({'name': kv[0].trim(), 'hosts': hosts});
        }
      }
    }
    await _runTool(() => _svc.subnetPlan(baseCtrl.text.trim(), reqs));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      maxChildSize: 0.92,
      builder: (_, scroll) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: ListView(
          controller: scroll,
          children: [
            Text(
              'Fitur Lanjutan Muse Network Lab',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
              ),
            ),
            if (_busy) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppTheme.dangerRed)),
            ],
            const SizedBox(height: 12),
            Text('Analisis & Export',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: colors.textMuted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: const Text('Bill of Materials'),
                  onPressed: _busy
                      ? null
                      : () => _runTool(() => _svc.billOfMaterials(widget.currentSpec)),
                ),
                ActionChip(
                  label: const Text('Export Multi-Vendor'),
                  onPressed: _busy
                      ? null
                      : () => _runTool(() => _svc.multivendorExport(widget.currentSpec)),
                ),
                ActionChip(
                  label: const Text('Subnet / VLSM'),
                  onPressed: _busy ? null : _promptSubnetPlan,
                ),
                ActionChip(
                  label: const Text('Simulasi Kegagalan'),
                  onPressed: _busy ? null : _promptFailureSim,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text('Generator Layanan Server',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: colors.textMuted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final svc in const [
                  'dhcp',
                  'dns',
                  'web',
                  'ftp',
                  'mail',
                  'proxy',
                  'radius',
                ])
                  ActionChip(
                    label: Text(svc.toUpperCase()),
                    onPressed: _busy
                        ? null
                        : () => _runTool(() => _svc.serviceTemplate(svc)),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text('Generator Routing',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: colors.textMuted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final proto in const [
                  'static',
                  'rip',
                  'ospf',
                  'eigrp',
                  'bgp',
                ])
                  ActionChip(
                    label: Text(proto.toUpperCase()),
                    onPressed: _busy
                        ? null
                        : () => _runTool(() => _svc.routingTemplate(proto)),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text('Keamanan, Redundansi & Wireless',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: colors.textMuted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: const Text('ACL'),
                  onPressed:
                      _busy ? null : () => _runTool(() => _svc.aclTemplate()),
                ),
                ActionChip(
                  label: const Text('NAT / PAT'),
                  onPressed:
                      _busy ? null : () => _runTool(() => _svc.natTemplate()),
                ),
                ActionChip(
                  label: const Text('Redundant Core (HSRP/STP/LACP)'),
                  onPressed:
                      _busy ? null : () => _runTool(() => _svc.redundantCore()),
                ),
                ActionChip(
                  label: const Text('Wireless Design'),
                  onPressed: _busy
                      ? null
                      : () => _runTool(() => _svc.wirelessDesign()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
