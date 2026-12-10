part of 'mentari_native_forum_screen.dart';

extension _MentariForumAiSheets on _MentariNativeForumScreenState {
  /// Modal preview & editor jawaban AI yang lega (~78% tinggi layar) agar mudah
  /// dibaca, dicek kemiripan, disunting, dan langsung dikirim ke Forum Mentari.
  Future<void> _showAiDraftPreviewSheet({
    String? questionPreview,
    String? targetLabel,
    Future<void> Function()? onRegenerate,
  }) async {
    if (!mounted) return;
    final colors = context.appColors;
    final label = targetLabel ??
        (_replyTargetPost != null
            ? (_replyTargetPost!.isLecturer
                ? 'Menjawab Pertanyaan ${_replyTargetPost!.authorName}'
                : 'Menanggapi Pendapat ${_replyTargetPost!.authorName}')
            : 'Menjawab Pertanyaan ${_thread?.lecturerName ?? 'Dosen Pengampu'}');
    final previewQ = (questionPreview != null && questionPreview.trim().isNotEmpty)
        ? questionPreview.trim()
        : (_replyTargetPost?.content ?? _resolvedTopicPrompt);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final sheetHeight = MediaQuery.of(ctx).size.height * 0.80;
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          return Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Container(
              height: sheetHeight,
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 10, bottom: 6),
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Color.lerp(
                                colors.surface,
                                Colors.teal,
                                0.14,
                              )!,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.auto_awesome_rounded,
                              color: Colors.teal,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Preview & Editor Jawaban AI',
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                Text(
                                  _lastDraftAiName != null
                                      ? '$label • ✨ $_lastDraftAiName'
                                      : label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: colors.textMuted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Salin Jawaban',
                            icon: Icon(
                              Icons.copy_rounded,
                              size: 20,
                              color: colors.textMuted,
                            ),
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: _replyController.text),
                              );
                              ThePamsToast.info(
                                context,
                                'Jawaban disalin ke papan klip.',
                              );
                            },
                          ),
                          IconButton(
                            tooltip: 'Tutup',
                            icon: Icon(
                              Icons.close_rounded,
                              color: colors.textMuted,
                            ),
                            onPressed: () => Navigator.of(ctx).pop(),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        'Fokus Pertanyaan: $previewQ',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.textMuted,
                          height: 1.4,
                        ),
                      ),
                    ),
                    if (_similarityReport != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Color.lerp(
                            colors.surface,
                            _similarityReport!.verdictColor,
                            0.12,
                          )!,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Color.lerp(
                              colors.surface,
                              _similarityReport!.verdictColor,
                              0.4,
                            )!,
                          ),
                        ),
                        child: Text(
                          _similarityReport!.mostSimilarAuthor != null
                              ? '${_similarityReport!.verdictLabel} (vs ${_similarityReport!.mostSimilarAuthor})'
                              : _similarityReport!.verdictLabel,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _similarityReport!.verdictColor,
                          ),
                        ),
                      ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: TextField(
                          controller: _replyController,
                          onChanged: (_) {
                            _updateState(() {});
                            setSheetState(() {});
                          },
                          expands: true,
                          maxLines: null,
                          minLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 14,
                            height: 1.55,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Tulis atau sunting jawaban diskusi...',
                            hintStyle: TextStyle(color: colors.textMuted),
                            filled: true,
                            fillColor: colors.surfaceAlt,
                            contentPadding: const EdgeInsets.all(14),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: colors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: colors.border),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                      child: Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: () {
                              _runSimilarityCheck();
                              setSheetState(() {});
                            },
                            icon: const Icon(
                              Icons.fact_check_outlined,
                              size: 16,
                              color: Colors.teal,
                            ),
                            label: const Text(
                              'Cek Mirip',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          if (onRegenerate != null) ...[
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: _isDraftingAi
                                  ? null
                                  : () async {
                                      setSheetState(() {});
                                      await onRegenerate();
                                      if (ctx.mounted) setSheetState(() {});
                                    },
                              icon: _isDraftingAi
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.aiThinking),
                                    )
                                  : const Icon(Icons.refresh_rounded, size: 16),
                              label: const Text(
                                'Ulang',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                          const Spacer(),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.primaryLight,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: (_isSending ||
                                    _replyController.text.trim().isEmpty)
                                ? null
                                : () async {
                                    Navigator.of(ctx).pop();
                                    await _sendReply();
                                  },
                            icon: const Icon(Icons.send_rounded, size: 16),
                            label: const Text('Kirim'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Fitur "Buat Pertanyaan" pada topik dosen (porting dari discus.js)
  Future<void> _generateLecturerQuestions() async {
    if (_isGeneratingQuestions) return;
    _updateState(() => _isGeneratingQuestions = true);
    try {
      final aiProv = context.read<AiProvider>();
      final questions = await aiProv.generateForumQuestions(
        topic:
            '${_thread?.topicTitle ?? widget.sectionTitle}\n$_resolvedTopicPrompt',
        courseName: widget.courseTitle,
      );
      if (!mounted) return;
      final durText =
          AiMessage.formatResponseSeconds(aiProv.lastResponseDurationMs);
      _updateState(() {
        _generatedQuestions = questions;
        _lastQuestionsAiName = durText != null
            ? '${aiProv.lastUsedAiLabel} • $durText'
            : aiProv.lastUsedAiLabel;
      });
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal membuat daftar pertanyaan: $e');
    } finally {
      if (mounted) _updateState(() => _isGeneratingQuestions = false);
    }
  }

  /// Fitur "Tanggapi Pendapat" pada komentar teman sekelas (reply_level: 2)
  Future<void> _replyToPeerPost(MentariForumPostModel peerPost) async {
    if (_replyingPeerId != null || _isDraftingAi) return;
    _updateState(() {
      _replyingPeerId = peerPost.id;
      _replyTargetPost = peerPost;
      _similarityReport = null;
    });
    try {
      final aiProv = context.read<AiProvider>();
      final toneGuide =
          _MentariNativeForumScreenState._tonePresets[_selectedTone]?.$2 ?? '';
      final draft = await aiProv.generatePeerReply(
        mainTopic: _resolvedTopicPrompt,
        peerName: peerPost.authorName,
        peerContent: peerPost.content,
        toneInstruction: toneGuide,
        courseName: widget.courseTitle,
      );
      if (!mounted) return;
      final durText =
          AiMessage.formatResponseSeconds(aiProv.lastResponseDurationMs);
      _updateState(() {
        _replyController.text = draft.trim();
        _lastDraftAiName = durText != null
            ? '${aiProv.lastUsedAiLabel} • $durText'
            : aiProv.lastUsedAiLabel;
      });
      ThePamsToast.success(
        context,
        'Tanggapan untuk ${peerPost.authorName} siap dikirim! Ketuk tombol kirim di bawah.',
      );
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal membuat tanggapan teman: $e');
    } finally {
      if (mounted) _updateState(() => _replyingPeerId = null);
    }
  }

  /// Fitur "Cek Kemiripan" draf jawaban dengan jawaban teman sekelas (porting dari similarityCheck.js)
  void _runSimilarityCheck() {
    final draft = _replyController.text.trim();
    if (draft.length < 15) {
      ThePamsToast.info(
        context,
        'Isi atau buat draf jawaban terlebih dahulu.',
      );
      return;
    }

    if (_posts.isEmpty) {
      _updateState(() {
        _similarityReport = (
          maxScore: 0,
          verdictLabel: 'Aman & Orisinal (Belum ada postingan teman)',
          verdictColor: AppTheme.successGreen,
          mostSimilarAuthor: null,
        );
      });
      return;
    }

    List<String> tokenize(String text) {
      return text
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
          .split(RegExp(r'\s+'))
          .where(
            (w) =>
                w.length > 2 &&
                !_MentariNativeForumScreenState._idStopWords.contains(w),
          )
          .toList();
    }

    double cosineSim(List<String> a, List<String> b) {
      if (a.isEmpty || b.isEmpty) return 0;
      final freqA = <String, int>{};
      final freqB = <String, int>{};
      for (final w in a) {
        freqA[w] = (freqA[w] ?? 0) + 1;
      }
      for (final w in b) {
        freqB[w] = (freqB[w] ?? 0) + 1;
      }
      double dot = 0;
      double magA = 0;
      double magB = 0;
      freqA.forEach((k, va) {
        magA += va * va;
        if (freqB.containsKey(k)) {
          dot += va * freqB[k]!;
        }
      });
      freqB.forEach((_, vb) {
        magB += vb * vb;
      });
      if (magA == 0 || magB == 0) return 0;
      return dot / (math.sqrt(magA) * math.sqrt(magB));
    }

    final draftTokens = tokenize(draft);
    int maxScore = 0;
    String? mostSimilarAuthor;

    for (final p in _posts) {
      final peerTokens = tokenize(p.content);
      final score = (cosineSim(draftTokens, peerTokens) * 100).round();
      if (score > maxScore) {
        maxScore = score;
        mostSimilarAuthor = p.authorName;
      }
    }

    final Color color;
    final String label;
    if (maxScore >= 65) {
      color = AppTheme.dangerRed;
      label = 'Terlalu Mirip ($maxScore%) — Disarankan klik Perjelas / Buat Ulang';
    } else if (maxScore >= 38) {
      color = AppTheme.accentGold;
      label = 'Cukup Mirip ($maxScore%) — Masih wajar namun bisa divariasikan';
    } else {
      color = AppTheme.successGreen;
      label = 'Aman & Orisinal ($maxScore% kemiripan)';
    }

    _updateState(() {
      _similarityReport = (
        maxScore: maxScore,
        verdictLabel: label,
        verdictColor: color,
        mostSimilarAuthor: mostSimilarAuthor,
      );
    });
  }

  Future<void> _autoReplyAndSubmitWithAi() async {
    if (_isDraftingAi || _isSending) return;
    if (_replyController.text.trim().isEmpty) {
      await _generateAiDraft();
    }
    if (!mounted || _replyController.text.trim().isEmpty) return;
    await _sendReply();
  }

  void _addAttachmentFile(String filePath, {String? displayName}) {
    final cleanPath = filePath.trim();
    if (cleanPath.isEmpty) return;
    if (_selectedAttachments.any((a) => a.path == cleanPath)) return;

    final file = File(cleanPath);
    if (!file.existsSync()) return;
    final sizeBytes = file.lengthSync();
    final err = MentariService.validateForumAttachment(
      currentCount: _selectedAttachments.length,
      fileSizeBytes: sizeBytes,
    );
    if (err != null) {
      if (!mounted) return;
      ThePamsToast.error(context, err);
      return;
    }

    _updateState(() {
      _selectedAttachments.add((
        path: cleanPath,
        name: (displayName != null && displayName.trim().isNotEmpty)
            ? displayName.trim()
            : p.basename(cleanPath),
        sizeBytes: sizeBytes,
      ));
    });
  }

  Future<void> _pickDocumentAttachments() async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.any);
      if (files.isEmpty || !mounted) return;
      for (final f in files) {
        if (f.path != null && f.path!.isNotEmpty) {
          _addAttachmentFile(f.path!, displayName: f.name);
        }
      }
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal memilih berkas: $e');
    }
  }

  Future<void> _pickImageAttachment(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      _addAttachmentFile(picked.path, displayName: picked.name);
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal mengambil gambar: $e');
    }
  }

  bool _isImageFileName(String nameOrUrl) {
    final clean = nameOrUrl.split('?').first.trim().toLowerCase();
    return clean.endsWith('.png') ||
        clean.endsWith('.jpg') ||
        clean.endsWith('.jpeg') ||
        clean.endsWith('.webp') ||
        clean.endsWith('.gif');
  }

  Map<String, String> _buildMentariImageHeaders() {
    final storage = context.read<StorageService>();
    final headers = <String, String>{
      'Referer': 'https://mentari.unpam.ac.id/',
    };
    final token = storage.getMentariToken()?.trim();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    final cookies = storage.getMentariCookies()?.trim();
    if (cookies != null && cookies.isNotEmpty) {
      headers['Cookie'] = cookies;
    }
    final ua = storage.getRuntimeUserAgent()?.trim();
    if (ua != null && ua.isNotEmpty) {
      headers['User-Agent'] = ua;
    }
    return headers;
  }

  void _openImageGallery(List<String> urls, int initialIndex) {
    if (urls.isEmpty) return;
    final headers = _buildMentariImageHeaders();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _ForumImageGalleryViewer(
          networkUrls: urls,
          networkHeaders: headers,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  void _openLocalImagePreview(String path, String title) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _ForumImageGalleryViewer(
          localFilePath: path,
          localTitle: title,
        ),
      ),
    );
  }

  Future<void> _showCodeToImageSheet() async {
    if (_isSending) return;
    if (_selectedAttachments.length >= MentariService.maxForumAttachments) {
      ThePamsToast.error(
        context,
        'Maksimal ${MentariService.maxForumAttachments} lampiran per komentar.',
      );
      return;
    }

    final codeCtrl = TextEditingController();
    var selectedLang = 'auto';
    var isRendering = false;
    final colors = context.appColors;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          final detectedLang = selectedLang == 'auto' &&
                  codeCtrl.text.trim().isNotEmpty
              ? CodeLanguageOption.displayLabelFor(
                  CodeScreenshotRenderer.detectLanguage(codeCtrl.text),
                )
              : null;

          return Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.86,
              ),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 10, bottom: 6),
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 4, 12, 8),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: colors.accentMuted,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.code_rounded,
                              color: colors.accent,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Ubah Kode / Teks jadi Gambar',
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                Text(
                                  'Tempel kode atau hasil output lalu langsung lampirkan.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed:
                                isRendering ? null : () => Navigator.pop(ctx),
                            icon: Icon(
                              Icons.close_rounded,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 38,
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        scrollDirection: Axis.horizontal,
                        itemCount: CodeLanguageOption.presets.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 6),
                        itemBuilder: (_, idx) {
                          final opt = CodeLanguageOption.presets[idx];
                          final isSelected = selectedLang == opt.id;
                          return ChoiceChip(
                            label: Text(
                              opt.label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isSelected
                                    ? Colors.white
                                    : colors.textPrimary,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: colors.accent,
                            backgroundColor: colors.surfaceAlt,
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            side: BorderSide(
                              color: isSelected
                                  ? colors.accent
                                  : colors.border,
                            ),
                            onSelected: isRendering
                                ? null
                                : (_) => setSheetState(
                                      () => selectedLang = opt.id,
                                    ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: TextField(
                          controller: codeCtrl,
                          onChanged: (_) => setSheetState(() {}),
                          maxLines: 12,
                          minLines: 7,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12.5,
                            height: 1.45,
                            color: colors.textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText:
                                'Tempel kode program atau hasil output di sini...',
                            hintStyle: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12.5,
                              color: colors.textMuted,
                            ),
                            filled: true,
                            fillColor: colors.surfaceAlt,
                            contentPadding: const EdgeInsets.all(14),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: colors.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: colors.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color: colors.accent,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
                      child: Row(
                        children: [
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              foregroundColor: colors.accent,
                            ),
                            onPressed: isRendering
                                ? null
                                : () async {
                                    final clip = await Clipboard.getData(
                                      Clipboard.kTextPlain,
                                    );
                                    final clipText = clip?.text ?? '';
                                    if (clipText.trim().isEmpty) return;
                                    codeCtrl.text = clipText;
                                    codeCtrl.selection =
                                        TextSelection.collapsed(
                                      offset: clipText.length,
                                    );
                                    if (ctx.mounted) setSheetState(() {});
                                  },
                            icon: const Icon(
                              Icons.content_paste_rounded,
                              size: 16,
                            ),
                            label: const Text(
                              'Tempel',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (codeCtrl.text.isNotEmpty)
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                foregroundColor: colors.textMuted,
                              ),
                              onPressed: isRendering
                                  ? null
                                  : () {
                                      codeCtrl.clear();
                                      setSheetState(() {});
                                    },
                              icon: const Icon(
                                Icons.delete_sweep_outlined,
                                size: 16,
                              ),
                              label: const Text(
                                'Hapus',
                                style: TextStyle(fontSize: 12.5),
                              ),
                            ),
                          const Spacer(),
                          if (detectedLang != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: colors.accentMuted,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Terdeteksi: $detectedLang',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: colors.accent,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
                      child: SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: colors.accent,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed:
                              (isRendering || codeCtrl.text.trim().isEmpty)
                                  ? null
                                  : () async {
                                      setSheetState(() => isRendering = true);
                                      try {
                                        final pngFile =
                                            await CodeScreenshotRenderer
                                                .renderToPngFile(
                                          code: codeCtrl.text,
                                          language: selectedLang,
                                        );
                                        if (!mounted) return;
                                        _addAttachmentFile(
                                          pngFile.path,
                                          displayName: p.basename(pngFile.path),
                                        );
                                        if (ctx.mounted) {
                                          Navigator.of(ctx).pop();
                                        }
                                        ThePamsToast.success(
                                          context,
                                          'Gambar kode berhasil dibuat dan dilampirkan.',
                                          assetPath: ThePamsLottieAssets.upload,
                                        );
                                      } catch (e) {
                                        if (ctx.mounted) {
                                          setSheetState(
                                            () => isRendering = false,
                                          );
                                        }
                                        if (mounted) {
                                          ThePamsToast.error(
                                            context,
                                            'Gagal membuat gambar dari teks. Coba lagi.',
                                          );
                                        }
                                      }
                                    },
                          icon: isRendering
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.upload),
                                )
                              : const Icon(Icons.auto_awesome_rounded, size: 18),
                          label: Text(
                            isRendering
                                ? 'Membuat Gambar...'
                                : 'Jadikan & Lampirkan Gambar',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    codeCtrl.dispose();
  }
}
