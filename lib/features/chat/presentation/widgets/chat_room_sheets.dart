import 'package:flutter/material.dart';

import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/chat_models.dart';
import '../providers/chat_provider.dart';

Future<void> showSafetyNumberDialog(
  BuildContext context, {
  required String peerPublicKey,
  required ChatProvider chatProvider,
}) async {
  final safety = await chatProvider.computeSafetyNumber(peerPublicKey);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Verifikasi Keamanan E2EE'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Cocokkan kode keamanan di bawah ini dengan lawan bicara untuk memastikan chat tidak disadap:',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          SelectableText(
            safety,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Tutup'),
        ),
      ],
    ),
  );
}

Future<void> showGroupSettingsSheet(
  BuildContext context, {
  required ChatRoomModel room,
  required ChatProvider chatProvider,
}) async {
  final colors = context.appColors;
  var slow = room.slowModeSeconds;
  var ann = room.announcementsOnly;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Pengaturan Grup Komunitas',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mode Pengumuman'),
                  subtitle: const Text(
                    'Hanya Admin yang dapat mengirim pesan',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: ann,
                  onChanged: (v) async {
                    setSheetState(() => ann = v);
                    final err = await chatProvider.updateRoomSettings(
                      room.id,
                      announcementsOnly: v,
                    );
                    if (err != null && ctx.mounted) {
                      ThePamsToast.error(ctx, err);
                    }
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  'Slow Mode (jeda antar pesan)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [0, 5, 15, 30].map((sec) {
                    final selected = slow == sec;
                    return ChoiceChip(
                      label: Text(sec == 0 ? 'Mati' : '${sec}d'),
                      selected: selected,
                      onSelected: (_) async {
                        setSheetState(() => slow = sec);
                        final err = await chatProvider.updateRoomSettings(
                          room.id,
                          slowModeSeconds: sec,
                        );
                        if (err != null && ctx.mounted) {
                          ThePamsToast.error(ctx, err);
                        }
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

Future<bool?> showCreatePollDialog(
  BuildContext context, {
  required int roomId,
  required ChatProvider chatProvider,
}) async {
  final questionCtrl = TextEditingController();
  final optionCtrls = [
    TextEditingController(),
    TextEditingController(),
  ];
  final created = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: const Text('Buat Polling'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: questionCtrl,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Pertanyaan',
                      hintText: 'Mis. Kapan jadwal kumpul?',
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < optionCtrls.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: optionCtrls[i],
                              maxLength: 80,
                              decoration: InputDecoration(
                                labelText: 'Opsi ${i + 1}',
                                counterText: '',
                              ),
                            ),
                          ),
                          if (optionCtrls.length > 2)
                            IconButton(
                              onPressed: () {
                                setDialogState(() {
                                  final removed = optionCtrls.removeAt(i);
                                  removed.dispose();
                                });
                              },
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                        ],
                      ),
                    ),
                  if (optionCtrls.length < 5)
                    TextButton(
                      onPressed: () {
                        setDialogState(() {
                          optionCtrls.add(TextEditingController());
                        });
                      },
                      child: const Text('+ Tambah Opsi'),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Kirim Polling'),
              ),
            ],
          );
        },
      );
    },
  );

  final question = questionCtrl.text.trim();
  final options = optionCtrls
      .map((c) => c.text.trim())
      .where((s) => s.isNotEmpty)
      .toList(growable: false);
  questionCtrl.dispose();
  for (final c in optionCtrls) {
    c.dispose();
  }

  if (created != true || !context.mounted) return false;
  if (question.isEmpty || options.length < 2) {
    ThePamsToast.error(context, 'Isi pertanyaan dan minimal 2 opsi.');
    return false;
  }
  final err = await chatProvider.sendPoll(
    roomId,
    question: question,
    options: options,
  );
  if (!context.mounted) return false;
  if (err != null) {
    ThePamsToast.error(context, err);
    return false;
  }
  return true;
}
