import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/core/services/notification_service.dart';
import 'package:unpam_mobile/features/chat/data/chat_service.dart';
import 'package:unpam_mobile/features/chat/domain/models/chat_models.dart';
import 'package:unpam_mobile/features/chat/presentation/providers/chat_provider.dart';

class _FakeRoomsChatService extends ChatService {
  List<ChatRoomModel> nextRooms = const [];

  @override
  Future<ChatUserSession> ensureSession({
    required String nim,
    required String name,
    String? publicKey,
    ChatProfileSyncPayload? profile,
    String? deviceModel,
    String? appVersion,
  }) async {
    return const ChatUserSession(
      userId: 1,
      nim: '20240001',
      name: 'Saya',
      role: 'user',
    );
  }

  @override
  Future<List<ChatRoomModel>> fetchRooms() async => nextRooms;

  @override
  Future<List<ChatMessageModel>> fetchMessages(
    int roomId, {
    int? afterId,
    int? beforeId,
    String? query,
    int limit = 30,
  }) async =>
      const [];

  @override
  Future<void> markRoomRead(int roomId) async {}
}

void main() {
  final sentNotifications = <({int id, String title, String body, String? payload})>[];

  setUp(() {
    sentNotifications.clear();
    NotificationService().debugChatNotificationSender = ({
      required int id,
      required String title,
      required String body,
      String? payload,
    }) async {
      sentNotifications.add((id: id, title: title, body: body, payload: payload));
      return true;
    };
  });

  tearDown(() {
    NotificationService().debugChatNotificationSender = null;
  });

  test('ChatRoomModel.fromJson parses last_message metadata', () {
    final room = ChatRoomModel.fromJson({
      'id': '5',
      'type': 'group',
      'title': 'Grup Komunitas',
      'last_message_id': '101',
      'last_sender_id': '9',
      'last_sender_name': 'Budi',
      'last_message_type': 'text',
      'last_message_preview': 'Halo semua',
    });

    expect(room.lastMessageId, 101);
    expect(room.lastSenderId, 9);
    expect(room.lastSenderName, 'Budi');
    expect(room.lastMessageType, 'text');
  });

  test('ChatProvider notifies on new DM and Komunitas messages and tracks unread',
      () async {
    final service = _FakeRoomsChatService();
    service.nextRooms = const [
      ChatRoomModel(
        id: 1,
        type: 'group',
        title: 'Grup Komunitas UNPAM',
        lastMessageId: 10,
        lastSenderId: 2,
        lastSenderName: 'Ani',
        lastMessageType: 'text',
        lastMessagePreview: 'Pesan lama',
      ),
      ChatRoomModel(
        id: 2,
        type: 'dm',
        ownerNim: '20240001',
        title: 'Chat Admin',
        lastMessageId: 20,
        lastSenderId: 99,
        lastSenderName: 'Admin',
        lastMessageType: 'text',
        lastMessagePreview: 'Halo',
      ),
    ];

    final provider = ChatProvider(service, enableRoomsWatcher: false);
    await provider.initialize(nim: '20240001', name: 'Saya');

    // Initial seed should not fire notifications.
    expect(sentNotifications, isEmpty);
    expect(provider.unreadRoomCount, 0);

    // New DM message from Admin (userId 99 != 1) + new Komunitas message from Budi (userId 3 != 1)
    service.nextRooms = const [
      ChatRoomModel(
        id: 1,
        type: 'group',
        title: 'Grup Komunitas UNPAM',
        lastMessageId: 11,
        lastSenderId: 3,
        lastSenderName: 'Budi',
        lastMessageType: 'text',
        lastMessagePreview: 'Ada tugas baru guys',
      ),
      ChatRoomModel(
        id: 2,
        type: 'dm',
        ownerNim: '20240001',
        title: 'Chat Admin',
        lastMessageId: 21,
        lastSenderId: 99,
        lastSenderName: 'Admin',
        lastMessageType: 'text',
        lastMessagePreview: 'Silakan cek API key kamu',
      ),
    ];
    await provider.refreshRooms();

    expect(sentNotifications.length, 2);
    expect(sentNotifications[0].title, 'Grup Komunitas UNPAM');
    expect(sentNotifications[0].body, 'Budi: Ada tugas baru guys');
    expect(sentNotifications[1].title, 'Admin');
    expect(sentNotifications[1].body, 'Silakan cek API key kamu');
    expect(provider.unreadRoomCount, 2);

    // Own message should not notify.
    service.nextRooms = const [
      ChatRoomModel(
        id: 1,
        type: 'group',
        title: 'Grup Komunitas UNPAM',
        lastMessageId: 12,
        lastSenderId: 1,
        lastSenderName: 'Saya',
        lastMessageType: 'text',
        lastMessagePreview: 'Oke siap',
      ),
      ChatRoomModel(
        id: 2,
        type: 'dm',
        ownerNim: '20240001',
        title: 'Chat Admin',
        lastMessageId: 21,
        lastSenderId: 99,
        lastSenderName: 'Admin',
        lastMessageType: 'text',
        lastMessagePreview: 'Silakan cek API key kamu',
      ),
    ];
    await provider.refreshRooms();
    expect(sentNotifications.length, 2);

    // Opening / marking room 1 read clears its unread badge.
    await provider.markRoomRead(1);
    expect(provider.unreadRoomCount, 1);

    // Active room (room 2) should not notify when polling.
    provider.startPollingRoom(2);
    expect(provider.unreadRoomCount, 0);

    service.nextRooms = const [
      ChatRoomModel(
        id: 1,
        type: 'group',
        title: 'Grup Komunitas UNPAM',
        lastMessageId: 12,
        lastSenderId: 1,
        lastSenderName: 'Saya',
        lastMessageType: 'text',
        lastMessagePreview: 'Oke siap',
      ),
      ChatRoomModel(
        id: 2,
        type: 'dm',
        ownerNim: '20240001',
        title: 'Chat Admin',
        lastMessageId: 22,
        lastSenderId: 99,
        lastSenderName: 'Admin',
        lastMessageType: 'text',
        lastMessagePreview: 'Sama-sama',
      ),
    ];
    await provider.refreshRooms();
    expect(sentNotifications.length, 2);

    await Future<void>.delayed(Duration.zero);
    provider.dispose();
  });

  test('ChatMessageModel parses is_deleted and copyWith(isDeleted)', () {
    final msg = ChatMessageModel.fromJson({
      'id': '77',
      'room_id': '1',
      'sender_id': '5',
      'sender_nim': '20240005',
      'sender_name': 'Budi',
      'sender_role': 'user',
      'content': 'Pesan rahasia',
      'message_type': 'text',
      'is_deleted': 1,
      'created_at': '2026-12-13T03:00:00Z',
    });

    expect(msg.isDeleted, isTrue);
    expect(msg.content, 'Pesan rahasia');

    final active = msg.copyWith(isDeleted: false);
    expect(active.isDeleted, isFalse);
  });

  test('Admin deleteMessage removes message for everyone', () async {
    final service = _AntiDeleteChatService(isAdmin: true);
    final provider = ChatProvider(service, enableRoomsWatcher: false);
    await provider.initialize(nim: '00000001', name: 'Admin');
    await provider.loadMessages(1);

    expect(provider.messagesFor(1).length, 1);
    await provider.deleteMessage(1, 55);
    expect(provider.messagesFor(1), isEmpty);

    provider.dispose();
  });

  test('Regular user deleteMessage removes message from list', () async {
    final service = _AntiDeleteChatService(isAdmin: false);
    final provider = ChatProvider(service, enableRoomsWatcher: false);
    await provider.initialize(nim: '20240001', name: 'User');
    await provider.loadMessages(1);

    expect(provider.messagesFor(1).length, 1);
    await provider.deleteMessage(1, 55);
    expect(provider.messagesFor(1), isEmpty);

    provider.dispose();
  });

  test('initialize preloads group room and filters deleted messages for users',
      () async {
    final service = _PreloadAndFilterChatService();
    final provider = ChatProvider(service, enableRoomsWatcher: false);
    await provider.initialize(nim: '20240001', name: 'User');
    await Future<void>.delayed(Duration.zero);

    final msgs = provider.messagesFor(1);
    expect(msgs.length, 1);
    expect(msgs.first.id, 101);
    expect(msgs.first.content, 'Pesan aktif');

    provider.dispose();
  });

  test('stopPolling(forRoomId) only stops polling for matching active room',
      () async {
    final service = _PreloadAndFilterChatService();
    final provider = ChatProvider(service, enableRoomsWatcher: false);
    provider.startPollingRoom(2);
    expect(provider.activeRoomId, 2);
    expect(provider.isPollingActiveRoom, isTrue);

    provider.stopPolling(forRoomId: 1);
    expect(provider.activeRoomId, 2);
    expect(provider.isPollingActiveRoom, isTrue);

    provider.stopPolling(forRoomId: 2);
    expect(provider.activeRoomId, isNull);
    expect(provider.isPollingActiveRoom, isFalse);

    await Future<void>.delayed(Duration.zero);
    provider.dispose();
  });
}

class _AntiDeleteChatService extends ChatService {
  final bool isAdmin;
  _AntiDeleteChatService({required this.isAdmin});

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
      userId: 1,
      nim: nim,
      name: name,
      role: isAdmin ? 'admin' : 'user',
    );
  }

  @override
  Future<List<ChatRoomModel>> fetchRooms() async => const [
        ChatRoomModel(id: 1, type: 'group', title: 'Grup Komunitas'),
      ];

  @override
  Future<List<ChatMessageModel>> fetchMessages(
    int roomId, {
    int? afterId,
    int? beforeId,
    String? query,
    int limit = 30,
  }) async =>
      [
        ChatMessageModel(
          id: 55,
          roomId: 1,
          senderId: 1,
          senderNim: '20240001',
          senderName: 'User',
          senderRole: 'user',
          content: 'Halo admin',
          messageType: 'text',
          createdAt: DateTime.utc(2026, 12, 13, 3, 0),
        ),
      ];

  @override
  Future<void> deleteMessage(int messageId) async {}
}

class _PreloadAndFilterChatService extends ChatService {
  @override
  Future<ChatUserSession> ensureSession({
    required String nim,
    required String name,
    String? publicKey,
    ChatProfileSyncPayload? profile,
    String? deviceModel,
    String? appVersion,
  }) async {
    return const ChatUserSession(
      userId: 1,
      nim: '20240001',
      name: 'User',
      role: 'user',
    );
  }

  @override
  Future<List<ChatRoomModel>> fetchRooms() async => const [
        ChatRoomModel(id: 1, type: 'group', title: 'Grup Komunitas'),
      ];

  @override
  Future<List<ChatMessageModel>> fetchMessages(
    int roomId, {
    int? afterId,
    int? beforeId,
    String? query,
    int limit = 30,
  }) async =>
      [
        ChatMessageModel(
          id: 100,
          roomId: 1,
          senderId: 2,
          senderNim: '20240002',
          senderName: 'Budi',
          senderRole: 'user',
          content: 'Pesan sudah dihapus',
          messageType: 'text',
          isDeleted: true,
          createdAt: DateTime.utc(2026, 12, 13, 3, 0),
        ),
        ChatMessageModel(
          id: 101,
          roomId: 1,
          senderId: 2,
          senderNim: '20240002',
          senderName: 'Budi',
          senderRole: 'user',
          content: 'Pesan aktif',
          messageType: 'text',
          isDeleted: false,
          createdAt: DateTime.utc(2026, 12, 13, 3, 1),
        ),
      ];
}
