import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_model_config.dart';
import 'package:unpam_mobile/features/chat/data/chat_service.dart';
import 'package:unpam_mobile/features/chat/domain/models/chat_models.dart';
import 'package:unpam_mobile/features/chat/presentation/providers/chat_provider.dart';
import 'package:unpam_mobile/features/chat/presentation/screens/chat_room_screen.dart';
import 'package:unpam_mobile/features/portal/presentation/widgets/portal_bottom_nav.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

class _FakeSecureStorage extends FlutterSecureStorage {
  final Map<String, String> _data = {
    'thepams_chat_access_token_v1': 'tok',
    'thepams_chat_refresh_token_v1': 'ref',
    'thepams_chat_device_secret_v1': '1234567890abcdef',
  };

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
      _data[key];
}

class _FakeAdapter implements HttpClientAdapter {
  final String longText;
  _FakeAdapter(this.longText);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/api/v1/rooms/1/messages' && options.method == 'GET') {
      return ResponseBody.fromString(
        jsonEncode({
          'messages': [
            {
              'id': 1,
              'room_id': 1,
              'sender_id': 99,
              'sender_nim': '241011750099',
              'sender_name': 'Admin',
              'sender_role': 'admin',
              'reply_to_id': 10,
              'reply_to_sender_name': 'Budi',
              'reply_to_content': 'Halo min',
              'content': longText,
              'message_type': 'text',
              'created_at': '2026-12-13 02:00:00',
            },
            {
              'id': 2,
              'room_id': 1,
              'sender_id': 99,
              'sender_nim': '241011750099',
              'sender_name': 'Admin',
              'sender_role': 'admin',
              'content': 'Mengirim API Key GROQ',
              'message_type': 'api_key_grant',
              'metadata_json':
                  '{"provider_id":"groq","api_key":"gsk_blackbox_test_1234","note":"Gratis"}',
              'created_at': '2026-12-13 02:01:00',
            },
          ],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    return ResponseBody.fromString('{}', 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Blackbox: Long message, quoted reply preview, and 1-tap Pasang API Key',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      final longText = List.filled(420, 'A').join();

      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
      dio.httpClientAdapter = _FakeAdapter(longText);
      final chatProvider = ChatProvider(
        ChatService(dio: dio, secureStorage: _FakeSecureStorage()),
      );

      const room = ChatRoomModel(
        id: 1,
        type: 'dm',
        ownerNim: '241011750001',
        title: 'Chat Admin',
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<StorageService>.value(value: storage),
            ChangeNotifierProvider<ChatProvider>.value(value: chatProvider),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: ChatRoomView(room: room)),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Quoted reply preview rendered
      expect(find.text('Budi'), findsOneWidget);
      expect(find.text('Halo min'), findsOneWidget);

      // Long message starts collapsed
      expect(find.text('Baca selengkapnya'), findsOneWidget);
      await tester.tap(find.text('Baca selengkapnya'));
      await tester.pump();
      expect(find.text('Ringkas'), findsOneWidget);

      // 1-tap API key install
      await tester.ensureVisible(find.text('Pasang API Key'));
      await tester.pump();
      expect(find.text('Pasang API Key'), findsOneWidget);
      await tester.tap(find.text('Pasang API Key'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        storage.getProviderApiKey(AiProviderType.groq),
        'gsk_blackbox_test_1234',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 4));
    },
  );

  testWidgets('Blackbox: PortalBottomNav renders 5 tabs with Chat at index 4', (
    tester,
  ) async {
    int? tappedIndex;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          bottomNavigationBar: PortalBottomNav(
            currentIndex: 3,
            onDestinationSelected: (idx) => tappedIndex = idx,
          ),
        ),
      ),
    );

    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    await tester.tap(find.text('Chat'));
    await tester.pump();
    expect(tappedIndex, 4);
  });
}
