part of 'mentari_native_forum_screen.dart';

extension _MentariForumComposerSheets on _MentariNativeForumScreenState {
  void _showAttachmentPickerSheet() {
    if (_isSending) return;
    if (_selectedAttachments.length >= MentariService.maxForumAttachments) {
      ThePamsToast.error(
        context,
        'Maksimal ${MentariService.maxForumAttachments} lampiran per komentar.',
      );
      return;
    }

    final colors = context.appColors;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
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
              const SizedBox(height: 14),
              Text(
                'Lampirkan Berkas ke Forum',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Maksimal ${MentariService.maxForumAttachments} berkas (masing-masing maks. 10 MB)',
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: colors.accentMuted,
                  child: Icon(
                    Icons.code_rounded,
                    color: colors.accent,
                  ),
                ),
                title: const Text(
                  'Ubah Kode / Teks jadi Gambar',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: const Text(
                  'Tempel kode atau output lalu langsung lampirkan sebagai gambar rapi',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _showCodeToImageSheet();
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: context.appColors.accentMuted,
                  child: Icon(
                    Icons.description_rounded,
                    color: context.appColors.accent,
                  ),
                ),
                title: const Text(
                  'Pilih Dokumen (PDF, DOCX, PPT, ZIP)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: const Text(
                  'Buka pengelola berkas perangkat',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickDocumentAttachments();
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: colors.successMuted,
                  child: const Icon(
                    Icons.photo_library_rounded,
                    color: AppTheme.successGreen,
                  ),
                ),
                title: const Text(
                  'Pilih Foto dari Galeri',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: const Text(
                  'Lampirkan tangkapan layar atau gambar tugas',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImageAttachment(ImageSource.gallery);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: colors.warningMuted,
                  child: const Icon(
                    Icons.camera_alt_rounded,
                    color: AppTheme.accentGold,
                  ),
                ),
                title: const Text(
                  'Ambil Foto (Kamera)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: const Text(
                  'Foto langsung catatan atau lembar kerja',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImageAttachment(ImageSource.camera);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _sendReply() async {
    final rawText = _replyController.text.trim();
    if ((rawText.isEmpty && _selectedAttachments.isEmpty) || _isSending) return;
    final text = rawText.isNotEmpty
        ? rawText
        : 'Terlampir berkas pendukung tanggapan diskusi (${_selectedAttachments.map((a) => a.name).join(', ')}).';

    _updateState(() => _isSending = true);
    try {
      final biodata = context.read<AcademicPortalProvider>().biodata.data;
      final provider = context.read<MentariProvider>();
      final hadAttachments = _selectedAttachments.isNotEmpty;

      await provider.service.submitForumReply(
        widget.module,
        topicId: _thread?.topicId ?? '',
        topicTitle: _thread?.topicTitle ?? widget.sectionTitle,
        authorName: biodata?.namaMahasiswa ?? 'Mahasiswa UNPAM',
        authorNim: biodata?.nim ?? '',
        content: text,
        courseCode: widget.courseCode,
        parentPostId: _replyTargetPost?.id,
        replyLevel: _replyTargetPost != null ? 2 : 1,
        attachmentPaths: _selectedAttachments.map((a) => a.path).toList(),
      );

      // Muat ulang langsung dari Mentari untuk memastikan balasan benar-benar tersimpan di web
      final refreshed = await provider.service.loadForumThread(
        widget.module,
        selectedTopicId: _selectedTopicId,
      );
      provider.markModuleCompleted(widget.module.id);

      if (!mounted) return;
      final repliedRootId = _replyTargetPost?.id;
      final previousIds = _posts.map((p) => p.id).toSet();
      _updateState(() {
        _thread = refreshed;
        _posts = refreshed.replies;
        if (repliedRootId != null && repliedRootId.isNotEmpty) {
          _expandedPostIds.add(repliedRootId);
        } else {
          for (final p in refreshed.replies) {
            if (!previousIds.contains(p.id) && p.replyLevel < 2) {
              _expandedPostIds.add(p.id);
            }
          }
        }
        _replyController.clear();
        _selectedAttachments.clear();
        _replyTargetPost = null;
        _similarityReport = null;
        _lastDraftAiName = null;
      });

      ThePamsToast.success(
        context,
        hadAttachments
            ? 'Komentar beserta lampiran berhasil dikirim ke Forum Mentari!'
            : 'Komentar berhasil dikirim dan tersimpan di Forum Mentari!',
        assetPath: ThePamsLottieAssets.submit,
      );

      if (widget.autoStartAiSolve && mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      final cleanErr = e
          .toString()
          .replaceFirst('MentariAuthException: ', '')
          .replaceFirst('Exception: ', '');
      ThePamsToast.error(context, cleanErr);
    } finally {
      if (mounted) _updateState(() => _isSending = false);
    }
  }

  Future<void> _showEditPostSheet(MentariForumPostModel post) async {
    final editCtrl = TextEditingController(text: post.content);
    bool isSaving = false;
    final colors = context.appColors;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final sheetHeight = MediaQuery.of(ctx).size.height * 0.72;
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          return Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Container(
              height: sheetHeight,
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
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
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: colors.warningMuted,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const ThePamsLottie(
                              assetPath: ThePamsLottieAssets.edit,
                              size: 44,
                              repeat: true,
                              fallbackIcon: Icons.edit_rounded,
                              fallbackColor: AppTheme.accentGold,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Sunting Komentar Anda',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              color: colors.textMuted,
                            ),
                            onPressed: () => Navigator.of(ctx).pop(),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: TextField(
                          controller: editCtrl,
                          expands: true,
                          maxLines: null,
                          minLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 14,
                            height: 1.5,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Sunting isi komentar...',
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
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: isSaving
                                ? null
                                : () => Navigator.of(ctx).pop(),
                            child: const Text('Batal'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.primaryLight,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: isSaving
                                ? null
                                : () async {
                                    final updated = editCtrl.text.trim();
                                    if (updated.isEmpty) return;
                                    setSheetState(() => isSaving = true);
                                    try {
                                      final provider =
                                          context.read<MentariProvider>();
                                      await provider.service.editForumReply(
                                        widget.module,
                                        postId: post.id,
                                        topicId: post.topicId.isNotEmpty
                                            ? post.topicId
                                            : (_thread?.topicId ?? ''),
                                        topicTitle: _thread?.topicTitle ??
                                            widget.sectionTitle,
                                        content: updated,
                                      );
                                      final refreshed = await provider.service
                                          .loadForumThread(
                                        widget.module,
                                        selectedTopicId: _selectedTopicId,
                                      );
                                      if (!mounted) return;
                                      _updateState(() {
                                        _thread = refreshed;
                                        _posts = refreshed.replies;
                                      });
                                      if (ctx.mounted) Navigator.of(ctx).pop();
                                      ThePamsToast.success(
                                        context,
                                        'Komentar berhasil diperbarui di Forum Mentari.',
                                      );
                                    } catch (e) {
                                      if (ctx.mounted) {
                                        setSheetState(() => isSaving = false);
                                      }
                                      if (mounted) {
                                        ThePamsToast.error(
                                          context,
                                          e.toString().replaceFirst(
                                                'MentariAuthException: ',
                                                '',
                                              ),
                                        );
                                      }
                                    }
                                  },
                            icon: isSaving
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.submit),
                                  )
                                : const Icon(Icons.save_rounded, size: 16),
                            label: Text(
                              isSaving ? 'Menyimpan...' : 'Simpan Perubahan',
                            ),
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
    editCtrl.dispose();
  }

  Future<void> _confirmDeletePost(MentariForumPostModel post) async {
    final confirmed = await ThePamsConfirmDialog.show(
      context,
      assetPath: ThePamsLottieAssets.delete,
      title: 'Hapus Komentar?',
      message:
          'Komentar ini akan dihapus dari Forum Diskusi Mentari secara permanen. Lanjutkan?',
      confirmLabel: 'Hapus',
      cancelLabel: 'Batal',
      confirmColor: AppTheme.dangerRed,
      fallbackIcon: Icons.delete_outline_rounded,
    );
    if (confirmed != true || !mounted) return;

    try {
      final provider = context.read<MentariProvider>();
      await provider.service.deleteForumReply(widget.module, postId: post.id);
      final refreshed = await provider.service.loadForumThread(
        widget.module,
        selectedTopicId: _selectedTopicId,
      );
      if (!mounted) return;
      _updateState(() {
        _thread = refreshed;
        _posts = refreshed.replies;
      });
      ThePamsToast.success(
        context,
        'Komentar berhasil dihapus dari Forum Mentari.',
      );
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(
        context,
        e.toString().replaceFirst('MentariAuthException: ', ''),
      );
    }
  }

}
