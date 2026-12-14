import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/features/chat/data/chat_e2ee_service.dart';
import 'package:unpam_mobile/features/chat/data/chat_service.dart';
import 'package:unpam_mobile/features/chat/data/pusher_realtime_client.dart';
import 'package:unpam_mobile/features/chat/domain/models/chat_models.dart';
import 'package:unpam_mobile/features/chat/presentation/providers/chat_provider.dart';
import 'package:unpam_mobile/features/chat/presentation/screens/chat_room_screen.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

class _FakeChatE2eeService extends ChatE2eeService {
  @override
  Future<String> getPublicKeyBase64() async => '';
}

class _FakeChatService extends ChatService {
  List<ChatRoomModel> roomsToReturn;
  List<ChatMessageModel> messagesToReturn;
  int? lastVotedMessageId;
  int? lastVotedOptionIndex;

  _FakeChatService({
    this.roomsToReturn = const [],
    this.messagesToReturn = const [],
  });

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
      userId: 10,
      nim: nim,
      name: name,
      role: 'user',
    );
  }

  @override
  Future<List<ChatRoomModel>> fetchRooms() async => roomsToReturn;

  @override
  Future<List<ChatMessageModel>> fetchMessages(
    int roomId, {
    int? afterId,
    int? beforeId,
    String? query,
    int limit = 30,
  }) async {
    return messagesToReturn;
  }

  @override
  Future<String?> getAccessToken() async => 'fake-token';

  @override
  Future<void> markRoomRead(int roomId) async {}

  @override
  Future<({List<int> counts, int? myVote})> votePoll(
    int messageId,
    int optionIndex,
  ) async {
    lastVotedMessageId = messageId;
    lastVotedOptionIndex = optionIndex;
    return (counts: [1, 0], myVote: optionIndex);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('ChatRoomModel.fromJson parses slow_mode_seconds and announcements_only', () {
    final room = ChatRoomModel.fromJson({
      'id': 1,
      'type': 'group',
      'title': 'Grup Komunitas',
      'slow_mode_seconds': 15,
      'announcements_only': 1,
    });
    expect(room.slowModeSeconds, 15);
    expect(room.announcementsOnly, isTrue);

    final roomBool = ChatRoomModel.fromJson({
      'id': 2,
      'type': 'group',
      'title': 'Grup 2',
      'slow_mode_seconds': '30',
      'announcements_only': false,
    });
    expect(roomBool.slowModeSeconds, 30);
    expect(roomBool.announcementsOnly, isFalse);
  });

  test('ChatMessageModel.fromJson parses poll message into ChatPollPayload', () {
    final msg = ChatMessageModel.fromJson({
      'id': 99,
      'room_id': 1,
      'sender_id': 2,
      'sender_nim': '2024001',
      'sender_name': 'Budi',
      'sender_role': 'user',
      'content': 'Kapan kumpul?',
      'message_type': 'poll',
      'metadata_json': '{"question":"Kapan kumpul?","options":["Sabtu","Minggu"]}',
      'poll_votes': {
        'counts': [3, 2],
        'my_vote': 0,
      },
      'created_at': '2026-12-13 08:00:00',
    });

    expect(msg.isPollMessage, isTrue);
    expect(msg.pollPayload, isNotNull);
    expect(msg.pollPayload!.question, 'Kapan kumpul?');
    expect(msg.pollPayload!.options, ['Sabtu', 'Minggu']);
    expect(msg.pollPayload!.counts, [3, 2]);
    expect(msg.pollPayload!.myVote, 0);
    expect(msg.pollPayload!.totalVotes, 5);
  });

  test('ChatProvider.handleRealtimeEvent updates typingUsersFor and ignores self', () async {
    final service = _FakeChatService();
    final provider = ChatProvider(
      service,
      e2ee: _FakeChatE2eeService(),
      enableRoomsWatcher: false,
    );
    await provider.initialize(nim: '2024001', name: 'Saya');

    await provider.handleRealtimeEvent(
      const PusherEvent(
        channel: 'private-room-1',
        event: 'room.typing',
        data: {'room_id': 1, 'user_id': 10, 'user_name': 'Saya'},
      ),
    );
    expect(provider.typingUsersFor(1), isEmpty);

    await provider.handleRealtimeEvent(
      const PusherEvent(
        channel: 'private-room-1',
        event: 'room.typing',
        data: {'room_id': 1, 'user_id': 22, 'user_name': 'Budi'},
      ),
    );
    expect(provider.typingUsersFor(1), ['Budi']);
    provider.dispose();
  });

  testWidgets('ChatRoomView locks input in Announcement Mode for non-admin', (tester) async {
    const room = ChatRoomModel(
      id: 1,
      type: 'group',
      title: 'Grup Komunitas',
      announcementsOnly: true,
    );
    final service = _FakeChatService(roomsToReturn: [room]);
    final provider = ChatProvider(
      service,
      e2ee: _FakeChatE2eeService(),
      enableRoomsWatcher: false,
    );
    await provider.initialize(nim: '2024001', name: 'Mahasiswa');

    await tester.pumpWidget(
      ChangeNotifierProvider<ChatProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(body: ChatRoomView(room: room)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Mode Pengumuman aktif — hanya Admin yang dapat mengirim pesan.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextField, 'Tulis pesan...'), findsNothing);
    provider.dispose();
  });

  testWidgets('ChatRoomView renders poll card and triggers votePoll on tap', (tester) async {
    const room = ChatRoomModel(
      id: 1,
      type: 'group',
      title: 'Grup Komunitas',
    );
    final pollMsg = ChatMessageModel(
      id: 55,
      roomId: 1,
      senderId: 2,
      senderNim: '2024002',
      senderName: 'Budi',
      senderRole: 'user',
      content: 'Pilih hari',
      messageType: 'poll',
      pollPayload: const ChatPollPayload(
        question: 'Pilih hari',
        options: ['Sabtu', 'Minggu'],
        counts: [0, 0],
      ),
      createdAt: DateTime(2026, 12, 13, 8, 0),
    );
    final service = _FakeChatService(
      roomsToReturn: [room],
      messagesToReturn: [pollMsg],
    );
    final provider = ChatProvider(
      service,
      e2ee: _FakeChatE2eeService(),
      enableRoomsWatcher: false,
    );
    await provider.initialize(nim: '2024001', name: 'Mahasiswa');

    await tester.pumpWidget(
      ChangeNotifierProvider<ChatProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(body: ChatRoomView(room: room)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('POLLING'), findsOneWidget);
    expect(find.text('Pilih hari'), findsOneWidget);
    expect(find.text('Sabtu'), findsOneWidget);

    await tester.tap(find.text('Sabtu'));
    await tester.pumpAndSettle();

    expect(service.lastVotedMessageId, 55);
    expect(service.lastVotedOptionIndex, 0);
    provider.dispose();
  });
}
