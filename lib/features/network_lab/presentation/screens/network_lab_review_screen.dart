import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../data/network_lab_service.dart';

class NetworkLabReviewScreen extends StatefulWidget {
  const NetworkLabReviewScreen({
    super.key,
    required this.initialSpec,
    this.initialValidation,
    required this.baseUrl,
    required this.token,
  });

  final Map<String, dynamic> initialSpec;
  final Map<String, dynamic>? initialValidation;
  final String baseUrl;
  final String token;

  @override
  State<NetworkLabReviewScreen> createState() => _NetworkLabReviewScreenState();
}

class _NetworkLabReviewScreenState extends State<NetworkLabReviewScreen> {
  late final TextEditingController _specController;
  Map<String, dynamic>? _validation;
  bool _validating = false;
  String? _parseError;

  @override
  void initState() {
    super.initState();
    _specController = TextEditingController(
      text: const JsonEncoder.withIndent('  ').convert(widget.initialSpec),
    );
    _validation = widget.initialValidation;
  }

  @override
  void dispose() {
    _specController.dispose();
    super.dispose();
  }

  Future<void> _revalidate() async {
    setState(() {
      _validating = true;
      _parseError = null;
    });
    try {
      final decoded = jsonDecode(_specController.text);
      if (decoded is! Map) {
        throw const FormatException('Topology Spec harus berupa JSON object.');
      }
      final service = NetworkLabService(
        baseUrl: widget.baseUrl,
        token: widget.token,
      );
      final res = await service.validate(Map<String, dynamic>.from(decoded));
      if (!mounted) return;
      setState(() => _validation = res);
    } catch (e) {
      if (!mounted) return;
      setState(() => _parseError = e.toString());
    } finally {
      if (mounted) setState(() => _validating = false);
    }
  }

  void _confirmAndUse() {
    try {
      final decoded = jsonDecode(_specController.text);
      if (decoded is! Map) {
        throw const FormatException('Topology Spec harus berupa JSON object.');
      }
      Navigator.of(context).pop(
        const JsonEncoder.withIndent('  ').convert(decoded),
      );
    } catch (e) {
      setState(() => _parseError = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isValid = _validation?['valid'] == true;
    final errors = (_validation?['errors'] as List?) ?? const [];
    final warnings = (_validation?['warnings'] as List?) ?? const [];

    return Scaffold(
      appBar: AppBar(title: const Text('Review Hasil AI Vision')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isValid ? colors.successMuted : colors.dangerMuted,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isValid
                      ? 'Validasi Deterministik: LOLOS'
                      : 'Validasi Deterministik: Ditemukan Masalah',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: isValid ? AppTheme.successGreen : AppTheme.dangerRed,
                  ),
                ),
                if (errors.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  for (final err in errors)
                    Text('• $err',
                        style: const TextStyle(
                            fontSize: 12.5, color: AppTheme.dangerRed)),
                ],
                if (warnings.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  for (final w in warnings)
                    Text('! $w',
                        style: const TextStyle(
                            fontSize: 12.5, color: AppTheme.accentGold)),
                ],
              ],
            ),
          ),
          if (_parseError != null) ...[
            const SizedBox(height: 10),
            Text(
              _parseError!,
              style: const TextStyle(color: AppTheme.dangerRed, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _specController,
            minLines: 16,
            maxLines: 28,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: const InputDecoration(
              labelText: 'Edit Topology Spec JSON',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _validating ? null : _revalidate,
                  icon: const Icon(Icons.verified_outlined),
                  label: const Text('Validasi Ulang'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _validating ? null : _confirmAndUse,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Gunakan JSON Ini'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
