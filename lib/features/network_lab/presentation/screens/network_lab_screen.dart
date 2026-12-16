import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/widgets/pams_segmented_tabs.dart';
import '../../../../theme/app_theme.dart';
import '../../data/network_lab_history_store.dart';
import '../../data/network_lab_service.dart';
import '../../data/network_lab_settings_store.dart';
import '../widgets/network_lab_diagram_preview.dart';
import '../widgets/network_lab_history_sheet.dart';
import '../widgets/network_lab_tools_sheet.dart';
import '../widgets/network_lab_topology_editor.dart';
import '../widgets/network_lab_vision_card.dart';
import 'network_lab_review_screen.dart';

class NetworkLabScreen extends StatefulWidget {
  const NetworkLabScreen({super.key});

  @override
  State<NetworkLabScreen> createState() => _NetworkLabScreenState();
}

class _NetworkLabScreenState extends State<NetworkLabScreen> {
  final _settingsStore = NetworkLabSettingsStore();
  final _historyStore = NetworkLabHistoryStore();
  final _baseUrlController = TextEditingController(
    text: NetworkLabSettingsStore.defaultBaseUrl,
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
  bool _obscureToken = true;
  int _activeTab = 0; // 0 = Editor, 1 = Diagram, 2 = JSON
  NetworkLabConnectionResult _connectionStatus =
      const NetworkLabConnectionResult(
    state: NetworkLabConnectionState.idle,
    message: 'Belum diuji. Ketuk "Tes Koneksi" untuk cek server & token.',
  );
  String _result = 'Hasil validasi/analisis akan muncul di sini.';
  List<dynamic> _files = const [];
  Map<String, dynamic>? _zipBundle;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final loaded = await _settingsStore.load();
    if (!mounted) return;
    setState(() {
      _baseUrlController.text = loaded.baseUrl;
      _tokenController.text = loaded.token;
    });
  }

  Future<void> _saveSettings({bool showFeedback = false}) async {
    await _settingsStore.save(
      baseUrl: _baseUrlController.text,
      token: _tokenController.text,
    );
    if (!mounted || !showFeedback) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Pengaturan API URL & token tersimpan.')),
    );
  }

  Future<void> _deleteToken() async {
    await _settingsStore.deleteToken();
    if (!mounted) return;
    setState(() {
      _tokenController.clear();
      _connectionStatus = const NetworkLabConnectionResult(
        state: NetworkLabConnectionState.idle,
        message: 'Token dihapus dari penyimpanan aman.',
      );
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Token berhasil dihapus.')),
    );
  }

  Future<void> _testConnection() async {
    await _saveSettings();
    if (!mounted) return;
    setState(() {
      _connectionStatus = const NetworkLabConnectionResult(
        state: NetworkLabConnectionState.checking,
        message: 'Menguji koneksi ke server...',
      );
    });
    final service = NetworkLabService(
      baseUrl: _baseUrlController.text.trim(),
      token: _tokenController.text.trim(),
    );
    final res = await service.testConnection();
    if (!mounted) return;
    setState(() => _connectionStatus = res);
  }

  Future<void> _openReviewScreen(NetworkLabExtractResult res) async {
    if (res.spec == null) return;
    final reviewedJson = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => NetworkLabReviewScreen(
          initialSpec: res.spec!,
          initialValidation: res.validation,
          baseUrl: _baseUrlController.text.trim(),
          token: _tokenController.text.trim(),
        ),
      ),
    );
    if (!mounted || reviewedJson == null) return;
    setState(() {
      _specController.text = reviewedJson;
      _result = 'Hasil ekstraksi AI Vision siap divalidasi atau di-build.';
    });
  }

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
      await _saveSettings();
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
        'build' => await service.build(spec),
        _ => await service.validate(spec),
      };
      if (!mounted) return;
      final files =
          result['files'] is List ? result['files'] as List : const [];
      final zip = result['zip_bundle'] is Map
          ? Map<String, dynamic>.from(result['zip_bundle'] as Map)
          : null;
      setState(() {
        _files = files;
        _zipBundle = zip;
        final shown = Map<String, dynamic>.from(result)
          ..remove('files')
          ..remove('zip_bundle');
        _result = const JsonEncoder.withIndent('  ').convert(shown);
      });
      if (action == 'build' && result['valid'] == true) {
        final fileNames = files
            .whereType<Map>()
            .map((e) => e['name']?.toString() ?? '')
            .where((n) => n.isNotEmpty)
            .toList();
        await _historyStore.addJob(
          name: 'Topologi ${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}',
          spec: spec,
          isValid: true,
          fileNames: fileNames,
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _result = 'Gagal: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _download(Map<String, dynamic> file) async {
    try {
      final bytes = base64Decode(file['base64'] as String);
      Directory dir;
      if (Platform.isAndroid) {
        dir = Directory('/storage/emulated/0/Download');
        if (!await dir.exists()) dir = await getApplicationDocumentsDirectory();
      } else {
        dir = await getApplicationDocumentsDirectory();
      }
      final saved = File('${dir.path}/${file['name']}');
      await saved.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      setState(() => _result = 'Tersimpan di: ${saved.path}');
      try {
        final openRes = await OpenFilex.open(saved.path);
        if (openRes.type != ResultType.done && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('File tersimpan di: ${saved.path}')),
          );
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('File tersimpan di: ${saved.path}')),
          );
        }
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _result = 'Gagal download: $error');
    }
  }

  Map<String, dynamic> _parseCurrentSpec() {
    try {
      final decoded = jsonDecode(_specController.text);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return {'devices': <Map<String, dynamic>>[], 'links': <Map<String, dynamic>>[]};
  }

  void _updateSpecFromEditor(Map<String, dynamic> nextSpec) {
    setState(() {
      _specController.text = const JsonEncoder.withIndent('  ').convert(nextSpec);
    });
  }

  Future<void> _exportDiagramFile(String kind) async {
    setState(() => _loading = true);
    try {
      await _saveSettings();
      final spec = _parseCurrentSpec();
      final service = NetworkLabService(
        baseUrl: _baseUrlController.text.trim(),
        token: _tokenController.text.trim(),
      );
      final content = kind == 'svg'
          ? await service.exportSvg(spec)
          : await service.exportDrawio(spec);
      final fileName =
          kind == 'svg' ? 'diagram-topologi.svg' : 'diagram-topologi.drawio';
      await _download({
        'name': fileName,
        'base64': base64Encode(utf8.encode(content)),
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _result = 'Gagal export $kind: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatSize(dynamic sizeBytes) {
    final b = sizeBytes is num ? sizeBytes.toInt() : 0;
    if (b <= 0) return '';
    if (b < 1024) return '$b B';
    final kb = b / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    return '${(kb / 1024).toStringAsFixed(2)} MB';
  }

  void _openHistorySheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => NetworkLabHistorySheet(
        store: _historyStore,
        onOpenItem: (item) {
          setState(() {
            _specController.text =
                const JsonEncoder.withIndent('  ').convert(item.spec);
            _result = 'Riwayat "${item.name}" dimuat (${item.deviceCount} perangkat).';
          });
        },
      ),
    );
  }

  void _openToolsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => NetworkLabToolsSheet(
        baseUrl: _baseUrlController.text.trim(),
        token: _tokenController.text.trim(),
        currentSpec: _parseCurrentSpec(),
        onResult: (res) {
          setState(() {
            _result = const JsonEncoder.withIndent('  ').convert(res);
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Muse Network Lab'),
        actions: [
          IconButton(
            tooltip: 'Riwayat',
            icon: const Icon(Icons.history_rounded),
            onPressed: _openHistorySheet,
          ),
          IconButton(
            tooltip: 'Fitur Lanjutan',
            icon: const Icon(Icons.extension_rounded),
            onPressed: _openToolsSheet,
          ),
        ],
      ),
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
            obscureText: _obscureToken,
            decoration: InputDecoration(
              labelText: 'Token (Bearer)',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _obscureToken ? 'Tampilkan token' : 'Sembunyikan token',
                icon: Icon(
                  _obscureToken
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => _obscureToken = !_obscureToken),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: _connectionStatus.state ==
                        NetworkLabConnectionState.checking
                    ? null
                    : _testConnection,
                icon: const Icon(Icons.wifi_tethering_rounded),
                label: const Text('Tes Koneksi'),
              ),
              OutlinedButton.icon(
                onPressed: () => _saveSettings(showFeedback: true),
                icon: const Icon(Icons.save_outlined),
                label: const Text('Simpan'),
              ),
              OutlinedButton.icon(
                onPressed: _deleteToken,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Hapus Token'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Builder(
            builder: (context) {
              final colors = context.appColors;
              final (Color bg, Color fg, IconData icon) =
                  switch (_connectionStatus.state) {
                NetworkLabConnectionState.online => (
                    colors.successMuted,
                    AppTheme.successGreen,
                    Icons.check_circle_rounded,
                  ),
                NetworkLabConnectionState.invalidToken => (
                    colors.warningMuted,
                    AppTheme.accentGold,
                    Icons.key_off_rounded,
                  ),
                NetworkLabConnectionState.offline ||
                NetworkLabConnectionState.timeout => (
                    colors.dangerMuted,
                    AppTheme.dangerRed,
                    Icons.cloud_off_rounded,
                  ),
                NetworkLabConnectionState.checking => (
                    colors.accentMuted,
                    colors.accent,
                    Icons.sync_rounded,
                  ),
                NetworkLabConnectionState.idle => (
                    colors.surfaceAlt,
                    colors.textMuted,
                    Icons.info_outline_rounded,
                  ),
              };
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(icon, size: 18, color: fg),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _connectionStatus.message,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          NetworkLabVisionCard(
            baseUrlProvider: () => _baseUrlController.text,
            tokenProvider: () => _tokenController.text,
            onExtracted: _openReviewScreen,
          ),
          const SizedBox(height: 12),
          PamsSegmentedTabs(
            tabs: const [
              PamsSegmentedTabItem(label: 'Editor'),
              PamsSegmentedTabItem(label: 'Diagram'),
              PamsSegmentedTabItem(label: 'JSON'),
            ],
            selectedIndex: _activeTab,
            onSelected: (idx) => setState(() => _activeTab = idx),
          ),
          const SizedBox(height: 12),
          if (_activeTab == 0)
            NetworkLabTopologyEditor(
              spec: _parseCurrentSpec(),
              onSpecChanged: _updateSpecFromEditor,
            )
          else if (_activeTab == 1)
            NetworkLabDiagramPreview(
              spec: _parseCurrentSpec(),
              exporting: _loading,
              onDownloadSvg: () => _exportDiagramFile('svg'),
              onDownloadDrawio: () => _exportDiagramFile('drawio'),
            )
          else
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
              FilledButton.icon(
                onPressed: _loading ? null : () => _run('build'),
                icon: const Icon(Icons.download_rounded),
                label: const Text('Build & Download'),
              ),
              FilledButton.tonalIcon(
                onPressed: _loading ? null : () => _run('security'),
                icon: const Icon(Icons.security_rounded),
                label: const Text('Security Audit'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_files.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Download hasil',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                if (_zipBundle != null)
                  FilledButton.tonalIcon(
                    onPressed: () => _download(_zipBundle!),
                    icon: const Icon(Icons.folder_zip_outlined, size: 18),
                    label: Text(
                      'Download ZIP (${_formatSize(_zipBundle!['size_bytes'])})',
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (final raw in _files)
              Builder(
                builder: (context) {
                  final map = Map<String, dynamic>.from(raw as Map);
                  final sizeStr = _formatSize(map['size_bytes']);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.insert_drive_file_rounded),
                    title: Text(map['name'].toString()),
                    subtitle: sizeStr.isNotEmpty ? Text(sizeStr) : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Salin / Bagikan Info',
                          icon: const Icon(Icons.share_outlined, size: 20),
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: map['name'].toString()),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Nama file ${map['name']} disalin. Ketuk unduh untuk menyimpan & membuka.',
                                ),
                              ),
                            );
                          },
                        ),
                        IconButton(
                          tooltip: 'Download',
                          icon: const Icon(Icons.download_rounded),
                          onPressed: () => _download(map),
                        ),
                      ],
                    ),
                    onTap: () => _download(map),
                  );
                },
              ),
            const SizedBox(height: 8),
          ],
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
