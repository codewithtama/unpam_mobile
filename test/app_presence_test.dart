import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/features/chat/data/chat_service.dart';
import 'package:unpam_mobile/features/chat/domain/models/chat_models.dart';
import 'package:unpam_mobile/features/chat/presentation/providers/chat_provider.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('initialize sends initial Beranda online heartbeat and starts timer',
      () async {
    final service = _PresenceTestChatService();
    final provider = ChatProvider(
      service,
      enableRoomsWatcher: false,
      enablePresenceHeartbeat: true,
    );

    await provider.initialize(nim: '20240001', name: 'Budi');
    await Future<void>.delayed(Duration.zero);

    expect(service.heartbeats, hasLength(1));
    expect(service.heartbeats.first.activity, 'Beranda');
    expect(service.heartbeats.first.status, 'online');
    expect(provider.isPresenceHeartbeatActive, isTrue);

    provider.dispose();
  });

  test('reportActivity before initialize preserves context until session ready',
      () async {
    final service = _PresenceTestChatService();
    final provider = ChatProvider(
      service,
      enableRoomsWatcher: false,
      enablePresenceHeartbeat: true,
    );

    await provider.reportActivity(
      activity: 'Mentari Forum',
      course: 'Pemrograman Mobile',
      section: 'Pertemuan 5',
    );
    expect(service.heartbeats, isEmpty);

    await provider.initialize(nim: '20240001', name: 'Budi');
    await Future<void>.delayed(Duration.zero);

    expect(service.heartbeats, hasLength(1));
    expect(service.heartbeats.first.activity, 'Mentari Forum');
    expect(service.heartbeats.first.course, 'Pemrograman Mobile');
    expect(service.heartbeats.first.section, 'Pertemuan 5');
    expect(service.heartbeats.first.status, 'online');

    provider.dispose();
  });

  test('setAppForeground toggles heartbeat timer and sends offline/online',
      () async {
    final service = _PresenceTestChatService();
    final provider = ChatProvider(
      service,
      enableRoomsWatcher: false,
      enablePresenceHeartbeat: true,
    );

    await provider.initialize(nim: '20240001', name: 'Budi');
    await provider.reportActivity(activity: 'Jadwal');
    service.heartbeats.clear();

    provider.setAppForeground(false);
    await Future<void>.delayed(Duration.zero);

    expect(provider.isAppForeground, isFalse);
    expect(provider.isPresenceHeartbeatActive, isFalse);
    expect(service.heartbeats.single.status, 'offline');
    expect(service.heartbeats.single.activity, 'Jadwal');

    service.heartbeats.clear();
    provider.setAppForeground(true);
    await Future<void>.delayed(Duration.zero);

    expect(provider.isAppForeground, isTrue);
    expect(provider.isPresenceHeartbeatActive, isTrue);
    expect(service.heartbeats.single.status, 'online');
    expect(service.heartbeats.single.activity, 'Jadwal');

    provider.dispose();
  });

  test('setAppForeground(true) retries initialize when previous init failed',
      () async {
    final service = _PresenceTestChatService()..failEnsureSession = true;
    final provider = ChatProvider(
      service,
      enableRoomsWatcher: false,
      enablePresenceHeartbeat: true,
    );

    await provider.initialize(nim: '20240001', name: 'Budi');
    expect(provider.session, isNull);

    provider.setAppForeground(false);
    service.failEnsureSession = false;
    provider.setAppForeground(true);
    await Future<void>.delayed(Duration.zero);

    expect(provider.session, isNotNull);
    expect(service.heartbeats, isNotEmpty);
    expect(service.heartbeats.last.status, 'online');

    provider.dispose();
  });
}

class _RecordedHeartbeat {
  final String activity;
  final String? course;
  final String? section;
  final String status;

  const _RecordedHeartbeat({
    required this.activity,
    this.course,
    this.section,
    required this.status,
  });
}

class _PresenceTestChatService extends ChatService {
  bool failEnsureSession = false;
  final List<_RecordedHeartbeat> heartbeats = [];

  @override
  Future<ChatUserSession> ensureSession({
    required String nim,
    required String name,
    String? publicKey,
    ChatProfileSyncPayload? profile,
    String? deviceModel,
    String? appVersion,
  }) async {
    if (failEnsureSession) {
      throw const ChatApiException('NETWORK_ERROR', 'Offline');
    }
    return ChatUserSession(
      userId: 10,
      nim: nim,
      name: name,
      role: 'user',
    );
  }

  @override
  Future<List<ChatRoomModel>> fetchRooms() async => const [
        ChatRoomModel(id: 1, type: 'group', title: 'Komunitas'),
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

  @override
  Future<void> sendPresenceHeartbeat({
    required String activity,
    String? course,
    String? section,
    String status = 'online',
  }) async {
    heartbeats.add(
      _RecordedHeartbeat(
        activity: activity,
        course: course,
        section: section,
        status: status,
      ),
    );
  }
}
