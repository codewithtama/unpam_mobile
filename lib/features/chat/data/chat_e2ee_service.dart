import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ChatE2eeService {
  static const String _privateKeyStorageKey = 'thepams_chat_e2ee_priv_v1';
  static const String _prefix = 'e2ee_v1:';

  final FlutterSecureStorage _secureStorage;
  final X25519 _x25519 = X25519();
  final AesGcm _aesGcm = AesGcm.with256bits();
  final Hkdf _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);

  SimpleKeyPair? _cachedKeyPair;

  ChatE2eeService({FlutterSecureStorage? secureStorage})
      : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  Future<SimpleKeyPair> getOrCreateKeyPair() async {
    if (_cachedKeyPair != null) return _cachedKeyPair!;

    final saved = await _secureStorage.read(key: _privateKeyStorageKey);
    if (saved != null && saved.isNotEmpty) {
      try {
        final seed = base64Decode(saved);
        if (seed.length == 32) {
          final kp = await _x25519.newKeyPairFromSeed(seed);
          _cachedKeyPair = kp;
          return kp;
        }
      } catch (_) {}
    }

    final kp = await _x25519.newKeyPair();
    final privateBytes = await kp.extractPrivateKeyBytes();
    await _secureStorage.write(
      key: _privateKeyStorageKey,
      value: base64Encode(privateBytes),
    );
    _cachedKeyPair = kp;
    return kp;
  }

  Future<String> getPublicKeyBase64() async {
    final kp = await getOrCreateKeyPair();
    final pub = await kp.extractPublicKey();
    return base64Encode(pub.bytes);
  }

  Future<SecretKey> _deriveSharedAesKey(String peerPublicKeyBase64) async {
    final kp = await getOrCreateKeyPair();
    final peerPubBytes = base64Decode(peerPublicKeyBase64.trim());
    final peerPub = SimplePublicKey(peerPubBytes, type: KeyPairType.x25519);
    final shared = await _x25519.sharedSecretKey(
      keyPair: kp,
      remotePublicKey: peerPub,
    );
    return _hkdf.deriveKey(
      secretKey: shared,
      info: utf8.encode('thepams-chat-e2ee-v1'),
    );
  }

  Future<String> encryptForPeer(
    String plaintext,
    String peerPublicKeyBase64,
  ) async {
    final aesKey = await _deriveSharedAesKey(peerPublicKeyBase64);
    final secretBox = await _aesGcm.encrypt(
      utf8.encode(plaintext),
      secretKey: aesKey,
    );
    return '$_prefix'
        '${base64Encode(secretBox.nonce)}:'
        '${base64Encode(secretBox.cipherText)}:'
        '${base64Encode(secretBox.mac.bytes)}';
  }

  Future<String?> decryptFromPeer(
    String ciphertext,
    String peerPublicKeyBase64,
  ) async {
    if (!ciphertext.startsWith(_prefix)) return ciphertext;
    final parts = ciphertext.substring(_prefix.length).split(':');
    if (parts.length != 3) return null;

    try {
      final nonce = base64Decode(parts[0]);
      final cipherBytes = base64Decode(parts[1]);
      final macBytes = base64Decode(parts[2]);
      final aesKey = await _deriveSharedAesKey(peerPublicKeyBase64);
      final box = SecretBox(cipherBytes, nonce: nonce, mac: Mac(macBytes));
      final clear = await _aesGcm.decrypt(box, secretKey: aesKey);
      return utf8.decode(clear);
    } catch (_) {
      return null;
    }
  }

  Future<String> computeSafetyNumber(String peerPublicKeyBase64) async {
    final myPub = await getPublicKeyBase64();
    final pair = [myPub.trim(), peerPublicKeyBase64.trim()]..sort();
    final digest = await Sha256().hash(utf8.encode(pair.join('|')));
    final bytes = digest.bytes;
    final blocks = <String>[];
    for (var i = 0; i < 24; i += 4) {
      final numVal = ((bytes[i] << 24) |
              (bytes[i + 1] << 16) |
              (bytes[i + 2] << 8) |
              bytes[i + 3]) &
          0x7FFFFFFF;
      blocks.add((numVal % 100000).toString().padLeft(5, '0'));
    }
    return blocks.join(' ');
  }
}
