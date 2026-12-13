import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_model_config.dart';
import 'package:unpam_mobile/features/chat/data/chat_service.dart';
import 'package:unpam_mobile/features/chat/domain/models/chat_models.dart';
import 'package:unpam_mobile/features/chat/presentation/providers/chat_provider.dart';

class _InMemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> _store = {};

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
      _store[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      _store.remove(key);
    } else {
      _store[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _store.remove(key);
  }
}

class _MockAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _MockAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(int status, Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Chat Whitebox Tests', () {
    test('ChatService handles 401 with single in-flight refresh & retry', () async {
      final storage = _InMemorySecureStorage();
      await storage.write(key: 'thepams_chat_access_token_v1', value: 'expired');
      await storage.write(key: 'thepams_chat_refresh_token_v1', value: 'ref_1');

      int refreshCalls = 0;
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
      dio.httpClientAdapter = _MockAdapter((opts) async {
        if (opts.path == '/api/v1/auth/refresh') {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return _jsonBody(200, {
            'access_token': 'fresh_access',
            'refresh_token': 'ref_2',
          });
        }
        if (opts.path == '/api/v1/rooms') {
          if (opts.headers['Authorization'] == 'Bearer expired') {
            return _jsonBody(401, {
              'error': {'code': 'TOKEN_EXPIRED', 'message': 'Expired'},
            });
          }
          return _jsonBody(200, {
            'rooms': [
              {'id': 1, 'type': 'group', 'title': 'Grup Komunitas'},
            ],
          });
        }
        return _jsonBody(404, {});
      });

      final service = ChatService(dio: dio, secureStorage: storage);
      final results = await Future.wait([
        service.fetchRooms(),
        service.fetchRooms(),
      ]);

      expect(refreshCalls, 1);
      expect(results[0].length, 1);
      expect(results[1].length, 1);
      expect(await service.getAccessToken(), 'fresh_access');
    });

    test('ChatService maps RATE_LIMITED, USER_MUTED, and DUPLICATE_SPAM errors', () async {
      final storage = _InMemorySecureStorage();
      await storage.write(key: 'thepams_chat_access_token_v1', value: 'ok');
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));

      for (final code in ['RATE_LIMITED', 'USER_MUTED', 'DUPLICATE_SPAM']) {
        dio.httpClientAdapter = _MockAdapter((_) async {
          return _jsonBody(code == 'USER_MUTED' ? 403 : 429, {
            'error': {'code': code, 'message': 'Blocked: $code'},
          });
        });
        final service = ChatService(dio: dio, secureStorage: storage);
        await expectLater(
          () => service.sendMessage(1, content: 'spam'),
          throwsA(
            isA<ChatApiException>().having((e) => e.code, 'code', code),
          ),
        );
      }
    });

    test('ChatService maps HTML 403 WAF response without leaking raw Dio error',
        () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
      final storage = _InMemorySecureStorage();
      await storage.write(key: 'thepams_chat_access_token_v1', value: 'ok');
      dio.httpClientAdapter = _MockAdapter((_) async {
        return ResponseBody.fromString(
          '<html><body>403 Forbidden</body></html>',
          403,
          headers: {
            Headers.contentTypeHeader: ['text/html'],
          },
        );
      });

      final service = ChatService(dio: dio, secureStorage: storage);
      await expectLater(
        () => service.fetchRooms(),
        throwsA(
          isA<ChatApiException>()
              .having((e) => e.code, 'code', 'HTTP_403')
              .having(
                (e) => e.message,
                'message',
                isNot(contains('validateStatus')),
              )
              .having((e) => e.message, 'message', contains('403')),
        ),
      );
    });

    test('ChatService decodes stringified JSON 403 error payload', () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
      final storage = _InMemorySecureStorage();
      dio.httpClientAdapter = _MockAdapter((_) async {
        return ResponseBody.fromString(
          jsonEncode({
            'error': {
              'code': 'DEVICE_MISMATCH',
              'message': 'Device secret mismatch',
            },
          }),
          403,
          headers: {
            Headers.contentTypeHeader: ['text/plain'],
          },
        );
      });

      final service = ChatService(dio: dio, secureStorage: storage);
      await expectLater(
        () => service.ensureSession(nim: '20240001', name: 'Budi'),
        throwsA(
          isA<ChatApiException>()
              .having((e) => e.code, 'code', 'DEVICE_MISMATCH')
              .having((e) => e.message, 'message', 'Device secret mismatch'),
        ),
      );
    });

    test('ChatMessageModel round-trip toJson/fromJson preserves replyTo & image', () {
      final original = ChatMessageModel(
        id: 42,
        roomId: 1,
        senderId: 7,
        senderNim: '241011750001',
        senderName: 'Budi',
        senderRole: 'user',
        replyToId: 40,
        replyToContent: 'Pesan lama',
        replyToSenderName: 'Ani',
        content: 'Siap setuju',
        messageType: 'text',
        createdAt: DateTime.utc(2026, 12, 13, 3, 0, 0),
      );

      final roundTrip = ChatMessageModel.fromJson(original.toJson());
      expect(roundTrip.id, 42);
      expect(roundTrip.replyToId, 40);
      expect(roundTrip.replyToContent, 'Pesan lama');
      expect(roundTrip.replyToSenderName, 'Ani');
      expect(roundTrip.content, 'Siap setuju');

      final broken = ChatMessageModel.fromJson({
        'id': 1,
        'room_id': 1,
        'sender_id': 1,
        'content': 'Halo',
        'message_type': 'api_key_grant',
        'metadata_json': '{not-valid-json',
        'created_at': '2026-12-13 02:00:00',
      });
      expect(broken.isApiKeyGrant, isFalse);
    });

    test('ChatProvider optimistic send -> failed -> retryMessage succeeds', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = _InMemorySecureStorage();
      await storage.write(key: 'thepams_chat_access_token_v1', value: 'ok');

      bool shouldFail = true;
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
      dio.httpClientAdapter = _MockAdapter((opts) async {
        if (opts.path == '/api/v1/rooms/1/messages' && opts.method == 'POST') {
          if (shouldFail) {
            return _jsonBody(429, {
              'error': {'code': 'RATE_LIMITED', 'message': 'Terlalu cepat'},
            });
          }
          return _jsonBody(201, {
            'message': {
              'id': 101,
              'room_id': 1,
              'sender_id': 1,
              'sender_name': 'Budi',
              'content': 'Halo retry',
              'message_type': 'text',
              'created_at': '2026-12-13 03:10:00',
            },
          });
        }
        return _jsonBody(200, {'messages': []});
      });

      final provider = ChatProvider(ChatService(dio: dio, secureStorage: storage));
      final err1 = await provider.sendTextMessage(1, 'Halo retry');
      expect(err1, 'Terlalu cepat');
      expect(provider.messagesFor(1).length, 1);
      expect(provider.messagesFor(1).first.sendStatus, ChatSendStatus.failed);

      shouldFail = false;
      final err2 = await provider.retryMessage(1, provider.messagesFor(1).first);
      expect(err2, isNull);
      expect(provider.messagesFor(1).length, 1);
      expect(provider.messagesFor(1).first.id, 101);
      expect(provider.messagesFor(1).first.sendStatus, ChatSendStatus.sent);
    });

    test('ChatProvider loadOlder deduplicates, caches locally, and purges user', () async {
      SharedPreferences.setMockInitialValues({});
      final appStorage = await StorageService.getInstance();
      final secStorage = _InMemorySecureStorage();
      await secStorage.write(key: 'thepams_chat_access_token_v1', value: 'ok');

      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
      dio.httpClientAdapter = _MockAdapter((opts) async {
        if (opts.path == '/api/v1/rooms/1/messages' && opts.method == 'GET') {
          final beforeId = opts.queryParameters['before_id'];
          if (beforeId == 10) {
            return _jsonBody(200, {
              'messages': [
                {
                  'id': 8,
                  'room_id': 1,
                  'sender_id': 2,
                  'sender_name': 'Spammer',
                  'content': 'Lama',
                  'message_type': 'text',
                  'created_at': '2026-12-13 01:00:00',
                },
                {
                  'id': 10,
                  'room_id': 1,
                  'sender_id': 3,
                  'sender_name': 'Budi',
                  'content': 'Duplikat',
                  'message_type': 'text',
                  'created_at': '2026-12-13 01:05:00',
                },
              ],
            });
          }
          return _jsonBody(200, {
            'messages': [
              {
                'id': 10,
                'room_id': 1,
                'sender_id': 3,
                'sender_name': 'Budi',
                'content': 'Baru',
                'message_type': 'text',
                'created_at': '2026-12-13 01:05:00',
              },
            ],
          });
        }
        return _jsonBody(200, {'purged': 1});
      });

      final provider = ChatProvider(ChatService(dio: dio, secureStorage: secStorage));
      await provider.loadMessages(1);
      expect(provider.messagesFor(1).map((m) => m.id).toList(), [10]);

      await provider.loadMessages(1, loadOlder: true);
      expect(provider.messagesFor(1).map((m) => m.id).toList(), [8, 10]);

      // Purge user 2 removes message 8 locally
      await provider.purgeUserMessages(1, 2);
      expect(provider.messagesFor(1).map((m) => m.id).toList(), [10]);

      final saved = await provider.applyApiKeyGrant(
        const ApiKeyGrantPayload(
          providerId: 'gemini',
          apiKey: 'AIzaTestWhiteboxKey999',
        ),
        appStorage,
      );
      expect(saved, isTrue);
      expect(
        appStorage.getProviderApiKey(AiProviderType.gemini),
        'AIzaTestWhiteboxKey999',
      );
    });

    test('Chat models parse stringified PDO numbers and booleans safely', () {
      final session = ChatUserSession.fromJson({
        'id': '12',
        'nim': '241011750001',
        'name': 'Budi',
        'role': 'user',
      });
      expect(session.userId, 12);

      final room = ChatRoomModel.fromJson({
        'id': '1',
        'type': 'group',
        'pinned_message_id': '5',
        'disappear_seconds': '3600',
        'title': 'Grup Komunitas',
      });
      expect(room.id, 1);
      expect(room.pinnedMessageId, 5);
      expect(room.disappearSeconds, 3600);

      final msg = ChatMessageModel.fromJson({
        'id': '99',
        'room_id': '1',
        'sender_id': '12',
        'reply_to_id': '50',
        'content': 'Halo',
        'message_type': 'text',
        'is_encrypted': '1',
        'is_deleted': '0',
        'reactions': {'👍': '3'},
        'created_at': '2026-12-13 03:30:00',
      });
      expect(msg.id, 99);
      expect(msg.roomId, 1);
      expect(msg.senderId, 12);
      expect(msg.replyToId, 50);
      expect(msg.isEncrypted, isTrue);
      expect(msg.isDeleted, isFalse);
      expect(msg.reactions['👍'], 3);
    });
  });
}
