import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../../core/services/storage_service.dart';
import '../domain/models/satu_unpam_app_model.dart';

class SatuUnpamService {
  static const String _cacheKey = 'satu_unpam_cached_apps_v1';
  static const String _appsUrl = 'https://satu.unpam.ac.id/api/apps';

  final StorageService _storage;
  final Dio _dio;

  SatuUnpamService(this._storage, {Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 15),
                validateStatus: (status) => status != null && status < 500,
              ),
            );

  List<SatuUnpamAppItem> getCachedApps() {
    final cached = _storage.getCachedJson(_cacheKey);
    if (cached == null || cached.isEmpty) {
      return SatuUnpamAppItem.defaultApps;
    }
    try {
      final decoded = jsonDecode(cached);
      final parsed = _parseAppsPayload(decoded);
      return parsed.isNotEmpty ? parsed : SatuUnpamAppItem.defaultApps;
    } catch (e) {
      debugPrint('[SatuUnpamService] invalid cache: $e');
      return SatuUnpamAppItem.defaultApps;
    }
  }

  static List<SatuUnpamAppItem> _parseAppsPayload(dynamic raw) {
    final list = raw is Map && raw['data'] is List
        ? raw['data'] as List
        : (raw is List ? raw : const []);
    final items = list
        .whereType<Map>()
        .map((e) => SatuUnpamAppItem.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.status && e.name.isNotEmpty)
        .toList()
      ..sort((a, b) => a.sort.compareTo(b.sort));
    return items;
  }

  Future<List<SatuUnpamAppItem>> fetchApps({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cachedRaw = _storage.getCachedJson(_cacheKey);
      if (cachedRaw != null && cachedRaw.isNotEmpty) {
        final cached = getCachedApps();
        if (cached.isNotEmpty) return cached;
      }
    }

    try {
      final token = _storage.getSatuUnpamToken();
      final cookies = _storage.getSatuUnpamCookies();
      final ua = _storage.getRuntimeUserAgent();

      final headers = <String, dynamic>{
        'Accept': 'application/json',
        'Referer': 'https://satu.unpam.ac.id/',
      };
      if (token != null && token.trim().isNotEmpty) {
        headers['Authorization'] =
            token.toLowerCase().startsWith('bearer ') ? token : 'Bearer $token';
      }
      if (cookies != null && cookies.trim().isNotEmpty) {
        headers['Cookie'] = cookies;
      }
      if (ua != null && ua.trim().isNotEmpty) {
        headers['User-Agent'] = ua;
      }

      final resp = await _dio.get<dynamic>(
        _appsUrl,
        options: Options(headers: headers),
      );
      if (resp.statusCode == 200 && resp.data != null) {
        final parsed = _parseAppsPayload(resp.data);
        if (parsed.isNotEmpty) {
          await _storage.saveCachedJson(_cacheKey, jsonEncode(resp.data));
          return parsed;
        }
      }
    } catch (e) {
      debugPrint('[SatuUnpamService] fetchApps fallback: $e');
    }

    return getCachedApps();
  }
}
