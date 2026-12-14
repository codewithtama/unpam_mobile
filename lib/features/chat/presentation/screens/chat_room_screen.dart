import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';

import '../../../../core/services/screen_privacy_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/chat_models.dart';
import '../providers/chat_provider.dart';
import '../widgets/chat_api_key_sheet.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/chat_mention_panel.dart';
import '../widgets/chat_readers_sheet.dart';
import '../widgets/chat_room_sheets.dart';
import '../widgets/mention_text_controller.dart';

class ChatRoomScreen extends StatelessWidget {
  final ChatRoomModel room;

  const ChatRoomScreen({super.key, required this.room});

  @override
  Widget build(BuildContext context) {
    return LiquidGlassScaffold(
      body: Column(
        children: [
          CampusCurvedHeader(
            title: room.ownerName ?? room.title,
            subtitle: (room.ownerNim != null && room.ownerNim!.isNotEmpty)
                ? 'NIM ${room.ownerNim}'
                : null,
            showBackButton: true,
          ),
          Expanded(
            child: AdaptiveContentFrame(
              child: ChatRoomView(room: room),
            ),
          ),
        ],
      ),
    );
  }
}

class ChatRoomView extends StatefulWidget {
  final ChatRoomModel room;
  final bool embeddedInBottomNav;

  const ChatRoomView({
    super.key,
    required this.room,
    this.embeddedInBottomNav = false,
  });

  @override
  State<ChatRoomView> createState() => _ChatRoomViewState();
}

class _ChatRoomViewState extends State<ChatRoomView>
    with WidgetsBindingObserver {
  final MentionTextEditingController _msgController =
      MentionTextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final ChatProvider _chatProvider;
  int? _lastTailMessageId;
  String? _accessToken;
  ChatMessageModel? _replyingTo;
  bool _showScrollToBottom = false;
  bool _isSearching = false;
  List<ChatMessageModel>? _searchResults;
  final Map<int, GlobalKey> _messageKeys = {};
  int? _highlightedMessageId;
  Timer? _highlightTimer;
  Timer? _slowModeTicker;
  Timer? _mentionDebounce;
  DateTime? _lastTypingSentAt;
  String? _mentionQuery;
  List<ChatMentionCandidate> _remoteMentionables = const [];

  @override
  void initState() {
    super.initState();
    _chatProvider = context.read<ChatProvider>();
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_onScroll);
    _msgController.addListener(_onComposerChanged);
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
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _chatProvider.reconnectRealtime();
      unawaited(_chatProvider.pollNow(widget.room.id));
      unawaited(_chatProvider.refreshRooms());
      if (!_chatProvider.isPollingActiveRoom) {
        _chatProvider.startPollingRoom(widget.room.id);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.room.isDm) {
      ScreenPrivacyService.setSecureScreen(false);
    }
    _chatProvider.stopPolling(forRoomId: widget.room.id);
    _highlightTimer?.cancel();
    _slowModeTicker?.cancel();
    _mentionDebounce?.cancel();
    _msgController.removeListener(_onComposerChanged);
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

  void _onComposerChanged() {
    final text = _msgController.text;
    if (text.trim().isNotEmpty) {
      final now = DateTime.now();
      if (_lastTypingSentAt == null ||
          now.difference(_lastTypingSentAt!).inSeconds >= 3) {
        _lastTypingSentAt = now;
        unawaited(_chatProvider.notifyTyping(widget.room.id));
      }
    }

    if (!widget.room.isGroup) {
      if (_mentionQuery != null) {
        setState(() => _mentionQuery = null);
      }
      return;
    }

    final sel = _msgController.selection;
    final offset = sel.isValid ? sel.baseOffset : text.length;
    final nextQuery = MentionTextEditingController.extractMentionQuery(
      text,
      offset,
    );
    if (nextQuery != _mentionQuery) {
      setState(() => _mentionQuery = nextQuery);
      _mentionDebounce?.cancel();
      if (nextQuery != null) {
        _mentionDebounce = Timer(const Duration(milliseconds: 250), () async {
          final remote = await _chatProvider.searchMentionables(
            widget.room.id,
            query: nextQuery,
          );
          if (!mounted || _mentionQuery == null) return;
          setState(() => _remoteMentionables = remote);
        });
      } else if (_remoteMentionables.isNotEmpty) {
        setState(() => _remoteMentionables = const []);
      }
    }
  }

  void _insertMentionCandidate(ChatMentionCandidate candidate) {
    _msgController.insertMention(candidate);
    _mentionDebounce?.cancel();
    setState(() {
      _mentionQuery = null;
      _remoteMentionables = const [];
    });
  }

  void _jumpToMessage(int targetId) {
    final key = _messageKeys[targetId];
    final ctx = key?.currentContext;
    if (ctx == null) {
      ThePamsToast.info(
        context,
        'Pesan asli belum dimuat (gulir ke atas untuk memuat riwayat).',
      );
      return;
    }
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
      alignment: 0.35,
    );
    _highlightTimer?.cancel();
    setState(() => _highlightedMessageId = targetId);
    _highlightTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() => _highlightedMessageId = null);
      }
    });
  }

  void _startSlowModeTickerIfNeeded() {
    if (_chatProvider.slowModeRemainingSeconds(widget.room.id) <= 0) return;
    _slowModeTicker?.cancel();
    _slowModeTicker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_chatProvider.slowModeRemainingSeconds(widget.room.id) <= 0) {
        t.cancel();
      }
      setState(() {});
    });
  }

  Future<void> _sendText() async {
    final text = _msgController.text.trim();
    if (text.isEmpty) return;
    final reply = _replyingTo;
    final mentions = _msgController.activeMentions;
    _msgController.clear();
    _msgController.clearMentions();
    setState(() {
      _replyingTo = null;
      _mentionQuery = null;
      _remoteMentionables = const [];
    });
    final sendFuture = _chatProvider.sendTextMessage(
      widget.room.id,
      text,
      replyTo: reply,
      mentions: mentions,
    );
    _scrollToBottom();
    final err = await sendFuture;
    if (!mounted) return;
    if (err != null) {
      ThePamsToast.error(context, err);
    } else {
      _startSlowModeTickerIfNeeded();
    }
  }

  Future<void> _showAttachmentPickerSheet() async {
    final colors = context.appColors;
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
            ListTile(
              leading: Icon(Icons.camera_alt_rounded, color: colors.accent),
              title: Text(
                'Ambil Foto (Kamera)',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                unawaited(_pickAndSendImage(ImageSource.camera));
              },
            ),
            ListTile(
              leading: Icon(Icons.photo_library_rounded, color: colors.accent),
              title: Text(
                'Pilih dari Galeri',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                unawaited(_pickAndSendImage(ImageSource.gallery));
              },
            ),
            ListTile(
              leading: Icon(Icons.description_rounded, color: colors.accent),
              title: Text(
                'Kirim Dokumen',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              subtitle: Text(
                'PDF, Word, Excel, PPT, TXT, ZIP (maks. 10 MB)',
                style: TextStyle(fontSize: 11.5, color: colors.textMuted),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                unawaited(_pickAndSendDocument());
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    XFile? picked;
    try {
      final picker = ImagePicker();
      picked = await picker.pickImage(
        source: source,
        imageQuality: 72,
        maxWidth: 1280,
        maxHeight: 720,
      );
    } on PlatformException catch (e) {
      if (!mounted) return;
      ThePamsToast.error(
        context,
        e.message ?? 'Tidak dapat mengakses kamera/galeri. Periksa izin aplikasi.',
      );
      return;
    }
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

  Future<void> _pickAndSendDocument() async {
    List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const [
          'pdf',
          'doc',
          'docx',
          'xls',
          'xlsx',
          'ppt',
          'pptx',
          'txt',
          'zip',
        ],
      );
    } on PlatformException catch (e) {
      if (!mounted) return;
      ThePamsToast.error(
        context,
        e.message ?? 'Tidak dapat membuka pemilih dokumen.',
      );
      return;
    }
    if (files.isEmpty || !mounted) return;
    final picked = files.first;
    final filePath = picked.path;
    if (filePath == null || filePath.isEmpty) return;

    final fileSize = await File(filePath).length();
    if (!mounted) return;
    if (fileSize > 10 * 1024 * 1024) {
      ThePamsToast.error(context, 'Ukuran dokumen maksimal 10 MB.');
      return;
    }

    final caption = _msgController.text.trim();
    _msgController.clear();
    final err = await _chatProvider.sendDocumentMessage(
      widget.room.id,
      filePath: filePath,
      originalName: picked.name,
      caption: caption,
    );
    if (!mounted) return;
    if (err != null) {
      ThePamsToast.error(context, err);
    } else {
      _scrollToBottom();
    }
  }

  Future<void> _openDocument(ChatMessageModel msg) async {
    final doc = msg.documentPayload;
    if (doc == null) return;
    ThePamsToast.info(
      context,
      'Mengunduh ${doc.originalName}...',
      duration: const Duration(seconds: 2),
    );
    try {
      final localPath =
          await _chatProvider.downloadDocumentToCache(widget.room.id, doc);
      if (!mounted) return;
      final res = await OpenFilex.open(localPath);
      if (!mounted) return;
      if (res.type != ResultType.done) {
        ThePamsToast.error(
          context,
          res.message.isNotEmpty
              ? res.message
              : 'Tidak ada aplikasi untuk membuka file ${doc.extensionLabel}.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal mengunduh dokumen: $e');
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
    final sent = await showSendApiKeySheet(
      context,
      roomId: widget.room.id,
      chatProvider: _chatProvider,
    );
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
    await showSafetyNumberDialog(
      context,
      peerPublicKey: peerPub,
      chatProvider: _chatProvider,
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
    } else {
      _startSlowModeTickerIfNeeded();
    }
  }

  void _showMessageReadersSheet(ChatMessageModel msg) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.appColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => MessageReadersSheet(message: msg),
    );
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
                    for (final emoji in const ['\u{1F44D}', '\u{2764}\u{FE0F}', '\u{1F602}', '\u{1F525}', '\u{1F64F}'])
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
            if (widget.room.isGroup && msg.id > 0 && !msg.isDeleted)
              ListTile(
                leading: Icon(Icons.done_all_rounded, color: colors.accent),
                title: const Text('Info Pesan (Dibaca oleh)'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _showMessageReadersSheet(msg);
                },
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
                title: Text(
                  isAdmin ? 'Hapus Pesan untuk Semua' : 'Hapus Pesan',
                  style: const TextStyle(color: AppTheme.dangerRed),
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
    final isAdmin = _chatProvider.session?.isAdmin ?? false;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pesan?'),
        content: Text(
          isAdmin
              ? 'Pesan ini akan dihapus permanen untuk seluruh pengguna.'
              : 'Pesan ini akan dihapus untuk semua peserta.',
        ),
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
    } else {
      _startSlowModeTickerIfNeeded();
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

  Future<void> _openGroupSettingsSheet(ChatRoomModel room) =>
      showGroupSettingsSheet(
        context,
        room: room,
        chatProvider: _chatProvider,
      );

  Future<void> _openCreatePollDialog() async {
    final sent = await showCreatePollDialog(
      context,
      roomId: widget.room.id,
      chatProvider: _chatProvider,
    );
    if (sent == true && mounted) {
      _startSlowModeTickerIfNeeded();
      _scrollToBottom();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    _msgController.mentionColor = colors.accent;
    final provider = context.watch<ChatProvider>();
    final activeRoom = provider.rooms
            .where((r) => r.id == widget.room.id)
            .firstOrNull ??
        widget.room;
    if (provider.activeRoomId != widget.room.id ||
        !provider.isPollingActiveRoom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _chatProvider.startPollingRoom(widget.room.id);
        }
      });
    }
    final session = provider.session;
    final isAdmin = session?.isAdmin ?? false;
    final announcementsLocked = activeRoom.announcementsOnly && !isAdmin;
    final slowRemaining = provider.slowModeRemainingSeconds(widget.room.id);
    final typingUsers = provider.typingUsersFor(widget.room.id);
    final messages = _searchResults ?? provider.messagesFor(widget.room.id);
    final mentionCandidates = (_mentionQuery == null || !activeRoom.isGroup)
        ? const <ChatMentionCandidate>[]
        : buildMentionCandidates(
            query: _mentionQuery!,
            isAdmin: isAdmin,
            currentUserId: session?.userId,
            messages: messages,
            remote: _remoteMentionables,
          );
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
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 10, 4),
            child: Row(
              children: [
                if (widget.room.isDm)
                  InkWell(
                    onTap: (widget.room.peerPublicKey != null &&
                            widget.room.peerPublicKey!.isNotEmpty)
                        ? _showSafetyNumberDialog
                        : null,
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
                          const Icon(
                            Icons.lock_rounded,
                            size: 13,
                            color: AppTheme.successGreen,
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
                if (activeRoom.isGroup && !announcementsLocked)
                  InkWell(
                    onTap: _openCreatePollDialog,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.poll_outlined,
                            size: 15,
                            color: colors.accent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Poll',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: colors.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (activeRoom.isGroup && isAdmin)
                  IconButton(
                    tooltip: 'Pengaturan Grup',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _openGroupSettingsSheet(activeRoom),
                    icon: Icon(
                      Icons.tune_rounded,
                      size: 18,
                      color: colors.textMuted,
                    ),
                  ),
                InkWell(
                  onTap: () => setState(() => _isSearching = true),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.search_rounded,
                          size: 15,
                          color: colors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Cari',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (activeRoom.isGroup &&
            (activeRoom.announcementsOnly || activeRoom.slowModeSeconds > 0))
          Builder(
            builder: (ctx) {
              final warnTone = PastelCardTone.of(ctx, 3);
              return Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: warnTone.background,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(Icons.lock_rounded, size: 14, color: warnTone.accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        [
                          if (activeRoom.announcementsOnly)
                            'Mode Pengumuman (hanya Admin)',
                          if (activeRoom.slowModeSeconds > 0)
                            'Slow Mode ${activeRoom.slowModeSeconds}d',
                        ].join(' • '),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        if (activeRoom.pinnedMessageContent != null &&
            activeRoom.pinnedMessageContent!.trim().isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 18,
                  decoration: BoxDecoration(
                    color: colors.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.push_pin_rounded, size: 15, color: colors.accent),
                const SizedBox(width: 6),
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
                  ? const ShimmerSkeletonList(
                      message: 'Memuat percakapan...',
                      itemCount: 5,
                      showHeaderCard: false,
                    )
                  : messages.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    color: colors.accentMuted,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    size: 28,
                                    color: colors.accent,
                                  ),
                                ),
                                const SizedBox(height: 12),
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
                            final itemKey = _messageKeys.putIfAbsent(
                              msg.id,
                              () => GlobalKey(),
                            );
                            final isHighlighted = _highlightedMessageId == msg.id;

                            return RepaintBoundary(
                              key: ValueKey(msg.id),
                              child: Container(
                                key: itemKey,
                                color: isHighlighted
                                    ? colors.accentMuted
                                    : null,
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
                                        ),
                                        child: Text(
                                          _dateLabel(msg.createdAt),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: colors.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),
                                  SwipeToReplyWrapper(
                                    enabled: !msg.isDeleted && !announcementsLocked,
                                    onReply: () => setState(() => _replyingTo = msg),
                                    child: ChatBubble(
                                      message: msg,
                                      isMine: isMine,
                                      isGroupRoom: activeRoom.isGroup,
                                      groupPos: computeBubbleGroupPos(messages, idx),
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
                                      onTapReply: msg.replyToId != null
                                          ? () => _jumpToMessage(msg.replyToId!)
                                          : null,
                                      onOpenDocument: msg.isDocumentMessage
                                          ? () => _openDocument(msg)
                                          : null,
                                      onVotePoll: msg.isPollMessage
                                          ? (optIdx) async {
                                              final err = await provider.votePoll(
                                                widget.room.id,
                                                msg.id,
                                                optIdx,
                                              );
                                              if (err != null && context.mounted) {
                                                ThePamsToast.error(context, err);
                                              }
                                            }
                                          : null,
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
                                  ),
                                ],
                                ),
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
        if (typingUsers.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: Text(
              typingUsers.length == 1
                  ? '${typingUsers.first} sedang mengetik...'
                  : '${typingUsers.first} dan ${typingUsers.length - 1} lainnya sedang mengetik...',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontStyle: FontStyle.italic,
                color: colors.textMuted,
              ),
            ),
          ),
        if (mentionCandidates.isNotEmpty && !announcementsLocked)
          MentionSuggestionPanel(
            candidates: mentionCandidates,
            query: _mentionQuery ?? '',
            onSelect: _insertMentionCandidate,
          ),
        if (announcementsLocked)
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              14,
              14,
              14,
              widget.embeddedInBottomNav ? 24 : 14,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock_rounded, size: 16, color: colors.textMuted),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Mode Pengumuman aktif — hanya Admin yang dapat mengirim pesan.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: colors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          if (provider.isSending && provider.uploadProgress != null)
            LinearProgressIndicator(
              value: provider.uploadProgress,
              minHeight: 2.5,
              color: colors.accent,
              backgroundColor: colors.surfaceAlt,
            ),
          Container(
            padding: EdgeInsets.fromLTRB(
              6,
              8,
              10,
              widget.embeddedInBottomNav ? 22 : 10,
            ),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Lampiran (Kamera, Galeri, Dokumen)',
                  onPressed: (provider.isSending || slowRemaining > 0)
                      ? null
                      : _showAttachmentPickerSheet,
                  icon: Icon(
                    Icons.add_circle_outline_rounded,
                    color: colors.accent,
                    size: 24,
                  ),
                ),
                if ((session?.isAdmin ?? false) && widget.room.isDm)
                  IconButton(
                    tooltip: 'Kirim API Key',
                    onPressed: _openSendApiKeySheet,
                    icon: Icon(
                      Icons.vpn_key_rounded,
                      color: colors.accent,
                      size: 20,
                    ),
                  ),
                Expanded(
                  child: TextField(
                    controller: _msgController,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => slowRemaining > 0 ? null : _sendText(),
                    decoration: InputDecoration(
                      hintText: slowRemaining > 0
                          ? 'Slow Mode: tunggu ${slowRemaining}d...'
                          : 'Tulis pesan...',
                      isDense: true,
                      filled: true,
                      fillColor: colors.surfaceAlt,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (slowRemaining > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceAlt,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: colors.border),
                    ),
                    child: Text(
                      '${slowRemaining}d',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: colors.textMuted,
                      ),
                    ),
                  )
                else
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
      ],
    );
  }
}

