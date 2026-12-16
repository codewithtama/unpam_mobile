import 'package:dio/dio.dart';

class NetworkLabService {
  NetworkLabService({required String baseUrl, String? token})
      : _dio = Dio(BaseOptions(
          baseUrl: baseUrl.replaceAll(RegExp(r'/$'), ''),
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 60),
          headers: {
            'Content-Type': 'application/json',
            if (token != null && token.isNotEmpty)
              'Authorization': 'Bearer $token',
          },
        ));

  final Dio _dio;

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
