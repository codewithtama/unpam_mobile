import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/academic/data/academic_portal_service.dart';
import 'package:unpam_mobile/features/academic/data/my_unpam_session.dart';
import 'package:unpam_mobile/features/academic/presentation/providers/academic_portal_provider.dart';
import 'package:unpam_mobile/features/chat/data/chat_e2ee_service.dart';
import 'package:unpam_mobile/features/chat/data/chat_service.dart';
import 'package:unpam_mobile/features/chat/domain/models/chat_models.dart';
import 'package:unpam_mobile/features/chat/presentation/providers/chat_provider.dart';
import 'package:unpam_mobile/features/chat/presentation/screens/chat_hub_screen.dart';
import 'package:unpam_mobile/features/chat/presentation/screens/chat_room_screen.dart';
import 'package:unpam_mobile/features/portal/presentation/widgets/portal_bottom_nav.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

class _FakeChatE2eeService extends ChatE2eeService {
  @override
  Future<String> getPublicKeyBase64() async => '';
}

class _WidgetTestChatService extends ChatService {
  final List<ChatMessageModel> messages;

  _WidgetTestChatService({this.messages = const []});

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
      role: 'admin',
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
      messages;

  @override
  Future<void> markRoomRead(int roomId) async {}

  @override
  Future<String?> getAccessToken() async => null;

  @override
  Future<void> sendPresenceHeartbeat({
    required String activity,
    String? course,
    String? section,
    String status = 'online',
  }) async {}
}

void main() {
  testWidgets('PortalBottomNav renders unread badge and hides when Chat active',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          bottomNavigationBar: PortalBottomNav(
            currentIndex: 0,
            onDestinationSelected: (_) {},
            chatUnreadCount: 3,
          ),
        ),
      ),
    );
    expect(find.text('3'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          bottomNavigationBar: PortalBottomNav(
            currentIndex: 0,
            onDestinationSelected: (_) {},
            chatUnreadCount: 12,
          ),
        ),
      ),
    );
    expect(find.text('9+'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          bottomNavigationBar: PortalBottomNav(
            currentIndex: 4,
            onDestinationSelected: (_) {},
            chatUnreadCount: 3,
          ),
        ),
      ),
    );
    expect(find.text('3'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          bottomNavigationBar: PortalBottomNav(
            currentIndex: 0,
            onDestinationSelected: (_) {},
            chatUnreadCount: 0,
          ),
        ),
      ),
    );
    expect(find.text('0'), findsNothing);
  });

  testWidgets('ChatRoomView renders Anti-Delete badge for deleted messages',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final deletedMsg = ChatMessageModel(
      id: 99,
      roomId: 1,
      senderId: 2,
      senderNim: '20240002',
      senderName: 'Budi',
      senderRole: 'user',
      content: 'Pesan rahasia yang dihapus',
      messageType: 'text',
      isDeleted: true,
      createdAt: DateTime.utc(2026, 12, 13, 3, 15),
    );

    final provider = ChatProvider(
      _WidgetTestChatService(messages: [deletedMsg]),
      e2ee: _FakeChatE2eeService(),
      enableRoomsWatcher: false,
    );
    await provider.initialize(nim: '00000001', name: 'Admin');

    await tester.pumpWidget(
      ChangeNotifierProvider<ChatProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: ChatRoomView(
              room: ChatRoomModel(
                id: 1,
                type: 'group',
                title: 'Grup Komunitas',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Pesan dihapus (Anti-Delete)'), findsNothing);
    expect(find.byIcon(Icons.block_rounded), findsOneWidget);
    expect(find.text('Pesan rahasia yang dihapus'), findsOneWidget);
    expect(find.text('dihapus • '), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    provider.dispose();
  });

  testWidgets(
      'ChatHubScreen hides Mode Admin icon and opens dialog on long-press',
      (tester) async {
    final chatProvider = ChatProvider(
      _WidgetTestChatService(),
      enableRoomsWatcher: false,
    );
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.getInstance();
    final portalProvider = AcademicPortalProvider(
      AcademicPortalService(MyUnpamSession(storage), storage),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatProvider>.value(value: chatProvider),
          ChangeNotifierProvider<AcademicPortalProvider>.value(
            value: portalProvider,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const ChatHubScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byIcon(Icons.admin_panel_settings_outlined), findsNothing);

    await tester.longPress(find.text('Chat & Bantuan'));
    await tester.pumpAndSettle();

    expect(find.text('Aktivasi Mode Admin'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    chatProvider.dispose();
    portalProvider.dispose();
  });

  testWidgets('ChatHubScreen tapping ADMIN badge opens exit confirmation',
      (tester) async {
    final service = _AdminExitWidgetTestChatService();
    final chatProvider = ChatProvider(
      service,
      e2ee: _FakeChatE2eeService(),
      enableRoomsWatcher: false,
    );
    await chatProvider.initialize(nim: '00000001', name: 'Admin');

    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.getInstance();
    final portalProvider = AcademicPortalProvider(
      AcademicPortalService(MyUnpamSession(storage), storage),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatProvider>.value(value: chatProvider),
          ChangeNotifierProvider<AcademicPortalProvider>.value(
            value: portalProvider,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const ChatHubScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('ADMIN'), findsOneWidget);
    await tester.tap(find.text('ADMIN'));
    await tester.pumpAndSettle();

    expect(find.text('Keluar dari Mode Admin?'), findsOneWidget);
    await tester.tap(find.text('Keluar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(chatProvider.session?.isAdmin, isFalse);
    expect(find.text('ADMIN'), findsNothing);

    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    chatProvider.dispose();
    portalProvider.dispose();
  });
}

class _AdminExitWidgetTestChatService extends _WidgetTestChatService {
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
}
