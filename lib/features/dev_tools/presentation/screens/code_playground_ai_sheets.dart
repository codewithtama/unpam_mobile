part of 'code_playground_screen.dart';

extension _CodePlaygroundAiSheets on _CodePlaygroundScreenState {
  Future<void> _openAiActionsSheet() async {
    if (_isAskingAi) return;
    FocusScope.of(context).unfocus();
    final promptCtrl = TextEditingController();
    final hasError =
        _result?.hasError == true && _result!.combinedOutput.isNotEmpty;
    var translateTarget = PlaygroundLanguage.presets.firstWhere(
      (l) => l.id != _language.id && !l.isWebPreview,
      orElse: () => PlaygroundLanguage.byId('python'),
    );

    final action = await showModalBottomSheet<
        ({String mode, String prompt, PlaygroundLanguage? targetLang})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final colors = ctx.appColors;
        return StatefulBuilder(
          builder: (sCtx, setSheetState) {
            return Container(
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.fromLTRB(
                18,
                12,
                18,
                MediaQuery.of(sCtx).viewInsets.bottom +
                    MediaQuery.of(sCtx).padding.bottom +
                    18,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        color: colors.accent,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'AI Code Suite (${_language.label})',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: promptCtrl,
                    decoration: InputDecoration(
                      hintText:
                          'Buat kode ${_language.label} dari deskripsi (mis. kalkulator kasir)...',
                      suffixIcon: IconButton(
                        tooltip: 'Buat Kode',
                        onPressed: () {
                          final q = promptCtrl.text.trim();
                          if (q.isEmpty) return;
                          Navigator.of(sCtx).pop(
                            (mode: 'generate', prompt: q, targetLang: null),
                          );
                        },
                        icon: Icon(Icons.send_rounded, color: colors.accent),
                      ),
                    ),
                    onSubmitted: (val) {
                      final q = val.trim();
                      if (q.isEmpty) return;
                      Navigator.of(sCtx).pop(
                        (mode: 'generate', prompt: q, targetLang: null),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: hasError
                            ? ElevatedButton.icon(
                                onPressed: () => Navigator.of(sCtx).pop(
                                  (mode: 'fix', prompt: '', targetLang: null),
                                ),
                                icon: const Icon(Icons.build_rounded, size: 17),
                                label: const Text('Perbaiki Error'),
                              )
                            : OutlinedButton.icon(
                                onPressed: () => Navigator.of(sCtx).pop(
                                  (mode: 'fix', prompt: '', targetLang: null),
                                ),
                                icon:
                                    const Icon(Icons.build_outlined, size: 17),
                                label: const Text('Fix / Optimasi'),
                              ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.of(sCtx).pop(
                            (mode: 'explain', prompt: '', targetLang: null),
                          ),
                          icon: const Icon(Icons.menu_book_rounded, size: 17),
                          label: const Text('Jelaskan'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(sCtx).pop(
                        (mode: 'comment', prompt: '', targetLang: null),
                      ),
                      icon: const Icon(Icons.comment_outlined, size: 17),
                      label: const Text('Tambahkan Komentar & Test Case'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Code Translator (Konversi Bahasa)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.surfaceAlt,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.swap_horiz_rounded,
                          size: 18,
                          color: colors.accent,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Konversi ke:',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isDense: true,
                              value: translateTarget.id,
                              items: PlaygroundLanguage.presets
                                  .where((l) => l.id != _language.id)
                                  .map(
                                    (l) => DropdownMenuItem(
                                      value: l.id,
                                      child: Text(
                                        l.label,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: colors.textPrimary,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (id) {
                                if (id == null) return;
                                setSheetState(
                                  () => translateTarget =
                                      PlaygroundLanguage.byId(id),
                                );
                              },
                            ),
                          ),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            minimumSize: Size.zero,
                          ),
                          onPressed: () => Navigator.of(sCtx).pop(
                            (
                              mode: 'translate',
                              prompt: '',
                              targetLang: translateTarget,
                            ),
                          ),
                          child: const Text(
                            'Ubah',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    promptCtrl.dispose();

    if (action == null || !mounted) return;
    await _runAiRequest(
      mode: action.mode,
      customPrompt: action.prompt,
      targetLang: action.targetLang,
    );
  }

  Future<void> _runAiRequest({
    required String mode,
    String customPrompt = '',
    PlaygroundLanguage? targetLang,
  }) async {
    final code = _codeController.text.trim();
    if (mode != 'generate' && code.isEmpty) {
      ThePamsToast.info(context, 'Tulis kode dulu agar AI bisa membantu');
      return;
    }

    _updateState(() => _isAskingAi = true);
    final ai = context.read<AiProvider>();
    final hasError =
        _result?.hasError == true && _result!.combinedOutput.isNotEmpty;

    final String prompt;
    final String effectiveLangLabel = targetLang?.label ?? _language.label;
    final String effectiveLangId = targetLang?.id ?? _language.id;

    if (mode == 'generate') {
      prompt =
          'Buatkan kode ${_language.label} yang bersih, rapi, dan langsung bisa dijalankan untuk permintaan berikut:\n'
          '"$customPrompt"\n\n'
          'Berikan penjelasan singkat lalu sertakan kode lengkap dalam SATU blok ```${_language.id} ... ```.';
    } else if (mode == 'fix') {
      prompt = hasError
          ? 'Perbaiki error pada kode ${_language.label} berikut secara singkat, jelaskan penyebabnya, lalu berikan kode perbaikan lengkap dalam SATU blok ```${_language.id} ... ```:\n\nKode:\n```${_language.id}\n$code\n```\n\nError:\n${_result!.combinedOutput}'
          : 'Periksa potensi bug atau cara optimasi kode ${_language.label} berikut, lalu berikan versi kode yang lebih rapi dalam SATU blok ```${_language.id} ... ```:\n\n```${_language.id}\n$code\n```';
    } else if (mode == 'translate' && targetLang != null) {
      prompt =
          'Terjemahkan / konversi kode ${_language.label} berikut ke bahasa ${targetLang.label} yang idiomatik dan langsung bisa dijalankan. '
          'Sertakan hasil konversi lengkap dalam SATU blok ```${targetLang.id} ... ```:\n\n```${_language.id}\n$code\n```';
    } else if (mode == 'comment') {
      prompt =
          'Tambahkan komentar penjelasan berbahasa Indonesia yang jelas pada setiap bagian penting kode ${_language.label} berikut (serta contoh pemanggilan/test case jika relevan), '
          'lalu berikan kode lengkapnya dalam SATU blok ```${_language.id} ... ```:\n\n```${_language.id}\n$code\n```';
    } else {
      prompt =
          'Jelaskan cara kerja kode ${_language.label} berikut langkah demi langkah dengan bahasa yang mudah dipahami mahasiswa:\n\n```${_language.id}\n$code\n```';
    }

    try {
      final answer = await ai.askQuickCodeHelp(
        prompt: prompt,
        languageLabel: effectiveLangLabel,
      );
      final providerLabel = ai.lastUsedAiLabel;
      if (!mounted) return;
      _updateState(() => _isAskingAi = false);

      final extractedCode = _extractFirstCodeBlock(answer);
      await _showAiResultSheet(
        answer: answer,
        providerLabel: providerLabel,
        extractedCode: extractedCode,
        switchToLanguage: targetLang,
        codeTag: effectiveLangId,
      );
    } catch (_) {
      if (!mounted) return;
      ThePamsToast.error(
        context,
        'AI belum merespons. Periksa koneksi atau API Key di Pengaturan AI.',
      );
    } finally {
      if (mounted) _updateState(() => _isAskingAi = false);
    }
  }

  String? _extractFirstCodeBlock(String markdown) {
    final match =
        RegExp(r'```[a-zA-Z0-9+#_-]*\s*\n([\s\S]*?)```').firstMatch(markdown);
    final extracted = match?.group(1)?.trim();
    return (extracted != null && extracted.isNotEmpty) ? extracted : null;
  }

  Future<void> _showAiResultSheet({
    required String answer,
    required String providerLabel,
    String? extractedCode,
    PlaygroundLanguage? switchToLanguage,
    String? codeTag,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final colors = ctx.appColors;
        return Container(
          height: MediaQuery.sizeOf(ctx).height * 0.84,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(
            18,
            12,
            18,
            MediaQuery.of(ctx).padding.bottom + 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    color: colors.accent,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          switchToLanguage != null
                              ? 'Konversi ke ${switchToLanguage.label}'
                              : 'Hasil Bantuan AI',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        if (providerLabel.isNotEmpty)
                          Text(
                            'Dijawab oleh $providerLabel',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: colors.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: Icon(Icons.close_rounded, color: colors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Scrollbar(
                  thumbVisibility: true,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(right: 6, bottom: 12),
                    children: [
                      SelectionArea(
                        child: Text(
                          answer,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.55,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      if (extractedCode != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          'Kode Siap Terapkan (${(codeTag ?? _language.id).toUpperCase()})',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: colors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _editorTheme.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _editorTheme.border),
                          ),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Text(
                              extractedCode,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12.5,
                                height: 1.45,
                                color: _editorTheme.text,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: extractedCode ?? answer),
                        );
                        ThePamsToast.success(context, 'Disalin ke clipboard');
                      },
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('Salin'),
                    ),
                  ),
                  if (extractedCode != null) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          if (switchToLanguage != null) {
                            _selectLanguage(
                              switchToLanguage,
                              overrideCode: extractedCode,
                            );
                          } else {
                            _updateState(() {
                              _codeController.recordSnapshot(
                                _codeController.text,
                              );
                              _codeController.text = extractedCode;
                              _codeController.recordSnapshot(extractedCode);
                              _result = null;
                              _runError = null;
                            });
                            _saveCurrentDraft();
                          }
                          Navigator.of(ctx).pop();
                          ThePamsToast.success(
                            context,
                            switchToLanguage != null
                                ? 'Pindah ke ${switchToLanguage.label} & kode diterapkan'
                                : 'Kode diterapkan ke editor',
                          );
                        },
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: Text(
                          switchToLanguage != null
                              ? 'Terapkan (${switchToLanguage.label})'
                              : 'Terapkan Kode',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
