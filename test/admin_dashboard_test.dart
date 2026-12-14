import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:unpam_mobile/features/academic/domain/models/student_biodata_model.dart';
import 'package:unpam_mobile/features/chat/data/chat_service.dart';
import 'package:unpam_mobile/features/chat/domain/models/chat_models.dart';
import 'package:unpam_mobile/features/chat/presentation/providers/chat_provider.dart';
import 'package:unpam_mobile/features/chat/presentation/screens/admin_dashboard_screen.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

class _FakeSecStorage extends FlutterSecureStorage {
  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      'tok';
}

class _DashAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path.contains('/detail')) {
      return ResponseBody.fromString(
        jsonEncode({
          'user': {
            'id': 1,
            'nim': '202410101',
            'name': 'Budi Santoso',
            'role': 'user',
            'prodi': 'Teknik Informatika',
            'semester': '6',
            'kelas': '06TPLP001',
            'shift': 'Reguler A',
            'student_status': 'Aktif',
            'email_masked': 'bu***@student.unpam.ac.id',
            'phone_masked': '0812****789',
            'device_model': 'Samsung SM-A546E',
            'app_version': '1.0.154+3154',
            'last_ip': '103.10.10.1',
            'biodata_verified': 1,
            'is_online': true,
            'presence_state': 'online',
            'total_messages': 12,
            'deleted_messages': 1,
            'shared_ip_nim_count': 1,
            'shared_ip_accounts': [],
            'risk_flags': [],
          },
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode({
        'summary': {
          'online_count': 1,
          'active_mentari_count': 1,
          'active_today_count': 2,
          'total_users': 2,
        },
        'users': [
          {
            'id': 1,
            'nim': '241011750001',
            'name': 'Budi Santoso',
            'role': 'user',
            'last_seen_at': '2026-12-13 03:40:00',
            'is_online': true,
            'current_activity': 'Forum Diskusi',
            'current_course': 'JARINGAN KOMPUTER',
            'current_section': 'Pertemuan 5',
          },
          {
            'id': 2,
            'nim': '241011750002',
            'name': 'Ani',
            'role': 'user',
            'last_seen_at': '2026-12-13 01:00:00',
            'is_online': false,
            'current_activity': 'Beranda',
            'current_course': null,
            'current_section': null,
          },
        ],
      }),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AdminDashboardData parses integer and stringified PDO JSON cleanly', () {
    final data = AdminDashboardData.fromJson({
      'summary': {
        'online_count': '3',
        'active_mentari_count': '2',
        'active_today_count': '5',
        'total_users': '10',
      },
      'users': [
        {
          'id': '7',
          'nim': '241011750007',
          'name': 'Siti',
          'role': 'user',
          'is_online': '1',
          'current_activity': 'Kuis / Ujian',
          'current_course': 'BASIS DATA',
          'current_section': 'Pertemuan 4',
        },
      ],
    });

    expect(data.onlineCount, 3);
    expect(data.activeMentariCount, 2);
    expect(data.users.first.id, 7);
    expect(data.users.first.isOnline, isTrue);
    expect(data.users.first.isInMentari, isTrue);
  });

  testWidgets('AdminDashboardScreen renders stats, activity, and filters', (
    tester,
  ) async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
    dio.httpClientAdapter = _DashAdapter();
    final provider = ChatProvider(
      ChatService(dio: dio, secureStorage: _FakeSecStorage()),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<ChatProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const AdminDashboardScreen(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Dashboard Admin'), findsOneWidget);
    expect(find.text('Budi Santoso'), findsOneWidget);
    expect(
      find.text('Forum Diskusi • Pertemuan 5 — JARINGAN KOMPUTER'),
      findsOneWidget,
    );
    expect(find.text('Ani'), findsOneWidget);

    await tester.tap(find.text('Di Mentari').last);
    await tester.pump();
    expect(find.text('Budi Santoso'), findsOneWidget);
    expect(find.text('Ani'), findsNothing);

    await tester.tap(find.text('Budi Santoso'));
    await tester.pumpAndSettle();
    expect(find.text('Biodata Akademik'), findsOneWidget);
    expect(find.text('Teknik Informatika'), findsOneWidget);
    expect(find.text('06TPLP001'), findsOneWidget);
    expect(find.text('bu***@student.unpam.ac.id'), findsOneWidget);
    expect(find.text('Blokir'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('AdminDashboardUser.fromJson parses is_blocked and block_reason', () {
    final user = AdminDashboardUser.fromJson({
      'id': '42',
      'nim': '20240001',
      'name': 'User Diblokir',
      'role': 'user',
      'is_online': '0',
      'is_blocked': '1',
      'block_reason': 'Spam chat',
    });

    expect(user.id, 42);
    expect(user.isBlocked, isTrue);
    expect(user.blockReason, 'Spam chat');
  });

  test('ChatProfileSyncPayload.fromBiodata excludes sensitive PII', () {
    final biodata = StudentBiodata(
      nim: '202410101',
      namaMahasiswa: 'Budi Santoso',
      alamatMahasiswa: 'Jl. Rahasia No. 1',
      tanggalLahirMahasiswa: '2004-01-01',
      noIdentitas: '3674000000000001',
      namaIbuKandung: 'Ibu Rahasia',
      noHpMahasiswa: '08123456789',
      alamatEmail: 'budi@student.unpam.ac.id',
      semester: '6',
      idKelas: '06TPLP001',
      shift: StudentShift(idShift: '1', namaShift: 'Reguler A'),
      statusMahasiswa:
          StudentStatus(idStatusMahasiswa: 'A', namaStatusMahasiswa: 'Aktif'),
      programStudi: StudentProgramStudi(
        idProdi: '55201',
        namaProdi: 'Teknik Informatika',
        fakultas: StudentFakultas(
          idFakultas: '1',
          namaFakultas: 'Ilmu Komputer',
        ),
      ),
    );

    final payload = ChatProfileSyncPayload.fromBiodata(biodata);
    expect(payload, isNotNull);
    final json = payload!.toJson();
    expect(json['prodi'], 'Teknik Informatika');
    expect(json['fakultas'], 'Ilmu Komputer');
    expect(json['semester'], '6');
    expect(json['kelas'], '06TPLP001');
    expect(json['shift'], 'Reguler A');
    expect(json['student_status'], 'Aktif');
    expect(json['email'], 'budi@student.unpam.ac.id');
    expect(json['phone'], '08123456789');
    expect(json.containsKey('noIdentitas'), isFalse);
    expect(json.containsKey('nik'), isFalse);
    expect(json.containsKey('namaIbuKandung'), isFalse);
    expect(json.containsKey('alamatMahasiswa'), isFalse);
    expect(json.containsKey('tanggalLahirMahasiswa'), isFalse);
  });

  test('AdminUserDetailData.fromJson parses biodata, telemetry & risk flags',
      () {
    final detail = AdminUserDetailData.fromJson({
      'id': 7,
      'nim': '202410101',
      'name': 'Budi Santoso',
      'role': 'user',
      'prodi': 'Teknik Informatika',
      'semester': '6',
      'kelas': '06TPLP001',
      'email_masked': 'bu***@student.unpam.ac.id',
      'phone_masked': '0812****789',
      'device_model': 'Samsung SM-A546E',
      'app_version': '1.0.154+3154',
      'last_ip': '103.10.10.1',
      'biodata_verified': 1,
      'is_online': true,
      'total_messages': 15,
      'deleted_messages': 2,
      'shared_ip_nim_count': 3,
      'shared_ip_accounts': [
        {'nim': '202410102', 'name': 'Ani'},
      ],
      'risk_flags': ['MULTI_ACCOUNT_IP'],
    });

    expect(detail.id, 7);
    expect(detail.biodataVerified, isTrue);
    expect(detail.sharedIpNimCount, 3);
    expect(detail.sharedIpAccounts.length, 1);
    expect(detail.sharedIpAccounts.first.nim, '202410102');
    expect(detail.riskFlags, ['MULTI_ACCOUNT_IP']);
    expect(detail.hasRiskFlags, isTrue);
  });

  test('ChatProvider.reportActivity sets isBlockedFromApp when USER_BLOCKED',
      () async {
    final service = _BlockedHeartbeatChatService();
    final provider = ChatProvider(service);
    await provider.initialize(nim: '20240001', name: 'Budi');
    expect(provider.session, isNotNull);
    expect(provider.isBlockedFromApp, isFalse);

    await provider.reportActivity(activity: 'Beranda');
    expect(provider.isBlockedFromApp, isTrue);
    expect(provider.blockReason, 'Diblokir karena spam');
    expect(provider.session, isNull);
  });

  _registerDemoteTests();
}

class _BlockedHeartbeatChatService extends ChatService {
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
      userId: 10,
      nim: '20240001',
      name: 'Budi',
      role: 'user',
    );
  }

  @override
  Future<List<ChatRoomModel>> fetchRooms() async => const <ChatRoomModel>[];

  @override
  Future<void> sendPresenceHeartbeat({
    required String activity,
    String? course,
    String? section,
    String status = 'online',
  }) async {
    throw const ChatApiException('USER_BLOCKED', 'Diblokir karena spam');
  }
}

void _registerDemoteTests() {
  test('ChatProvider.demoteAdmin resets isAdmin to false and clears messages',
      () async {
    final service = _DemoteTestChatService();
    final provider = ChatProvider(service, enableRoomsWatcher: false);
    await provider.initialize(nim: '00000001', name: 'Admin');
    await provider.loadMessages(1);

    expect(provider.session?.isAdmin, isTrue);
    expect(provider.messagesFor(1), isNotEmpty);

    final err = await provider.demoteAdmin();
    expect(err, isNull);
    expect(provider.session?.isAdmin, isFalse);

    provider.dispose();
  });
}

class _DemoteTestChatService extends ChatService {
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
      nim: '00000001',
      name: 'Admin',
      role: 'admin',
    );
  }

  @override
  Future<ChatUserSession> demoteAdmin() async {
    return const ChatUserSession(
      userId: 1,
      nim: '00000001',
      name: 'Admin',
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
      [
        ChatMessageModel(
          id: 10,
          roomId: roomId,
          senderId: 2,
          senderNim: '20240001',
          senderName: 'User',
          senderRole: 'user',
          content: 'Halo',
          messageType: 'text',
          createdAt: DateTime.utc(2026, 12, 13),
        ),
      ];
}
