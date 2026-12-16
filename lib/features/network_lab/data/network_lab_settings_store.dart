import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Menyimpan pengaturan koneksi Muse Network Lab:
/// - API URL di `SharedPreferences`
/// - Bearer token di `FlutterSecureStorage`
class NetworkLabSettingsStore {
  NetworkLabSettingsStore({
    SharedPreferences? prefs,
    Future<String?> Function()? readToken,
    Future<void> Function(String token)? writeToken,
    Future<void> Function()? removeToken,
  })  : _prefs = prefs,
        _readToken = readToken ?? _defaultReadToken,
        _writeToken = writeToken ?? _defaultWriteToken,
        _removeToken = removeToken ?? _defaultRemoveToken;

  static const String apiUrlKey = 'network_lab_api_url_v1';
  static const String apiTokenKey = 'network_lab_api_token_v1';
  static const String defaultBaseUrl = String.fromEnvironment(
    'NETWORK_LAB_BASE_URL',
    defaultValue: 'https://network-lab.202.155.132.215.sslip.io',
  );

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  final SharedPreferences? _prefs;
  final Future<String?> Function() _readToken;
  final Future<void> Function(String token) _writeToken;
  final Future<void> Function() _removeToken;

  static Future<String?> _defaultReadToken() =>
      _secureStorage.read(key: apiTokenKey);

  static Future<void> _defaultWriteToken(String token) =>
      _secureStorage.write(key: apiTokenKey, value: token);

  static Future<void> _defaultRemoveToken() =>
      _secureStorage.delete(key: apiTokenKey);

  Future<SharedPreferences> _getPrefs() async =>
      _prefs ?? await SharedPreferences.getInstance();

  Future<({String baseUrl, String token})> load() async {
    final prefs = await _getPrefs();
    final savedUrl = (prefs.getString(apiUrlKey) ?? '').trim();
    final savedToken = (await _readToken() ?? '').trim();
    return (
      baseUrl: savedUrl.isNotEmpty ? savedUrl : defaultBaseUrl,
      token: savedToken,
    );
  }

  Future<void> save({
    required String baseUrl,
    required String token,
  }) async {
    final prefs = await _getPrefs();
    final cleanUrl = baseUrl.trim();
    if (cleanUrl.isNotEmpty) {
      await prefs.setString(apiUrlKey, cleanUrl);
    }
    final cleanToken = token.trim();
    if (cleanToken.isNotEmpty) {
      await _writeToken(cleanToken);
    } else {
      await _removeToken();
    }
  }

  Future<void> deleteToken() => _removeToken();
}
