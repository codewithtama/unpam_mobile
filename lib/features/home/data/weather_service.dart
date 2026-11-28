import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/services/storage_service.dart';

@immutable
class HourlyWeatherSlot {
  final String label;
  final int tempCelsius;
  final String weatherDesc;
  final int weatherCode;

  const HourlyWeatherSlot({
    required this.label,
    required this.tempCelsius,
    required this.weatherDesc,
    required this.weatherCode,
  });

  factory HourlyWeatherSlot.fromJson(Map<String, dynamic> json) {
    return HourlyWeatherSlot(
      label: (json['label'] ?? '--:--').toString(),
      tempCelsius: (json['tempCelsius'] as num?)?.toInt() ?? 30,
      weatherDesc: (json['weatherDesc'] ?? 'Berawan').toString(),
      weatherCode: (json['weatherCode'] as num?)?.toInt() ?? 3,
    );
  }

  Map<String, dynamic> toJson() => {
        'label': label,
        'tempCelsius': tempCelsius,
        'weatherDesc': weatherDesc,
        'weatherCode': weatherCode,
      };
}

@immutable
class PamulangWeatherForecast {
  final String locationLabel;
  final List<HourlyWeatherSlot> slots;
  final DateTime fetchedAt;

  const PamulangWeatherForecast({
    required this.locationLabel,
    required this.slots,
    required this.fetchedAt,
  });

  factory PamulangWeatherForecast.fromJson(Map<String, dynamic> json) {
    final rawSlots = json['slots'] is List ? json['slots'] as List : const [];
    return PamulangWeatherForecast(
      locationLabel: (json['locationLabel'] ??
              'Kelurahan Pamulang Barat, Pamulang, Kota Tangerang Selatan, Banten')
          .toString(),
      slots: rawSlots
          .whereType<Map<String, dynamic>>()
          .map(HourlyWeatherSlot.fromJson)
          .toList(),
      fetchedAt: DateTime.tryParse((json['fetchedAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'locationLabel': locationLabel,
        'slots': slots.map((s) => s.toJson()).toList(),
        'fetchedAt': fetchedAt.toIso8601String(),
      };
}

/// Fetches Pamulang campus weather from official BMKG public API with 30-min TTL cache.
class WeatherService {
  static const String _bmkgPamulangEndpoint =
      'https://api.bmkg.go.id/publik/prakiraan-cuaca?adm4=36.74.06.1003';
  static const Duration _cacheTtl = Duration(minutes: 30);

  final StorageService _storage;
  final Dio _dio;

  WeatherService(this._storage, {Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 10),
                headers: const {'Accept': 'application/json'},
              ),
            );

  PamulangWeatherForecast? getCachedForecast() {
    final raw = _storage.getCachedJson(ApiConstants.pamulangWeatherCacheKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) {
        return PamulangWeatherForecast.fromJson(map);
      }
    } catch (e) {
      debugPrint('[WeatherService] Failed reading weather cache: $e');
    }
    return null;
  }

  Future<PamulangWeatherForecast?> fetchPamulangWeather({
    bool forceRefresh = false,
  }) async {
    final cached = getCachedForecast();
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.fetchedAt) < _cacheTtl) {
      return cached;
    }

    try {
      final response = await _dio.get<dynamic>(_bmkgPamulangEndpoint);
      if (response.statusCode == 200 && response.data is Map<String, dynamic>) {
        final parsed = parseBmkgPayload(response.data as Map<String, dynamic>);
        if (parsed != null && parsed.slots.isNotEmpty) {
          await _storage.saveCachedJson(
            ApiConstants.pamulangWeatherCacheKey,
            jsonEncode(parsed.toJson()),
          );
          return parsed;
        }
      }
    } catch (e) {
      debugPrint('[WeatherService] BMKG fetch failed: $e');
    }
    return cached;
  }

  static PamulangWeatherForecast? parseBmkgPayload(Map<String, dynamic> raw) {
    final lokasi = raw['lokasi'] is Map ? raw['lokasi'] as Map : const {};
    final desa = (lokasi['desa'] ?? 'Pamulang Barat').toString();
    final kec = (lokasi['kecamatan'] ?? 'Pamulang').toString();
    final kota = (lokasi['kotkab'] ?? 'Kota Tangerang Selatan').toString();
    final prov = (lokasi['provinsi'] ?? 'Banten').toString();
    final locationLabel = 'Kelurahan $desa, $kec, $kota, $prov';

    final dataList = raw['data'];
    if (dataList is! List || dataList.isEmpty) return null;
    final firstBlock = dataList.first;
    if (firstBlock is! Map) return null;

    final cuacaGroups = firstBlock['cuaca'];
    if (cuacaGroups is! List) return null;

    final allItems = <Map<String, dynamic>>[];
    for (final group in cuacaGroups) {
      if (group is List) {
        for (final item in group) {
          if (item is Map<String, dynamic>) {
            allItems.add(item);
          }
        }
      }
    }
    if (allItems.isEmpty) return null;

    final now = DateTime.now();
    // Pick slots starting from the closest current/upcoming forecast.
    final upcoming = allItems.where((item) {
      final dt = DateTime.tryParse((item['local_datetime'] ?? '').toString());
      if (dt == null) return true;
      return dt.isAfter(now.subtract(const Duration(hours: 2)));
    }).toList();

    final selected = (upcoming.isNotEmpty ? upcoming : allItems).take(4).toList();
    final slots = <HourlyWeatherSlot>[];
    for (var i = 0; i < selected.length; i++) {
      final item = selected[i];
      final dt = DateTime.tryParse((item['local_datetime'] ?? '').toString());
      final label = i == 0
          ? 'Sekarang'
          : (dt != null
              ? '${dt.hour.toString().padLeft(2, '0')}:00'
              : '+${i * 3}j');
      slots.add(
        HourlyWeatherSlot(
          label: label,
          tempCelsius: (item['t'] as num?)?.round() ?? 30,
          weatherDesc: (item['weather_desc'] ?? 'Berawan').toString(),
          weatherCode: (item['weather'] as num?)?.toInt() ?? 3,
        ),
      );
    }

    return PamulangWeatherForecast(
      locationLabel: locationLabel,
      slots: slots,
      fetchedAt: DateTime.now(),
    );
  }
}
