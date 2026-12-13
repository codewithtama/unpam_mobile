import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../core/services/screen_privacy_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';
import '../../../ai_assistant/domain/models/ai_model_config.dart';
import '../../domain/models/chat_models.dart';
import '../providers/chat_provider.dart';

class ChatRoomScreen extends StatelessWidget {
  final ChatRoomModel room;

  const ChatRoomScreen({super.key, required this.room});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Scaffold(
      backgroundColor: colors.canvas,
      appBar: AppBar(
        backgroundColor: colors.headerSurface,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              room.ownerName ?? room.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
            ),
            if (room.ownerNim != null && room.ownerNim!.isNotEmpty)
              Text(
                'NIM ${room.ownerNim}',
                style: TextStyle(fontSize: 11.5, color: colors.headerTextMuted),
              ),
          ],
        ),
      ),
      body: ChatRoomView(room: room),
    );
  }
}

class ChatRoomView extends StatefulWidget {
  final ChatRoomModel room;

  const ChatRoomView({super.key, required this.room});

  @override
  State<ChatRoomView> createState() => _ChatRoomViewState();
}

class _ChatRoomViewState extends State<ChatRoomView> {
  final TextEditingController _msgController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final ChatProvider _chatProvider;
  int? _lastTailMessageId;
  String? _accessToken;
  ChatMessageModel? _replyingTo;
  bool _showScrollToBottom = false;
  bool _isSearching = false;
  List<ChatMessageModel>? _searchResults;

  @override
  void initState() {
    super.initState();
    _chatProvider = context.read<ChatProvider>();
    _scrollController.addListener(_onScroll);
    if (widget.room.isDm) {
      ScreenPrivacyService.setSecureScreen(true);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      _chatProvider.startPollingRoom(widget.room.id);
      _chatProvider.markRoomRead(widget.room.id);
      final token = await _chatProvider.getAccessToken();
      if (mounted) {
        setState(() => _accessToken = token);
      }
    });
  }

  @override
  void didUpdateWidget(covariant ChatRoomView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room.id != widget.room.id) {
      _lastTailMessageId = null;
      _replyingTo = null;
      _isSearching = false;
      _searchResults = null;
      _chatProvider.startPollingRoom(widget.room.id);
    }
  }

  @override
  void dispose() {
    if (widget.room.isDm) {
      ScreenPrivacyService.setSecureScreen(false);
    }
    _chatProvider.stopPolling();
    _scrollController.removeListener(_onScroll);
    _msgController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final farFromBottom = (pos.maxScrollExtent - pos.pixels) > 250;
    if (farFromBottom != _showScrollToBottom) {
      setState(() => _showScrollToBottom = farFromBottom);
    }
    if (pos.pixels <= 80 &&
        _chatProvider.hasMoreOlder(widget.room.id) &&
        !_chatProvider.isLoadingRoom(widget.room.id)) {
      _chatProvider.loadMessages(widget.room.id, loadOlder: true);
    }
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _sendText() async {
    final text = _msgController.text.trim();
    if (text.isEmpty) return;
    final reply = _replyingTo;
    _msgController.clear();
    setState(() => _replyingTo = null);
    final sendFuture = _chatProvider.sendTextMessage(
      widget.room.id,
      text,
      replyTo: reply,
    );
    _scrollToBottom();
    final err = await sendFuture;
    if (!mounted) return;
    if (err != null) {
      ThePamsToast.error(context, err);
    }
  }

  Future<void> _pickAndSendImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 72,
      maxWidth: 1280,
      maxHeight: 720,
    );
    if (picked == null || !mounted) return;

    final caption = _msgController.text.trim();
    _msgController.clear();
    final err = await _chatProvider.sendImageMessage(
      widget.room.id,
      filePath: picked.path,
      caption: caption,
    );
    if (!mounted) return;
    if (err != null) {
      ThePamsToast.error(context, err);
    } else {
      _scrollToBottom();
    }
  }

  Future<void> _runSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) {
      setState(() => _searchResults = null);
      return;
    }
    try {
      final res = await _chatProvider.searchMessages(widget.room.id, q);
      if (mounted) {
        setState(() => _searchResults = res);
      }
    } catch (_) {}
  }

  Future<void> _openSendApiKeySheet() async {
    final colors = context.appColors;
    AiProviderType selectedProvider = AiProviderType.gemini;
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
                    'Kirim API Key ke Pengguna',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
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
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(p.name.toUpperCase()),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setSheetState(() => selectedProvider = v);
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: keyController,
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
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteController,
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
                    onPressed: () async {
                      final key = keyController.text.trim();
                      if (key.isEmpty) {
                        ThePamsToast.error(ctx, 'API Key wajib diisi.');
                        return;
                      }
                      final err = await _chatProvider.sendApiKeyGrant(
                        widget.room.id,
                        provider: selectedProvider,
                        apiKey: key,
                        note: noteController.text.trim(),
                      );
                      if (!ctx.mounted) return;
                      if (err != null) {
                        ThePamsToast.error(ctx, err);
                      } else {
                        Navigator.of(ctx).pop(true);
                      }
                    },
                    icon: const Icon(Icons.vpn_key_rounded),
                    label: const Text('Kirim Sekarang'),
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
    if (sent == true && mounted) {
      _scrollToBottom();
    }
  }

  Future<void> _showMuteDialog(ChatMessageModel msg) async {
    final choice = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Moderasi ${msg.senderName}'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(10),
            child: const Text('Mute 10 Menit'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(60),
            child: const Text('Mute 1 Jam'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(1440),
            child: const Text('Mute 24 Jam'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(-1),
            child: const Text('Mute Permanen'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(0),
            child: const Text('Buka Mute (Unmute)'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final err = await _chatProvider.muteUser(
      msg.senderId,
      durationMinutes: choice,
    );
    if (!mounted) return;
    if (err != null) {
      ThePamsToast.error(context, err);
    } else {
      ThePamsToast.success(
        context,
        choice == 0
            ? '${msg.senderName} berhasil di-unmute.'
            : '${msg.senderName} berhasil di-mute.',
      );
    }
  }

  Future<void> _showSafetyNumberDialog() async {
    final peerPub = widget.room.peerPublicKey;
    if (peerPub == null || peerPub.isEmpty) return;
    final safety = await _chatProvider.computeSafetyNumber(peerPub);
    if (!mounted) return;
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

  Future<void> _showEditDialog(ChatMessageModel msg) async {
    final ctrl = TextEditingController(text: msg.content);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Pesan'),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          autofocus: true,
        ),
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
    ctrl.dispose();
    if (updated == null || updated.isEmpty || updated == msg.content || !mounted) {
      return;
    }
    final err = await _chatProvider.editMessage(widget.room.id, msg.id, updated);
    if (!mounted) return;
    if (err != null) {
      ThePamsToast.error(context, err);
    }
  }

  Future<void> _showMessageActions(
    ChatMessageModel msg, {
    required bool isMine,
    required bool isAdmin,
  }) async {
    final colors = context.appColors;
    final canDelete = isMine || isAdmin;
    final canEdit = isMine &&
        msg.id > 0 &&
        !msg.isApiKeyGrant &&
        !msg.isImageMessage &&
        DateTime.now().difference(msg.createdAt).inMinutes < 15;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (msg.id > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final emoji in const ['👍', '❤️', '😂', '🔥', '🙏'])
                      InkWell(
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _chatProvider.toggleReaction(
                            widget.room.id,
                            msg.id,
                            emoji,
                          );
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 22),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (msg.id > 0)
              ListTile(
                leading: Icon(Icons.reply_rounded, color: colors.accent),
                title: const Text('Balas Pesan'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  setState(() => _replyingTo = msg);
                },
              ),
            if (canEdit)
              ListTile(
                leading: Icon(Icons.edit_rounded, color: colors.accent),
                title: const Text('Edit Pesan'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _showEditDialog(msg);
                },
              ),
            if (isAdmin && msg.id > 0)
              ListTile(
                leading: Icon(Icons.push_pin_outlined, color: colors.accent),
                title: const Text('Sematkan Pesan'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _chatProvider.pinMessage(widget.room.id, msg.id);
                },
              ),
            if (!msg.isApiKeyGrant)
              ListTile(
                leading: Icon(Icons.copy_rounded, color: colors.accent),
                title: const Text('Salin Pesan'),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: msg.content));
                  if (!ctx.mounted) return;
                  Navigator.of(ctx).pop();
                  if (mounted) {
                    ThePamsToast.success(context, 'Pesan disalin.');
                  }
                },
              ),
            if (isAdmin && !isMine) ...[
              ListTile(
                leading: Icon(Icons.volume_off_rounded, color: colors.textMuted),
                title: const Text('Mute / Unmute Pengguna'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _showMuteDialog(msg);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.cleaning_services_rounded,
                  color: AppTheme.dangerRed,
                ),
                title: const Text(
                  'Hapus Semua Pesan User Ini',
                  style: TextStyle(color: AppTheme.dangerRed),
                ),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final err = await _chatProvider.purgeUserMessages(
                    widget.room.id,
                    msg.senderId,
                  );
                  if (!mounted) return;
                  if (err != null) {
                    ThePamsToast.error(context, err);
                  } else {
                    ThePamsToast.success(context, 'Semua pesan user dihapus.');
                  }
                },
              ),
            ],
            if (canDelete)
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppTheme.dangerRed,
                ),
                title: const Text(
                  'Hapus Pesan',
                  style: TextStyle(color: AppTheme.dangerRed),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _confirmDelete(msg);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(ChatMessageModel msg) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pesan?'),
        content: const Text('Pesan ini akan dihapus untuk semua peserta.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final err = await _chatProvider.deleteMessage(widget.room.id, msg.id);
    if (!mounted) return;
    if (err != null) {
      ThePamsToast.error(context, err);
    }
  }

  String _dateLabel(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(msgDay).inDays;
    if (diff == 0) return 'Hari ini';
    if (diff == 1) return 'Kemarin';
    return DateFormat('dd MMM yyyy', 'id_ID').format(dt);
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final provider = context.watch<ChatProvider>();
    final session = provider.session;
    final messages = _searchResults ?? provider.messagesFor(widget.room.id);
    final isLoading = provider.isLoadingRoom(widget.room.id);
    final showLoadOlder = _searchResults == null &&
        messages.length >= 30 &&
        provider.hasMoreOlder(widget.room.id);

    final tailId = messages.isNotEmpty ? messages.last.id : null;
    if (_searchResults == null &&
        tailId != null &&
        tailId != _lastTailMessageId) {
      _lastTailMessageId = tailId;
      final isOwnTail =
          session != null && messages.last.senderId == session.userId;
      if (!_showScrollToBottom || isOwnTail) {
        _scrollToBottom();
      }
    }

    return Column(
      children: [
        if (_isSearching)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            color: colors.surface,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    autofocus: true,
                    onSubmitted: _runSearch,
                    decoration: InputDecoration(
                      hintText: 'Cari pesan...',
                      isDense: true,
                      filled: true,
                      fillColor: colors.surfaceAlt,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => _runSearch(_searchController.text),
                  icon: Icon(Icons.search_rounded, color: colors.accent),
                ),
                IconButton(
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _isSearching = false;
                      _searchResults = null;
                    });
                  },
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                if (widget.room.isDm &&
                    widget.room.peerPublicKey != null &&
                    widget.room.peerPublicKey!.isNotEmpty)
                  InkWell(
                    onTap: _showSafetyNumberDialog,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.successMuted,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.lock_rounded,
                            size: 13,
                            color: colors.textPrimary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'E2EE Anti-Sadap',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const Spacer(),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => setState(() => _isSearching = true),
                  icon: Icon(
                    Icons.search_rounded,
                    size: 16,
                    color: colors.textMuted,
                  ),
                  label: Text(
                    'Cari',
                    style: TextStyle(fontSize: 12, color: colors.textMuted),
                  ),
                ),
              ],
            ),
          ),
        if (widget.room.pinnedMessageContent != null &&
            widget.room.pinnedMessageContent!.trim().isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Row(
              children: [
                Icon(Icons.push_pin_rounded, size: 15, color: colors.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.room.pinnedMessageContent!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (provider.isOffline)
          Container(
            width: double.infinity,
            color: colors.warningMuted,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                Icon(Icons.wifi_off_rounded, size: 15, color: colors.textPrimary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Koneksi terputus. Mencoba menyambung ulang...',
                    style: TextStyle(fontSize: 12, color: colors.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: Stack(
            children: [
              isLoading && messages.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: colors.accent),
                          const SizedBox(height: 10),
                          Text(
                            'Memuat percakapan...',
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    )
                  : messages.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 44,
                                  color: colors.textMuted,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _searchResults != null
                                      ? 'Tidak ada pesan yang cocok.'
                                      : (widget.room.isGroup
                                          ? 'Belum ada pesan di Grup Komunitas. Mulai obrolan!'
                                          : 'Belum ada pesan. Tulis pesan ke Admin untuk minta API Key atau bantuan.'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: colors.textMuted,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          cacheExtent: 600,
                          addAutomaticKeepAlives: false,
                          physics: const BouncingScrollPhysics(
                            parent: AlwaysScrollableScrollPhysics(),
                          ),
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                          itemCount: messages.length + (showLoadOlder ? 1 : 0),
                          itemBuilder: (ctx, rawIdx) {
                            if (showLoadOlder && rawIdx == 0) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Center(
                                  child: TextButton.icon(
                                    onPressed: isLoading
                                        ? null
                                        : () => provider.loadMessages(
                                              widget.room.id,
                                              loadOlder: true,
                                            ),
                                    icon: const Icon(
                                      Icons.history_rounded,
                                      size: 16,
                                    ),
                                    label: Text(
                                      isLoading
                                          ? 'Memuat...'
                                          : 'Muat pesan sebelumnya',
                                    ),
                                  ),
                                ),
                              );
                            }

                            final idx = showLoadOlder ? rawIdx - 1 : rawIdx;
                            final msg = messages[idx];
                            final showDate = idx == 0 ||
                                !_isSameDay(
                                  messages[idx - 1].createdAt,
                                  msg.createdAt,
                                );
                            final isMine =
                                session != null && msg.senderId == session.userId;

                            return RepaintBoundary(
                              key: ValueKey(msg.id),
                              child: Column(
                                children: [
                                if (showDate)
                                  Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.surfaceAlt,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border:
                                            Border.all(color: colors.border),
                                      ),
                                      child: Text(
                                        _dateLabel(msg.createdAt),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: colors.textMuted,
                                        ),
                                      ),
                                    ),
                                  ),
                                _ChatBubble(
                                  message: msg,
                                  isMine: isMine,
                                  imageUrl: msg.isImageMessage
                                      ? provider.mediaUrl(
                                          msg.imagePayload!.filename,
                                          widget.room.id,
                                        )
                                      : null,
                                  authToken: _accessToken,
                                  onLongPress: () => _showMessageActions(
                                    msg,
                                    isMine: isMine,
                                    isAdmin: session?.isAdmin ?? false,
                                  ),
                                  onRetry: msg.sendStatus == ChatSendStatus.failed
                                      ? () => provider.retryMessage(
                                            widget.room.id,
                                            msg,
                                          )
                                      : null,
                                  onApplyApiKey: msg.isApiKeyGrant
                                      ? () async {
                                          final storage =
                                              context.read<StorageService>();
                                          final ok =
                                              await provider.applyApiKeyGrant(
                                            msg.apiKeyGrant!,
                                            storage,
                                          );
                                          if (!context.mounted) return;
                                          if (ok) {
                                            ThePamsToast.success(
                                              context,
                                              'API Key ${msg.apiKeyGrant!.providerId.toUpperCase()} berhasil dipasang!',
                                            );
                                          } else {
                                            ThePamsToast.error(
                                              context,
                                              'Provider API Key tidak dikenali.',
                                            );
                                          }
                                        }
                                      : null,
                                ),
                              ],
                              ),
                            );
                          },
                        ),
              if (_showScrollToBottom)
                Positioned(
                  right: 14,
                  bottom: 14,
                  child: IconButton.filled(
                    onPressed: _scrollToBottom,
                    style: IconButton.styleFrom(
                      backgroundColor: colors.accent,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                ),
            ],
          ),
        ),
        if (_replyingTo != null)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 32,
                  color: colors.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Membalas ${_replyingTo!.senderName}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: colors.accent,
                        ),
                      ),
                      Text(
                        _replyingTo!.content,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() => _replyingTo = null),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
          ),
        Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 10, 10),
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border(top: BorderSide(color: colors.border)),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Kirim Gambar',
                onPressed: provider.isSending ? null : _pickAndSendImage,
                icon: Icon(Icons.image_outlined, color: colors.textMuted),
              ),
              if ((session?.isAdmin ?? false) && widget.room.isDm)
                IconButton(
                  tooltip: 'Kirim API Key',
                  onPressed: _openSendApiKeySheet,
                  icon: Icon(Icons.vpn_key_rounded, color: colors.accent),
                ),
              Expanded(
                child: TextField(
                  controller: _msgController,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendText(),
                  decoration: InputDecoration(
                    hintText: 'Tulis pesan...',
                    filled: true,
                    fillColor: colors.surfaceAlt,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: provider.isSending ? null : _sendText,
                style: IconButton.styleFrom(
                  backgroundColor: colors.accent,
                  foregroundColor: Colors.white,
                ),
                icon: provider.isSending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMine;
  final String? imageUrl;
  final String? authToken;
  final VoidCallback? onLongPress;
  final VoidCallback? onRetry;
  final VoidCallback? onApplyApiKey;

  const _ChatBubble({
    required this.message,
    required this.isMine,
    this.imageUrl,
    this.authToken,
    this.onLongPress,
    this.onRetry,
    this.onApplyApiKey,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final baseBubbleBg = isMine ? colors.accentMuted : colors.surface;
    final bubbleBg = message.isDeleted
        ? Color.lerp(baseBubbleBg, AppTheme.dangerRed, 0.10)!
        : baseBubbleBg;
    final dt = message.createdAt;
    final timeStr =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bubbleBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: message.isDeleted
                  ? AppTheme.dangerRed
                  : (isMine ? colors.accent : colors.border),
              width: message.isDeleted ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message.isDeleted)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Color.lerp(colors.surface, AppTheme.dangerRed, 0.14)!,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.block_rounded,
                        size: 12,
                        color: AppTheme.dangerRed,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Pesan dihapus (Anti-Delete)',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.dangerRed,
                        ),
                      ),
                    ],
                  ),
                ),
              if (!isMine)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          message.senderName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      if (message.isAdminSender) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color:
                                Color.lerp(colors.surface, Colors.teal, 0.16)!,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: const Text(
                            'Admin',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.teal,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              if (message.replyToId != null &&
                  message.replyToContent != null) ...[
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.surfaceAlt,
                    borderRadius: BorderRadius.circular(10),
                    border: Border(
                      left: BorderSide(color: colors.accent, width: 3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message.replyToSenderName ?? 'Pengguna',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: colors.accent,
                        ),
                      ),
                      Text(
                        message.replyToContent!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (message.isApiKeyGrant && message.apiKeyGrant != null)
                _ApiKeyGrantCard(
                  grant: message.apiKeyGrant!,
                  onApply: onApplyApiKey,
                )
              else if (message.isImageMessage && imageUrl != null)
                _ChatImageBubble(
                  imageUrl: imageUrl!,
                  authToken: authToken,
                  caption: message.content,
                )
              else
                _ExpandableMessageText(text: message.content),
              const SizedBox(height: 4),
              if (message.reactions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Wrap(
                    spacing: 4,
                    children: message.reactions.entries
                        .map(
                          (e) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceAlt,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: colors.border),
                            ),
                            child: Text(
                              '${e.key} ${e.value}',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (message.isDeleted) ...[
                    const Icon(
                      Icons.block_rounded,
                      size: 11,
                      color: AppTheme.dangerRed,
                    ),
                    const SizedBox(width: 3),
                    const Text(
                      'dihapus • ',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.dangerRed,
                      ),
                    ),
                  ],
                  if (message.editedAt != null) ...[
                    Text(
                      'diedit • ',
                      style: TextStyle(fontSize: 10, color: colors.textMuted),
                    ),
                  ],
                  Text(
                    timeStr,
                    style: TextStyle(fontSize: 10, color: colors.textMuted),
                  ),
                  if (isMine) ...[
                    const SizedBox(width: 4),
                    if (message.sendStatus == ChatSendStatus.sending)
                      Icon(
                        Icons.schedule_rounded,
                        size: 13,
                        color: colors.textMuted,
                      )
                    else if (message.sendStatus == ChatSendStatus.failed)
                      GestureDetector(
                        onTap: onRetry,
                        child: const Icon(
                          Icons.error_outline_rounded,
                          size: 14,
                          color: AppTheme.dangerRed,
                        ),
                      )
                    else
                      Icon(
                        message.readAt != null
                            ? Icons.done_all_rounded
                            : Icons.done_rounded,
                        size: 14,
                        color: colors.accent,
                      ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExpandableMessageText extends StatefulWidget {
  final String text;
  static const int collapseThreshold = 350;

  const _ExpandableMessageText({required this.text});

  @override
  State<_ExpandableMessageText> createState() => _ExpandableMessageTextState();
}

class _ExpandableMessageTextState extends State<_ExpandableMessageText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isLong = widget.text.length > _ExpandableMessageText.collapseThreshold;
    final displayed = (!isLong || _expanded)
        ? widget.text
        : '${widget.text.substring(0, 320)}...';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          displayed,
          style: TextStyle(
            fontSize: 13.5,
            color: colors.textPrimary,
            height: 1.4,
          ),
        ),
        if (isLong) ...[
          const SizedBox(height: 4),
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Text(
              _expanded ? 'Ringkas' : 'Baca selengkapnya',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colors.accent,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ChatImageBubble extends StatelessWidget {
  final String imageUrl;
  final String? authToken;
  final String caption;

  const _ChatImageBubble({
    required this.imageUrl,
    required this.authToken,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final headers = authToken != null && authToken!.isNotEmpty
        ? {'Authorization': 'Bearer $authToken'}
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () {
            showDialog<void>(
              context: context,
              builder: (ctx) => Dialog(
                backgroundColor: colors.canvas,
                insetPadding: const EdgeInsets.all(12),
                child: Stack(
                  children: [
                    InteractiveViewer(
                      child: Image.network(
                        imageUrl,
                        headers: headers,
                        fit: BoxFit.contain,
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: IconButton.filled(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              imageUrl,
              headers: headers,
              width: 220,
              cacheWidth: 520,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: 220,
                height: 120,
                color: colors.surfaceAlt,
                alignment: Alignment.center,
                child: Icon(
                  Icons.broken_image_outlined,
                  color: colors.textMuted,
                ),
              ),
            ),
          ),
        ),
        if (caption.trim().isNotEmpty && caption.trim() != 'Mengirim gambar')
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _ExpandableMessageText(text: caption),
          ),
      ],
    );
  }
}

class _ApiKeyGrantCard extends StatelessWidget {
  final ApiKeyGrantPayload grant;
  final VoidCallback? onApply;

  const _ApiKeyGrantCard({required this.grant, this.onApply});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.accent),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.vpn_key_rounded, size: 16, color: colors.accent),
              const SizedBox(width: 6),
              Text(
                'API Key ${grant.providerId.toUpperCase()}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            grant.maskedKey,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.textMuted,
            ),
          ),
          if (grant.note != null && grant.note!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              grant.note!,
              style: TextStyle(fontSize: 11.5, color: colors.textPrimary),
            ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onApply,
              style: FilledButton.styleFrom(
                backgroundColor: colors.accent,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.download_done_rounded, size: 16),
              label: const Text('Pasang API Key'),
            ),
          ),
        ],
      ),
    );
  }
}
