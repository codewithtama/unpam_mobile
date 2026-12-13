import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/features/chat/data/chat_e2ee_service.dart';

class _MemStorage extends FlutterSecureStorage {
  final Map<String, String> _m = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _m[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      _m.remove(key);
    } else {
      _m[key] = value;
    }
  }
}

void main() {
  group('ChatE2eeService X25519 + AES-256-GCM Whitebox Tests', () {
    test('Alice encrypts for Bob, Bob decrypts, Eve fails, Safety Number matches', () async {
      final alice = ChatE2eeService(secureStorage: _MemStorage());
      final bob = ChatE2eeService(secureStorage: _MemStorage());
      final eve = ChatE2eeService(secureStorage: _MemStorage());

      final alicePub = await alice.getPublicKeyBase64();
      final bobPub = await bob.getPublicKeyBase64();

      const secret = 'API Key: AIzaSySuperSecretKey12345';
      final cipher = await alice.encryptForPeer(secret, bobPub);

      expect(cipher.startsWith('e2ee_v1:'), isTrue);
      expect(cipher.contains('AIzaSySuperSecretKey12345'), isFalse);

      final decryptedByBob = await bob.decryptFromPeer(cipher, alicePub);
      expect(decryptedByBob, secret);

      // Eve with different private key cannot decrypt
      final decryptedByEve = await eve.decryptFromPeer(cipher, alicePub);
      expect(decryptedByEve, isNull);

      // Tampered ciphertext fails MAC verification
      final tampered = '${cipher.substring(0, cipher.length - 2)}AA';
      expect(await bob.decryptFromPeer(tampered, alicePub), isNull);

      // Safety numbers match symmetrically
      final aliceSafety = await alice.computeSafetyNumber(bobPub);
      final bobSafety = await bob.computeSafetyNumber(alicePub);
      expect(aliceSafety, bobSafety);
      expect(aliceSafety.split(' ').length, 6);
    });
  });
}
