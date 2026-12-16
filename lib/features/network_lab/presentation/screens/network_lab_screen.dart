import 'dart:convert';

import 'package:flutter/material.dart';

import '../../data/network_lab_service.dart';

class NetworkLabScreen extends StatefulWidget {
  const NetworkLabScreen({super.key});

  @override
  State<NetworkLabScreen> createState() => _NetworkLabScreenState();
}

class _NetworkLabScreenState extends State<NetworkLabScreen> {
  final _baseUrlController = TextEditingController(
    text: const String.fromEnvironment(
      'NETWORK_LAB_BASE_URL',
      defaultValue: 'http://10.0.2.2:8765',
    ),
  );
  final _tokenController = TextEditingController();
  final _specController = TextEditingController(
    text: const JsonEncoder.withIndent('  ').convert({
      'devices': [
        {'name': 'R1', 'type': 'router', 'x': 450, 'y': 120},
        {
          'name': 'PC1',
          'type': 'pc',
          'x': 250,
          'y': 420,
          'ip': '192.168.10.10',
          'subnet': '255.255.255.0',
          'gateway': '192.168.10.1',
        },
      ],
      'links': [
        {
          'a': 'R1',
          'a_port': 'GigabitEthernet0/0',
          'b': 'PC1',
          'b_port': 'FastEthernet0',
        },
      ],
    }),
  );

  bool _loading = false;
  String _result = 'Hasil validasi/analisis akan muncul di sini.';

  @override
  void dispose() {
    _baseUrlController.dispose();
    _tokenController.dispose();
    _specController.dispose();
    super.dispose();
  }

  Future<void> _run(String action) async {
    setState(() => _loading = true);
    try {
      final decoded = jsonDecode(_specController.text);
      if (decoded is! Map) {
        throw const FormatException('Topology spec harus berupa JSON object');
      }
      final spec = Map<String, dynamic>.from(decoded);
      final service = NetworkLabService(
        baseUrl: _baseUrlController.text.trim(),
        token: _tokenController.text.trim(),
      );
      final result = switch (action) {
        'analyze' => await service.analyze(spec),
        'ping' => await service.pingMatrix(spec),
        'security' => await service.securityAudit(spec),
        _ => await service.validate(spec),
      };
      if (!mounted) return;
      setState(() {
        _result = const JsonEncoder.withIndent('  ').convert(result);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _result = 'Gagal: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Muse Network Lab')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Validasi dan analisis topologi Cisco Packet Tracer dari The PAMs.',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _baseUrlController,
            decoration: const InputDecoration(
              labelText: 'Network Lab API URL',
              hintText: 'https://api.example.com',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tokenController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Token (opsional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _specController,
            minLines: 14,
            maxLines: 24,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: const InputDecoration(
              labelText: 'Topology Spec JSON',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: _loading ? null : () => _run('validate'),
                icon: const Icon(Icons.verified_rounded),
                label: const Text('Validasi'),
              ),
              FilledButton.tonalIcon(
                onPressed: _loading ? null : () => _run('analyze'),
                icon: const Icon(Icons.hub_rounded),
                label: const Text('Analisis'),
              ),
              FilledButton.tonalIcon(
                onPressed: _loading ? null : () => _run('ping'),
                icon: const Icon(Icons.network_ping_rounded),
                label: const Text('Ping Matrix'),
              ),
              FilledButton.tonalIcon(
                onPressed: _loading ? null : () => _run('security'),
                icon: const Icon(Icons.security_rounded),
                label: const Text('Security Audit'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_loading) const LinearProgressIndicator(),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: SelectableText(
              _result,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
