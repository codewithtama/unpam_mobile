import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/models/chat_models.dart';

class ChatApiException implements Exception {
  final String code;
  final String message;

  const ChatApiException(this.code, this.message);

  @override
  String toString() => '$code: $message';
}

class ChatService {
  static const String baseUrl = String.fromEnvironment(
    'CHAT_API_BASE_URL',
    defaultValue: 'https://dimasalfapratama.cloud/chat-api',
  );

  static const String _accessTokenKey = 'thepams_chat_access_token_v1';
  static const String _refreshTokenKey = 'thepams_chat_refresh_token_v1';
  static const String _deviceSecretKey = 'thepams_chat_device_secret_v1';

  final Dio _dio;
  final FlutterSecureStorage _secureStorage;
  Completer<bool>? _refreshInFlight;

  ChatService({
    Dio? dio,
    FlutterSecureStorage? secureStorage,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl,
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 15),
                sendTimeout: const Duration(seconds: 15),
                headers: const {
                  'Accept': 'application/json',
                  'User-Agent':
                      'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) ThePAMs/1.0 Mobile Safari/537.36',
                  'X-Requested-With': 'com.unpam.thepams',
                },
              ),
            ),
        _secureStorage = secureStorage ?? const FlutterSecureStorage();

  Future<String> _getOrCreateDeviceSecret() async {
    try {
      final existing = await _secureStorage.read(key: _deviceSecretKey);
      if (existing != null && existing.length >= 16) return existing;
    } on PlatformException {
      // Android Keystore / BadPaddingException after reinstall or backup restore:
      // wipe the corrupted entry and regenerate a fresh device secret.
      try {
        await _secureStorage.delete(key: _deviceSecretKey);
      } catch (_) {}
    }

    final rng = Random.secure();
    const chars =
        'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
    final secret = List.generate(
      32,
      (_) => chars[rng.nextInt(chars.length)],
    ).join();
    try {
      await _secureStorage.write(key: _deviceSecretKey, value: secret);
    } on PlatformException {
      try {
        await _secureStorage.delete(key: _deviceSecretKey);
        await _secureStorage.write(key: _deviceSecretKey, value: secret);
      } catch (_) {}
    }
    return secret;
  }

  Future<void> _saveTokens(String access, String refresh) async {
    await _secureStorage.write(key: _accessTokenKey, value: access);
    await _secureStorage.write(key: _refreshTokenKey, value: refresh);
  }

  Future<String?> getAccessToken() => _secureStorage.read(key: _accessTokenKey);

  String mediaUrl(String filename, int roomId) =>
      '$baseUrl/api/v1/media/$filename?room_id=$roomId';

  Future<void> clearSession() async {
    await _secureStorage.delete(key: _accessTokenKey);
    await _secureStorage.delete(key: _refreshTokenKey);
  }

  Future<ChatUserSession> ensureSession({
    required String nim,
    required String name,
    String? publicKey,
    ChatProfileSyncPayload? profile,
    String? deviceModel,
    String? appVersion,
  }) async {
    try {
      final secret = await _getOrCreateDeviceSecret();
      final deviceMap = <String, dynamic>{};
      if (deviceModel != null && deviceModel.trim().isNotEmpty) {
        deviceMap['device_model'] = deviceModel.trim();
      }
      if (appVersion != null && appVersion.trim().isNotEmpty) {
        deviceMap['app_version'] = appVersion.trim();
      }
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/auth/session',
        data: {
          'nim': nim.trim(),
          'name': name.trim(),
          'device_secret': secret,
          if (publicKey != null && publicKey.isNotEmpty) 'public_key': publicKey,
          if (profile != null && !profile.isEmpty) 'profile': profile.toJson(),
          if (deviceMap.isNotEmpty) 'device': deviceMap,
        },
      );
      final data = res.data ?? const <String, dynamic>{};
      final access = (data['access_token'] ?? '').toString();
      final refresh = (data['refresh_token'] ?? '').toString();
      if (access.isEmpty || refresh.isEmpty) {
        throw const ChatApiException(
          'INVALID_RESPONSE',
          'Server tidak mengembalikan token sesi.',
        );
      }
      await _saveTokens(access, refresh);
      final rt = data['realtime'] is Map
          ? (data['realtime'] as Map).cast<String, dynamic>()
          : null;
      return ChatUserSession.fromJson(
        (data['user'] as Map?)?.cast<String, dynamic>() ?? const {},
        realtimeKey: rt?['key']?.toString(),
        realtimeCluster: rt?['cluster']?.toString(),
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<ChatUserSession> elevateAdmin(String passphrase) async {
    try {
      final res = await _authorizedRequest<Map<String, dynamic>>(
        () async {
          final token = await _secureStorage.read(key: _accessTokenKey);
          return _dio.post<Map<String, dynamic>>(
            '/api/v1/auth/admin-elevate',
            data: {'passphrase': passphrase},
            options: Options(headers: {'Authorization': 'Bearer $token'}),
          );
        },
      );
      final data = res.data ?? const <String, dynamic>{};
      final access = (data['access_token'] ?? '').toString();
      final refresh = (data['refresh_token'] ?? '').toString();
      if (access.isNotEmpty && refresh.isNotEmpty) {
        await _saveTokens(access, refresh);
      }
      final rt = data['realtime'] is Map
          ? (data['realtime'] as Map).cast<String, dynamic>()
          : null;
      return ChatUserSession.fromJson(
        (data['user'] as Map?)?.cast<String, dynamic>() ?? const {},
        realtimeKey: rt?['key']?.toString(),
        realtimeCluster: rt?['cluster']?.toString(),
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<ChatUserSession> demoteAdmin() async {
    try {
      final res = await _authorizedRequest<Map<String, dynamic>>(
        () async {
          final token = await _secureStorage.read(key: _accessTokenKey);
          return _dio.post<Map<String, dynamic>>(
            '/api/v1/auth/admin-demote',
            options: Options(headers: {'Authorization': 'Bearer $token'}),
          );
        },
      );
      final data = res.data ?? const <String, dynamic>{};
      final access = (data['access_token'] ?? '').toString();
      final refresh = (data['refresh_token'] ?? '').toString();
      if (access.isNotEmpty && refresh.isNotEmpty) {
        await _saveTokens(access, refresh);
      }
      final rt = data['realtime'] is Map
          ? (data['realtime'] as Map).cast<String, dynamic>()
          : null;
      return ChatUserSession.fromJson(
        (data['user'] as Map?)?.cast<String, dynamic>() ?? const {},
        realtimeKey: rt?['key']?.toString(),
        realtimeCluster: rt?['cluster']?.toString(),
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<String?> authenticateRealtimeChannel({
    required String socketId,
    required String channelName,
  }) async {
    try {
      final res = await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/realtime/auth',
          data: {
            'socket_id': socketId,
            'channel_name': channelName,
          },
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
      return res.data?['auth']?.toString();
    } catch (_) {
      return null;
    }
  }

  Future<List<ChatRoomModel>> fetchRooms() async {
    try {
      final res = await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.get<Map<String, dynamic>>(
          '/api/v1/rooms',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
      final rawList = (res.data?['rooms'] as List?) ?? const [];
      return rawList
          .whereType<Map>()
          .map((m) => ChatRoomModel.fromJson(m.cast<String, dynamic>()))
          .toList();
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<List<ChatMessageModel>> fetchMessages(
    int roomId, {
    int? afterId,
    int? beforeId,
    String? query,
    int limit = 30,
  }) async {
    try {
      final res = await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.get<Map<String, dynamic>>(
          '/api/v1/rooms/$roomId/messages',
          queryParameters: {
            'limit': limit,
            if (afterId != null) 'after_id': afterId,
            if (beforeId != null) 'before_id': beforeId,
            if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
          },
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
      final rawList = (res.data?['messages'] as List?) ?? const [];
      return rawList
          .whereType<Map>()
          .map((m) => ChatMessageModel.fromJson(m.cast<String, dynamic>()))
          .toList();
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<ChatMessageModel> sendMessage(
    int roomId, {
    required String content,
    String messageType = 'text',
    Map<String, dynamic>? metadata,
    int? replyToId,
    bool isEncrypted = false,
    int? ttlSeconds,
  }) async {
    try {
      final res = await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/rooms/$roomId/messages',
          data: {
            'content': content,
            'message_type': messageType,
            if (metadata != null) 'metadata': metadata,
            if (replyToId != null) 'reply_to_id': replyToId,
            if (isEncrypted) 'is_encrypted': true,
            if (ttlSeconds != null && ttlSeconds > 0) 'ttl_seconds': ttlSeconds,
          },
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
      final msgMap =
          (res.data?['message'] as Map?)?.cast<String, dynamic>() ?? const {};
      return ChatMessageModel.fromJson(msgMap);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<ChatMessageModel> sendImageMessage(
    int roomId, {
    required String filePath,
    String caption = '',
    void Function(double progress)? onProgress,
  }) async {
    try {
      final form = FormData.fromMap({
        'image': await MultipartFile.fromFile(filePath),
        if (caption.trim().isNotEmpty) 'caption': caption.trim(),
      });
      final res = await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/rooms/$roomId/images',
          data: form,
          options: Options(headers: {'Authorization': 'Bearer $token'}),
          onSendProgress: (sent, total) {
            if (total > 0 && onProgress != null) {
              onProgress((sent / total).clamp(0.0, 1.0));
            }
          },
        );
      });
      final msgMap =
          (res.data?['message'] as Map?)?.cast<String, dynamic>() ?? const {};
      return ChatMessageModel.fromJson(msgMap);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<ChatMessageModel> sendDocumentMessage(
    int roomId, {
    required String filePath,
    String? originalName,
    String caption = '',
    void Function(double progress)? onProgress,
  }) async {
    try {
      final form = FormData.fromMap({
        'document': await MultipartFile.fromFile(
          filePath,
          filename: originalName,
        ),
        if (caption.trim().isNotEmpty) 'caption': caption.trim(),
      });
      final res = await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/rooms/$roomId/documents',
          data: form,
          options: Options(headers: {'Authorization': 'Bearer $token'}),
          onSendProgress: (sent, total) {
            if (total > 0 && onProgress != null) {
              onProgress((sent / total).clamp(0.0, 1.0));
            }
          },
        );
      });
      final msgMap =
          (res.data?['message'] as Map?)?.cast<String, dynamic>() ?? const {};
      return ChatMessageModel.fromJson(msgMap);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<String> downloadMediaFile(
    String filename,
    int roomId,
    String savePath,
  ) async {
    try {
      await _authorizedRequest<dynamic>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.download(
          '/api/v1/media/$filename',
          savePath,
          queryParameters: {'room_id': roomId},
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
      return savePath;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> deleteMessage(int messageId) async {
    try {
      await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.delete<Map<String, dynamic>>(
          '/api/v1/messages/$messageId',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> muteUser(int userId, {required int durationMinutes}) async {
    try {
      await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/admin/users/$userId/mute',
          data: {'duration_minutes': durationMinutes},
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> purgeUserMessages(int roomId, int userId) async {
    try {
      await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.delete<Map<String, dynamic>>(
          '/api/v1/admin/rooms/$roomId/users/$userId/messages',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<String?> editMessage(int messageId, String newContent) async {
    try {
      final res = await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.patch<Map<String, dynamic>>(
          '/api/v1/messages/$messageId',
          data: {'content': newContent},
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
      return res.data?['edited_at']?.toString();
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<Map<String, int>> toggleReaction(int messageId, String emoji) async {
    try {
      final res = await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/messages/$messageId/reactions',
          data: {'emoji': emoji},
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
      final raw = res.data?['reactions'];
      final out = <String, int>{};
      if (raw is Map) {
        raw.forEach((k, v) {
          final cnt = v is num ? v.toInt() : (int.tryParse(v.toString()) ?? 0);
          if (cnt > 0) out[k.toString()] = cnt;
        });
      }
      return out;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> markRoomRead(int roomId) async {
    try {
      await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/rooms/$roomId/read',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
    } on DioException catch (e) {
      final mapped = _mapDioError(e);
      if (mapped.code == 'USER_BLOCKED') {
        throw mapped;
      }
    } catch (_) {}
  }

  Future<void> notifyTyping(int roomId) async {
    try {
      await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/rooms/$roomId/typing',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
    } on DioException catch (e) {
      final mapped = _mapDioError(e);
      if (mapped.code == 'USER_BLOCKED') {
        throw mapped;
      }
    } catch (_) {}
  }

  Future<void> pinMessage(int roomId, int? messageId) async {
    try {
      await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/rooms/$roomId/pin',
          data: {'message_id': messageId},
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> setDisappearSeconds(int roomId, int? seconds) async {
    try {
      await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/rooms/$roomId/disappear',
          data: {'disappear_seconds': seconds ?? 0},
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> updateRoomSettings(
    int roomId, {
    int? slowModeSeconds,
    bool? announcementsOnly,
  }) async {
    try {
      await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/rooms/$roomId/settings',
          data: {
            if (slowModeSeconds != null) 'slow_mode_seconds': slowModeSeconds,
            if (announcementsOnly != null)
              'announcements_only': announcementsOnly,
          },
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<ChatMessageModel> sendPollMessage(
    int roomId, {
    required String question,
    required List<String> options,
  }) {
    return sendMessage(
      roomId,
      content: question,
      messageType: 'poll',
      metadata: {
        'question': question,
        'options': options,
      },
    );
  }

  Future<({List<int> counts, int? myVote})> votePoll(
    int messageId,
    int optionIndex,
  ) async {
    try {
      final res = await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/messages/$messageId/vote',
          data: {'option_index': optionIndex},
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
      final pv = res.data?['poll_votes'];
      final counts = <int>[];
      int? myVote;
      if (pv is Map) {
        final rawCounts = pv['counts'];
        if (rawCounts is List) {
          for (final c in rawCounts) {
            counts.add(c is num ? c.toInt() : (int.tryParse(c.toString()) ?? 0));
          }
        }
        final rawMy = pv['my_vote'];
        if (rawMy is num) {
          myVote = rawMy.toInt();
        } else if (rawMy != null) {
          myVote = int.tryParse(rawMy.toString());
        }
      }
      return (counts: counts, myVote: myVote);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> consumeApiKeyMessage(int messageId) async {
    try {
      await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/messages/$messageId/consume-key',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
    } on DioException catch (e) {
      final mapped = _mapDioError(e);
      if (mapped.code == 'USER_BLOCKED') {
        throw mapped;
      }
    } catch (_) {}
  }

  Future<void> sendPresenceHeartbeat({
    required String activity,
    String? course,
    String? section,
    String status = 'online',
  }) async {
    try {
      await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/presence/heartbeat',
          data: {
            'activity': activity,
            'status': status,
            if (course != null && course.trim().isNotEmpty)
              'course': course.trim(),
            if (section != null && section.trim().isNotEmpty)
              'section': section.trim(),
          },
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
    } on DioException catch (e) {
      final mapped = _mapDioError(e);
      if (mapped.code == 'USER_BLOCKED') {
        throw mapped;
      }
    } catch (_) {}
  }

  Future<AdminDashboardData> fetchAdminDashboard() async {
    try {
      final res = await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.get<Map<String, dynamic>>(
          '/api/v1/admin/dashboard',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
      return AdminDashboardData.fromJson(res.data ?? const <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<AdminUserDetailData> fetchAdminUserDetail(int userId) async {
    try {
      final res = await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.get<Map<String, dynamic>>(
          '/api/v1/admin/users/$userId/detail',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
      final raw =
          (res.data?['user'] as Map?)?.cast<String, dynamic>() ?? const {};
      return AdminUserDetailData.fromJson(raw);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<List<ChatMentionCandidate>> fetchMentionables(
    int roomId, {
    String query = '',
  }) async {
    try {
      final res = await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.get<Map<String, dynamic>>(
          '/api/v1/rooms/$roomId/mentionables',
          queryParameters: {
            if (query.trim().isNotEmpty) 'q': query.trim(),
          },
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
      final rawList = (res.data?['users'] as List?) ?? const [];
      return rawList
          .whereType<Map>()
          .map((m) => ChatMentionCandidate.fromJson(m.cast<String, dynamic>()))
          .toList(growable: false);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<List<ChatMessageReader>> fetchMessageReaders(int messageId) async {
    try {
      final res = await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.get<Map<String, dynamic>>(
          '/api/v1/messages/$messageId/readers',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
      final rawList = (res.data?['readers'] as List?) ?? const [];
      return rawList
          .whereType<Map>()
          .map((m) => ChatMessageReader.fromJson(m.cast<String, dynamic>()))
          .toList(growable: false);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<void> setUserBlocked(
    int userId, {
    required bool blocked,
    String? reason,
  }) async {
    try {
      await _authorizedRequest<Map<String, dynamic>>(() async {
        final token = await _secureStorage.read(key: _accessTokenKey);
        return _dio.post<Map<String, dynamic>>(
          '/api/v1/admin/users/$userId/block',
          data: {
            'blocked': blocked,
            if (reason != null && reason.trim().isNotEmpty)
              'reason': reason.trim(),
          },
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      });
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<Response<T>> _authorizedRequest<T>(
    Future<Response<T>> Function() call,
  ) async {
    try {
      return await call();
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        final refreshed = await _refreshAccessToken();
        if (refreshed) {
          return await call();
        }
      }
      rethrow;
    }
  }

  Future<bool> _refreshAccessToken() async {
    if (_refreshInFlight != null) {
      return _refreshInFlight!.future;
    }
    final completer = Completer<bool>();
    _refreshInFlight = completer;

    try {
      final refresh = await _secureStorage.read(key: _refreshTokenKey);
      if (refresh == null || refresh.isEmpty) {
        completer.complete(false);
        return false;
      }
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/auth/refresh',
        data: {'refresh_token': refresh},
      );
      final data = res.data ?? const <String, dynamic>{};
      final newAccess = (data['access_token'] ?? '').toString();
      final newRefresh = (data['refresh_token'] ?? '').toString();
      if (newAccess.isEmpty || newRefresh.isEmpty) {
        completer.complete(false);
        return false;
      }
      await _saveTokens(newAccess, newRefresh);
      completer.complete(true);
      return true;
    } catch (_) {
      completer.complete(false);
      return false;
    } finally {
      _refreshInFlight = null;
    }
  }

  ChatApiException _mapDioError(DioException e) {
    dynamic data = e.response?.data;
    if (data is String && data.trimLeft().startsWith('{')) {
      try {
        data = jsonDecode(data);
      } catch (_) {}
    }
    if (data is Map && data['error'] is Map) {
      final err = data['error'] as Map;
      return ChatApiException(
        (err['code'] ?? 'API_ERROR').toString(),
        (err['message'] ?? 'Terjadi kesalahan pada server chat.').toString(),
      );
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.connectionError) {
      return const ChatApiException(
        'NETWORK_ERROR',
        'Tidak dapat terhubung ke server chat. Periksa koneksi internet Anda.',
      );
    }
    final status = e.response?.statusCode ?? 0;
    final friendlyMessage = switch (status) {
      403 =>
        'Koneksi ke server chat ditolak sementara oleh firewall server (403). Coba lagi beberapa saat atau ganti jaringan.',
      429 =>
        'Terlalu banyak permintaan ke server chat. Tunggu beberapa detik lalu coba lagi.',
      >= 500 =>
        'Server chat sedang sibuk atau mengalami gangguan sementara. Silakan coba lagi.',
      _ => 'Gagal menghubungi server chat (HTTP $status). Silakan coba lagi.',
    };
    return ChatApiException('HTTP_$status', friendlyMessage);
  }
}
