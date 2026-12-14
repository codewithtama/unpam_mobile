import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/core/services/notification_service.dart';
import 'package:unpam_mobile/features/chat/data/chat_e2ee_service.dart';
import 'package:unpam_mobile/features/chat/data/chat_service.dart';
import 'package:unpam_mobile/features/chat/data/pusher_realtime_client.dart';
import 'package:unpam_mobile/features/chat/domain/models/chat_models.dart';
import 'package:unpam_mobile/features/chat/presentation/providers/chat_provider.dart';

class _FakeE2ee extends ChatE2eeService {
  @override
  Future<String> getPublicKeyBase64() async => '';
}

class _FakeRealtimeChatService extends ChatService {
  final String role;
  _FakeRealtimeChatService({this.role = 'user'});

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
      role: role,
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
      const [];
}

void main() {
  final notifs = <({int id, String title, String body, String? payload})>[];

  setUp(() {
    notifs.clear();
    NotificationService().debugChatNotificationSender = ({
      required int id,
      required String title,
      required String body,
      String? payload,
    }) async {
      notifs.add((id: id, title: title, body: body, payload: payload));
      return true;
    };
  });

  tearDown(() {
    NotificationService().debugChatNotificationSender = null;
  });

  test('room.message adds message immediately and fires notification',
      () async {
    final provider = ChatProvider(
      _FakeRealtimeChatService(role: 'user'),
      e2ee: _FakeE2ee(),
      enableRoomsWatcher: false,
    );
    await provider.initialize(nim: '20240001', name: 'Saya');

    await provider.handleRealtimeEvent(
      const PusherEvent(
        channel: 'private-room-1',
        event: 'room.message',
        data: {
          'message': {
            'id': 501,
            'room_id': 1,
            'sender_id': 2,
            'sender_nim': '20240002',
            'sender_name': 'Budi',
            'sender_role': 'user',
            'content': 'Halo real-time!',
            'message_type': 'text',
            'is_deleted': 0,
            'created_at': '2026-12-13T04:00:00Z',
          },
        },
      ),
    );

    expect(provider.messagesFor(1).length, 1);
    expect(provider.messagesFor(1).first.content, 'Halo real-time!');
    expect(provider.unreadRoomCount, 1);
    expect(notifs.length, 1);
    expect(notifs.first.title, 'Grup Komunitas');
    expect(notifs.first.body, 'Budi: Halo real-time!');

    await Future<void>.delayed(Duration.zero);
    provider.dispose();
  });

  test('room.deleted soft-delete hides for user, marks isDeleted for Admin',
      () async {
    const msgEvent = PusherEvent(
      channel: 'private-room-1',
      event: 'room.message',
      data: {
        'message': {
          'id': 600,
          'room_id': 1,
          'sender_id': 2,
          'sender_nim': '20240002',
          'sender_name': 'Budi',
          'sender_role': 'user',
          'content': 'Pesan yang akan dihapus',
          'message_type': 'text',
          'is_deleted': 0,
          'created_at': '2026-12-13T04:00:00Z',
        },
      },
    );

    final userProvider = ChatProvider(
      _FakeRealtimeChatService(role: 'user'),
      e2ee: _FakeE2ee(),
      enableRoomsWatcher: false,
    );
    await userProvider.initialize(nim: '20240001', name: 'User');
    await userProvider.handleRealtimeEvent(msgEvent);
    expect(userProvider.messagesFor(1).length, 1);

    await userProvider.handleRealtimeEvent(
      const PusherEvent(
        channel: 'private-room-1',
        event: 'room.deleted',
        data: {'id': 600, 'room_id': 1, 'hard_deleted': false},
      ),
    );
    expect(userProvider.messagesFor(1), isEmpty);
    await Future<void>.delayed(Duration.zero);
    userProvider.dispose();

    final adminProvider = ChatProvider(
      _FakeRealtimeChatService(role: 'admin'),
      e2ee: _FakeE2ee(),
      enableRoomsWatcher: false,
    );
    await adminProvider.initialize(nim: '00000001', name: 'Admin');
    await adminProvider.handleRealtimeEvent(msgEvent);
    expect(adminProvider.messagesFor(1).length, 1);

    await adminProvider.handleRealtimeEvent(
      const PusherEvent(
        channel: 'private-room-1',
        event: 'room.deleted',
        data: {'id': 600, 'room_id': 1, 'hard_deleted': false},
      ),
    );
    expect(adminProvider.messagesFor(1).length, 1);
    expect(adminProvider.messagesFor(1).first.isDeleted, isTrue);

    await adminProvider.handleRealtimeEvent(
      const PusherEvent(
        channel: 'private-room-1',
        event: 'room.deleted',
        data: {'id': 600, 'room_id': 1, 'hard_deleted': true},
      ),
    );
    expect(adminProvider.messagesFor(1), isEmpty);
    await Future<void>.delayed(Duration.zero);
    adminProvider.dispose();
  });
}
