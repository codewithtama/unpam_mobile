import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/services/storage_service.dart';
import '../../../../core/widgets/pams_segmented_tabs.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';
import '../../../ai_assistant/domain/models/ai_model_config.dart';
import '../providers/chat_provider.dart';

Future<bool?> showSendApiKeySheet(
  BuildContext context, {
  required int roomId,
  required ChatProvider chatProvider,
}) async {
  final colors = context.appColors;
  final storage = context.read<StorageService>();
  final installedKeys = <({
    AiProviderType provider,
    String apiKey,
    int poolIndex,
    int poolTotal,
  })>[];
  for (final p in AiProviderType.values) {
    if (p == AiProviderType.freeCloud) continue;
    final pool = storage.getProviderKeyPool(p);
    for (var i = 0; i < pool.length; i++) {
      installedKeys.add((
        provider: p,
        apiKey: pool[i],
        poolIndex: i + 1,
        poolTotal: pool.length,
      ));
    }
  }

  String maskApiKey(String raw) {
    if (raw.length <= 10) {
      final tail = raw.length > 4 ? raw.substring(raw.length - 4) : raw;
      return '••••$tail';
    }
    return '${raw.substring(0, 6)}••••${raw.substring(raw.length - 4)}';
  }

  int mode = installedKeys.isNotEmpty ? 0 : 1;
  final selectedIndexes = <int>{if (installedKeys.isNotEmpty) 0};
  AiProviderType selectedProvider = AiProviderType.gemini;
  bool isSubmitting = false;
  final keyController = TextEditingController();
  final noteController = TextEditingController();

  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          final allSelected = installedKeys.isNotEmpty &&
              selectedIndexes.length == installedKeys.length;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.viewInsetsOf(ctx).bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Bagikan API Key ke Pengguna',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                PamsSegmentedTabs(
                  tabs: [
                    PamsSegmentedTabItem(
                      label: 'Terpasang (${installedKeys.length})',
                    ),
                    const PamsSegmentedTabItem(label: 'Input Manual'),
                  ],
                  selectedIndex: mode,
                  enabled: !isSubmitting,
                  onSelected: (idx) => setSheetState(() => mode = idx),
                ),
                const SizedBox(height: 12),
                if (mode == 0) ...[
                  if (installedKeys.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        'Belum ada API Key yang terpasang di HP Anda. Gunakan tab Input Manual untuk menempel API Key.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: colors.textMuted,
                          height: 1.4,
                        ),
                      ),
                    )
                  else ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Pilih API Key yang terpasang di HP Anda',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: colors.textMuted,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: isSubmitting
                              ? null
                              : () {
                                  setSheetState(() {
                                    if (allSelected) {
                                      selectedIndexes.clear();
                                    } else {
                                      selectedIndexes.addAll(
                                        List.generate(
                                          installedKeys.length,
                                          (i) => i,
                                        ),
                                      );
                                    }
                                  });
                                },
                          child: Text(
                            allSelected ? 'Hapus Pilihan' : 'Pilih Semua',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: colors.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 240),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: installedKeys.length,
                        itemBuilder: (itemCtx, idx) {
                          final item = installedKeys[idx];
                          final tone = PastelCardTone.of(itemCtx, idx);
                          final isSelected = selectedIndexes.contains(idx);
                          final title =
                              '${item.provider.name.toUpperCase()}${item.poolTotal > 1 ? ' #${item.poolIndex}' : ''}';
                          return GestureDetector(
                            onTap: isSubmitting
                                ? null
                                : () {
                                    setSheetState(() {
                                      if (isSelected) {
                                        selectedIndexes.remove(idx);
                                      } else {
                                        selectedIndexes.add(idx);
                                      }
                                    });
                                  },
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: tone.background,
                                borderRadius: BorderRadius.circular(14),
                                border: isSelected
                                    ? Border.all(
                                        color: tone.accent,
                                        width: 1.5,
                                      )
                                    : null,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: Color.lerp(
                                        tone.background,
                                        tone.accent,
                                        0.16,
                                      )!,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      Icons.vpn_key_rounded,
                                      size: 17,
                                      color: tone.accent,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: colors.textPrimary,
                                          ),
                                        ),
                                        Text(
                                          maskApiKey(item.apiKey),
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: colors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    isSelected
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    color: isSelected
                                        ? tone.accent
                                        : colors.textMuted,
                                    size: 20,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ] else ...[
                  DropdownButtonFormField<AiProviderType>(
                    initialValue: selectedProvider,
                    dropdownColor: colors.surface,
                    decoration: InputDecoration(
                      labelText: 'Provider AI',
                      filled: true,
                      fillColor: colors.surfaceAlt,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.border),
                      ),
                    ),
                    items: AiProviderType.values
                        .where((p) => p != AiProviderType.freeCloud)
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(p.name.toUpperCase()),
                          ),
                        )
                        .toList(),
                    onChanged: isSubmitting
                        ? null
                        : (v) {
                            if (v != null) {
                              setSheetState(() => selectedProvider = v);
                            }
                          },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: keyController,
                    enabled: !isSubmitting,
                    decoration: InputDecoration(
                      labelText: 'API Key',
                      hintText: 'Tempel API key di sini...',
                      filled: true,
                      fillColor: colors.surfaceAlt,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.border),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: noteController,
                  enabled: !isSubmitting,
                  decoration: InputDecoration(
                    labelText: 'Catatan (opsional)',
                    hintText: 'Mis. Kuota gratis untuk tugas kuliah',
                    filled: true,
                    fillColor: colors.surfaceAlt,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.border),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final note = noteController.text.trim();
                          if (mode == 0) {
                            if (selectedIndexes.isEmpty) {
                              ThePamsToast.error(
                                ctx,
                                'Pilih minimal satu API Key.',
                              );
                              return;
                            }
                            setSheetState(() => isSubmitting = true);
                            final sorted = selectedIndexes.toList()..sort();
                            for (final idx in sorted) {
                              final item = installedKeys[idx];
                              final err = await chatProvider.sendApiKeyGrant(
                                roomId,
                                provider: item.provider,
                                apiKey: item.apiKey,
                                note: note,
                              );
                              if (!ctx.mounted) return;
                              if (err != null) {
                                setSheetState(() => isSubmitting = false);
                                ThePamsToast.error(ctx, err);
                                return;
                              }
                            }
                            Navigator.of(ctx).pop(true);
                            return;
                          }

                          final key = keyController.text.trim();
                          if (key.isEmpty) {
                            ThePamsToast.error(ctx, 'API Key wajib diisi.');
                            return;
                          }
                          setSheetState(() => isSubmitting = true);
                          final err = await chatProvider.sendApiKeyGrant(
                            roomId,
                            provider: selectedProvider,
                            apiKey: key,
                            note: note,
                          );
                          if (!ctx.mounted) return;
                          if (err != null) {
                            setSheetState(() => isSubmitting = false);
                            ThePamsToast.error(ctx, err);
                          } else {
                            Navigator.of(ctx).pop(true);
                          }
                        },
                  icon: isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.vpn_key_rounded),
                  label: Text(
                    mode == 0 && selectedIndexes.length > 1
                        ? 'Bagikan ${selectedIndexes.length} API Key'
                        : 'Bagikan Sekarang',
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );

  keyController.dispose();
  noteController.dispose();
  return sent;
}
