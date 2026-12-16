import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../data/network_lab_templates.dart';

class NetworkLabTopologyEditor extends StatelessWidget {
  const NetworkLabTopologyEditor({
    super.key,
    required this.spec,
    required this.onSpecChanged,
  });

  final Map<String, dynamic> spec;
  final ValueChanged<Map<String, dynamic>> onSpecChanged;

  List<Map<String, dynamic>> get _devices {
    final raw = spec['devices'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  List<Map<String, dynamic>> get _links {
    final raw = spec['links'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  void _emit(List<Map<String, dynamic>> devices, List<Map<String, dynamic>> links) {
    final next = Map<String, dynamic>.from(spec);
    next['devices'] = devices;
    next['links'] = links;
    onSpecChanged(next);
  }

  Future<void> _showDeviceDialog(
    BuildContext context, {
    int? editIndex,
    Map<String, dynamic>? existing,
  }) async {
    final nameCtrl = TextEditingController(
      text: existing?['name']?.toString() ?? 'DEV${_devices.length + 1}',
    );
    var selectedType = (existing?['type']?.toString() ?? 'pc').toLowerCase();
    if (!NetworkLabTemplates.deviceTypes.any((d) => d.type == selectedType)) {
      selectedType = 'pc';
    }
    final ipCtrl = TextEditingController(text: existing?['ip']?.toString() ?? '');
    final subnetCtrl = TextEditingController(
      text: existing?['subnet']?.toString() ?? '255.255.255.0',
    );
    final gwCtrl = TextEditingController(
      text: existing?['gateway']?.toString() ?? '',
    );
    final vlanCtrl = TextEditingController(
      text: existing?['vlan']?.toString() ?? '',
    );
    final cfgRaw = existing?['config'];
    final configCtrl = TextEditingController(
      text: cfgRaw is Map ? jsonEncode(cfgRaw) : (cfgRaw?.toString() ?? ''),
    );

    final saved = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(editIndex == null ? 'Tambah Perangkat' : 'Edit Perangkat'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Perangkat'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: selectedType,
                  decoration: const InputDecoration(labelText: 'Tipe Perangkat'),
                  items: [
                    for (final dt in NetworkLabTemplates.deviceTypes)
                      DropdownMenuItem(
                        value: dt.type,
                        child: Text(dt.label),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlgState(() => selectedType = v);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: ipCtrl,
                  decoration: const InputDecoration(
                    labelText: 'IP Address (opsional)',
                    hintText: '192.168.10.10',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: subnetCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Subnet Mask',
                    hintText: '255.255.255.0',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: gwCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Gateway (opsional)',
                    hintText: '192.168.10.1',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: vlanCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'VLAN ID (opsional)',
                    hintText: '10',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: configCtrl,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Konfigurasi (JSON/teks opsional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final idx = editIndex ?? _devices.length;
                final x = (existing?['x'] as num?)?.toInt() ??
                    (180 + (idx % 3) * 240);
                final y = (existing?['y'] as num?)?.toInt() ??
                    (120 + (idx ~/ 3) * 160);
                final out = <String, dynamic>{
                  'name': name,
                  'type': selectedType,
                  'x': x,
                  'y': y,
                  if (ipCtrl.text.trim().isNotEmpty) 'ip': ipCtrl.text.trim(),
                  if (ipCtrl.text.trim().isNotEmpty &&
                      subnetCtrl.text.trim().isNotEmpty)
                    'subnet': subnetCtrl.text.trim(),
                  if (gwCtrl.text.trim().isNotEmpty)
                    'gateway': gwCtrl.text.trim(),
                  if (int.tryParse(vlanCtrl.text.trim()) != null)
                    'vlan': int.parse(vlanCtrl.text.trim()),
                };
                final cfgText = configCtrl.text.trim();
                if (cfgText.isNotEmpty) {
                  try {
                    out['config'] = jsonDecode(cfgText);
                  } catch (_) {
                    out['config'] = cfgText;
                  }
                }
                Navigator.of(ctx).pop(out);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (saved == null) return;
    final nextDevs = List<Map<String, dynamic>>.from(_devices);
    final nextLinks = List<Map<String, dynamic>>.from(_links);
    if (editIndex == null) {
      nextDevs.add(saved);
    } else {
      final oldName = nextDevs[editIndex]['name']?.toString();
      final newName = saved['name']?.toString();
      nextDevs[editIndex] = saved;
      if (oldName != null && newName != null && oldName != newName) {
        for (var i = 0; i < nextLinks.length; i++) {
          final l = Map<String, dynamic>.from(nextLinks[i]);
          if (l['a'] == oldName) l['a'] = newName;
          if (l['b'] == oldName) l['b'] = newName;
          nextLinks[i] = l;
        }
      }
    }
    _emit(nextDevs, nextLinks);
  }

  Future<void> _showAddLinkDialog(BuildContext context) async {
    final devs = _devices;
    if (devs.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Minimal butuh 2 perangkat untuk membuat link.')),
      );
      return;
    }
    var devA = devs.first['name'].toString();
    var devB = devs[1]['name'].toString();
    String firstPortFor(String name) {
      final d = devs.firstWhere((e) => e['name'] == name, orElse: () => devs.first);
      return NetworkLabTemplates.infoFor(d['type']?.toString() ?? 'pc').defaultPorts.first;
    }

    final portACtrl = TextEditingController(text: firstPortFor(devA));
    final portBCtrl = TextEditingController(text: firstPortFor(devB));

    final added = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Tambah Link'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: devA,
                  decoration: const InputDecoration(labelText: 'Perangkat Asal (A)'),
                  items: [
                    for (final d in devs)
                      DropdownMenuItem(
                        value: d['name'].toString(),
                        child: Text(d['name'].toString()),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setDlgState(() {
                        devA = v;
                        portACtrl.text = firstPortFor(v);
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: portACtrl,
                  decoration: const InputDecoration(labelText: 'Port A'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: devB,
                  decoration: const InputDecoration(labelText: 'Perangkat Tujuan (B)'),
                  items: [
                    for (final d in devs)
                      DropdownMenuItem(
                        value: d['name'].toString(),
                        child: Text(d['name'].toString()),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setDlgState(() {
                        devB = v;
                        portBCtrl.text = firstPortFor(v);
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: portBCtrl,
                  decoration: const InputDecoration(labelText: 'Port B'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop({
                  'a': devA,
                  'a_port': portACtrl.text.trim(),
                  'b': devB,
                  'b_port': portBCtrl.text.trim(),
                });
              },
              child: const Text('Tambah'),
            ),
          ],
        ),
      ),
    );
    if (added == null) return;
    final nextLinks = List<Map<String, dynamic>>.from(_links)..add(added);
    _emit(_devices, nextLinks);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final devs = _devices;
    final links = _links;
    final validation = NetworkLabTemplates.validateSpecLocally(spec);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Template Cepat',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final tpl in NetworkLabTemplates.all) ...[
                ActionChip(
                  label: Text(tpl.title),
                  onPressed: () => onSpecChanged(
                    jsonDecode(jsonEncode(tpl.spec)) as Map<String, dynamic>,
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Perangkat (${devs.length})',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _showDeviceDialog(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Tambah'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < devs.length; i++) ...[
          Builder(
            builder: (context) {
              final d = devs[i];
              final name = d['name']?.toString() ?? 'Device';
              final info = NetworkLabTemplates.infoFor(d['type']?.toString() ?? '');
              final errs = validation.deviceErrors[name] ?? const [];
              final subtitleParts = <String>[
                info.label,
                if ((d['ip'] ?? '').toString().isNotEmpty) d['ip'].toString(),
                if (d['vlan'] != null) 'VLAN ${d['vlan']}',
              ];
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: errs.isNotEmpty ? colors.dangerMuted : colors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: errs.isNotEmpty ? AppTheme.dangerRed : colors.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(info.icon, size: 20, color: colors.accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: colors.textPrimary,
                                ),
                              ),
                              Text(
                                subtitleParts.join(' • '),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit',
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () => _showDeviceDialog(
                            context,
                            editIndex: i,
                            existing: d,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Hapus',
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 18, color: AppTheme.dangerRed),
                          onPressed: () {
                            final nextDevs = List<Map<String, dynamic>>.from(devs)
                              ..removeAt(i);
                            final nextLinks = links
                                .where((l) => l['a'] != name && l['b'] != name)
                                .toList();
                            _emit(nextDevs, nextLinks);
                          },
                        ),
                      ],
                    ),
                    for (final err in errs)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '• $err',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.dangerRed,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Link (${links.length})',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _showAddLinkDialog(context),
              icon: const Icon(Icons.cable_rounded, size: 18),
              label: const Text('Tambah Link'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < links.length; i++) ...[
          Builder(
            builder: (context) {
              final l = links[i];
              final errs = validation.linkErrors[i] ?? const [];
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: errs.isNotEmpty ? colors.dangerMuted : colors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: errs.isNotEmpty ? AppTheme.dangerRed : colors.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${l['a']} (${l['a_port']})  ↔  ${l['b']} (${l['b_port']})',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Hapus Link',
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 18, color: AppTheme.dangerRed),
                          onPressed: () {
                            final nextLinks =
                                List<Map<String, dynamic>>.from(links)
                                  ..removeAt(i);
                            _emit(devs, nextLinks);
                          },
                        ),
                      ],
                    ),
                    for (final err in errs)
                      Text(
                        '• $err',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.dangerRed,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
