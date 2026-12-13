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
}
