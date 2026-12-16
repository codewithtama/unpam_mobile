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
