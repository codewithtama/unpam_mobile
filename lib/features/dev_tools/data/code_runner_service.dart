import 'package:dio/dio.dart';
import '../domain/models/code_playground_model.dart';

class CodeRunnerException implements Exception {
  final String message;

  const CodeRunnerException(this.message);

  @override
  String toString() => message;
}

/// Service eksekusi kode multi-bahasa memakai Judge0 CE publik (`https://ce.judge0.com`).
class CodeRunnerService {
  static const String _baseUrl = 'https://ce.judge0.com';

  final Dio _dio;

  CodeRunnerService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: _baseUrl,
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 25),
                headers: const {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                  'User-Agent': 'ThePams/1.0',
                },
                validateStatus: (status) => status != null && status < 500,
              ),
            );

  Future<CodeExecutionResult> execute({
    required PlaygroundLanguage language,
    required String sourceCode,
    String stdin = '',
  }) async {
    final trimmed = sourceCode.trim();
    if (trimmed.isEmpty) {
      throw const CodeRunnerException('Tulis atau tempel kode terlebih dahulu.');
    }

    try {
      final response = await _dio.post<dynamic>(
        '/submissions',
        queryParameters: const {
          'base64_encoded': 'false',
          'wait': 'true',
        },
        data: {
          'source_code': sourceCode,
          'language_id': language.judge0Id,
          if (stdin.isNotEmpty) 'stdin': stdin,
        },
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (response.data is Map) {
          return CodeExecutionResult.fromJudge0Json(
            Map<String, dynamic>.from(response.data as Map),
          );
        }
        throw const CodeRunnerException('Respons server compiler tidak valid.');
      }

      if (response.statusCode == 429) {
        throw const CodeRunnerException(
          'Server compiler sedang sibuk. Tunggu beberapa detik lalu coba lagi.',
        );
      }

      throw CodeRunnerException(
        'Gagal menjalankan kode (HTTP ${response.statusCode ?? '-'}).',
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout) {
        throw const CodeRunnerException(
          'Waktu eksekusi habis. Pastikan kode tidak memiliki infinite loop.',
        );
      }
      throw const CodeRunnerException(
        'Tidak dapat terhubung ke server compiler. Periksa koneksi internet kamu.',
      );
    }
  }
}
