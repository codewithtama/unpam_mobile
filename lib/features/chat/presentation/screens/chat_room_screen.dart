import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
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
import '../../../ai_assistant/domain/models/ai_model_config.dart';
import '../../domain/models/chat_models.dart';
import '../providers/chat_provider.dart';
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
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: colors.surfaceAlt,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: isSubmitting
                                ? null
                                : () => setSheetState(() => mode = 0),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: mode == 0
                                    ? colors.accent
                                    : colors.surfaceAlt,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                'Terpasang (${installedKeys.length})',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: mode == 0
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: mode == 0
                                      ? Colors.white
                                      : colors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: isSubmitting
                                ? null
                                : () => setSheetState(() => mode = 1),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: mode == 1
                                    ? colors.accent
                                    : colors.surfaceAlt,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                'Input Manual',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: mode == 1
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: mode == 1
                                      ? Colors.white
                                      : colors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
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
                                final err =
                                    await _chatProvider.sendApiKeyGrant(
                                  widget.room.id,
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
                            final err = await _chatProvider.sendApiKeyGrant(
                              widget.room.id,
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
      builder: (_) => _MessageReadersSheet(message: msg),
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

  Future<void> _openGroupSettingsSheet(ChatRoomModel room) async {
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
                      final err = await _chatProvider.updateRoomSettings(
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
                          final err = await _chatProvider.updateRoomSettings(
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

  Future<void> _openCreatePollDialog() async {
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

    if (created != true || !mounted) return;
    if (question.isEmpty || options.length < 2) {
      ThePamsToast.error(context, 'Isi pertanyaan dan minimal 2 opsi.');
      return;
    }
    final err = await _chatProvider.sendPoll(
      widget.room.id,
      question: question,
      options: options,
    );
    if (!mounted) return;
    if (err != null) {
      ThePamsToast.error(context, err);
    } else {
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
        : _buildMentionCandidates(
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
                                  _SwipeToReplyWrapper(
                                    enabled: !msg.isDeleted && !announcementsLocked,
                                    onReply: () => setState(() => _replyingTo = msg),
                                    child: _ChatBubble(
                                      message: msg,
                                      isMine: isMine,
                                      isGroupRoom: activeRoom.isGroup,
                                      groupPos: _computeGroupPos(messages, idx),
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
          _MentionSuggestionPanel(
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

class _SwipeToReplyWrapper extends StatefulWidget {
  final bool enabled;
  final VoidCallback onReply;
  final Widget child;

  const _SwipeToReplyWrapper({
    required this.enabled,
    required this.onReply,
    required this.child,
  });

  @override
  State<_SwipeToReplyWrapper> createState() => _SwipeToReplyWrapperState();
}

class _SwipeToReplyWrapperState extends State<_SwipeToReplyWrapper> {
  double _dragOffset = 0;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final colors = context.appColors;
    return GestureDetector(
      onHorizontalDragUpdate: (details) {
        if (details.delta.dx > 0 || _dragOffset > 0) {
          setState(() {
            _dragOffset = (_dragOffset + details.delta.dx).clamp(0.0, 56.0);
          });
        }
      },
      onHorizontalDragEnd: (_) {
        if (_dragOffset >= 36.0) {
          HapticFeedback.lightImpact();
          widget.onReply();
        }
        if (_dragOffset != 0) {
          setState(() => _dragOffset = 0);
        }
      },
      onHorizontalDragCancel: () {
        if (_dragOffset != 0) {
          setState(() => _dragOffset = 0);
        }
      },
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_dragOffset > 6)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Icon(
                Icons.reply_rounded,
                size: 20,
                color: colors.accent,
              ),
            ),
          Transform.translate(
            offset: Offset(_dragOffset, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMine;
  final bool isGroupRoom;
  final _BubbleGroupPos groupPos;
  final String? imageUrl;
  final String? authToken;
  final VoidCallback? onLongPress;
  final VoidCallback? onTapReply;
  final ValueChanged<int>? onVotePoll;
  final VoidCallback? onRetry;
  final VoidCallback? onApplyApiKey;
  final VoidCallback? onOpenDocument;

  const _ChatBubble({
    required this.message,
    required this.isMine,
    this.isGroupRoom = false,
    this.groupPos = _BubbleGroupPos.standalone,
    this.imageUrl,
    this.authToken,
    this.onLongPress,
    this.onTapReply,
    this.onVotePoll,
    this.onRetry,
    this.onApplyApiKey,
    this.onOpenDocument,
  });

  PastelCardTone _bubbleTone(BuildContext context) {
    if (message.isPollMessage) return PastelCardTone.of(context, 3);
    if (message.isApiKeyGrant) return PastelCardTone.of(context, 1);
    if (isMine) return PastelCardTone.of(context, 2);
    if (!isGroupRoom) return PastelCardTone.of(context, 1);
    const incomingTones = [0, 1, 3];
    return PastelCardTone.of(
      context,
      incomingTones[message.senderId.abs() % incomingTones.length],
    );
  }

  BorderRadius _bubbleRadius() {
    const r = Radius.circular(18);
    const tail = Radius.circular(4);
    const mid = Radius.circular(6);
    if (isMine) {
      return switch (groupPos) {
        _BubbleGroupPos.standalone =>
          const BorderRadius.only(topLeft: r, topRight: r, bottomLeft: r, bottomRight: tail),
        _BubbleGroupPos.first =>
          const BorderRadius.only(topLeft: r, topRight: r, bottomLeft: r, bottomRight: mid),
        _BubbleGroupPos.middle =>
          const BorderRadius.only(topLeft: r, topRight: mid, bottomLeft: r, bottomRight: mid),
        _BubbleGroupPos.last =>
          const BorderRadius.only(topLeft: r, topRight: mid, bottomLeft: r, bottomRight: tail),
      };
    }
    return switch (groupPos) {
      _BubbleGroupPos.standalone =>
        const BorderRadius.only(topLeft: r, topRight: r, bottomLeft: tail, bottomRight: r),
      _BubbleGroupPos.first =>
        const BorderRadius.only(topLeft: r, topRight: r, bottomLeft: mid, bottomRight: r),
      _BubbleGroupPos.middle =>
        const BorderRadius.only(topLeft: mid, topRight: r, bottomLeft: mid, bottomRight: r),
      _BubbleGroupPos.last =>
        const BorderRadius.only(topLeft: mid, topRight: r, bottomLeft: tail, bottomRight: r),
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = _bubbleTone(context);
    final bubbleBg = message.isDeleted
        ? Color.lerp(tone.background, AppTheme.dangerRed, 0.16)!
        : tone.background;
    final metaColor = colors.textMuted;
    final showSenderHeader = !isMine &&
        (groupPos == _BubbleGroupPos.standalone ||
            groupPos == _BubbleGroupPos.first);
    final showGroupAvatar = isGroupRoom &&
        !isMine &&
        (groupPos == _BubbleGroupPos.standalone ||
            groupPos == _BubbleGroupPos.last);
    final bottomGap = (groupPos == _BubbleGroupPos.first ||
            groupPos == _BubbleGroupPos.middle)
        ? 3.0
        : 10.0;
    final dt = message.createdAt;
    final timeStr =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

    final bubble = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * (isGroupRoom && !isMine ? 0.72 : 0.78),
      ),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
      decoration: BoxDecoration(
        color: bubbleBg,
        borderRadius: _bubbleRadius(),
        border: message.isDeleted
            ? Border.all(color: AppTheme.dangerRed, width: 1.5)
            : null,
      ),
      child: Column(
        crossAxisAlignment:
            isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showSenderHeader)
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
                        color: message.isAdminSender
                            ? AppTheme.successGreen
                            : tone.accent,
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
                        color: colors.successMuted,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Text(
                        'Admin',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.successGreen,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (message.replyToId != null && message.replyToContent != null) ...[
            GestureDetector(
              onTap: onTapReply,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 140),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Color.lerp(tone.background, tone.accent, 0.10)!,
                    borderRadius: BorderRadius.circular(10),
                    border: Border(
                      left: BorderSide(
                        color: tone.accent,
                        width: 3,
                      ),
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
                          color: tone.accent,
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
              ),
            ),
          ],
          if (message.isApiKeyGrant && message.apiKeyGrant != null)
            _ApiKeyGrantCard(
              grant: message.apiKeyGrant!,
              onApply: onApplyApiKey,
            )
          else if (message.isPollMessage && message.pollPayload != null)
            _PollMessageCard(
              poll: message.pollPayload!,
              onVote: onVotePoll,
            )
          else if (message.isDocumentMessage && message.documentPayload != null)
            _DocumentMessageCard(
              document: message.documentPayload!,
              caption: message.content != message.documentPayload!.originalName
                  ? message.content
                  : null,
              onTap: onOpenDocument,
            )
          else if (message.isImageMessage && imageUrl != null)
            _ChatImageBubble(
              imageUrl: imageUrl!,
              authToken: authToken,
              caption: message.content,
            )
          else
            _ExpandableMessageText(
              text: message.content,
              isMine: isMine,
              mentions: message.mentions,
              isSelfMentioned: message.mentionsUser(
                userId: context.read<ChatProvider>().session?.userId,
                nim: context.read<ChatProvider>().session?.nim,
                name: context.read<ChatProvider>().session?.name,
              ),
              onMentionTap: (entry) {
                ThePamsToast.info(
                  context,
                  entry.isEveryone
                      ? 'Mention semua anggota grup'
                      : (entry.nim.isNotEmpty
                          ? '${entry.name} (NIM ${entry.nim})'
                          : entry.name),
                );
              },
            ),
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
              if (message.editedAt != null)
                Text(
                  'diedit • ',
                  style: TextStyle(fontSize: 10, color: metaColor),
                ),
              Text(
                timeStr,
                style: TextStyle(fontSize: 10, color: metaColor),
              ),
              if (isMine) ...[
                const SizedBox(width: 4),
                if (message.sendStatus == ChatSendStatus.sending)
                  Icon(
                    Icons.schedule_rounded,
                    size: 13,
                    color: metaColor,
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
                else ...[
                  Icon(
                    message.isReadByOthers
                        ? Icons.done_all_rounded
                        : Icons.done_rounded,
                    size: 14,
                    color: message.isReadByOthers ? tone.accent : metaColor,
                  ),
                  if (isGroupRoom && message.readCount > 0) ...[
                    const SizedBox(width: 2),
                    Text(
                      '${message.readCount}',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: tone.accent,
                      ),
                    ),
                  ],
                ],
              ],
            ],
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: bottomGap),
      child: Align(
        alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
        child: GestureDetector(
          onLongPress: onLongPress,
          child: isGroupRoom && !isMine
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (showGroupAvatar)
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Color.lerp(
                            tone.background,
                            tone.accent,
                            0.16,
                          )!,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          message.senderName.trim().isNotEmpty
                              ? message.senderName
                                  .trim()
                                  .characters
                                  .first
                                  .toUpperCase()
                              : '?',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: tone.accent,
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 30),
                    const SizedBox(width: 6),
                    bubble,
                  ],
                )
              : bubble,
        ),
      ),
    );
  }
}

class _ExpandableMessageText extends StatefulWidget {
  final String text;
  final bool isMine;
  final List<ChatMentionEntry> mentions;
  final bool isSelfMentioned;
  final ValueChanged<ChatMentionEntry>? onMentionTap;
  static const int collapseThreshold = 350;

  const _ExpandableMessageText({
    required this.text,
    this.isMine = false,
    this.mentions = const [],
    this.isSelfMentioned = false,
    this.onMentionTap,
  });

  @override
  State<_ExpandableMessageText> createState() => _ExpandableMessageTextState();
}

class _ExpandableMessageTextState extends State<_ExpandableMessageText> {
  bool _expanded = false;
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    final colors = context.appColors;
    final isLong = widget.text.length > _ExpandableMessageText.collapseThreshold;
    final displayed = (!isLong || _expanded)
        ? widget.text
        : '${widget.text.substring(0, 320)}...';

    final baseStyle = TextStyle(
      fontSize: 13.5,
      color: colors.textPrimary,
      height: 1.4,
    );
    final mentionStyle = baseStyle.copyWith(
      fontWeight: FontWeight.w800,
      color: colors.accent,
      backgroundColor: (!widget.isMine && widget.isSelfMentioned)
          ? colors.accentMuted
          : null,
    );

    final entryByLowerToken = <String, ChatMentionEntry>{};
    for (final m in widget.mentions) {
      entryByLowerToken['@${m.name.toLowerCase()}'] = m;
    }

    final RegExp mentionRegex;
    if (widget.mentions.isNotEmpty) {
      final escaped = widget.mentions
          .map((m) => RegExp.escape('@${m.name}'))
          .toList(growable: false)
        ..sort((a, b) => b.length.compareTo(a.length));
      mentionRegex = RegExp(
        '(?:(?<=^)|(?<=\\s))(?:${escaped.join('|')}|@[A-Za-z0-9_.-]+)(?=\\s|\$|[.,!?:;])',
      );
    } else {
      mentionRegex = RegExp(
        r'(?:(?<=^)|(?<=\s))@[A-Za-z0-9_.-]+(?=\s|$|[.,!?:;])',
      );
    }

    final spans = <InlineSpan>[];
    var lastEnd = 0;
    for (final m in mentionRegex.allMatches(displayed)) {
      if (m.start > lastEnd) {
        spans.add(TextSpan(text: displayed.substring(lastEnd, m.start)));
      }
      final token = m.group(0)!;
      final matchedEntry = entryByLowerToken[token.toLowerCase()];
      TapGestureRecognizer? recognizer;
      if (widget.onMentionTap != null && matchedEntry != null) {
        recognizer = TapGestureRecognizer()
          ..onTap = () => widget.onMentionTap!(matchedEntry);
        _recognizers.add(recognizer);
      }
      spans.add(
        TextSpan(
          text: token,
          style: mentionStyle,
          recognizer: recognizer,
        ),
      );
      lastEnd = m.end;
    }
    if (lastEnd < displayed.length) {
      spans.add(TextSpan(text: displayed.substring(lastEnd)));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(style: baseStyle, children: spans),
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

class _DocumentMessageCard extends StatelessWidget {
  final ChatDocumentPayload document;
  final String? caption;
  final VoidCallback? onTap;

  const _DocumentMessageCard({
    required this.document,
    this.caption,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final ext = document.extensionLabel;
    final sizeText = document.formattedSize;
    final iconData = switch (ext) {
      'PDF' => Icons.picture_as_pdf_rounded,
      'DOC' || 'DOCX' => Icons.description_rounded,
      'XLS' || 'XLSX' => Icons.table_chart_rounded,
      'PPT' || 'PPTX' => Icons.slideshow_rounded,
      'ZIP' => Icons.folder_zip_rounded,
      _ => Icons.insert_drive_file_rounded,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: colors.accentMuted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(iconData, color: colors.accent, size: 20),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        document.originalName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sizeText.isNotEmpty ? '$ext • $sizeText' : ext,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.download_rounded,
                  size: 18,
                  color: colors.accent,
                ),
              ],
            ),
          ),
        ),
        if (caption != null && caption!.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            caption!,
            style: TextStyle(
              fontSize: 13.5,
              color: colors.textPrimary,
              height: 1.35,
            ),
          ),
        ],
      ],
    );
  }
}

class _PollMessageCard extends StatelessWidget {
  final ChatPollPayload poll;
  final ValueChanged<int>? onVote;

  const _PollMessageCard({
    required this.poll,
    this.onVote,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final total = poll.totalVotes;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: colors.accentMuted,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'POLLING',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: colors.accent,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            poll.question,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < poll.options.length; i++) ...[
            Builder(
              builder: (context) {
                final count = i < poll.counts.length ? poll.counts[i] : 0;
                final ratio = total > 0 ? (count / total).clamp(0.0, 1.0) : 0.0;
                final pct = total > 0 ? (ratio * 100).round() : 0;
                final selected = poll.myVote == i;
                final fillBg = selected
                    ? Color.lerp(colors.surface, colors.accent, 0.22)!
                    : Color.lerp(colors.surface, colors.accent, 0.10)!;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    onTap: onVote == null ? null : () => onVote!(i),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected ? colors.accent : colors.border,
                          width: selected ? 1.5 : 1.0,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: ratio,
                              child: ColoredBox(color: fillBg),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  selected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  size: 16,
                                  color: selected
                                      ? colors.accent
                                      : colors.textMuted,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    poll.options[i],
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '$pct% ($count)',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: colors.textMuted,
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
          ],
          const SizedBox(height: 2),
          Text(
            '$total suara • Ketuk opsi untuk memilih',
            style: TextStyle(
              fontSize: 11,
              color: colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

List<ChatMentionCandidate> _buildMentionCandidates({
  required String query,
  required bool isAdmin,
  required int? currentUserId,
  required List<ChatMessageModel> messages,
  required List<ChatMentionCandidate> remote,
}) {
  final q = query.trim().toLowerCase();
  final seen = <String>{};
  final candidates = <ChatMentionCandidate>[];

  void addIfMatch(ChatMentionCandidate c) {
    final key = c.isEveryone
        ? '__everyone__'
        : (c.nim.isNotEmpty ? c.nim : c.name.toLowerCase());
    if (seen.contains(key)) return;
    if (q.isEmpty ||
        c.name.toLowerCase().contains(q) ||
        c.nim.toLowerCase().contains(q)) {
      seen.add(key);
      candidates.add(c);
    }
  }

  if (isAdmin) {
    addIfMatch(
      const ChatMentionCandidate(
        nim: '',
        name: 'semua',
        role: 'admin',
        isEveryone: true,
      ),
    );
  }

  addIfMatch(
    const ChatMentionCandidate(
      nim: 'admin',
      name: 'Admin',
      role: 'admin',
      isOnline: true,
    ),
  );

  for (final r in remote) {
    if (r.userId != currentUserId && r.name.trim().isNotEmpty) {
      addIfMatch(r);
    }
  }

  for (final m in messages.reversed) {
    if (m.senderId != currentUserId && m.senderName.trim().isNotEmpty) {
      addIfMatch(
        ChatMentionCandidate(
          userId: m.senderId,
          nim: m.senderNim,
          name: m.senderName.trim(),
          role: m.senderRole,
        ),
      );
    }
  }

  return candidates.take(12).toList(growable: false);
}

class _MentionSuggestionPanel extends StatelessWidget {
  final List<ChatMentionCandidate> candidates;
  final String query;
  final ValueChanged<ChatMentionCandidate> onSelect;

  const _MentionSuggestionPanel({
    required this.candidates,
    required this.query,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      constraints: const BoxConstraints(maxHeight: 200),
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: candidates.length,
        separatorBuilder: (_, __) => Divider(height: 1, color: colors.border),
        itemBuilder: (_, idx) {
          final c = candidates[idx];
          final initial = c.isEveryone
              ? '@'
              : (c.name.trim().isNotEmpty
                  ? c.name.trim().characters.first.toUpperCase()
                  : '?');
          final subtitle = c.isEveryone
              ? 'Semua anggota grup'
              : (c.isAdmin
                  ? 'Admin'
                  : (c.nim.isNotEmpty ? 'NIM ${c.nim}' : 'Mahasiswa'));
          return InkWell(
            onTap: () => onSelect(c),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: colors.accentMuted,
                        child: Text(
                          initial,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: colors.accent,
                          ),
                        ),
                      ),
                      if (c.isOnline)
                        Positioned(
                          right: -1,
                          bottom: -1,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: AppTheme.successGreen,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: colors.surface,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _HighlightedName(
                          name: c.name,
                          query: query,
                          baseColor: colors.textPrimary,
                          highlightColor: colors.accent,
                        ),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.north_west_rounded,
                    size: 16,
                    color: colors.textMuted,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HighlightedName extends StatelessWidget {
  final String name;
  final String query;
  final Color baseColor;
  final Color highlightColor;

  const _HighlightedName({
    required this.name,
    required this.query,
    required this.baseColor,
    required this.highlightColor,
  });

  @override
  Widget build(BuildContext context) {
    final q = query.trim();
    final baseStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: baseColor,
    );
    if (q.isEmpty) {
      return Text(name, style: baseStyle);
    }
    final idx = name.toLowerCase().indexOf(q.toLowerCase());
    if (idx < 0) {
      return Text(name, style: baseStyle);
    }
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          if (idx > 0) TextSpan(text: name.substring(0, idx)),
          TextSpan(
            text: name.substring(idx, idx + q.length),
            style: baseStyle.copyWith(
              fontWeight: FontWeight.w800,
              color: highlightColor,
            ),
          ),
          if (idx + q.length < name.length)
            TextSpan(text: name.substring(idx + q.length)),
        ],
      ),
    );
  }
}

enum _BubbleGroupPos { standalone, first, middle, last }

_BubbleGroupPos _computeGroupPos(List<ChatMessageModel> messages, int index) {
  final current = messages[index];
  bool sameGroup(ChatMessageModel a, ChatMessageModel b) {
    if (a.senderId != b.senderId) return false;
    final da = a.createdAt.toLocal();
    final db = b.createdAt.toLocal();
    if (da.year != db.year || da.month != db.month || da.day != db.day) {
      return false;
    }
    return a.createdAt.difference(b.createdAt).inMinutes.abs() <= 3;
  }

  final hasPrev = index > 0 && sameGroup(messages[index - 1], current);
  final hasNext =
      index + 1 < messages.length && sameGroup(current, messages[index + 1]);
  if (hasPrev && hasNext) return _BubbleGroupPos.middle;
  if (hasPrev) return _BubbleGroupPos.last;
  if (hasNext) return _BubbleGroupPos.first;
  return _BubbleGroupPos.standalone;
}

class _MessageReadersSheet extends StatefulWidget {
  final ChatMessageModel message;

  const _MessageReadersSheet({required this.message});

  @override
  State<_MessageReadersSheet> createState() => _MessageReadersSheetState();
}

class _MessageReadersSheetState extends State<_MessageReadersSheet> {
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
