import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../theme/app_theme.dart';
import '../../domain/models/chat_models.dart';
import '../providers/chat_provider.dart';

class MessageReadersSheet extends StatefulWidget {
  final ChatMessageModel message;

  const MessageReadersSheet({super.key, required this.message});

  @override
  State<MessageReadersSheet> createState() => _MessageReadersSheetState();
}

class _MessageReadersSheetState extends State<MessageReadersSheet> {
  bool _loading = true;
  String? _error;
  List<ChatMessageReader> _readers = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await context
        .read<ChatProvider>()
        .fetchMessageReaders(widget.message.id);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _readers = res.readers;
      _error = res.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.65,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(
                children: [
                  Icon(Icons.done_all_rounded, color: colors.accent, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Dibaca oleh (${_readers.length})',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colors.border),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: CircularProgressIndicator(),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.textMuted),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: _load,
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              )
            else if (_readers.isEmpty)
              Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  'Belum ada anggota lain yang membaca pesan ini.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textMuted, fontSize: 13),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _readers.length,
                  separatorBuilder: (_, __) =>
                      Divider(height: 1, color: colors.border),
                  itemBuilder: (_, idx) {
                    final r = _readers[idx];
                    final dt = r.readAt?.toLocal();
                    final timeStr = dt != null
                        ? '${dt.day.toString().padLeft(2, '0')}/'
                            '${dt.month.toString().padLeft(2, '0')} '
                            '${dt.hour.toString().padLeft(2, '0')}:'
                            '${dt.minute.toString().padLeft(2, '0')}'
                        : '';
                    final initial = r.name.trim().isNotEmpty
                        ? r.name.trim().characters.first.toUpperCase()
                        : '?';
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: colors.accentMuted,
                        child: Text(
                          initial,
                          style: TextStyle(
                            color: colors.accent,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      title: Text(
                        r.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          color: colors.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        r.isAdmin ? 'Admin' : 'NIM ${r.nim}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.textMuted,
                        ),
                      ),
                      trailing: Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.textMuted,
                        ),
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
