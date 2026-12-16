import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../theme/app_theme.dart';
import '../../data/network_lab_service.dart';

class NetworkLabVisionCard extends StatefulWidget {
  const NetworkLabVisionCard({
    super.key,
    required this.baseUrlProvider,
    required this.tokenProvider,
    required this.onExtracted,
  });

  final String Function() baseUrlProvider;
  final String Function() tokenProvider;
  final ValueChanged<NetworkLabExtractResult> onExtracted;

  @override
  State<NetworkLabVisionCard> createState() => _NetworkLabVisionCardState();
}

class _NetworkLabVisionCardState extends State<NetworkLabVisionCard> {
  final _picker = ImagePicker();
  final _instructionsController = TextEditingController();

  Uint8List? _imageBytes;
  String? _fileName;
  String? _mimeType;
  bool _extracting = false;
  double _uploadProgress = 0;
  String? _statusMessage;
  bool _statusIsError = false;
  CancelToken? _cancelToken;

  @override
  void dispose() {
    _cancelToken?.cancel();
    _instructionsController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final check = NetworkLabService.validateTopologyImage(
        fileName: picked.name,
        byteLength: bytes.length,
      );
      if (!mounted) return;
      if (check.error != null || check.mimeType == null) {
        setState(() {
          _statusMessage = check.error;
          _statusIsError = true;
        });
        return;
      }
      setState(() {
        _imageBytes = bytes;
        _fileName = picked.name;
        _mimeType = check.mimeType;
        _statusMessage = null;
        _statusIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Gagal mengambil gambar: $e';
        _statusIsError = true;
      });
    }
  }

  Future<void> _extract() async {
    if (_imageBytes == null || _mimeType == null) return;
    final token = CancelToken();
    setState(() {
      _extracting = true;
      _uploadProgress = 0;
      _cancelToken = token;
      _statusMessage = 'Mengunggah & memproses gambar dengan AI Vision...';
      _statusIsError = false;
    });

    final service = NetworkLabService(
      baseUrl: widget.baseUrlProvider().trim(),
      token: widget.tokenProvider().trim(),
    );

    final res = await service.extractTopologyFromImage(
      imageBytes: _imageBytes!,
      mimeType: _mimeType!,
      instructions: _instructionsController.text.trim(),
      cancelToken: token,
      onSendProgress: (sent, total) {
        if (!mounted || total <= 0) return;
        setState(() => _uploadProgress = (sent / total).clamp(0.0, 1.0));
      },
    );

    if (!mounted) return;
    setState(() {
      _extracting = false;
      _cancelToken = null;
      if (res.ok && res.spec != null) {
        _statusMessage =
            'Ekstraksi selesai (${res.provider ?? 'AI'}). Silakan tinjau JSON sebelum build.';
        _statusIsError = false;
      } else {
        _statusMessage = res.error ?? 'Gagal mengekstrak topologi.';
        _statusIsError = res.code != 'CANCELLED';
      }
    });

    if (res.ok && res.spec != null) {
      widget.onExtracted(res);
    }
  }

  void _cancel() {
    _cancelToken?.cancel();
  }

  String _formatBytes(int bytes) {
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
    return '${(kb / 1024).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Upload Gambar Topologi (AI Vision)',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: _extracting
                    ? null
                    : () => _pickImage(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Galeri'),
              ),
              FilledButton.tonalIcon(
                onPressed:
                    _extracting ? null : () => _pickImage(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Kamera'),
              ),
              if (_imageBytes != null && !_extracting)
                OutlinedButton.icon(
                  onPressed: () => setState(() {
                    _imageBytes = null;
                    _fileName = null;
                    _mimeType = null;
                    _statusMessage = null;
                  }),
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('Hapus Gambar'),
                ),
            ],
          ),
          if (_imageBytes != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(
                _imageBytes!,
                height: 170,
                width: double.infinity,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${_fileName ?? 'gambar'} • ${_formatBytes(_imageBytes!.length)}',
              style: TextStyle(fontSize: 12, color: colors.textMuted),
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: _instructionsController,
            minLines: 2,
            maxLines: 4,
            enabled: !_extracting,
            decoration: const InputDecoration(
              labelText: 'Arahan / Setting (opsional)',
              hintText:
                  'Misal: VLAN 10 & 20, OSPF area 0, DHCP server, firewall DMZ...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed:
                      (_imageBytes == null || _extracting) ? null : _extract,
                  icon: const Icon(Icons.auto_awesome_rounded),
                  label: const Text('Ekstrak Topologi'),
                ),
              ),
              if (_extracting) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _cancel,
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Batal'),
                ),
              ],
            ],
          ),
          if (_extracting) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: _uploadProgress > 0 && _uploadProgress < 1
                  ? _uploadProgress
                  : null,
            ),
          ],
          if (_statusMessage != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _statusIsError ? colors.dangerMuted : colors.surfaceAlt,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _statusMessage!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _statusIsError
                      ? AppTheme.dangerRed
                      : colors.textPrimary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
