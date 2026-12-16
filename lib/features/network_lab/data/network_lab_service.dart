import 'dart:convert';

import 'package:dio/dio.dart';

enum NetworkLabConnectionState {
  idle,
  checking,
  online,
  offline,
  invalidToken,
  timeout,
}

class NetworkLabConnectionResult {
  const NetworkLabConnectionResult({
    required this.state,
    required this.message,
    this.version,
    this.latencyMs,
  });

  final NetworkLabConnectionState state;
  final String message;
  final String? version;
  final int? latencyMs;
}

class NetworkLabExtractResult {
  const NetworkLabExtractResult({
    required this.ok,
    this.code,
    this.error,
    this.provider,
    this.spec,
    this.validation,
  });

  final bool ok;
  final String? code;
  final String? error;
  final String? provider;
  final Map<String, dynamic>? spec;
  final Map<String, dynamic>? validation;
}

class NetworkLabService {
  NetworkLabService({
    required String baseUrl,
    String? token,
    Dio? dio,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl.replaceAll(RegExp(r'/$'), ''),
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 60),
                headers: {
                  'Content-Type': 'application/json',
                  if (token != null && token.isNotEmpty)
                    'Authorization': 'Bearer $token',
                },
              ),
            );

  final Dio _dio;

  Future<Map<String, dynamic>> health() async {
    final response = await _dio.get<dynamic>('/health');
    final data = response.data;
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    throw const FormatException('Respons /health Network Lab tidak valid');
  }

  Future<NetworkLabConnectionResult> testConnection() async {
    final sw = Stopwatch()..start();
    String? version;
    try {
      final healthData = await health();
      version = healthData['version']?.toString();
    } on DioException catch (e) {
      sw.stop();
      if (_isTimeout(e)) {
        return const NetworkLabConnectionResult(
          state: NetworkLabConnectionState.timeout,
          message: 'Timeout saat menghubungi server Network Lab.',
        );
      }
      return NetworkLabConnectionResult(
        state: NetworkLabConnectionState.offline,
        message: 'Server offline atau tidak terjangkau (${e.message ?? e.type.name}).',
      );
    } catch (e) {
      sw.stop();
      return NetworkLabConnectionResult(
        state: NetworkLabConnectionState.offline,
        message: 'Server offline: $e',
      );
    }

    try {
      await validate({'devices': <Map<String, dynamic>>[], 'links': <Map<String, dynamic>>[]});
      sw.stop();
      return NetworkLabConnectionResult(
        state: NetworkLabConnectionState.online,
        message: 'Terhubung & token valid'
            '${version != null ? ' (v$version)' : ''} • ${sw.elapsedMilliseconds} ms',
        version: version,
        latencyMs: sw.elapsedMilliseconds,
      );
    } on DioException catch (e) {
      sw.stop();
      final code = e.response?.statusCode;
      if (code == 401 || code == 403) {
        return NetworkLabConnectionResult(
          state: NetworkLabConnectionState.invalidToken,
          message: 'Token salah atau tidak valid (HTTP $code).',
          version: version,
          latencyMs: sw.elapsedMilliseconds,
        );
      }
      if (_isTimeout(e)) {
        return const NetworkLabConnectionResult(
          state: NetworkLabConnectionState.timeout,
          message: 'Timeout saat memverifikasi token.',
        );
      }
      return NetworkLabConnectionResult(
        state: NetworkLabConnectionState.offline,
        message: 'Gagal memverifikasi endpoint (${e.message ?? e.type.name}).',
      );
    }
  }

  static bool _isTimeout(DioException e) =>
      e.type == DioExceptionType.connectionTimeout ||
      e.type == DioExceptionType.sendTimeout ||
      e.type == DioExceptionType.receiveTimeout;

  Future<Map<String, dynamic>> validate(Map<String, dynamic> spec) =>
      _post('/api/validate', {'spec': spec});

  Future<Map<String, dynamic>> analyze(Map<String, dynamic> spec) =>
      _post('/api/analyze', {'spec': spec});

  Future<Map<String, dynamic>> pingMatrix(Map<String, dynamic> spec) =>
      _post('/api/ping-matrix', {'spec': spec});

  Future<Map<String, dynamic>> build(Map<String, dynamic> spec) =>
      _post('/api/build', {'spec': spec});

  Future<Map<String, dynamic>> securityAudit(Map<String, dynamic> spec) =>
      _post('/api/security-audit', {'spec': spec});

  Future<String> exportSvg(Map<String, dynamic> spec) async {
    final res = await _post('/api/svg', {'spec': spec});
    return (res['svg'] ?? '').toString();
  }

  Future<String> exportDrawio(Map<String, dynamic> spec) async {
    final res = await _post('/api/drawio', {'spec': spec});
    return (res['drawio'] ?? '').toString();
  }

  Future<Map<String, dynamic>> billOfMaterials(Map<String, dynamic> spec) =>
      _post('/api/bill-of-materials', {'spec': spec});

  Future<Map<String, dynamic>> multivendorExport(Map<String, dynamic> spec) =>
      _post('/api/multivendor-export', {'spec': spec});

  Future<Map<String, dynamic>> simulateFailure(
    Map<String, dynamic> spec,
    String failedDevice,
  ) =>
      _post('/api/simulate-failure', {
        'spec': spec,
        'failed_device': failedDevice,
      });

  Future<Map<String, dynamic>> subnetPlan(
    String baseNetwork,
    List<Map<String, dynamic>> requirements,
  ) =>
      _post('/api/subnet-plan', {
        'base_network': baseNetwork,
        'requirements': requirements,
      });

  Future<Map<String, dynamic>> serviceTemplate(
    String service, {
    Map<String, dynamic>? options,
  }) =>
      _post('/api/service-template', {
        'service': service,
        if (options != null) 'options': options,
      });

  Future<Map<String, dynamic>> routingTemplate(
    String protocol, {
    Map<String, dynamic>? options,
  }) =>
      _post('/api/routing-template', {
        'protocol': protocol,
        if (options != null) 'options': options,
      });

  Future<Map<String, dynamic>> aclTemplate({
    String name = 'BLOCK-GUEST',
    List<String>? rules,
  }) =>
      _post('/api/acl-template', {
        'name': name,
        if (rules != null) 'rules': rules,
      });

  Future<Map<String, dynamic>> natTemplate({Map<String, dynamic>? options}) =>
      _post('/api/nat-template', {if (options != null) 'options': options});

  Future<Map<String, dynamic>> redundantCore({Map<String, dynamic>? options}) =>
      _post('/api/redundant-core', {if (options != null) 'options': options});

  Future<Map<String, dynamic>> wirelessDesign({Map<String, dynamic>? options}) =>
      _post('/api/wireless-design', {if (options != null) 'options': options});

  static const int maxImageBytes = 4 * 1024 * 1024;

  static ({String? mimeType, String? error}) validateTopologyImage({
    required String fileName,
    required int byteLength,
  }) {
    final lower = fileName.trim().toLowerCase();
    String? mime;
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      mime = 'image/jpeg';
    } else if (lower.endsWith('.png')) {
      mime = 'image/png';
    } else if (lower.endsWith('.webp')) {
      mime = 'image/webp';
    }
    if (mime == null) {
      return (
        mimeType: null,
        error: 'Format file tidak didukung. Gunakan gambar JPG, PNG, atau WebP.',
      );
    }
    if (byteLength <= 0 || byteLength > maxImageBytes) {
      return (
        mimeType: null,
        error: 'Ukuran gambar maksimal 4 MB. Gunakan foto yang lebih ringkas.',
      );
    }
    return (mimeType: mime, error: null);
  }

  Future<NetworkLabExtractResult> extractTopologyFromImage({
    required List<int> imageBytes,
    required String mimeType,
    required String instructions,
    CancelToken? cancelToken,
    void Function(int sent, int total)? onSendProgress,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        '/api/extract-topology',
        data: {
          'image_base64': base64Encode(imageBytes),
          'mime_type': mimeType,
          'instructions': instructions,
        },
        cancelToken: cancelToken,
        onSendProgress: onSendProgress,
        options: Options(receiveTimeout: const Duration(seconds: 60)),
      );
      final raw = response.data;
      final map = raw is Map<String, dynamic>
          ? raw
          : (raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{});
      return NetworkLabExtractResult(
        ok: map['ok'] == true,
        code: map['code']?.toString(),
        error: map['error']?.toString(),
        provider: map['provider']?.toString(),
        spec: map['spec'] is Map
            ? Map<String, dynamic>.from(map['spec'] as Map)
            : null,
        validation: map['validation'] is Map
            ? Map<String, dynamic>.from(map['validation'] as Map)
            : null,
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        return const NetworkLabExtractResult(
          ok: false,
          code: 'CANCELLED',
          error: 'Upload & ekstraksi dibatalkan.',
        );
      }
      final status = e.response?.statusCode;
      final data = e.response?.data;
      final map = data is Map ? Map<String, dynamic>.from(data) : null;
      if (status == 401 || status == 403) {
        return NetworkLabExtractResult(
          ok: false,
          code: 'UNAUTHORIZED',
          error: 'Token salah atau tidak valid (HTTP $status).',
        );
      }
      if (_isTimeout(e)) {
        return const NetworkLabExtractResult(
          ok: false,
          code: 'TIMEOUT',
          error: 'Timeout saat menghubungi AI Vision di server.',
        );
      }
      return NetworkLabExtractResult(
        ok: false,
        code: map?['code']?.toString() ?? 'HTTP_${status ?? 0}',
        error: map?['error']?.toString() ??
            'Gagal mengekstrak topologi (${e.message ?? e.type.name}).',
      );
    } catch (e) {
      return NetworkLabExtractResult(
        ok: false,
        code: 'UNKNOWN',
        error: 'Gagal mengekstrak topologi: $e',
      );
    }
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await _dio.post<dynamic>(path, data: body);
    final data = response.data;
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    throw const FormatException('Respons Network Lab tidak valid');
  }
}
