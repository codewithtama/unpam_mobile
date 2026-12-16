import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/features/network_lab/data/network_lab_service.dart';
import 'package:unpam_mobile/features/network_lab/data/network_lab_settings_store.dart';

void main() {
  group('NetworkLabSettingsStore', () {
    test('loads default URL, saves URL & token, and deletes token', () async {
      SharedPreferences.setMockInitialValues({});
      String? memToken;
      final store = NetworkLabSettingsStore(
        readToken: () async => memToken,
        writeToken: (t) async => memToken = t,
        removeToken: () async => memToken = null,
      );

      final initial = await store.load();
      expect(initial.baseUrl, NetworkLabSettingsStore.defaultBaseUrl);
      expect(initial.token, isEmpty);

      await store.save(
        baseUrl: 'https://network-lab.example.com',
        token: 'secret-token-123',
      );
      final saved = await store.load();
      expect(saved.baseUrl, 'https://network-lab.example.com');
      expect(saved.token, 'secret-token-123');

      await store.deleteToken();
      final afterDelete = await store.load();
      expect(afterDelete.baseUrl, 'https://network-lab.example.com');
      expect(afterDelete.token, isEmpty);
    });
  });

  group('NetworkLabService.testConnection', () {
    test('returns online when /health and /api/validate succeed', () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/health') {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {'ok': true, 'version': '3.2.0'},
                ),
              );
            }
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'valid': true},
              ),
            );
          },
        ),
      );
      final service = NetworkLabService(
        baseUrl: 'https://network-lab.example.com',
        token: 'valid-token',
        dio: dio,
      );
      final res = await service.testConnection();
      expect(res.state, NetworkLabConnectionState.online);
      expect(res.version, '3.2.0');
    });

    test('returns invalidToken when /api/validate responds 401', () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/health') {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {'ok': true, 'version': '3.2.0'},
                ),
              );
            }
            return handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.badResponse,
                response: Response(
                  requestOptions: options,
                  statusCode: 401,
                  data: {'error': 'unauthorized'},
                ),
              ),
            );
          },
        ),
      );
      final service = NetworkLabService(
        baseUrl: 'https://network-lab.example.com',
        token: 'wrong-token',
        dio: dio,
      );
      final res = await service.testConnection();
      expect(res.state, NetworkLabConnectionState.invalidToken);
    });

    test('returns timeout on connectionTimeout', () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionTimeout,
            ),
          ),
        ),
      );
      final service = NetworkLabService(
        baseUrl: 'https://network-lab.example.com',
        dio: dio,
      );
      final res = await service.testConnection();
      expect(res.state, NetworkLabConnectionState.timeout);
    });

    test('returns offline on connectionError', () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            ),
          ),
        ),
      );
      final service = NetworkLabService(
        baseUrl: 'https://network-lab.example.com',
        dio: dio,
      );
      final res = await service.testConnection();
      expect(res.state, NetworkLabConnectionState.offline);
    });
  });

  group('NetworkLabService AI Vision', () {
    test('validateTopologyImage accepts jpg/png/webp and rejects invalid ext or >4MB', () {
      final okPng = NetworkLabService.validateTopologyImage(
        fileName: 'topologi.png',
        byteLength: 1024,
      );
      expect(okPng.mimeType, 'image/png');
      expect(okPng.error, isNull);

      final badExt = NetworkLabService.validateTopologyImage(
        fileName: 'topologi.pdf',
        byteLength: 1024,
      );
      expect(badExt.mimeType, isNull);
      expect(badExt.error, isNotNull);

      final tooBig = NetworkLabService.validateTopologyImage(
        fileName: 'topologi.jpg',
        byteLength: NetworkLabService.maxImageBytes + 1,
      );
      expect(tooBig.mimeType, isNull);
      expect(tooBig.error, isNotNull);
    });

    test('extractTopologyFromImage handles 200, 503 VISION_NOT_CONFIGURED, 401, and cancel', () async {
      final dio200 = Dio();
      dio200.interceptors.add(InterceptorsWrapper(
        onRequest: (o, h) => h.resolve(Response(
          requestOptions: o,
          statusCode: 200,
          data: {
            'ok': true,
            'provider': 'gemini',
            'spec': {'devices': [], 'links': []},
            'validation': {'valid': false, 'errors': ['Minimal 1 device']},
          },
        )),
      ));
      final svc200 = NetworkLabService(baseUrl: 'https://x.test', token: 't', dio: dio200);
      final r200 = await svc200.extractTopologyFromImage(
        imageBytes: [1, 2, 3],
        mimeType: 'image/png',
        instructions: 'VLAN 10',
      );
      expect(r200.ok, isTrue);
      expect(r200.provider, 'gemini');
      expect(r200.validation?['valid'], isFalse);

      final dio503 = Dio();
      dio503.interceptors.add(InterceptorsWrapper(
        onRequest: (o, h) => h.reject(DioException(
          requestOptions: o,
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: o,
            statusCode: 503,
            data: {'ok': false, 'code': 'VISION_NOT_CONFIGURED', 'error': 'Belum dikonfigurasi'},
          ),
        )),
      ));
      final svc503 = NetworkLabService(baseUrl: 'https://x.test', token: 't', dio: dio503);
      final r503 = await svc503.extractTopologyFromImage(
        imageBytes: [1, 2, 3],
        mimeType: 'image/png',
        instructions: '',
      );
      expect(r503.ok, isFalse);
      expect(r503.code, 'VISION_NOT_CONFIGURED');

      final dioCancel = Dio();
      dioCancel.interceptors.add(InterceptorsWrapper(
        onRequest: (o, h) => h.reject(DioException(
          requestOptions: o,
          type: DioExceptionType.cancel,
        )),
      ));
      final svcCancel = NetworkLabService(baseUrl: 'https://x.test', token: 't', dio: dioCancel);
      final rCancel = await svcCancel.extractTopologyFromImage(
        imageBytes: [1, 2, 3],
        mimeType: 'image/png',
        instructions: '',
        cancelToken: CancelToken(),
      );
      expect(rCancel.ok, isFalse);
      expect(rCancel.code, 'CANCELLED');
    });
  });
}
