part of 'mentari_native_forum_screen.dart';

/// Tombol ikon Edit (✏️) & Hapus (🗑️) bergaya kotak membulat dengan border aksen
/// (selaras ekstensi The PAMs) pada komentar milik pengguna sendiri.
class _ForumPostActionIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  const _ForumPostActionIcon({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: colors.surfaceAlt,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: Color.lerp(colors.surfaceAlt, color, 0.45)!,
            ),
          ),
          child: Icon(icon, size: 15, color: color),
        ),
      ),
    );
  }
}

/// Penampil gambar layar penuh dengan cubit-perbesar (pinch-to-zoom) dan geser antar gambar.
class _ForumImageGalleryViewer extends StatefulWidget {
  final List<String> networkUrls;
  final Map<String, String> networkHeaders;
  final int initialIndex;
  final String? localFilePath;
  final String? localTitle;

  const _ForumImageGalleryViewer({
    this.networkUrls = const [],
    this.networkHeaders = const {},
    this.initialIndex = 0,
    this.localFilePath,
    this.localTitle,
  });

  @override
  State<_ForumImageGalleryViewer> createState() =>
      _ForumImageGalleryViewerState();
}

class _ForumImageGalleryViewerState extends State<_ForumImageGalleryViewer> {
  late final PageController _pageController;
  late int _currentIndex;

  bool get _isLocal =>
      widget.localFilePath != null && widget.localFilePath!.isNotEmpty;

  int get _itemCount => _isLocal ? 1 : widget.networkUrls.length;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, math.max(0, _itemCount - 1));
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: _itemCount,
            onPageChanged: (idx) => setState(() => _currentIndex = idx),
            itemBuilder: (_, idx) {
              return InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.5,
                child: Center(
                  child: _isLocal
                      ? Image.file(
                          File(widget.localFilePath!),
                          fit: BoxFit.contain,
                        )
                      : Image.network(
                          widget.networkUrls[idx],
                          headers: widget.networkHeaders,
                          cacheWidth: 1440,
                          fit: BoxFit.contain,
                          loadingBuilder: (_, child, progress) {
                            if (progress == null) return child;
                            return const Center(
                              child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.aiThinking),
                            );
                          },
                          errorBuilder: (_, __, ___) => const Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.broken_image_outlined,
                                color: Color(0xFF8A8A8A),
                                size: 42,
                              ),
                              SizedBox(height: 8),
                              Text(
                                'Gambar tidak dapat dimuat.',
                                style: TextStyle(color: Color(0xFFB3B3B3)),
                              ),
                            ],
                          ),
                        ),
                ),
              );
            },
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F1F1F),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _isLocal
                          ? (widget.localTitle ?? 'Pratinjau Gambar')
                          : '${_currentIndex + 1} / $_itemCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  CircleAvatar(
                    backgroundColor: const Color(0xFF1F1F1F),
                    child: IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bar pemilih topik forum yang menempel tepat di atas kotak komentar
/// agar selalu terlihat saat menggulir diskusi dan mudah dijangkau satu tangan.
class ForumTopicSwitcherBar extends StatelessWidget {
  final List<MentariForumTopicSummary> topics;
  final String activeTopicId;
  final bool isSwitching;
  final VoidCallback onTap;

  const ForumTopicSwitcherBar({
    super.key,
    required this.topics,
    required this.activeTopicId,
    required this.isSwitching,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final activeIdx = topics.indexWhere((t) => t.id == activeTopicId);
    final resolvedIdx = activeIdx >= 0 ? activeIdx : 0;
    final activeTopic = topics[resolvedIdx];

    return Material(
      color: colors.surfaceAlt,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isSwitching)
            const LinearProgressIndicator(minHeight: 2.5)
          else
            Divider(height: 1, thickness: 1, color: colors.border),
          InkWell(
            onTap: isSwitching ? null : onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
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
                        'Topik ${resolvedIdx + 1}/${topics.length}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: colors.accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        activeTopic.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Ganti Topik',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(
                            Icons.keyboard_arrow_up_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom Sheet daftar vertikal semua topik diskusi lengkap dengan cuplikan isi
/// sehingga tidak ada topik yang terpotong atau terlewat.
class ForumTopicPickerSheet extends StatelessWidget {
  final List<MentariForumTopicSummary> topics;
  final String activeTopicId;
  final ValueChanged<String> onSelectTopic;

  const ForumTopicPickerSheet({
    super.key,
    required this.topics,
    required this.activeTopicId,
    required this.onSelectTopic,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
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
              padding: const EdgeInsets.fromLTRB(18, 4, 10, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colors.accentMuted,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.forum_outlined,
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
                          'Pilih Topik Diskusi',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          '${topics.length} topik tersedia pada pertemuan ini',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: colors.textMuted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colors.border),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                itemCount: topics.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, idx) {
                  final topic = topics[idx];
                  final isActive = topic.id == activeTopicId;
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onSelectTopic(topic.id),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isActive
                            ? colors.accentMuted
                            : colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isActive ? colors.accent : colors.border,
                          width: isActive ? 1.5 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: isActive
                                      ? colors.accent
                                      : colors.surface,
                                  borderRadius: BorderRadius.circular(6),
                                  border: isActive
                                      ? null
                                      : Border.all(color: colors.border),
                                ),
                                child: Text(
                                  'Topik ${idx + 1}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: isActive
                                        ? Colors.white
                                        : colors.textPrimary,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              if (isActive)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.check_circle_rounded,
                                      size: 15,
                                      color: colors.accent,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Sedang Dibuka',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: colors.accent,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            topic.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                              height: 1.35,
                            ),
                          ),
                          if (topic.contentPreview.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              topic.contentPreview,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textMuted,
                                height: 1.4,
                              ),
                            ),
                          ],
                          if (topic.createdAt != null ||
                              topic.replyCount != null) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                if (topic.createdAt != null)
                                  Text(
                                    DateFormat('dd MMM yyyy, HH:mm')
                                        .format(topic.createdAt!),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colors.textMuted,
                                    ),
                                  ),
                                if (topic.createdAt != null &&
                                    topic.replyCount != null)
                                  Text(
                                    ' • ',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colors.textMuted,
                                    ),
                                  ),
                                if (topic.replyCount != null)
                                  Text(
                                    '${topic.replyCount} tanggapan',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: colors.textMuted,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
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

extension _MentariForumThreadCards on _MentariNativeForumScreenState {
  Widget _buildCollapsibleThreadCard(
    BuildContext context, {
    required ForumThreadGroup group,
    required AppColorTokens colors,
  }) {
    final root = group.root;
    final children = group.children;
    final isExpanded = _expandedPostIds.contains(root.id);
    final isRootHighlighted =
        _activeHighlightReplyId != null && root.id == _activeHighlightReplyId;
    final hasHighlightedChild = _activeHighlightReplyId != null &&
        children.any((c) => c.id == _activeHighlightReplyId);
    final hasLecturerReply = children.any((c) => c.isLecturer);
    final cardTone = PastelCardTone.of(context, root.id.hashCode.abs());

    final portalForRoot = context.read<AcademicPortalProvider>();
    final isRootMine = MentariNativeForumScreen.isOwnForumPost(
      post: root,
      currentNim: portalForRoot.biodata.data?.nim,
      currentName: portalForRoot.biodata.data?.namaMahasiswa,
    );

    final card = Container(
      key: isRootHighlighted ? _highlightCardKey : null,
      margin: (isRootHighlighted || hasHighlightedChild)
          ? EdgeInsets.zero
          : const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cardTone.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () {
              _updateState(() {
                if (isExpanded) {
                  _expandedPostIds.remove(root.id);
                } else {
                  _expandedPostIds.add(root.id);
                }
              });
            },
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isRootHighlighted)
                    _buildHighlightedPill(colors, label: 'Balasan untuk Anda'),
                  Row(
                    children: [
                      _buildPostAvatar(
                        post: root,
                        isMine: isRootMine,
                        colors: colors,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildAuthorNameRow(post: root, colors: colors),
                            const SizedBox(height: 2),
                            Text(
                              DateFormat(
                                'EEEE, dd MMMM yyyy - HH:mm',
                                'id_ID',
                              ).format(root.createdAt),
                              style: TextStyle(
                                fontSize: 10.5,
                                color: colors.textMuted,
                              ),
                            ),
                            if (children.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Row(
                                children: [
                                  Icon(
                                    Icons.forum_outlined,
                                    size: 13,
                                    color: hasLecturerReply
                                        ? Colors.teal
                                        : cardTone.accent,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      hasLecturerReply
                                          ? '${children.length} balasan • Dosen menanggapi'
                                          : '${children.length} balasan mahasiswa',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: hasLecturerReply
                                            ? Colors.teal
                                            : cardTone.accent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        isExpanded
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 18,
                        color: colors.textMuted,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            Divider(height: 1, color: colors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildPostBodyAndAttachments(post: root, colors: colors),
                  if (MentariNativeForumScreen.canReplyToPost(root) ||
                      isRootMine) ...[
                    const SizedBox(height: 10),
                    _buildPostActionsRow(
                      post: root,
                      isNested: false,
                      isMine: isRootMine,
                      colors: colors,
                    ),
                  ],
                  if (children.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Divider(height: 1, color: colors.border),
                    const SizedBox(height: 10),
                    Text(
                      'Balasan (${children.length})',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: colors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < children.length; i++)
                      _buildNestedReplyCard(
                        context,
                        post: children[i],
                        colors: colors,
                        isLast: i == children.length - 1,
                      ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );

    if (!isRootHighlighted && !hasHighlightedChild) return card;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: colors.accent, width: 2),
        color: colors.accentMuted,
      ),
      child: card,
    );
  }

  Widget _buildNestedReplyCard(
    BuildContext context, {
    required MentariForumPostModel post,
    required AppColorTokens colors,
    required bool isLast,
  }) {
    final isHighlightedTarget =
        _activeHighlightReplyId != null && post.id == _activeHighlightReplyId;
    final portalForPost = context.read<AcademicPortalProvider>();
    final isMine = MentariNativeForumScreen.isOwnForumPost(
      post: post,
      currentNim: portalForPost.biodata.data?.nim,
      currentName: portalForPost.biodata.data?.namaMahasiswa,
    );

    return Container(
      key: isHighlightedTarget ? _highlightCardKey : null,
      margin: EdgeInsets.only(bottom: isLast ? 0 : 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isHighlightedTarget ? colors.accentMuted : colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isHighlightedTarget ? colors.accent : colors.border,
          width: isHighlightedTarget ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isHighlightedTarget)
            _buildHighlightedPill(colors, label: 'Balasan untuk Anda'),
          Row(
            children: [
              _buildPostAvatar(post: post, isMine: isMine, colors: colors),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildAuthorNameRow(post: post, colors: colors),
                    Text(
                      DateFormat(
                        'EEEE, dd MMMM yyyy - HH:mm',
                        'id_ID',
                      ).format(post.createdAt),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (isMine) ...[
                const SizedBox(width: 4),
                _ForumPostActionIcon(
                  icon: Icons.edit_rounded,
                  tooltip: 'Sunting Komentar',
                  color: AppTheme.accentGold,
                  onTap: () => _showEditPostSheet(post),
                ),
                const SizedBox(width: 6),
                _ForumPostActionIcon(
                  icon: Icons.delete_outline_rounded,
                  tooltip: 'Hapus Komentar',
                  color: AppTheme.dangerRed,
                  onTap: () => _confirmDeletePost(post),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          _buildPostBodyAndAttachments(post: post, colors: colors),
        ],
      ),
    );
  }

  Widget _buildHighlightedPill(
    AppColorTokens colors, {
    required String label,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.accentMuted,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.mark_chat_unread_rounded,
            size: 12,
            color: colors.accent,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: colors.accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPostAvatar({
    required MentariForumPostModel post,
    required bool isMine,
    required AppColorTokens colors,
  }) {
    return Builder(
      builder: (ctx) {
        final myPhoto = isMine
            ? ctx.watch<AcademicPortalProvider>().studentPhotoBytes
            : null;
        return CircleAvatar(
          radius: 16,
          backgroundColor: colors.accentMuted,
          backgroundImage: myPhoto != null ? MemoryImage(myPhoto) : null,
          child: myPhoto != null
              ? null
              : Text(
                  post.authorName.isNotEmpty
                      ? post.authorName[0].toUpperCase()
                      : 'M',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colors.accent,
                  ),
                ),
        );
      },
    );
  }

  Widget _buildAuthorNameRow({
    required MentariForumPostModel post,
    required AppColorTokens colors,
  }) {
    return Row(
      children: [
        Flexible(
          child: Text(
            post.authorName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: colors.textPrimary,
            ),
          ),
        ),
        if (post.isLecturer) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: Color.lerp(colors.surface, Colors.teal, 0.14)!,
              borderRadius: BorderRadius.circular(5),
            ),
            child: const Text(
              'Dosen',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: Colors.teal,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPostBodyAndAttachments({
    required MentariForumPostModel post,
    required AppColorTokens colors,
  }) {
    final allImages = <String>[
      ...post.inlineImageUrls,
      for (final u in post.attachmentUrls)
        if (u.startsWith('http') && !post.inlineImageUrls.contains(u)) u,
    ];
    final headers = allImages.isNotEmpty ? _buildMentariImageHeaders() : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          post.content,
          style: TextStyle(
            fontSize: 13.5,
            color: colors.textPrimary,
            height: 1.45,
          ),
        ),
        if (post.attachmentUrls.isNotEmpty)
          _buildAttachmentChips(post.attachmentUrls, colors),
        if (allImages.isNotEmpty && headers != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var imgIdx = 0; imgIdx < allImages.length; imgIdx++)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: GestureDetector(
                    onTap: () => _openImageGallery(allImages, imgIdx),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        allImages[imgIdx],
                        headers: headers,
                        cacheWidth: 960,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildPostActionsRow({
    required MentariForumPostModel post,
    required bool isNested,
    required bool isMine,
    required AppColorTokens colors,
  }) {
    final isReplyingThisPeer = _replyingPeerId == post.id;
    return Row(
      children: [
        if (!isNested && MentariNativeForumScreen.canReplyToPost(post))
          TextButton.icon(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor:
                  post.isLecturer ? Colors.teal : AppTheme.primaryLight,
            ),
            onPressed: (isReplyingThisPeer || _isDraftingAi)
                ? null
                : () {
                    if (post.isLecturer) {
                      _updateState(() => _replyTargetPost = post);
                      _generateAiDraft(
                        lecturerQuestionOverride: post.content,
                        lecturerNameOverride: post.authorName,
                      );
                    } else {
                      _replyToPeerPost(post);
                    }
                  },
            icon: isReplyingThisPeer
                ? const SizedBox(
                    width: 13,
                    height: 13,
                    child: ThePamsMiniLoader(
                      size: 36,
                      assetPath: ThePamsLottieAssets.runRex,
                    ),
                  )
                : const Icon(Icons.reply_rounded, size: 16),
            label: Text(
              isReplyingThisPeer
                  ? 'Menyusun...'
                  : (post.isLecturer ? 'Jawab Dosen' : 'Tanggapi Pendapat'),
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        const Spacer(),
        if (isMine) ...[
          _ForumPostActionIcon(
            icon: Icons.edit_rounded,
            tooltip: 'Sunting Komentar',
            color: AppTheme.accentGold,
            onTap: () => _showEditPostSheet(post),
          ),
          const SizedBox(width: 6),
          _ForumPostActionIcon(
            icon: Icons.delete_outline_rounded,
            tooltip: 'Hapus Komentar',
            color: AppTheme.dangerRed,
            onTap: () => _confirmDeletePost(post),
          ),
        ],
      ],
    );
  }
}
