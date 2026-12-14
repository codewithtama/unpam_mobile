import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/features/chat/data/chat_service.dart';
import 'package:unpam_mobile/features/chat/data/pusher_realtime_client.dart';
import 'package:unpam_mobile/features/chat/domain/models/chat_models.dart';
import 'package:unpam_mobile/features/chat/presentation/providers/chat_provider.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  ChatMessageModel makeMsg(
    int id, {
    int roomId = 1,
    int senderId = 10,
    String content = 'Halo',
    bool isDeleted = false,
  }) {
    return ChatMessageModel(
      id: id,
      roomId: roomId,
      senderId: senderId,
      senderNim: '20240001',
      senderName: 'User',
      senderRole: 'user',
      content: content,
      messageType: 'text',
      isDeleted: isDeleted,
      createdAt: DateTime.utc(2026, 12, 13, 12, 0),
    );
  }

  test('stale in-flight poll does not resurrect a deleted message', () async {
    final stalePollCompleter = Completer<List<ChatMessageModel>>();
    final service = _SyncTestChatService(
      rooms: const [ChatRoomModel(id: 1, type: 'group', title: 'Komunitas')],
      initialMessages: [makeMsg(101, content: 'A'), makeMsg(102, content: 'B')],
    );
    final provider = ChatProvider(service, enableRoomsWatcher: false);
    await provider.initialize(nim: '20240001', name: 'User');
    await provider.loadMessages(1);
    expect(provider.messagesFor(1).map((m) => m.id), [101, 102]);

    // Start polling room 1 (tick 1: delta after 102, then tick 2: full window).
    provider.startPollingRoom(1);
    // Let initial loadMessages settle, then trigger an in-flight poll that stalls.
    service.nextFetchCompleter = stalePollCompleter;
    final pollFuture = provider.pollNow(1, forceFullWindow: true);

    // Delete message 102 while the poll is still in flight.
    final err = await provider.deleteMessage(1, 102);
    expect(err, isNull);
    expect(provider.messagesFor(1).map((m) => m.id), [101]);

    // Now the stale poll resolves with the old server snapshot containing 102.
    stalePollCompleter.complete([
      makeMsg(101, content: 'A'),
      makeMsg(102, content: 'B'),
    ]);
    await pollFuture;

    // 102 must stay deleted.
    expect(provider.messagesFor(1).map((m) => m.id), [101]);
    provider.dispose();
  });

  test('stale in-flight loadMessages does not resurrect a deleted message',
      () async {
    final staleLoadCompleter = Completer<List<ChatMessageModel>>();
    final service = _SyncTestChatService(
      rooms: const [ChatRoomModel(id: 1, type: 'group', title: 'Komunitas')],
      initialMessages: [makeMsg(101), makeMsg(102)],
    );
    final provider = ChatProvider(service, enableRoomsWatcher: false);
    await provider.initialize(nim: '20240001', name: 'User');
    await provider.loadMessages(1);

    service.nextFetchCompleter = staleLoadCompleter;
    final loadFuture = provider.loadMessages(1);

    final err = await provider.deleteMessage(1, 102);
    expect(err, isNull);
    expect(provider.messagesFor(1).map((m) => m.id), [101]);

    staleLoadCompleter.complete([makeMsg(101), makeMsg(102)]);
    await loadFuture;

    expect(provider.messagesFor(1).map((m) => m.id), [101]);
    provider.dispose();
  });

  test('delayed Pusher room.message after deleteMessage is ignored', () async {
    final service = _SyncTestChatService(
      rooms: const [ChatRoomModel(id: 2, type: 'dm', title: 'DM')],
      initialMessages: [makeMsg(201, roomId: 2)],
    );
    final provider = ChatProvider(service, enableRoomsWatcher: false);
    await provider.initialize(nim: '20240001', name: 'User');
    await provider.loadMessages(2);

    await provider.deleteMessage(2, 201);
    expect(provider.messagesFor(2), isEmpty);

    await provider.handleRealtimeEvent(
      const PusherEvent(
        channel: 'private-room-2',
        event: 'room.message',
        data: {
          'message': {
            'id': 201,
            'room_id': 2,
            'sender_id': 10,
            'sender_nim': '20240001',
            'sender_name': 'User',
            'sender_role': 'user',
            'content': 'Zombie',
            'message_type': 'text',
            'is_deleted': 0,
            'created_at': '2026-12-13T12:00:00Z',
          },
        },
      ),
    );

    expect(provider.messagesFor(2), isEmpty);
    provider.dispose();
  });

  test('room.deleted before loadMessages prevents message from appearing',
      () async {
    final service = _SyncTestChatService(
      rooms: const [ChatRoomModel(id: 1, type: 'group', title: 'Komunitas')],
      initialMessages: [makeMsg(101), makeMsg(102)],
    );
    final provider = ChatProvider(service, enableRoomsWatcher: false);
    await provider.initialize(nim: '20240001', name: 'User');

    await provider.handleRealtimeEvent(
      const PusherEvent(
        channel: 'private-room-1',
        event: 'room.deleted',
        data: {'id': 101, 'room_id': 1, 'hard_deleted': false},
      ),
    );

    await provider.loadMessages(1);
    expect(provider.messagesFor(1).map((m) => m.id), [102]);
    provider.dispose();
  });

  test(
      'deleting oldest message in room with <30 messages removes it on full-window sync',
      () async {
    final service = _SyncTestChatService(
      rooms: const [ChatRoomModel(id: 1, type: 'group', title: 'Komunitas')],
      initialMessages: [makeMsg(10), makeMsg(11), makeMsg(12)],
    );
    final provider = ChatProvider(service, enableRoomsWatcher: false);
    await provider.initialize(nim: '20240001', name: 'User');
    provider.startPollingRoom(1);
    await Future<void>.delayed(Duration.zero);
    expect(provider.messagesFor(1).map((m) => m.id), [10, 11, 12]);

    // Simulate another user deleting the oldest message (id: 10) on server.
    service.serverMessages = [makeMsg(11), makeMsg(12)];
    await provider.pollNow(1, forceFullWindow: true);

    expect(provider.messagesFor(1).map((m) => m.id), [11, 12]);
    provider.dispose();
  });

  test('optimistic delete rolls back on network error and succeeds on 404',
      () async {
    final deleteCompleter = Completer<void>();
    final service = _SyncTestChatService(
      rooms: const [ChatRoomModel(id: 1, type: 'group', title: 'Komunitas')],
      initialMessages: [makeMsg(50, content: 'Keep me')],
    );
    final provider = ChatProvider(service, enableRoomsWatcher: false);
    await provider.initialize(nim: '20240001', name: 'User');
    await provider.loadMessages(1);

    service.nextDeleteCompleter = deleteCompleter;
    final deleteFuture = provider.deleteMessage(1, 50);

    // Immediately hidden optimistically.
    expect(provider.messagesFor(1), isEmpty);

    // Fail with network error -> should roll back.
    deleteCompleter.completeError(
      const ChatApiException('NETWORK_ERROR', 'Offline'),
    );
    final err = await deleteFuture;
    expect(err, 'Offline');
    expect(provider.messagesFor(1).map((m) => m.id), [50]);

    // Now simulate MESSAGE_NOT_FOUND (already deleted on server) -> idempotent success.
    service.deleteError =
        const ChatApiException('MESSAGE_NOT_FOUND', 'Message not found.');
    final err2 = await provider.deleteMessage(1, 50);
    expect(err2, isNull);
    expect(provider.messagesFor(1), isEmpty);
    provider.dispose();
  });

  test('Admin Anti-Delete keeps isDeleted=true even if stale poll returns false',
      () async {
    final stalePoll = Completer<List<ChatMessageModel>>();
    final service = _SyncTestChatService(
      isAdmin: true,
      rooms: const [ChatRoomModel(id: 1, type: 'group', title: 'Komunitas')],
      initialMessages: [makeMsg(77, content: 'Rahasia', isDeleted: false)],
    );
    final provider = ChatProvider(service, enableRoomsWatcher: false);
    await provider.initialize(nim: '00000001', name: 'Admin');
    provider.startPollingRoom(1);
    await Future<void>.delayed(Duration.zero);

    service.nextFetchCompleter = stalePoll;
    final pollFuture = provider.pollNow(1, forceFullWindow: true);

    await provider.handleRealtimeEvent(
      const PusherEvent(
        channel: 'private-room-1',
        event: 'room.deleted',
        data: {'id': 77, 'room_id': 1, 'hard_deleted': false},
      ),
    );
    expect(provider.messagesFor(1).single.isDeleted, isTrue);

    stalePoll.complete([makeMsg(77, content: 'Rahasia', isDeleted: false)]);
    await pollFuture;

    expect(provider.messagesFor(1).single.isDeleted, isTrue);
    provider.dispose();
  });

  test('room.updated purged triggers full-window sync and removes purged user messages',
      () async {
    final service = _SyncTestChatService(
      rooms: const [ChatRoomModel(id: 1, type: 'group', title: 'Komunitas')],
      initialMessages: [
        makeMsg(1, senderId: 10, content: 'A'),
        makeMsg(2, senderId: 99, content: 'Spam'),
      ],
    );
    final provider = ChatProvider(service, enableRoomsWatcher: false);
    await provider.initialize(nim: '20240001', name: 'User');
    provider.startPollingRoom(1);
    await Future<void>.delayed(Duration.zero);
    expect(provider.messagesFor(1).map((m) => m.id), [1, 2]);

    service.serverMessages = [makeMsg(1, senderId: 10, content: 'A')];
    await provider.handleRealtimeEvent(
      const PusherEvent(
        channel: 'private-room-1',
        event: 'room.updated',
        data: {'action': 'purged', 'room_id': 1},
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(provider.messagesFor(1).map((m) => m.id), [1]);
    provider.dispose();
  });
}

class _SyncTestChatService extends ChatService {
  final bool isAdmin;
  final List<ChatRoomModel> rooms;
  List<ChatMessageModel> serverMessages;
  Completer<List<ChatMessageModel>>? nextFetchCompleter;
  Completer<void>? nextDeleteCompleter;
  ChatApiException? deleteError;

  _SyncTestChatService({
    this.isAdmin = false,
    required this.rooms,
    required List<ChatMessageModel> initialMessages,
  }) : serverMessages = List<ChatMessageModel>.from(initialMessages);

  @override
  Future<ChatUserSession> ensureSession({
    required String nim,
    required String name,
    String? publicKey,
    ChatProfileSyncPayload? profile,
    String? deviceModel,
    String? appVersion,
  }) async {
    return ChatUserSession(
      userId: isAdmin ? 1 : 10,
      nim: nim,
      name: name,
      role: isAdmin ? 'admin' : 'user',
    );
  }

  @override
  Future<List<ChatRoomModel>> fetchRooms() async => rooms;

  @override
  Future<List<ChatMessageModel>> fetchMessages(
    int roomId, {
    int? afterId,
    int? beforeId,
    String? query,
    int limit = 30,
  }) async {
    final completer = nextFetchCompleter;
    if (completer != null) {
      nextFetchCompleter = null;
      return completer.future;
    }
    var list = serverMessages.where((m) => m.roomId == roomId).toList();
    if (afterId != null) {
      list = list.where((m) => m.id > afterId).toList();
    }
    if (beforeId != null) {
      list = list.where((m) => m.id < beforeId).toList();
    }
    return list;
  }

  @override
  Future<void> deleteMessage(int messageId) async {
    final completer = nextDeleteCompleter;
    if (completer != null) {
      nextDeleteCompleter = null;
      return completer.future;
    }
    if (deleteError != null) {
      final err = deleteError!;
      deleteError = null;
      throw err;
    }
    serverMessages = serverMessages.where((m) => m.id != messageId).toList();
  }
}
