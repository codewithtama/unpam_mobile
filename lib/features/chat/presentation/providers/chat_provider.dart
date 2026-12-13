import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/services/storage_service.dart';
import '../../../ai_assistant/domain/models/ai_model_config.dart';
import '../../data/chat_service.dart';
import '../../domain/models/chat_models.dart';

class ChatProvider extends ChangeNotifier {
  final ChatService _service;

  ChatUserSession? _session;
  List<ChatRoomModel> _rooms = const [];
  final Map<int, List<ChatMessageModel>> _messagesByRoom = {};
  final Map<int, bool> _hasMoreOlderByRoom = {};
  final Set<int> _loadingRooms = {};
  bool _isInitializing = false;
  bool _isSending = false;
  bool _isOffline = false;
  String? _errorMessage;
  Timer? _pollTimer;
  int? _activeRoomId;
  int _tempIdCounter = -1;

  ChatProvider(this._service);

  ChatUserSession? get session => _session;
  List<ChatRoomModel> get rooms => _rooms;
  bool get isInitializing => _isInitializing;
  bool get isSending => _isSending;
  bool get isOffline => _isOffline;
  String? get errorMessage => _errorMessage;

  ChatRoomModel? get groupRoom {
    for (final r in _rooms) {
      if (r.isGroup) return r;
    }
    return null;
  }

  ChatRoomModel? get personalDmRoom {
    final myNim = _session?.nim;
    for (final r in _rooms) {
      if (r.isDm && (myNim == null || r.ownerNim == myNim)) return r;
    }
    return null;
  }

  List<ChatRoomModel> get adminDmRooms =>
      _rooms.where((r) => r.isDm).toList(growable: false);

  List<ChatMessageModel> messagesFor(int roomId) =>
      _messagesByRoom[roomId] ?? const [];

  bool isLoadingRoom(int roomId) => _loadingRooms.contains(roomId);
  bool hasMoreOlder(int roomId) => _hasMoreOlderByRoom[roomId] ?? false;

  Future<String?> getAccessToken() => _service.getAccessToken();
  String mediaUrl(String filename, int roomId) =>
      _service.mediaUrl(filename, roomId);

  Future<void> initialize({
    required String nim,
    required String name,
  }) async {
    if (_isInitializing) return;
    _isInitializing = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _session = await _service.ensureSession(nim: nim, name: name);
      _rooms = await _service.fetchRooms();
      _isOffline = false;
    } on ChatApiException catch (e) {
      _errorMessage = e.message;
      _isOffline = e.code == 'NETWORK_ERROR';
    } catch (e) {
      _errorMessage = 'Gagal memuat layanan chat: $e';
    } finally {
      _isInitializing = false;
      notifyListeners();
    }
  }

  Future<void> refreshRooms() async {
    try {
      _rooms = await _service.fetchRooms();
      _isOffline = false;
      _errorMessage = null;
      notifyListeners();
    } on ChatApiException catch (e) {
      _isOffline = e.code == 'NETWORK_ERROR';
      _errorMessage = e.message;
      notifyListeners();
    }
  }

  Future<String?> elevateAdmin(String passphrase) async {
    try {
      _session = await _service.elevateAdmin(passphrase);
      _rooms = await _service.fetchRooms();
      _isOffline = false;
      notifyListeners();
      return null;
    } on ChatApiException catch (e) {
      return e.message;
    } catch (e) {
      return 'Gagal mengaktifkan mode Admin: $e';
    }
  }

  Future<void> _restoreCachedMessages(int roomId) async {
    if (_messagesByRoom.containsKey(roomId)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('thepams_chat_cache_room_$roomId');
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final cached = decoded
            .whereType<Map>()
            .map((m) => ChatMessageModel.fromJson(m.cast<String, dynamic>()))
            .toList();
        if (cached.isNotEmpty) {
          _messagesByRoom[roomId] = cached;
          notifyListeners();
        }
      }
    } catch (_) {}
  }

  Future<void> _persistCachedMessages(int roomId) async {
    try {
      final list = _messagesByRoom[roomId]
              ?.where((m) => m.id > 0 && m.sendStatus == ChatSendStatus.sent)
              .toList() ??
          const <ChatMessageModel>[];
      final tail = list.length > 50 ? list.sublist(list.length - 50) : list;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'thepams_chat_cache_room_$roomId',
        jsonEncode(tail.map((m) => m.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> loadMessages(int roomId, {bool loadOlder = false}) async {
    if (_loadingRooms.contains(roomId)) return;
    if (!loadOlder) {
      await _restoreCachedMessages(roomId);
    }
    _loadingRooms.add(roomId);
    notifyListeners();

    try {
      final existing = _messagesByRoom[roomId] ?? const <ChatMessageModel>[];
      final serverOnly = existing.where((m) => m.id > 0).toList();
      final beforeId =
          loadOlder && serverOnly.isNotEmpty ? serverOnly.first.id : null;
      final fetched = await _service.fetchMessages(
        roomId,
        beforeId: beforeId,
        limit: 30,
      );
      if (loadOlder && existing.isNotEmpty) {
        final merged = <int, ChatMessageModel>{
          for (final m in fetched) m.id: m,
          for (final m in existing) m.id: m,
        };
        final sorted = merged.values.toList()
          ..sort((a, b) => a.id.compareTo(b.id));
        _messagesByRoom[roomId] = sorted;
      } else {
        final pending = existing.where((m) => m.id < 0).toList();
        _messagesByRoom[roomId] = [...fetched, ...pending];
      }
      _hasMoreOlderByRoom[roomId] = fetched.length >= 30;
      _isOffline = false;
      _errorMessage = null;
      unawaited(_persistCachedMessages(roomId));
    } on ChatApiException catch (e) {
      _isOffline = e.code == 'NETWORK_ERROR';
      _errorMessage = e.message;
    } finally {
      _loadingRooms.remove(roomId);
      notifyListeners();
    }
  }

  Future<List<ChatMessageModel>> searchMessages(
    int roomId,
    String query,
  ) async {
    return _service.fetchMessages(roomId, query: query, limit: 50);
  }

  void startPollingRoom(int roomId) {
    if (_activeRoomId == roomId && _pollTimer != null) return;
    stopPolling();
    _activeRoomId = roomId;
    unawaited(loadMessages(roomId));
    _pollTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _pollDelta(roomId),
    );
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _activeRoomId = null;
  }

  Future<void> _pollDelta(int roomId) async {
    if (_activeRoomId != roomId) return;
    try {
      final existing = _messagesByRoom[roomId] ?? const <ChatMessageModel>[];
      final serverOnly = existing.where((m) => m.id > 0).toList();
      final afterId = serverOnly.isNotEmpty ? serverOnly.last.id : null;
      final delta = await _service.fetchMessages(
        roomId,
        afterId: afterId,
        limit: 50,
      );
      _isOffline = false;
      if (delta.isNotEmpty) {
        final merged = <int, ChatMessageModel>{
          for (final m in existing) m.id: m,
          for (final m in delta) m.id: m,
        };
        final sorted = merged.values.toList()
          ..sort((a, b) => a.id.compareTo(b.id));
        _messagesByRoom[roomId] = sorted;
        unawaited(_persistCachedMessages(roomId));
      }
      notifyListeners();
    } on ChatApiException catch (e) {
      if (e.code == 'NETWORK_ERROR' && !_isOffline) {
        _isOffline = true;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<String?> sendTextMessage(
    int roomId,
    String content, {
    ChatMessageModel? replyTo,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return null;

    final tempId = _tempIdCounter--;
    final optimistic = ChatMessageModel(
      id: tempId,
      roomId: roomId,
      senderId: _session?.userId ?? 0,
      senderNim: _session?.nim ?? '',
      senderName: _session?.name ?? 'Saya',
      senderRole: _session?.role ?? 'user',
      replyToId: replyTo?.id,
      replyToContent: replyTo?.content,
      replyToSenderName: replyTo?.senderName,
      content: trimmed,
      messageType: 'text',
      createdAt: DateTime.now(),
      sendStatus: ChatSendStatus.sending,
    );
    _appendMessage(roomId, optimistic);
    _isSending = true;
    notifyListeners();

    try {
      final msg = await _service.sendMessage(
        roomId,
        content: trimmed,
        replyToId: replyTo?.id,
      );
      _replaceMessage(roomId, tempId, msg);
      _isOffline = false;
      unawaited(_persistCachedMessages(roomId));
      return null;
    } on ChatApiException catch (e) {
      _markMessageFailed(roomId, tempId);
      _isOffline = e.code == 'NETWORK_ERROR';
      return e.message;
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }

  Future<String?> retryMessage(int roomId, ChatMessageModel failedMsg) async {
    final list = _messagesByRoom[roomId];
    if (list != null) {
      _messagesByRoom[roomId] = list
          .where((m) => m.id != failedMsg.id)
          .toList(growable: false);
      notifyListeners();
    }
    return sendTextMessage(
      roomId,
      failedMsg.content,
      replyTo: failedMsg.replyToId != null
          ? ChatMessageModel(
              id: failedMsg.replyToId!,
              roomId: roomId,
              senderId: 0,
              senderNim: '',
              senderName: failedMsg.replyToSenderName ?? '',
              senderRole: 'user',
              content: failedMsg.replyToContent ?? '',
              messageType: 'text',
              createdAt: DateTime.now(),
            )
          : null,
    );
  }

  Future<String?> sendImageMessage(
    int roomId, {
    required String filePath,
    String caption = '',
  }) async {
    if (_isSending) return null;
    _isSending = true;
    notifyListeners();

    try {
      final msg = await _service.sendImageMessage(
        roomId,
        filePath: filePath,
        caption: caption,
      );
      _appendMessage(roomId, msg);
      _isOffline = false;
      unawaited(_persistCachedMessages(roomId));
      return null;
    } on ChatApiException catch (e) {
      _isOffline = e.code == 'NETWORK_ERROR';
      return e.message;
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }

  Future<String?> sendApiKeyGrant(
    int roomId, {
    required AiProviderType provider,
    required String apiKey,
    String? note,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty || _isSending) return 'API key tidak boleh kosong.';
    _isSending = true;
    notifyListeners();

    try {
      final payload = ApiKeyGrantPayload(
        providerId: provider.name,
        apiKey: trimmedKey,
        note: note,
      );
      final msg = await _service.sendMessage(
        roomId,
        content: 'Mengirim API Key ${provider.name.toUpperCase()}',
        messageType: 'api_key_grant',
        metadata: payload.toJson(),
      );
      _appendMessage(roomId, msg);
      _isOffline = false;
      unawaited(_persistCachedMessages(roomId));
      return null;
    } on ChatApiException catch (e) {
      _isOffline = e.code == 'NETWORK_ERROR';
      return e.message;
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }

  Future<String?> deleteMessage(int roomId, int messageId) async {
    if (messageId < 0) {
      final list = _messagesByRoom[roomId];
      if (list != null) {
        _messagesByRoom[roomId] =
            list.where((m) => m.id != messageId).toList(growable: false);
        notifyListeners();
      }
      return null;
    }
    try {
      await _service.deleteMessage(messageId);
      final list = _messagesByRoom[roomId];
      if (list != null) {
        _messagesByRoom[roomId] =
            list.where((m) => m.id != messageId).toList(growable: false);
        notifyListeners();
        unawaited(_persistCachedMessages(roomId));
      }
      return null;
    } on ChatApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> muteUser(int userId, {required int durationMinutes}) async {
    try {
      await _service.muteUser(userId, durationMinutes: durationMinutes);
      return null;
    } on ChatApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> purgeUserMessages(int roomId, int userId) async {
    try {
      await _service.purgeUserMessages(roomId, userId);
      final list = _messagesByRoom[roomId];
      if (list != null) {
        _messagesByRoom[roomId] =
            list.where((m) => m.senderId != userId).toList(growable: false);
        notifyListeners();
        unawaited(_persistCachedMessages(roomId));
      }
      return null;
    } on ChatApiException catch (e) {
      return e.message;
    }
  }

  Future<bool> applyApiKeyGrant(
    ApiKeyGrantPayload payload,
    StorageService storage,
  ) async {
    final provider = payload.resolveProvider();
    if (provider == null || payload.apiKey.trim().isEmpty) return false;
    await storage.saveProviderApiKey(provider, payload.apiKey.trim());
    return true;
  }

  void _appendMessage(int roomId, ChatMessageModel msg) {
    final existing = _messagesByRoom[roomId] ?? const <ChatMessageModel>[];
    if (existing.any((m) => m.id == msg.id)) return;
    _messagesByRoom[roomId] = [...existing, msg];
  }

  void _replaceMessage(int roomId, int tempId, ChatMessageModel actual) {
    final existing = _messagesByRoom[roomId] ?? const <ChatMessageModel>[];
    _messagesByRoom[roomId] = existing
        .map((m) => m.id == tempId ? actual : m)
        .toList(growable: false);
  }

  void _markMessageFailed(int roomId, int tempId) {
    final existing = _messagesByRoom[roomId] ?? const <ChatMessageModel>[];
    _messagesByRoom[roomId] = existing
        .map(
          (m) => m.id == tempId
              ? m.copyWith(sendStatus: ChatSendStatus.failed)
              : m,
        )
        .toList(growable: false);
  }

  @override
  void dispose() {
    stopPolling();
    super.dispose();
  }
}
