import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/services/notification_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../ai_assistant/domain/models/ai_model_config.dart';
import '../../data/chat_e2ee_service.dart';
import '../../data/chat_service.dart';
import '../../data/pusher_realtime_client.dart';
import '../../domain/models/chat_models.dart';

class ChatProvider extends ChangeNotifier {
  final ChatService _service;
  final ChatE2eeService _e2ee;
  final PusherRealtimeClient _realtime = PusherRealtimeClient();
  StreamSubscription<PusherEvent>? _realtimeSub;

  ChatUserSession? _session;
  List<ChatRoomModel> _rooms = const [];
  final Map<int, List<ChatMessageModel>> _messagesByRoom = {};
  final Map<int, bool> _hasMoreOlderByRoom = {};
  final Set<int> _loadingRooms = {};
  bool _isInitializing = false;
  bool _isSending = false;
  double? _uploadProgress;
  bool _isOffline = false;
  bool _isBlockedFromApp = false;
  String? _blockReason;
  String? _errorMessage;
  final bool _enableRoomsWatcher;
  final bool _enablePresenceHeartbeat;
  Timer? _pollTimer;
  Timer? _roomsWatchTimer;
  Timer? _presenceHeartbeatTimer;
  bool _isAppForeground = true;
  String _lastActivity = 'Beranda';
  String? _lastCourse;
  String? _lastSection;
  int? _activeRoomId;
  bool _isPollingDelta = false;
  int _pollTickCount = 0;
  int _tempIdCounter = -1;
  final Map<int, int> _lastSeenMessageIdByRoom = {};
  final Set<int> _unreadRoomIds = {};
  bool _roomsSeeded = false;
  final Map<int, Map<int, ({String name, DateTime at})>> _typingUsersByRoom = {};
  Timer? _typingExpiryTimer;
  final Map<int, DateTime> _slowModeCooldownUntilByRoom = {};
  final Map<int, Set<int>> _tombstonedMessageIdsByRoom = {};
  final Map<int, Set<int>> _softDeletedMessageIdsByRoom = {};
  final Map<int, Set<int>> _pendingDeleteMessageIdsByRoom = {};
  final Map<int, int> _roomSyncEpoch = {};
  final Map<int, int> _cacheWriteSeqByRoom = {};

  ChatProvider(
    this._service, {
    ChatE2eeService? e2ee,
    bool enableRoomsWatcher = true,
    bool? enablePresenceHeartbeat,
  })  : _e2ee = e2ee ?? ChatE2eeService(),
        _enableRoomsWatcher = enableRoomsWatcher,
        _enablePresenceHeartbeat =
            enablePresenceHeartbeat ?? enableRoomsWatcher;

  ChatUserSession? get session => _session;
  List<ChatRoomModel> get rooms => _rooms;
  bool get isInitializing => _isInitializing;
  bool get isSending => _isSending;
  double? get uploadProgress => _uploadProgress;
  bool get isOffline => _isOffline;
  bool get isBlockedFromApp => _isBlockedFromApp;
  String? get blockReason => _blockReason;
  String? get errorMessage => _errorMessage;
  int get unreadRoomCount =>
      totalUnreadCount > 0 ? totalUnreadCount : _unreadRoomIds.length;

  int unreadCountForRoom(int roomId) {
    final room = _findRoom(roomId);
    if (room != null && room.unreadCount > 0) return room.unreadCount;
    return _unreadRoomIds.contains(roomId) ? 1 : 0;
  }

  int get totalUnreadCount {
    var sum = 0;
    for (final r in _rooms) {
      sum += unreadCountForRoom(r.id);
    }
    return sum;
  }

  int get groupUnreadCount {
    final g = groupRoom;
    return g == null ? 0 : unreadCountForRoom(g.id);
  }

  int get dmUnreadCount {
    var sum = 0;
    for (final r in _rooms) {
      if (r.isDm) sum += unreadCountForRoom(r.id);
    }
    return sum;
  }
  bool hasUnread(int roomId) => _unreadRoomIds.contains(roomId);
  int? get activeRoomId => _activeRoomId;
  bool get isPollingActiveRoom => _pollTimer != null && _pollTimer!.isActive;
  bool get isAppForeground => _isAppForeground;
  bool get isPresenceHeartbeatActive =>
      _presenceHeartbeatTimer != null && _presenceHeartbeatTimer!.isActive;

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

  List<String> typingUsersFor(int roomId) {
    final map = _typingUsersByRoom[roomId];
    if (map == null || map.isEmpty) return const [];
    final cutoff = DateTime.now().subtract(const Duration(seconds: 4));
    final names = <String>[];
    map.forEach((uid, entry) {
      if (uid != _session?.userId && entry.at.isAfter(cutoff)) {
        names.add(entry.name);
      }
    });
    return names;
  }

  int slowModeRemainingSeconds(int roomId) {
    if (_session?.isAdmin == true) return 0;
    final until = _slowModeCooldownUntilByRoom[roomId];
    if (until == null) return 0;
    final diff = until.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  void _recordSlowModeCooldown(int roomId) {
    if (_session?.isAdmin == true) return;
    final slow = _findRoom(roomId)?.slowModeSeconds ?? 0;
    if (slow > 0) {
      _slowModeCooldownUntilByRoom[roomId] =
          DateTime.now().add(Duration(seconds: slow));
    }
  }

  bool isLoadingRoom(int roomId) => _loadingRooms.contains(roomId);
  bool hasMoreOlder(int roomId) => _hasMoreOlderByRoom[roomId] ?? false;

  Future<String?> getAccessToken() => _service.getAccessToken();
  String mediaUrl(String filename, int roomId) =>
      _service.mediaUrl(filename, roomId);

  Future<String> computeSafetyNumber(String peerPublicKey) =>
      _e2ee.computeSafetyNumber(peerPublicKey);

  ChatRoomModel? _findRoom(int roomId) {
    for (final r in _rooms) {
      if (r.id == roomId) return r;
    }
    return null;
  }

  Future<List<ChatMessageModel>> _decryptListIfNeeded(
    int roomId,
    List<ChatMessageModel> list,
  ) async {
    final peerPub = _findRoom(roomId)?.peerPublicKey;
    if (peerPub == null || peerPub.isEmpty) return list;
    final out = <ChatMessageModel>[];
    for (final m in list) {
      if (m.isEncrypted && m.content.startsWith('e2ee_v1:')) {
        final clear = await _e2ee.decryptFromPeer(m.content, peerPub);
        out.add(m.copyWith(
          content: clear ?? '[Pesan terenkripsi - kunci perangkat berbeda]',
        ));
      } else {
        out.add(m);
      }
    }
    return out;
  }

  String? _lastNim;
  String? _lastName;
  ChatProfileSyncPayload? _lastProfile;
  String? _cachedDeviceModel;
  String? _cachedAppVersion;
  bool _deviceInfoCollected = false;

  Future<void> _collectDeviceInfo() async {
    if (_deviceInfoCollected) return;
    _deviceInfoCollected = true;
    try {
      final pkg = await PackageInfo.fromPlatform();
      if (pkg.version.isNotEmpty) {
        _cachedAppVersion = '${pkg.version}+${pkg.buildNumber}';
      }
    } catch (_) {}
    try {
      final plugin = DeviceInfoPlugin();
      if (!kIsWeb && Platform.isAndroid) {
        final info = await plugin.androidInfo;
        final brand = info.brand.trim();
        final model = info.model.trim();
        _cachedDeviceModel =
            brand.isNotEmpty ? '$brand $model (Android ${info.version.release})' : model;
      } else if (!kIsWeb && Platform.isIOS) {
        final info = await plugin.iosInfo;
        _cachedDeviceModel = '${info.utsname.machine} (iOS ${info.systemVersion})';
      } else if (!kIsWeb && Platform.isWindows) {
        _cachedDeviceModel = 'Windows';
      }
    } catch (_) {}
  }

  Future<void> retryInitialize() async {
    final nim = _lastNim;
    if (nim == null || nim.isEmpty) return;
    await initialize(
      nim: nim,
      name: _lastName ?? 'Mahasiswa UNPAM',
      profile: _lastProfile,
    );
  }

  bool _handleBlockedError(ChatApiException e) {
    if (e.code != 'USER_BLOCKED') return false;
    _isBlockedFromApp = true;
    _blockReason = e.message;
    _session = null;
    stopPolling();
    _stopPresenceHeartbeat();
    _roomsWatchTimer?.cancel();
    _roomsWatchTimer = null;
    _realtimeSub?.cancel();
    _realtimeSub = null;
    _realtime.dispose();
    return true;
  }

  Future<List<ChatRoomModel>> _decryptRoomPreviews(
    List<ChatRoomModel> rooms,
  ) async {
    final out = <ChatRoomModel>[];
    for (final r in rooms) {
      final preview = r.lastMessagePreview;
      if (preview != null && preview.startsWith('e2ee_v1:')) {
        String? clear;
        if (r.peerPublicKey != null && r.peerPublicKey!.isNotEmpty) {
          try {
            clear = await _e2ee.decryptFromPeer(preview, r.peerPublicKey!);
          } catch (_) {}
        }
        out.add(
          r.copyWith(
            lastMessagePreview: (clear != null && clear.isNotEmpty)
                ? clear
                : '🔒 Pesan terenkripsi',
          ),
        );
      } else {
        out.add(r);
      }
    }
    return out;
  }

  Future<void> initialize({
    required String nim,
    required String name,
    ChatProfileSyncPayload? profile,
  }) async {
    _lastNim = nim;
    _lastName = name;
    if (profile != null) {
      _lastProfile = profile;
    }
    if (_isInitializing) return;
    _isInitializing = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _collectDeviceInfo();
      String? pubKey;
      try {
        pubKey = await _e2ee.getPublicKeyBase64();
      } catch (_) {}
      _session = await _service.ensureSession(
        nim: nim,
        name: name,
        publicKey: pubKey,
        profile: _lastProfile,
        deviceModel: _cachedDeviceModel,
        appVersion: _cachedAppVersion,
      );
      _rooms = await _decryptRoomPreviews(await _service.fetchRooms());
      _seedSeenRooms(_rooms);
      _startRoomsWatcherIfNeeded();
      _connectRealtime();
      if (_isAppForeground) {
        unawaited(
          reportActivity(
            activity: _lastActivity,
            course: _lastCourse,
            section: _lastSection,
            status: 'online',
          ),
        );
        _startPresenceHeartbeatIfNeeded();
      }
      final grp = groupRoom;
      if (grp != null) {
        unawaited(loadMessages(grp.id));
      }
      _isBlockedFromApp = false;
      _blockReason = null;
      _isOffline = false;
    } on ChatApiException catch (e) {
      _handleBlockedError(e);
      _errorMessage = e.message;
      _isOffline = e.code == 'NETWORK_ERROR';
    } catch (e) {
      _errorMessage = 'Gagal memuat layanan chat: $e';
    } finally {
      _isInitializing = false;
      notifyListeners();
    }
  }

  String _roomsSignature(List<ChatRoomModel> list) {
    return list
        .map(
          (r) =>
              '${r.id}:${r.lastMessageId}:${r.lastMessageAt?.millisecondsSinceEpoch}:${r.pinnedMessageId}:${r.disappearSeconds}:${r.slowModeSeconds}:${r.announcementsOnly}',
        )
        .join('|');
  }

  Future<void> refreshRooms() async {
    final prevSig = _roomsSignature(_rooms);
    final prevUnread = _unreadRoomIds.length;
    final prevOffline = _isOffline;
    final prevErr = _errorMessage;
    try {
      _rooms = await _decryptRoomPreviews(await _service.fetchRooms());
      await _checkAndNotifyNewRoomMessages(_rooms);
      _isOffline = false;
      _errorMessage = null;
      if (_roomsSignature(_rooms) != prevSig ||
          _unreadRoomIds.length != prevUnread ||
          _isOffline != prevOffline ||
          _errorMessage != prevErr) {
        notifyListeners();
      }
    } on ChatApiException catch (e) {
      _handleBlockedError(e);
      _isOffline = e.code == 'NETWORK_ERROR';
      _errorMessage = e.message;
      if (_isOffline != prevOffline || _errorMessage != prevErr) {
        notifyListeners();
      }
    }
  }

  void _seedSeenRooms(List<ChatRoomModel> rooms) {
    for (final r in rooms) {
      if (r.lastMessageId != null) {
        _lastSeenMessageIdByRoom[r.id] = r.lastMessageId!;
      }
    }
    _roomsSeeded = true;
  }

  void _startRoomsWatcherIfNeeded() {
    if (!_enableRoomsWatcher || _roomsWatchTimer != null) return;
    _roomsWatchTimer = Timer.periodic(
      Duration(seconds: _realtime.isConnected ? 20 : 10),
      (_) => unawaited(refreshRooms()),
    );
  }

  Future<void> _checkAndNotifyNewRoomMessages(List<ChatRoomModel> rooms) async {
    if (!_roomsSeeded) {
      _seedSeenRooms(rooms);
      return;
    }
    for (final room in rooms) {
      final latestId = room.lastMessageId;
      if (latestId == null) continue;
      final prevId = _lastSeenMessageIdByRoom[room.id] ?? 0;
      if (latestId <= prevId) continue;
      _lastSeenMessageIdByRoom[room.id] = latestId;

      if (room.lastSenderId != null && room.lastSenderId == _session?.userId) {
        continue;
      }
      if (_activeRoomId == room.id) {
        continue;
      }

      _unreadRoomIds.add(room.id);

      String preview;
      if (room.lastMessageType == 'image') {
        preview = '📷 Mengirim gambar';
      } else if (room.lastMessageType == 'document') {
        preview = '📄 Mengirim dokumen';
      } else if (room.lastMessageType == 'api_key_grant') {
        preview = '🔑 Mengirim API Key';
      } else if (room.lastMessageType == 'poll') {
        preview = '📊 Polling: ${room.lastMessagePreview ?? ''}';
      } else if ((room.lastMessagePreview ?? '').startsWith('e2ee_v1:')) {
        final peerPub = room.peerPublicKey;
        if (peerPub != null && peerPub.isNotEmpty) {
          preview = await _e2ee.decryptFromPeer(
                room.lastMessagePreview!,
                peerPub,
              ) ??
              '🔒 Pesan terenkripsi';
        } else {
          preview = '🔒 Pesan terenkripsi';
        }
      } else {
        final raw = (room.lastMessagePreview ?? '').trim();
        preview = raw.isNotEmpty ? raw : 'Pesan baru';
      }

      final senderName = (room.lastSenderName ?? '').trim();
      final title = room.isDm
          ? (senderName.isNotEmpty ? senderName : room.title)
          : (room.title.isNotEmpty ? room.title : 'Grup Komunitas');
      final body = room.isDm
          ? preview
          : (senderName.isNotEmpty ? '$senderName: $preview' : preview);

      unawaited(
        NotificationService().showChatMessageNotification(
          id: 30000 + room.id,
          title: title,
          body: body,
          payload: jsonEncode({
            'type': 'chat_message',
            'room_id': room.id,
          }),
        ),
      );
    }
  }

  Future<String?> elevateAdmin(String passphrase) async {
    try {
      _session = await _service.elevateAdmin(passphrase);
      _rooms = await _decryptRoomPreviews(await _service.fetchRooms());
      _connectRealtime();
      _isOffline = false;
      notifyListeners();
      return null;
    } on ChatApiException catch (e) {
      return e.message;
    } catch (e) {
      return 'Gagal mengaktifkan mode Admin: $e';
    }
  }

  Future<String?> demoteAdmin() async {
    try {
      _session = await _service.demoteAdmin();
      _messagesByRoom.clear();
      _softDeletedMessageIdsByRoom.clear();
      _rooms = await _decryptRoomPreviews(await _service.fetchRooms());
      _seedSeenRooms(_rooms);
      final grp = groupRoom;
      if (grp != null) {
        unawaited(loadMessages(grp.id));
      }
      _isOffline = false;
      notifyListeners();
      return null;
    } on ChatApiException catch (e) {
      return e.message;
    } catch (e) {
      return 'Gagal keluar dari mode Admin: $e';
    }
  }

  Future<void> _restoreCachedMessages(int roomId) async {
    if (_messagesByRoom.containsKey(roomId)) return;
    if (_findRoom(roomId)?.isDm == true) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('thepams_chat_cache_room_$roomId');
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final parsed = decoded
            .whereType<Map>()
            .map((m) => ChatMessageModel.fromJson(m.cast<String, dynamic>()))
            .toList(growable: false);
        final cached = _applyDeletionGuards(roomId, parsed);
        if (cached.isNotEmpty && !_messagesByRoom.containsKey(roomId)) {
          _messagesByRoom[roomId] = cached;
          notifyListeners();
        }
      }
    } catch (_) {}
  }

  Future<void> _persistCachedMessages(int roomId) async {
    if (_findRoom(roomId)?.isDm == true) return;
    final seq = (_cacheWriteSeqByRoom[roomId] ?? 0) + 1;
    _cacheWriteSeqByRoom[roomId] = seq;
    try {
      final list = _messagesByRoom[roomId]
              ?.where((m) => m.id > 0 && m.sendStatus == ChatSendStatus.sent)
              .toList() ??
          const <ChatMessageModel>[];
      final tail = list.length > 50 ? list.sublist(list.length - 50) : list;
      final encoded = jsonEncode(tail.map((m) => m.toJson()).toList());
      final prefs = await SharedPreferences.getInstance();
      if (_cacheWriteSeqByRoom[roomId] != seq) return;
      await prefs.setString('thepams_chat_cache_room_$roomId', encoded);
    } catch (_) {}
  }

  void _bumpRoomSyncEpoch(int roomId) {
    _roomSyncEpoch[roomId] = (_roomSyncEpoch[roomId] ?? 0) + 1;
  }

  void _recordTombstone(int roomId, int messageId) {
    _tombstonedMessageIdsByRoom.putIfAbsent(roomId, () => <int>{}).add(messageId);
    _softDeletedMessageIdsByRoom[roomId]?.remove(messageId);
    _pendingDeleteMessageIdsByRoom[roomId]?.remove(messageId);
  }

  List<ChatMessageModel> _applyDeletionGuards(
    int roomId,
    List<ChatMessageModel> list,
  ) {
    final tombstones = _tombstonedMessageIdsByRoom[roomId];
    final pendingDeletes = _pendingDeleteMessageIdsByRoom[roomId];
    final softDeleted = _softDeletedMessageIdsByRoom[roomId];
    final isAdmin = _session?.isAdmin == true;

    final out = <ChatMessageModel>[];
    for (final m in list) {
      if (tombstones != null && tombstones.contains(m.id)) continue;
      if (pendingDeletes != null && pendingDeletes.contains(m.id)) continue;
      if (!isAdmin && m.isDeleted) continue;
      if (isAdmin && softDeleted != null && softDeleted.contains(m.id) && !m.isDeleted) {
        out.add(m.copyWith(isDeleted: true));
      } else {
        out.add(m);
      }
    }
    return out;
  }

  Future<void> loadMessages(int roomId, {bool loadOlder = false}) async {
    if (_loadingRooms.contains(roomId)) return;
    if (!loadOlder && (_messagesByRoom[roomId]?.isEmpty ?? true)) {
      await _restoreCachedMessages(roomId);
    }
    _loadingRooms.add(roomId);
    notifyListeners();

    final fetchEpoch = _roomSyncEpoch[roomId] ?? 0;
    try {
      final preExisting = _messagesByRoom[roomId] ?? const <ChatMessageModel>[];
      final preServerOnly = preExisting.where((m) => m.id > 0).toList();
      final beforeId =
          loadOlder && preServerOnly.isNotEmpty ? preServerOnly.first.id : null;
      final rawFetched = await _service.fetchMessages(
        roomId,
        beforeId: beforeId,
        limit: 30,
      );
      final decrypted = await _decryptListIfNeeded(roomId, rawFetched);
      final fetched = _applyDeletionGuards(roomId, decrypted);

      final currentExisting = _applyDeletionGuards(
        roomId,
        _messagesByRoom[roomId] ?? const <ChatMessageModel>[],
      );
      final epochChanged = (_roomSyncEpoch[roomId] ?? 0) != fetchEpoch;

      if (loadOlder && currentExisting.isNotEmpty) {
        final merged = <int, ChatMessageModel>{
          for (final m in fetched) m.id: m,
          for (final m in currentExisting) m.id: m,
        };
        final sorted = _applyDeletionGuards(roomId, merged.values.toList())
          ..sort((a, b) => a.id.compareTo(b.id));
        _messagesByRoom[roomId] = sorted;
      } else {
        final pending = currentExisting.where((m) => m.id < 0);
        final maxFetchedId = fetched.isNotEmpty ? fetched.last.id : 0;
        final merged = <int, ChatMessageModel>{
          for (final m in fetched) m.id: m,
          if (epochChanged)
            for (final m in currentExisting)
              if (m.id > 0 && (fetched.isEmpty || m.id > maxFetchedId)) m.id: m,
          for (final m in pending) m.id: m,
        };
        final sorted = _applyDeletionGuards(roomId, merged.values.toList())
          ..sort((a, b) => a.id.compareTo(b.id));
        _messagesByRoom[roomId] = sorted;
      }
      _hasMoreOlderByRoom[roomId] = rawFetched.length >= 30;
      _isOffline = false;
      _errorMessage = null;
      unawaited(_persistCachedMessages(roomId));
    } on ChatApiException catch (e) {
      _handleBlockedError(e);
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

  void reconnectRealtime() => _realtime.reconnectNow();

  void _connectRealtime() {
    final s = _session;
    final key = s?.realtimeKey;
    final cluster = s?.realtimeCluster;
    if (s == null ||
        key == null ||
        key.isEmpty ||
        cluster == null ||
        cluster.isEmpty) {
      return;
    }
    _realtimeSub ??= _realtime.events.listen(
      (evt) => unawaited(handleRealtimeEvent(evt)),
    );
    unawaited(
      _realtime.connect(
        key: key,
        cluster: cluster,
        authProvider: (socketId, channel) => _service.authenticateRealtimeChannel(
          socketId: socketId,
          channelName: channel,
        ),
      ),
    );
    for (final r in _rooms) {
      _realtime.subscribe('private-room-${r.id}');
    }
    if (s.isAdmin) {
      _realtime.subscribe('private-inbox-admin');
    }
  }

  @visibleForTesting
  Future<void> handleRealtimeEvent(PusherEvent evt) async {
    if (evt.event == 'inbox.updated') {
      unawaited(refreshRooms());
      return;
    }

    if (evt.event == 'room.typing') {
      final roomId = _parseRoomId(evt);
      final userId = (evt.data['user_id'] as num?)?.toInt() ??
          int.tryParse(evt.data['user_id']?.toString() ?? '');
      final userName = (evt.data['user_name'] ?? '').toString().trim();
      if (roomId == null ||
          userId == null ||
          userName.isEmpty ||
          userId == _session?.userId) {
        return;
      }
      final roomTyping = _typingUsersByRoom.putIfAbsent(roomId, () => {});
      roomTyping[userId] = (name: userName, at: DateTime.now());
      _typingExpiryTimer?.cancel();
      _typingExpiryTimer = Timer(const Duration(seconds: 4), () {
        final cutoff = DateTime.now().subtract(const Duration(seconds: 4));
        var changed = false;
        _typingUsersByRoom.forEach((_, map) {
          final before = map.length;
          map.removeWhere((_, v) => !v.at.isAfter(cutoff));
          if (map.length != before) changed = true;
        });
        if (changed) notifyListeners();
      });
      notifyListeners();
      return;
    }

    if (evt.event == 'room.updated') {
      final roomId = _parseRoomId(evt);
      final action = evt.data['action']?.toString();
      if (action == 'settings') {
        unawaited(refreshRooms());
      } else if (action == 'poll_vote' && roomId != null) {
        final msgId = (evt.data['id'] as num?)?.toInt() ??
            int.tryParse(evt.data['id']?.toString() ?? '');
        final rawCounts = evt.data['counts'];
        if (msgId != null && rawCounts is List) {
          final counts = rawCounts
              .map((c) => c is num ? c.toInt() : (int.tryParse(c.toString()) ?? 0))
              .toList(growable: false);
          final list = _messagesByRoom[roomId];
          if (list != null) {
            _messagesByRoom[roomId] = list
                .map((m) => (m.id == msgId && m.pollPayload != null)
                    ? m.copyWith(pollPayload: m.pollPayload!.copyWith(counts: counts))
                    : m)
                .toList(growable: false);
            notifyListeners();
          }
        }
      }
      if (roomId != null && action == 'read') {
        final readerId = (evt.data['reader_id'] as num?)?.toInt() ??
            int.tryParse(evt.data['reader_id']?.toString() ?? '');
        final lastReadId = (evt.data['last_read_message_id'] as num?)?.toInt() ??
            int.tryParse(evt.data['last_read_message_id']?.toString() ?? '');
        if (readerId == null || readerId != _session?.userId) {
          final existing = _messagesByRoom[roomId];
          if (existing != null && existing.isNotEmpty) {
            final nowUtc = DateTime.now().toUtc();
            _messagesByRoom[roomId] = existing.map((m) {
              if (m.senderId == _session?.userId &&
                  (lastReadId == null || m.id <= lastReadId)) {
                return m.copyWith(
                  readAt: m.readAt ?? nowUtc,
                  readCount: m.readCount > 0 ? m.readCount : 1,
                );
              }
              return m;
            }).toList(growable: false);
            notifyListeners();
          }
        }
      }
      if (roomId != null && _activeRoomId == roomId) {
        final forceFull = action == 'purged' ||
            action == 'edited' ||
            action == 'reaction' ||
            action == 'read';
        unawaited(pollNow(roomId, forceFullWindow: forceFull));
      }
      return;
    }

    if (evt.event == 'room.deleted') {
      final roomId = _parseRoomId(evt);
      final msgId = (evt.data['id'] as num?)?.toInt() ??
          int.tryParse(evt.data['id']?.toString() ?? '');
      if (roomId == null || msgId == null) return;
      final hardDeleted = evt.data['hard_deleted'] == true;
      _bumpRoomSyncEpoch(roomId);
      if (hardDeleted || _session?.isAdmin != true) {
        _recordTombstone(roomId, msgId);
      } else {
        _softDeletedMessageIdsByRoom.putIfAbsent(roomId, () => <int>{}).add(msgId);
      }
      final list = _messagesByRoom[roomId];
      if (list == null) return;
      if (hardDeleted || _session?.isAdmin != true) {
        _messagesByRoom[roomId] =
            list.where((m) => m.id != msgId).toList(growable: false);
      } else {
        _messagesByRoom[roomId] = list
            .map((m) => m.id == msgId ? m.copyWith(isDeleted: true) : m)
            .toList(growable: false);
      }
      notifyListeners();
      unawaited(_persistCachedMessages(roomId));
      return;
    }

    if (evt.event == 'room.message') {
      final rawMsg = evt.data['message'];
      if (rawMsg is! Map) return;
      var msg = ChatMessageModel.fromJson(rawMsg.cast<String, dynamic>());
      final roomId = msg.roomId;
      if (_tombstonedMessageIdsByRoom[roomId]?.contains(msg.id) == true ||
          _pendingDeleteMessageIdsByRoom[roomId]?.contains(msg.id) == true) {
        return;
      }
      final decrypted = await _decryptListIfNeeded(roomId, [msg]);
      msg = decrypted.first;

      final existing = _messagesByRoom[roomId] ?? const <ChatMessageModel>[];
      if (!existing.any((m) => m.id == msg.id)) {
        final sorted = _applyDeletionGuards(roomId, [...existing, msg])
          ..sort((a, b) => a.id.compareTo(b.id));
        _messagesByRoom[roomId] = sorted;
        _bumpRoomSyncEpoch(roomId);
        unawaited(_persistCachedMessages(roomId));
      }
      final prevSeen = _lastSeenMessageIdByRoom[roomId] ?? 0;
      if (msg.id > prevSeen) {
        _lastSeenMessageIdByRoom[roomId] = msg.id;
      }

      if (roomId != _activeRoomId && msg.senderId != _session?.userId) {
        _unreadRoomIds.add(roomId);
        final room = _findRoom(roomId);
        final preview = msg.isImageMessage
            ? '📷 Mengirim gambar'
            : (msg.isDocumentMessage
                ? '📄 Mengirim dokumen'
                : (msg.isApiKeyGrant
                    ? '🔑 Mengirim API Key'
                    : (msg.isPollMessage
                        ? '📊 Polling: ${msg.content}'
                        : msg.content)));
        final title = (room?.isDm == true)
            ? msg.senderName
            : (room?.title.isNotEmpty == true ? room!.title : 'Grup Komunitas');
        final body = (room?.isDm == true) ? preview : '${msg.senderName}: $preview';
        unawaited(
          NotificationService().showChatMessageNotification(
            id: 30000 + roomId,
            title: title,
            body: body,
            payload: jsonEncode({'type': 'chat_message', 'room_id': roomId}),
          ),
        );
      }
      notifyListeners();
    }
  }

  int? _parseRoomId(PusherEvent evt) {
    final fromData = (evt.data['room_id'] as num?)?.toInt() ??
        int.tryParse(evt.data['room_id']?.toString() ?? '');
    if (fromData != null) return fromData;
    final m = RegExp(r'^private-room-(\d+)$').firstMatch(evt.channel);
    return m != null ? int.tryParse(m.group(1)!) : null;
  }

  void startPollingRoom(int roomId) {
    if (_activeRoomId == roomId && _pollTimer != null) return;
    stopPolling();
    _activeRoomId = roomId;
    _pollTickCount = 0;
    _realtime.subscribe('private-room-$roomId');
    _markRoomSeenLocally(roomId, notify: true);
    unawaited(loadMessages(roomId));
    _pollTimer = Timer.periodic(
      Duration(seconds: _realtime.isConnected ? 6 : 2),
      (_) => _pollDelta(roomId),
    );
  }

  void _markRoomSeenLocally(int roomId, {bool notify = false}) {
    final removed = _unreadRoomIds.remove(roomId);
    final latestId = _findRoom(roomId)?.lastMessageId;
    if (latestId != null) {
      _lastSeenMessageIdByRoom[roomId] = latestId;
    }
    if (notify && removed) {
      notifyListeners();
    }
  }

  void stopPolling({int? forRoomId}) {
    if (forRoomId != null && _activeRoomId != forRoomId) return;
    _pollTimer?.cancel();
    _pollTimer = null;
    _activeRoomId = null;
  }

  Future<void> pollNow(int roomId, {bool forceFullWindow = false}) =>
      _pollDelta(roomId, forceFullWindow: forceFullWindow);

  bool _messagesChanged(
    List<ChatMessageModel> prev,
    List<ChatMessageModel> next,
  ) {
    if (prev.length != next.length) return true;
    for (var i = 0; i < prev.length; i++) {
      final a = prev[i];
      final b = next[i];
      if (a.id != b.id ||
          a.isDeleted != b.isDeleted ||
          a.content != b.content ||
          a.editedAt != b.editedAt ||
          a.readAt != b.readAt ||
          a.reactions.length != b.reactions.length ||
          a.pollPayload?.totalVotes != b.pollPayload?.totalVotes ||
          a.pollPayload?.myVote != b.pollPayload?.myVote) {
        return true;
      }
    }
    return false;
  }

  Future<void> _pollDelta(int roomId, {bool forceFullWindow = false}) async {
    if (_activeRoomId != roomId || _isPollingDelta) return;
    _isPollingDelta = true;
    _pollTickCount++;
    final prevOffline = _isOffline;
    final fetchEpoch = _roomSyncEpoch[roomId] ?? 0;
    try {
      final preExisting = _messagesByRoom[roomId] ?? const <ChatMessageModel>[];
      final preServerOnly = preExisting.where((m) => m.id > 0).toList();
      final isFullWindowSync = forceFullWindow || _pollTickCount % 2 == 0;
      final afterId = (!isFullWindowSync && preServerOnly.isNotEmpty)
          ? preServerOnly.last.id
          : null;
      final rawDelta = await _service.fetchMessages(
        roomId,
        afterId: afterId,
        limit: isFullWindowSync ? 30 : 50,
      );
      final decrypted = await _decryptListIfNeeded(roomId, rawDelta);
      final delta = _applyDeletionGuards(roomId, decrypted);

      final currentExisting = _messagesByRoom[roomId] ?? const <ChatMessageModel>[];
      final guardedExisting = _applyDeletionGuards(roomId, currentExisting);
      final hasOlderOnServer = rawDelta.length >= 30;
      final epochChanged = (_roomSyncEpoch[roomId] ?? 0) != fetchEpoch;

      _isOffline = false;
      if (delta.isNotEmpty) {
        final minDeltaId = delta.first.id;
        final maxDeltaId = delta.last.id;
        final deltaIds = {for (final m in delta) m.id};
        final merged = <int, ChatMessageModel>{
          for (final m in guardedExisting)
            if (!isFullWindowSync ||
                m.id < 0 ||
                (hasOlderOnServer && m.id < minDeltaId) ||
                deltaIds.contains(m.id) ||
                (epochChanged && m.id > maxDeltaId))
              m.id: m,
          for (final m in delta) m.id: m,
        };
        final sorted = _applyDeletionGuards(roomId, merged.values.toList())
          ..sort((a, b) => a.id.compareTo(b.id));
        if (_messagesChanged(currentExisting, sorted)) {
          _messagesByRoom[roomId] = sorted;
          unawaited(_persistCachedMessages(roomId));
          notifyListeners();
          return;
        }
      } else if (isFullWindowSync) {
        if (!epochChanged && guardedExisting.any((m) => m.id > 0)) {
          final pendingOnly =
              guardedExisting.where((m) => m.id < 0).toList(growable: false);
          _messagesByRoom[roomId] = pendingOnly;
          unawaited(_persistCachedMessages(roomId));
          notifyListeners();
          return;
        }
        if (_messagesChanged(currentExisting, guardedExisting)) {
          _messagesByRoom[roomId] = guardedExisting;
          unawaited(_persistCachedMessages(roomId));
          notifyListeners();
          return;
        }
      }
      if (prevOffline != _isOffline) {
        notifyListeners();
      }
    } on ChatApiException catch (e) {
      if (_handleBlockedError(e)) {
        notifyListeners();
        return;
      }
      if (e.code == 'NETWORK_ERROR' && !_isOffline) {
        _isOffline = true;
        notifyListeners();
      }
    } catch (_) {
    } finally {
      _isPollingDelta = false;
    }
  }

  Future<String?> sendTextMessage(
    int roomId,
    String content, {
    ChatMessageModel? replyTo,
    List<ChatMentionEntry> mentions = const [],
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
      mentions: mentions,
      createdAt: DateTime.now(),
      sendStatus: ChatSendStatus.sending,
    );
    _appendMessage(roomId, optimistic);
    _isSending = true;
    notifyListeners();

    try {
      final serverMsg = await _service.sendMessage(
        roomId,
        content: trimmed,
        replyToId: replyTo?.id,
        metadata: mentions.isNotEmpty
            ? {'mentions': mentions.map((m) => m.toJson()).toList(growable: false)}
            : null,
        isEncrypted: false,
      );
      _replaceMessage(roomId, tempId, serverMsg);
      _bumpRoomSyncEpoch(roomId);
      _recordSlowModeCooldown(roomId);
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
    _uploadProgress = 0.0;
    notifyListeners();

    try {
      final msg = await _service.sendImageMessage(
        roomId,
        filePath: filePath,
        caption: caption,
        onProgress: (p) {
          _uploadProgress = p;
          notifyListeners();
        },
      );
      _appendMessage(roomId, msg);
      _bumpRoomSyncEpoch(roomId);
      _recordSlowModeCooldown(roomId);
      _isOffline = false;
      unawaited(_persistCachedMessages(roomId));
      return null;
    } on ChatApiException catch (e) {
      _isOffline = e.code == 'NETWORK_ERROR';
      return e.message;
    } finally {
      _isSending = false;
      _uploadProgress = null;
      notifyListeners();
    }
  }

  Future<String?> sendDocumentMessage(
    int roomId, {
    required String filePath,
    String? originalName,
    String caption = '',
  }) async {
    if (_isSending) return null;
    _isSending = true;
    _uploadProgress = 0.0;
    notifyListeners();

    try {
      final msg = await _service.sendDocumentMessage(
        roomId,
        filePath: filePath,
        originalName: originalName,
        caption: caption,
        onProgress: (p) {
          _uploadProgress = p;
          notifyListeners();
        },
      );
      _appendMessage(roomId, msg);
      _bumpRoomSyncEpoch(roomId);
      _recordSlowModeCooldown(roomId);
      _isOffline = false;
      unawaited(_persistCachedMessages(roomId));
      return null;
    } on ChatApiException catch (e) {
      _isOffline = e.code == 'NETWORK_ERROR';
      return e.message;
    } finally {
      _isSending = false;
      _uploadProgress = null;
      notifyListeners();
    }
  }

  Future<String> downloadDocumentToCache(
    int roomId,
    ChatDocumentPayload doc,
  ) async {
    final tempDir = await getTemporaryDirectory();
    final cacheDir = Directory('${tempDir.path}/chat_docs');
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    final localFile = File('${cacheDir.path}/${doc.filename}');
    if (await localFile.exists() && await localFile.length() > 0) {
      return localFile.path;
    }
    return _service.downloadMediaFile(doc.filename, roomId, localFile.path);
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
      _bumpRoomSyncEpoch(roomId);
      _recordSlowModeCooldown(roomId);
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

    ChatMessageModel? previousMsg;
    final list = _messagesByRoom[roomId];
    if (list != null) {
      for (final m in list) {
        if (m.id == messageId) {
          previousMsg = m;
          break;
        }
      }
      _messagesByRoom[roomId] =
          list.where((m) => m.id != messageId).toList(growable: false);
    }
    _pendingDeleteMessageIdsByRoom.putIfAbsent(roomId, () => <int>{}).add(messageId);
    _bumpRoomSyncEpoch(roomId);
    notifyListeners();

    try {
      await _service.deleteMessage(messageId);
      _recordTombstone(roomId, messageId);
      unawaited(_persistCachedMessages(roomId));
      return null;
    } on ChatApiException catch (e) {
      _pendingDeleteMessageIdsByRoom[roomId]?.remove(messageId);
      if (e.code == 'MESSAGE_NOT_FOUND') {
        _recordTombstone(roomId, messageId);
        unawaited(_persistCachedMessages(roomId));
        return null;
      }
      if (previousMsg != null &&
          _tombstonedMessageIdsByRoom[roomId]?.contains(messageId) != true) {
        final current = _messagesByRoom[roomId] ?? const <ChatMessageModel>[];
        if (!current.any((m) => m.id == messageId)) {
          final restored = [...current, previousMsg]
            ..sort((a, b) => a.id.compareTo(b.id));
          _messagesByRoom[roomId] = restored;
        }
        notifyListeners();
      }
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
      _bumpRoomSyncEpoch(roomId);
      final list = _messagesByRoom[roomId];
      if (list != null) {
        for (final m in list) {
          if (m.senderId == userId && m.id > 0) {
            _recordTombstone(roomId, m.id);
          }
        }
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

  Future<String?> editMessage(int roomId, int messageId, String newContent) async {
    try {
      await _service.editMessage(messageId, newContent.trim());
      final list = _messagesByRoom[roomId];
      if (list != null) {
        _messagesByRoom[roomId] = list
            .map(
              (m) => m.id == messageId
                  ? m.copyWith(content: newContent.trim(), editedAt: DateTime.now())
                  : m,
            )
            .toList(growable: false);
        notifyListeners();
      }
      return null;
    } on ChatApiException catch (e) {
      return e.message;
    }
  }

  Future<void> toggleReaction(int roomId, int messageId, String emoji) async {
    try {
      final updated = await _service.toggleReaction(messageId, emoji);
      final list = _messagesByRoom[roomId];
      if (list != null) {
        _messagesByRoom[roomId] = list
            .map((m) => m.id == messageId ? m.copyWith(reactions: updated) : m)
            .toList(growable: false);
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> markRoomRead(int roomId) {
    _rooms = _rooms
        .map((r) => r.id == roomId ? r.copyWith(unreadCount: 0) : r)
        .toList(growable: false);
    _markRoomSeenLocally(roomId, notify: true);
    return _service.markRoomRead(roomId);
  }
  Future<void> notifyTyping(int roomId) => _service.notifyTyping(roomId);

  Future<String?> pinMessage(int roomId, int? messageId) async {
    try {
      await _service.pinMessage(roomId, messageId);
      await refreshRooms();
      return null;
    } on ChatApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> setDisappearSeconds(int roomId, int? seconds) async {
    try {
      await _service.setDisappearSeconds(roomId, seconds);
      await refreshRooms();
      return null;
    } on ChatApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> updateRoomSettings(
    int roomId, {
    int? slowModeSeconds,
    bool? announcementsOnly,
  }) async {
    try {
      await _service.updateRoomSettings(
        roomId,
        slowModeSeconds: slowModeSeconds,
        announcementsOnly: announcementsOnly,
      );
      await refreshRooms();
      return null;
    } on ChatApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> sendPoll(
    int roomId, {
    required String question,
    required List<String> options,
  }) async {
    if (_isSending) return null;
    _isSending = true;
    notifyListeners();
    try {
      final msg = await _service.sendPollMessage(
        roomId,
        question: question,
        options: options,
      );
      _appendMessage(roomId, msg);
      _bumpRoomSyncEpoch(roomId);
      _recordSlowModeCooldown(roomId);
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

  Future<String?> votePoll(
    int roomId,
    int messageId,
    int optionIndex,
  ) async {
    try {
      final res = await _service.votePoll(messageId, optionIndex);
      final list = _messagesByRoom[roomId];
      if (list != null) {
        _messagesByRoom[roomId] = list
            .map((m) => (m.id == messageId && m.pollPayload != null)
                ? m.copyWith(
                    pollPayload: m.pollPayload!.copyWith(
                      counts: res.counts,
                      myVote: res.myVote,
                      clearMyVote: res.myVote == null,
                    ),
                  )
                : m)
            .toList(growable: false);
        notifyListeners();
        unawaited(_persistCachedMessages(roomId));
      }
      return null;
    } on ChatApiException catch (e) {
      return e.message;
    }
  }

  Future<void> consumeApiKeyMessage(int roomId, int messageId) async {
    _recordTombstone(roomId, messageId);
    _bumpRoomSyncEpoch(roomId);
    await _service.consumeApiKeyMessage(messageId);
    final list = _messagesByRoom[roomId];
    if (list != null) {
      _messagesByRoom[roomId] =
          list.where((m) => m.id != messageId).toList(growable: false);
      notifyListeners();
      unawaited(_persistCachedMessages(roomId));
    }
  }

  void _startPresenceHeartbeatIfNeeded() {
    if (!_enablePresenceHeartbeat ||
        !_isAppForeground ||
        _session == null ||
        _isBlockedFromApp ||
        _presenceHeartbeatTimer != null) {
      return;
    }
    final jitterSeconds = 35 + Random().nextInt(6);
    _presenceHeartbeatTimer = Timer(Duration(seconds: jitterSeconds), () {
      _presenceHeartbeatTimer = null;
      if (!_isAppForeground || _session == null || _isBlockedFromApp) return;
      unawaited(
        reportActivity(
          activity: _lastActivity,
          course: _lastCourse,
          section: _lastSection,
          status: 'online',
        ),
      );
      _startPresenceHeartbeatIfNeeded();
    });
  }

  void _stopPresenceHeartbeat() {
    _presenceHeartbeatTimer?.cancel();
    _presenceHeartbeatTimer = null;
  }

  void setAppForeground(bool isForeground) {
    if (_isAppForeground == isForeground) return;
    _isAppForeground = isForeground;
    if (isForeground) {
      if (_session != null && !_isBlockedFromApp) {
        _startRoomsWatcherIfNeeded();
        _startPresenceHeartbeatIfNeeded();
        unawaited(
          reportActivity(
            activity: _lastActivity,
            course: _lastCourse,
            section: _lastSection,
            status: 'online',
          ),
        );
      } else if (_session == null &&
          !_isInitializing &&
          !_isBlockedFromApp &&
          _lastNim != null &&
          _lastNim!.isNotEmpty) {
        unawaited(retryInitialize());
      }
    } else {
      _stopPresenceHeartbeat();
      _roomsWatchTimer?.cancel();
      _roomsWatchTimer = null;
      if (_session != null && !_isBlockedFromApp) {
        unawaited(
          reportActivity(
            activity: _lastActivity,
            course: _lastCourse,
            section: _lastSection,
            status: 'offline',
          ),
        );
      }
    }
  }

  Future<void> reportActivity({
    required String activity,
    String? course,
    String? section,
    String status = 'online',
  }) async {
    _lastActivity = activity;
    _lastCourse = course;
    _lastSection = section;
    if (_session == null) return;
    try {
      await _service.sendPresenceHeartbeat(
        activity: activity,
        course: course,
        section: section,
        status: status,
      );
    } on ChatApiException catch (e) {
      if (_handleBlockedError(e)) {
        notifyListeners();
      }
    }
  }

  Future<AdminDashboardData> fetchAdminDashboard() =>
      _service.fetchAdminDashboard();

  Future<({List<ChatMessageReader> readers, String? error})> fetchMessageReaders(
    int messageId,
  ) async {
    try {
      final readers = await _service.fetchMessageReaders(messageId);
      return (readers: readers, error: null);
    } on ChatApiException catch (e) {
      return (readers: const <ChatMessageReader>[], error: e.message);
    } catch (_) {
      return (
        readers: const <ChatMessageReader>[],
        error: 'Gagal memuat daftar pembaca pesan.',
      );
    }
  }

  Future<List<ChatMentionCandidate>> searchMentionables(
    int roomId, {
    String query = '',
  }) async {
    try {
      return await _service.fetchMentionables(roomId, query: query);
    } catch (_) {
      return const [];
    }
  }

  Future<({AdminUserDetailData? data, String? error})> fetchAdminUserDetail(
    int userId,
  ) async {
    try {
      final data = await _service.fetchAdminUserDetail(userId);
      return (data: data, error: null);
    } on ChatApiException catch (e) {
      if (_handleBlockedError(e)) {
        notifyListeners();
      }
      return (data: null, error: e.message);
    } catch (_) {
      return (data: null, error: 'Gagal memuat detail profil pengguna.');
    }
  }

  Future<String?> setUserBlocked(
    int userId, {
    required bool blocked,
    String? reason,
  }) async {
    try {
      await _service.setUserBlocked(userId, blocked: blocked, reason: reason);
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
    _stopPresenceHeartbeat();
    _typingExpiryTimer?.cancel();
    _typingExpiryTimer = null;
    _roomsWatchTimer?.cancel();
    _roomsWatchTimer = null;
    _realtimeSub?.cancel();
    _realtimeSub = null;
    _realtime.dispose();
    super.dispose();
  }
}
