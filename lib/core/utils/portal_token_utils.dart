import 'dart:convert';

/// Utilitas validasi dan dekode JWT domain-spesifik untuk ekosistem SSO UNPAM:
/// - Satu UNPAM (`satu.unpam.ac.id`): HS256 JWT (`session_version`, `roles`) — masa aktif ~7 hari
/// - My UNPAM (`my.unpam.ac.id`): RS256 JWT (`id_user`, `kategori_pengguna`) — masa aktif ~6 jam
/// - Mentari LMS (`mentari.unpam.ac.id`): HS256 JWT (`id`, `role`, `prodi`) — masa aktif ~90 hari
class PortalTokenUtils {
  const PortalTokenUtils._();

  /// Membersihkan prefix Quasar (`__q_strn|`), `Bearer `, dan tanda kutip pembungkus.
  static String cleanToken(String? raw) {
    if (raw == null) return '';
    return raw
        .trim()
        .replaceAll(RegExp(r'^__q_strn\|'), '')
        .replaceAll(RegExp(r'^Bearer\s+', caseSensitive: false), '')
        .replaceAll('"', '')
        .replaceAll("'", '')
        .trim();
  }

  /// Menolak nilai kosong, literal `null`/`undefined`, atau placeholder pra-OTP `<NEED_OTP_TOKEN>`.
  static bool isPlaceholderOrInvalid(String? raw) {
    final cleaned = cleanToken(raw);
    if (cleaned.length < 8) return true;
    final lower = cleaned.toLowerCase();
    return lower == 'null' ||
        lower == 'undefined' ||
        lower.contains('need_otp') ||
        lower.startsWith('<');
  }

  static Map<String, dynamic>? decodeHeader(String? raw) {
    final cleaned = cleanToken(raw);
    final parts = cleaned.split('.');
    if (parts.length != 3) return null;
    return _decodeBase64JsonMap(parts[0]);
  }

  static Map<String, dynamic>? decodePayload(String? raw) {
    final cleaned = cleanToken(raw);
    final parts = cleaned.split('.');
    if (parts.length != 3) return null;
    return _decodeBase64JsonMap(parts[1]);
  }

  static Map<String, dynamic>? _decodeBase64JsonMap(String segment) {
    if (segment.isEmpty) return null;
    try {
      final normalized = base64Url.normalize(segment);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final json = jsonDecode(decoded);
      if (json is Map<String, dynamic>) return json;
      if (json is Map) {
        return json.map((k, v) => MapEntry(k.toString(), v));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Memeriksa apakah klaim `exp` JWT masih berlaku terhadap [now] ditambah [leeway].
  /// Jika bukan JWT atau tidak memiliki klaim `exp`, dianggap masih berlaku.
  static bool isTokenFresh(
    String? raw, {
    DateTime? now,
    Duration leeway = Duration.zero,
  }) {
    if (isPlaceholderOrInvalid(raw)) return false;
    final payload = decodePayload(raw);
    if (payload == null) return true;
    final exp = payload['exp'];
    if (exp is! num) return true;
    final expiry = DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000);
    final threshold = (now ?? DateTime.now()).add(leeway);
    return expiry.isAfter(threshold);
  }

  /// Mendeteksi apakah token yang hendak dipakai di My UNPAM sebenarnya milik
  /// Mentari LMS atau Satu UNPAM (mencegah *token cross-poisoning*).
  static bool isForeignTokenForMyUnpam(String? raw) {
    final header = decodeHeader(raw);
    final payload = decodePayload(raw);
    if (header == null || payload == null) return false;

    final alg = (header['alg'] ?? '').toString().toUpperCase();
    if (alg == 'RS256') return false;
    if (payload.containsKey('id_user') ||
        payload.containsKey('kategori_pengguna') ||
        payload.containsKey('id_group_user')) {
      return false;
    }

    // JWT HS256 milik Satu UNPAM atau Mentari LMS
    return payload.containsKey('session_version') ||
        payload.containsKey('roles') ||
        payload.containsKey('role') ||
        payload.containsKey('prodi');
  }

  /// Mendeteksi apakah token yang hendak dipakai di Mentari LMS sebenarnya milik
  /// My UNPAM (RS256 / `id_user`) atau Satu UNPAM (`session_version` / `roles`).
  static bool isForeignTokenForMentari(String? raw) {
    final header = decodeHeader(raw);
    final payload = decodePayload(raw);
    if (header == null || payload == null) return false;

    final alg = (header['alg'] ?? '').toString().toUpperCase();
    if (alg == 'RS256') return true;

    return payload.containsKey('id_user') ||
        payload.containsKey('kategori_pengguna') ||
        payload.containsKey('session_version') ||
        payload.containsKey('roles');
  }

  /// Mendeteksi apakah token yang hendak disimpan untuk Satu UNPAM sebenarnya milik
  /// My UNPAM (RS256 / `id_user`) atau Mentari LMS (`id` + `prodi` tanpa `session_version`).
  static bool isForeignTokenForSatuUnpam(String? raw) {
    final header = decodeHeader(raw);
    final payload = decodePayload(raw);
    if (header == null || payload == null) return false;

    final alg = (header['alg'] ?? '').toString().toUpperCase();
    if (alg == 'RS256') return true;
    if (payload.containsKey('id_user') ||
        payload.containsKey('kategori_pengguna')) {
      return true;
    }
    return payload.containsKey('prodi') &&
        payload.containsKey('id') &&
        !payload.containsKey('session_version');
  }

  static bool isValidMyUnpamToken(String? raw) =>
      !isPlaceholderOrInvalid(raw) && !isForeignTokenForMyUnpam(raw);

  static bool isValidMentariToken(String? raw) =>
      !isPlaceholderOrInvalid(raw) && !isForeignTokenForMentari(raw);

  static bool isValidSatuUnpamToken(String? raw) =>
      !isPlaceholderOrInvalid(raw) && !isForeignTokenForSatuUnpam(raw);
}
