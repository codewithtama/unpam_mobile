import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/api_constants.dart';
import '../utils/portal_token_utils.dart';
import '../../features/ai_assistant/domain/models/ai_model_config.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';
class StorageService {
  static StorageService? _instance;
  static SharedPreferences? _preferences;
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();
  static final Map<String, String> _secureCache = {};

  static bool get _useNativeSecureStorage =>
      !kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST');

  static const Set<String> _portalSensitiveKeys = {
    ApiConstants.tokenKey,
    ApiConstants.cookiesKey,
    ApiConstants.satuUnpamTokenKey,
    ApiConstants.satuUnpamSsoTicketKey,
    ApiConstants.satuUnpamCookiesKey,
    ApiConstants.myUnpamTokenKey,
    ApiConstants.myUnpamCookiesKey,
    ApiConstants.mentariTokenKey,
    ApiConstants.mentariCookiesKey,
    ApiConstants.mentariSesskeyKey,
  };

  static Set<String> get _sensitiveKeys => {
        ..._portalSensitiveKeys,
        for (final p in AiProviderType.values)
          if (_getPrefKeyForProvider(p) != null) _getPrefKeyForProvider(p)!,
      };

  static Set<String> get allManagedSecretKeysForTest => _sensitiveKeys;

  StorageService._();

  static Future<StorageService> getInstance() async {
    if (_instance == null) {
      _instance = StorageService._();
      _preferences = await SharedPreferences.getInstance();
      await _hydrateAndMigrateSecureKeys();
    }
    await _instance!._sanitizeCrossContaminatedTokens();
    return _instance!;
  }

  /// Muat kunci sensitif dari Android Keystore (`FlutterSecureStorage`) ke cache memori dalam 1 kali baca,
  /// sekaligus migrasikan otomatis dari `SharedPreferences` lama lalu hapus teks biasanya.
  static Future<void> _hydrateAndMigrateSecureKeys() async {
    Map<String, String> allSecure = const {};
    var readAllSucceeded = false;
    if (_useNativeSecureStorage) {
      try {
        allSecure = await _secureStorage.readAll();
        readAllSucceeded = true;
      } catch (err) {
        AppLogger.warn('StorageService', err);
      }
    }

    for (final entry in allSecure.entries) {
      if (entry.value.isNotEmpty) {
        _secureCache[entry.key] = entry.value;
      }
    }

    for (final key in _sensitiveKeys) {
      var secureVal = _secureCache[key] ?? allSecure[key];
      if ((secureVal == null || secureVal.isEmpty) &&
          _useNativeSecureStorage &&
          !readAllSucceeded) {
        try {
          secureVal = await _secureStorage.read(key: key);
        } catch (err) {
          AppLogger.warn('StorageService', err);
        }
      }

      if (secureVal != null && secureVal.isNotEmpty) {
        _secureCache[key] = secureVal;
        if (_preferences?.containsKey(key) == true) {
          await _preferences?.remove(key);
        }
        continue;
      }

      final legacyVal = _preferences?.getString(key);
      if (legacyVal != null && legacyVal.isNotEmpty) {
        _secureCache[key] = legacyVal;
        if (_useNativeSecureStorage) {
          try {
            await _secureStorage.write(key: key, value: legacyVal);
            await _preferences?.remove(key);
          } catch (err) {
            AppLogger.warn('StorageService', err);
          }
        }
      }
    }
  }

  /// Membersihkan otomatis slot token yang sempat tercemar silang (mis. JWT Mentari di slot My UNPAM
  /// atau JWT RS256 My UNPAM di slot Mentari) agar langsung di-provision ulang secara bersih.
  Future<void> _sanitizeCrossContaminatedTokens() async {
    final myToken = _readSecret(ApiConstants.myUnpamTokenKey);
    if (myToken != null && !PortalTokenUtils.isValidMyUnpamToken(myToken)) {
      debugPrint('[StorageService] Sanitizing foreign/invalid token in myUnpamToken slot');
      await _writeSecret(ApiConstants.myUnpamTokenKey, null);
    }

    final mentariToken = _readSecret(ApiConstants.mentariTokenKey);
    if (mentariToken != null && !PortalTokenUtils.isValidMentariToken(mentariToken)) {
      debugPrint('[StorageService] Sanitizing foreign/invalid token in mentariToken slot');
      await _writeSecret(ApiConstants.mentariTokenKey, null);
    }

    final satuToken = _readSecret(ApiConstants.satuUnpamTokenKey);
    if (satuToken != null && !PortalTokenUtils.isValidSatuUnpamToken(satuToken)) {
      debugPrint('[StorageService] Sanitizing foreign/invalid token in satuUnpamToken slot');
      await _writeSecret(ApiConstants.satuUnpamTokenKey, null);
    }
  }

  SharedPreferences get rawPreferences => _preferences!;

  String? _readSecret(String key) {
    final cached = _secureCache[key];
    if (cached != null && cached.isNotEmpty) return cached;
    final legacy = _preferences?.getString(key);
    if (legacy != null && legacy.isNotEmpty) {
      _secureCache[key] = legacy;
      return legacy;
    }
    return null;
  }

  Future<void> _writeSecret(String key, String? value) async {
    if (value == null || value.isEmpty) {
      _secureCache.remove(key);
      if (_useNativeSecureStorage) {
        try {
          await _secureStorage.delete(key: key);
        } catch (err) {
          AppLogger.warn('StorageService', err);
        }
      }
      await _preferences?.remove(key);
    } else {
      _secureCache[key] = value;
      if (_useNativeSecureStorage) {
        try {
          await _secureStorage.write(key: key, value: value);
          await _preferences?.remove(key);
        } catch (err) {
          AppLogger.warn('StorageService', err);
          await _preferences?.setString(key, value);
        }
      }
    }
  }

  Future<void> saveToken(String token) => _writeSecret(ApiConstants.tokenKey, token);

  String? getToken() => _readSecret(ApiConstants.tokenKey);

  bool get hasToken {
    final token = getToken();
    return token != null && token.isNotEmpty;
  }

  Future<void> saveCookies(String cookies) =>
      _writeSecret(ApiConstants.cookiesKey, cookies);

  String? getCookies() => _readSecret(ApiConstants.cookiesKey);

  String? _readString(String key) {
    if (_sensitiveKeys.contains(key)) return _readSecret(key);
    final value = _preferences?.getString(key);
    return value == null || value.isEmpty ? null : value;
  }

  Future<void> _writeString(String key, String? value) async {
    if (_sensitiveKeys.contains(key)) {
      await _writeSecret(key, value);
      return;
    }
    if (value == null || value.isEmpty) {
      await _preferences?.remove(key);
    } else {
      await _preferences?.setString(key, value);
    }
  }

  Future<void> saveSatuUnpamToken(String token) async {
    final clean = PortalTokenUtils.cleanToken(token);
    if (!PortalTokenUtils.isValidSatuUnpamToken(clean)) return;
    await _writeString(ApiConstants.satuUnpamTokenKey, clean);
  }

  String? getSatuUnpamToken() => _readString(ApiConstants.satuUnpamTokenKey);

  Future<void> saveSatuUnpamSsoTicket(String ticket) =>
      _writeString(ApiConstants.satuUnpamSsoTicketKey, ticket.trim());

  String? getSatuUnpamSsoTicket() =>
      _readString(ApiConstants.satuUnpamSsoTicketKey);

  Future<void> saveSatuUnpamCookies(String cookies) =>
      _writeString(ApiConstants.satuUnpamCookiesKey, cookies);

  String? getSatuUnpamCookies() => _readString(ApiConstants.satuUnpamCookiesKey);

  Future<void> saveMyUnpamToken(String token) async {
    final clean = PortalTokenUtils.cleanToken(token);
    if (!PortalTokenUtils.isValidMyUnpamToken(clean)) return;
    await _writeString(ApiConstants.myUnpamTokenKey, clean);
  }

  String? getMyUnpamToken() => _readString(ApiConstants.myUnpamTokenKey);

  bool get hasMyUnpamToken => getMyUnpamToken() != null;

  Future<void> saveMyUnpamCookies(String cookies) =>
      _writeString(ApiConstants.myUnpamCookiesKey, cookies);

  String? getMyUnpamCookies() => _readString(ApiConstants.myUnpamCookiesKey);

  Future<void> clearPortalSessions() async {
    for (final key in const [
      ApiConstants.satuUnpamTokenKey,
      ApiConstants.satuUnpamSsoTicketKey,
      ApiConstants.satuUnpamCookiesKey,
      ApiConstants.myUnpamTokenKey,
      ApiConstants.myUnpamCookiesKey,
    ]) {
      await _writeSecret(key, null);
    }
  }

  Future<void> clearPortalCache() async {
    for (final key in ApiConstants.myUnpamCacheKeys) {
      await _preferences?.remove(key);
    }
  }

  String? getCachedJson(String key) => _readString(key);

  Future<void> saveCachedJson(String key, String json) => _writeString(key, json);

  Future<void> saveCachedFinanceData(String json) =>
      _writeString(ApiConstants.myUnpamCachedKeuanganKey, json);

  String? getCachedFinanceData() => _readString(ApiConstants.myUnpamCachedKeuanganKey);

  Future<void> saveCachedSemesters(String json) =>
      _writeString(ApiConstants.myUnpamCachedSemestersListKey, json);

  String? getCachedSemesters() => _readString(ApiConstants.myUnpamCachedSemestersListKey);

  Future<void> saveSelectedSemester(String semester) =>
      _writeString(ApiConstants.myUnpamCachedSemesterKey, semester);

  String? getSelectedSemester() => _readString(ApiConstants.myUnpamCachedSemesterKey);

  // Mentari LMS Session & Cache
  Future<void> saveMentariToken(String token) async {
    final clean = PortalTokenUtils.cleanToken(token);
    if (!PortalTokenUtils.isValidMentariToken(clean)) return;
    await _writeString(ApiConstants.mentariTokenKey, clean);
  }

  String? getMentariToken() => _readString(ApiConstants.mentariTokenKey);

  bool get hasMentariToken => getMentariToken() != null && getMentariToken()!.isNotEmpty;

  Future<void> saveMentariCookies(String cookies) =>
      _writeString(ApiConstants.mentariCookiesKey, cookies);

  String? getMentariCookies() => _readString(ApiConstants.mentariCookiesKey);

  Future<void> saveMentariSesskey(String sesskey) =>
      _writeString(ApiConstants.mentariSesskeyKey, sesskey.trim());

  String? getMentariSesskey() => _readString(ApiConstants.mentariSesskeyKey);

  Future<void> saveMentariCachedCourses(String json) =>
      _writeString(ApiConstants.mentariCachedCoursesKey, json);

  String? getMentariCachedCourses() => _readString(ApiConstants.mentariCachedCoursesKey);

  Future<void> saveMentariCachedCourseDetail(int courseId, String json) =>
      _writeString('${ApiConstants.mentariCachedCourseDetailPrefix}$courseId', json);

  String? getMentariCachedCourseDetail(int courseId) =>
      _readString('${ApiConstants.mentariCachedCourseDetailPrefix}$courseId');

  static String normalizeQuizQuestionKey(String questionText) {
    final norm = questionText
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return 'mentari_qcache_${norm.hashCode.abs()}';
  }

  Future<void> saveCachedQuizAnswer({
    required String questionText,
    required String optionText,
  }) async {
    final cleanQ = questionText.trim();
    final cleanOpt = optionText.trim();
    if (cleanQ.isEmpty || cleanOpt.isEmpty) return;
    await _writeString(normalizeQuizQuestionKey(cleanQ), cleanOpt);
  }

  String? getCachedQuizAnswer(String questionText) {
    final cleanQ = questionText.trim();
    if (cleanQ.isEmpty) return null;
    return _readString(normalizeQuizQuestionKey(cleanQ));
  }

  Future<void> removeCachedQuizAnswer(String questionText) async {
    final cleanQ = questionText.trim();
    if (cleanQ.isEmpty) return;
    await _preferences?.remove(normalizeQuizQuestionKey(cleanQ));
  }

  Future<int> clearAllCachedQuizAnswers() async {
    final prefs = _preferences;
    if (prefs == null) return 0;
    final keys = prefs
        .getKeys()
        .where((k) => k.startsWith('mentari_qcache_'))
        .toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
    return keys.length;
  }

  Future<void> clearMentariSession() async {
    await _writeSecret(ApiConstants.mentariTokenKey, null);
    await _writeSecret(ApiConstants.mentariCookiesKey, null);
    await _writeSecret(ApiConstants.mentariSesskeyKey, null);
  }

  // Active AI Model Selection
  Future<void> saveActiveAiModelId(String modelId) async {
    await _preferences?.setString(ApiConstants.activeAiModelKey, modelId);
  }

  bool isAiAutoFailoverEnabled() {
    return _preferences?.getBool('unpam_ai_auto_failover_enabled') ?? true;
  }

  Future<void> setAiAutoFailoverEnabled(bool enabled) async {
    await _preferences?.setBool('unpam_ai_auto_failover_enabled', enabled);
  }

  bool isAiRoundRobinAllEnabled() {
    final stored = _preferences?.getBool('unpam_ai_round_robin_all_enabled');
    if (stored != null) return stored;
    var installedCount = 0;
    for (final option in AiModelOption.availableModels) {
      if (option.provider == AiProviderType.freeCloud) continue;
      if (hasProviderApiKey(option.provider)) {
        installedCount++;
        if (installedCount >= 2) return true;
      }
    }
    return false;
  }

  Future<void> setAiRoundRobinAllEnabled(bool enabled) async {
    await _preferences?.setBool('unpam_ai_round_robin_all_enabled', enabled);
  }

  String getActiveAiModelId() {
    final stored = _preferences?.getString(ApiConstants.activeAiModelKey);
    if (stored != null && stored.isNotEmpty) return stored;

    for (final option in AiModelOption.availableModels) {
      if (option.provider == AiProviderType.freeCloud) continue;
      if (getProviderApiKey(option.provider) != null) return option.id;
    }
    return 'free_cloud';
  }

  /// Mendukung penyimpanan 1 atau banyak API key (dipisahkan newline / koma) seperti aiRegistry.js
  static List<String> parseKeyPool(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    final seen = <String>{};
    final result = <String>[];
    for (final part in raw.split(RegExp(r'[\r\n,;]+'))) {
      final clean = part.trim().replaceAll(RegExp(r'^["\x27]|["\x27]$'), '').trim();
      if (clean.isNotEmpty && seen.add(clean)) {
        result.add(clean);
      }
    }
    return result;
  }

  List<String> getProviderKeyPool(AiProviderType provider) {
    final prefKey = _getPrefKeyForProvider(provider);
    if (prefKey == null) return const [];
    return parseKeyPool(_readSecret(prefKey));
  }

  // Multi-Provider AI API Keys
  Future<void> saveProviderApiKey(AiProviderType provider, String key) async {
    final cleanKey = key.trim();
    final prefKey = _getPrefKeyForProvider(provider);
    if (prefKey == null) return;
    await _writeSecret(prefKey, cleanKey.isEmpty ? null : cleanKey);
  }

  String? getProviderApiKey(AiProviderType provider) {
    final pool = getProviderKeyPool(provider);
    if (pool.isEmpty) return null;
    final rrKey = 'thepams_rr_idx_${provider.name}';
    final idx = (_preferences?.getInt(rrKey) ?? 0) % pool.length;
    if (pool.length > 1) {
      _preferences?.setInt(rrKey, (idx + 1) % pool.length);
    }
    return pool[idx];
  }

  bool hasProviderApiKey(AiProviderType provider) {
    if (provider == AiProviderType.freeCloud) return true;
    return getProviderKeyPool(provider).isNotEmpty;
  }

  Future<void> clearProviderApiKey(AiProviderType provider) async {
    final prefKey = _getPrefKeyForProvider(provider);
    if (prefKey != null) {
      await _writeSecret(prefKey, null);
    }
  }

  static String? _getPrefKeyForProvider(AiProviderType provider) {
    switch (provider) {
      case AiProviderType.gemini:
        return ApiConstants.geminiApiKey;
      case AiProviderType.groq:
        return ApiConstants.groqApiKey;
      case AiProviderType.deepseek:
        return ApiConstants.deepseekApiKey;
      case AiProviderType.claude:
        return ApiConstants.claudeApiKey;
      case AiProviderType.qwen:
        return ApiConstants.qwenApiKey;
      case AiProviderType.openai:
        return ApiConstants.openaiApiKey;
      case AiProviderType.openrouter:
        return ApiConstants.openrouterApiKey;
      case AiProviderType.bazaarlink:
        return ApiConstants.bazaarlinkApiKey;
      case AiProviderType.kimi:
        return ApiConstants.kimiApiKey;
      case AiProviderType.freeCloud:
        return null;
      default:
        return 'unpam_${provider.name}_api_key';
    }
  }

  // Backward compatibility methods for Gemini
  Future<void> saveGeminiApiKey(String apiKey) async {
    await saveProviderApiKey(AiProviderType.gemini, apiKey);
  }

  String? getGeminiApiKey() {
    return getProviderApiKey(AiProviderType.gemini);
  }

  static const String _runtimeUaKey = 'unpam_runtime_webview_ua_v1';

  Future<void> saveRuntimeUserAgent(String ua) async {
    final clean = ua.trim();
    if (clean.isEmpty) return;
    await _preferences?.setString(_runtimeUaKey, clean);
  }

  String? getRuntimeUserAgent() {
    final val = _preferences?.getString(_runtimeUaKey);
    return (val == null || val.trim().isEmpty) ? null : val.trim();
  }

  Future<void> clearSession() async {
    await _writeSecret(ApiConstants.tokenKey, null);
    await _writeSecret(ApiConstants.cookiesKey, null);
    await clearPortalSessions();
    await clearPortalCache();
  }

  /// Menghapus seluruh sesi login, cookie, User-Agent, dan cache portal/Mentari
  /// (setara hapus data untuk portal agar Cloudflare & login OTP kembali bersih),
  /// TANPA menghapus API Key AI, model AI aktif, atau pengaturan pengguna lainnya.
  Future<void> clearPortalDataKeepAiKeys() async {
    await clearSession();
    await clearMentariSession();
    await _preferences?.remove(_runtimeUaKey);
    await _preferences?.remove(ApiConstants.mentariCachedCoursesKey);
    final prefs = _preferences;
    if (prefs != null) {
      final detailKeys = prefs
          .getKeys()
          .where((k) => k.startsWith(ApiConstants.mentariCachedCourseDetailPrefix))
          .toList();
      for (final k in detailKeys) {
        await prefs.remove(k);
      }
    }
  }

  Future<void> setUserAgreementAccepted(bool accepted) async {
    await _preferences?.setBool(ApiConstants.userAgreementKey, accepted);
  }

  bool isUserAgreementAccepted() {
    return _preferences?.getBool(ApiConstants.userAgreementKey) ?? false;
  }

  Future<void> setAccountOnboardingDone(bool done) async {
    await _preferences?.setBool(ApiConstants.accountOnboardingDoneKey, done);
  }

  bool isAccountOnboardingDone() {
    return _preferences?.getBool(ApiConstants.accountOnboardingDoneKey) ?? false;
  }

  Future<void> resetAll() async {
    _secureCache.clear();
    if (_useNativeSecureStorage) {
      for (final key in _sensitiveKeys) {
        try {
          await _secureStorage.delete(key: key);
        } catch (err) {
          AppLogger.warn('StorageService', err);
        }
      }
    }
    await _preferences?.clear();
  }
}
