part of 'code_playground_screen.dart';

extension _CodePlaygroundSheets on _CodePlaygroundScreenState {
  Future<void> _openRunHistorySheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final colors = ctx.appColors;
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            MediaQuery.of(ctx).padding.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.history_rounded, color: colors.accent, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Riwayat Eksekusi (${_runHistory.length})',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: Icon(Icons.close_rounded, color: colors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_runHistory.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      const ThePamsLottie(
                        assetPath: ThePamsLottieAssets.empty,
                        size: 96,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Belum ada riwayat eksekusi di sesi ini.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _runHistory.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final entry = _runHistory[idx];
                      final lang = PlaygroundLanguage.byId(entry.languageId);
                      final ok = entry.result.isSuccess;
                      final hh =
                          entry.executedAt.hour.toString().padLeft(2, '0');
                      final mm =
                          entry.executedAt.minute.toString().padLeft(2, '0');
                      final ss =
                          entry.executedAt.second.toString().padLeft(2, '0');
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          _updateState(() {
                            _language = lang;
                            _result = entry.result;
                            _runError = null;
                            _codeController.languageId = lang.id;
                            _codeController.resetHistory(entry.code);
                          });
                          _saveCurrentDraft();
                          Navigator.of(ctx).pop();
                          ThePamsToast.info(
                            context,
                            'Riwayat ${lang.label} ($hh:$mm:$ss) dipulihkan',
                          );
                        },
                        child: LiquidGlassSurface(
                          borderRadius: 14,
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: (ok
                                              ? AppTheme.successGreen
                                              : AppTheme.dangerRed)
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '${lang.label} • ${ok ? "Sukses" : "Error"}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: ok
                                            ? AppTheme.successGreen
                                            : AppTheme.dangerRed,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '$hh:$mm:$ss',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                entry.result.combinedOutput.isEmpty
                                    ? '(Tanpa output)'
                                    : entry.result.combinedOutput,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11.5,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openFilesAndTemplatesSheet() async {
    FocusScope.of(context).unfocus();
    final titleCtrl = TextEditingController(
      text: _activeSnippetTitle ?? _language.fileName,
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final colors = sheetCtx.appColors;
        var activeTab = 0;

        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final savedList = _snippetRepo.loadAll();
            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.82,
              ),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                MediaQuery.of(ctx).viewInsets.bottom +
                    MediaQuery.of(ctx).padding.bottom +
                    16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.folder_rounded,
                          color: colors.accent, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'File, Import/Export & Template',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon:
                            Icon(Icons.close_rounded, color: colors.textMuted),
                      ),
                    ],
                  ),
                  // Import & Export File Kode Asli
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _importCodeFile();
                          },
                          icon: const Icon(Icons.file_open_outlined, size: 17),
                          label: const Text('Import File'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _exportSourceFile();
                          },
                          icon: const Icon(Icons.save_alt_rounded, size: 17),
                          label: const Text('Export File'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: Text('Kode Saya (${savedList.length})'),
                          selected: activeTab == 0,
                          selectedColor: colors.accent,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: activeTab == 0
                                ? Colors.white
                                : colors.textPrimary,
                          ),
                          showCheckmark: false,
                          onSelected: (_) => setSheetState(() => activeTab = 0),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: Text(
                            'Template (${PlaygroundTemplate.all.length})',
                          ),
                          selected: activeTab == 1,
                          selectedColor: colors.accent,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: activeTab == 1
                                ? Colors.white
                                : colors.textPrimary,
                          ),
                          showCheckmark: false,
                          onSelected: (_) => setSheetState(() => activeTab = 1),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (activeTab == 0) ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: titleCtrl,
                            decoration: const InputDecoration(
                              hintText: 'Nama file (mis. Tugas_1.py)',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () async {
                            final saved = await _snippetRepo.save(
                              existingId: _activeSnippetId,
                              title: titleCtrl.text,
                              languageId: _language.id,
                              code: _codeController.text,
                            );
                            if (!mounted) return;
                            _updateState(() {
                              _activeSnippetId = saved.id;
                              _activeSnippetTitle = saved.title;
                            });
                            setSheetState(() {});
                            ThePamsToast.success(
                              context,
                              'Tersimpan: ${saved.title}',
                            );
                          },
                          child: const Text('Simpan'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: savedList.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const ThePamsLottie(
                                    assetPath: ThePamsLottieAssets.empty,
                                    size: 90,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Belum ada file kode tersimpan.',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: colors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: savedList.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (_, idx) {
                                final item = savedList[idx];
                                final lang =
                                    PlaygroundLanguage.byId(item.languageId);
                                return LiquidGlassSurface(
                                  borderRadius: 14,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          onTap: () {
                                            _updateState(() {
                                              _language = lang;
                                              _activeSnippetId = item.id;
                                              _activeSnippetTitle = item.title;
                                              _result = null;
                                              _runError = null;
                                              _hasRunHtml = false;
                                              _codeController.languageId =
                                                  lang.id;
                                              _codeController
                                                  .resetHistory(item.code);
                                            });
                                            _saveCurrentDraft();
                                            Navigator.of(ctx).pop();
                                            ThePamsToast.info(
                                              context,
                                              'Membuka ${item.title}',
                                            );
                                          },
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.title,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: colors.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                lang.label,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: colors.accent,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Hapus',
                                        onPressed: () async {
                                          await _snippetRepo.delete(item.id);
                                          if (_activeSnippetId == item.id &&
                                              mounted) {
                                            _updateState(() {
                                              _activeSnippetId = null;
                                              _activeSnippetTitle = null;
                                            });
                                          }
                                          setSheetState(() {});
                                        },
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 19,
                                          color: AppTheme.dangerRed,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ] else ...[
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: PlaygroundTemplate.all.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final tpl = PlaygroundTemplate.all[idx];
                          final lang = PlaygroundLanguage.byId(tpl.languageId);
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              _selectLanguage(lang, overrideCode: tpl.code);
                              Navigator.of(ctx).pop();
                              ThePamsToast.success(
                                context,
                                'Template dimuat: ${tpl.title}',
                              );
                            },
                            child: LiquidGlassSurface(
                              borderRadius: 14,
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.accentMuted,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      lang.label,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: colors.accent,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          tpl.title,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: colors.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          tpl.subtitle,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: colors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: colors.textMuted,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
    titleCtrl.dispose();
  }

  Future<void> _openCarbonPreview() async {
    if (_isRenderingCarbon) return;
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      ThePamsToast.info(context, 'Tulis kode dulu sebelum membuat Carbon PNG');
      return;
    }
    FocusScope.of(context).unfocus();
    _updateState(() => _isRenderingCarbon = true);

    final hasOutput = _result != null && _result!.combinedOutput.isNotEmpty;

    try {
      final bytes = await _renderCarbonBytes(includeOutput: hasOutput);
      if (!mounted) return;
      _updateState(() => _isRenderingCarbon = false);

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        enableDrag: false,
        backgroundColor: Colors.transparent,
        builder: (sheetCtx) {
          var sheetIncludeOutput = hasOutput;
          var sheetBytes = bytes;
          var isUpdating = false;
          final colors = sheetCtx.appColors;

          return StatefulBuilder(
            builder: (ctx, setSheetState) {
              return Container(
                height: MediaQuery.sizeOf(ctx).height * 0.82,
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  MediaQuery.of(ctx).padding.bottom + 16,
                ),
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          Icons.photo_camera_rounded,
                          color: colors.accent,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Pratinjau Carbon PNG',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: Icon(Icons.close_rounded,
                              color: colors.textMuted),
                        ),
                      ],
                    ),
                    if (hasOutput)
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(
                          'Sertakan Output Terminal',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                        value: sheetIncludeOutput,
                        onChanged: isUpdating
                            ? null
                            : (val) async {
                                setSheetState(() {
                                  sheetIncludeOutput = val;
                                  isUpdating = true;
                                });
                                final nextBytes = await _renderCarbonBytes(
                                  includeOutput: val,
                                );
                                if (!ctx.mounted) return;
                                setSheetState(() {
                                  sheetBytes = nextBytes;
                                  isUpdating = false;
                                });
                              },
                      ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: colors.surfaceAlt,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: colors.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: isUpdating
                            ? const Center(
                                child: ThePamsMiniLoader(size: 36),
                              )
                            : Scrollbar(
                                thumbVisibility: true,
                                child: SingleChildScrollView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.all(8),
                                  child: InteractiveViewer(
                                    minScale: 0.8,
                                    maxScale: 3.5,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Image.memory(
                                        sheetBytes,
                                        fit: BoxFit.fitWidth,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: isUpdating
                            ? null
                            : () => _saveAndOpenCarbon(ctx, sheetBytes),
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('Simpan & Buka Gambar PNG'),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal membuat Carbon PNG: $e');
    } finally {
      if (mounted) _updateState(() => _isRenderingCarbon = false);
    }
  }

  Future<Uint8List> _renderCarbonBytes({required bool includeOutput}) {
    final buf = StringBuffer(_codeController.text.trimRight());
    if (includeOutput &&
        _result != null &&
        _result!.combinedOutput.isNotEmpty) {
      buf.writeln('\n\n// --- Output ---');
      buf.write(_result!.combinedOutput);
    }
    return CodeScreenshotRenderer.renderToPngBytes(
      code: buf.toString(),
      language: _language.rendererLangId,
    );
  }

  Future<void> _saveAndOpenCarbon(
      BuildContext sheetCtx, Uint8List bytes) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final path = '${dir.path}/Carbon_${_language.id}_$ts.png';
      final file = File(path);
      await file.writeAsBytes(bytes, flush: true);
      if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
      if (!mounted) return;
      ThePamsToast.success(
        context,
        'Carbon PNG tersimpan',
        assetPath: ThePamsLottieAssets.unduhPdf,
      );
      await OpenFilex.open(path);
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal menyimpan gambar: $e');
    }
  }
}
