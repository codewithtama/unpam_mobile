import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../data/network_lab_history_store.dart';

class NetworkLabHistorySheet extends StatefulWidget {
  const NetworkLabHistorySheet({
    super.key,
    required this.store,
    required this.onOpenItem,
  });

  final NetworkLabHistoryStore store;
  final ValueChanged<NetworkLabJobHistoryItem> onOpenItem;

  @override
  State<NetworkLabHistorySheet> createState() => _NetworkLabHistorySheetState();
}

class _NetworkLabHistorySheetState extends State<NetworkLabHistorySheet> {
  List<NetworkLabJobHistoryItem> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final items = await widget.store.load();
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _rename(NetworkLabJobHistoryItem item) async {
    final ctrl = TextEditingController(text: item.name);
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ganti Nama Riwayat'),
        content: TextField(controller: ctrl),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (next == null || next.isEmpty) return;
    final updated = await widget.store.renameJob(item.id, next);
    if (!mounted) return;
    setState(() => _items = updated);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.9,
      builder: (_, scroll) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Riwayat Generate (${_items.length})',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            if (_loading)
              const LinearProgressIndicator()
            else if (_items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Belum ada riwayat build topologi.',
                  style: TextStyle(color: colors.textMuted),
                ),
              )
            else
              Expanded(
                child: ListView.builder(
                  controller: scroll,
                  itemCount: _items.length,
                  itemBuilder: (_, i) {
                    final item = _items[i];
                    final dateShort = item.createdAtIso.length >= 16
                        ? item.createdAtIso.substring(0, 16).replaceFirst('T', ' ')
                        : item.createdAtIso;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: item.isValid
                                      ? colors.successMuted
                                      : colors.warningMuted,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  item.isValid ? 'Valid' : 'Perlu Cek',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: item.isValid
                                        ? AppTheme.successGreen
                                        : AppTheme.accentGold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$dateShort • ${item.deviceCount} perangkat • ${item.fileNames.length} file',
                            style: TextStyle(fontSize: 12, color: colors.textMuted),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            children: [
                              ActionChip(
                                label: const Text('Buka'),
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  widget.onOpenItem(item);
                                },
                              ),
                              ActionChip(
                                label: const Text('Ganti Nama'),
                                onPressed: () => _rename(item),
                              ),
                              ActionChip(
                                label: const Text('Duplikasi'),
                                onPressed: () async {
                                  final updated =
                                      await widget.store.duplicateJob(item.id);
                                  if (mounted) setState(() => _items = updated);
                                },
                              ),
                              ActionChip(
                                label: const Text('Hapus'),
                                onPressed: () async {
                                  final updated =
                                      await widget.store.deleteJob(item.id);
                                  if (mounted) setState(() => _items = updated);
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
