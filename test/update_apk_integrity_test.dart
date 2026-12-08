import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/features/updater/data/update_checker_service.dart';

void main() {
  test('isValidApkFile menolak file korup/HTML dan menerima APK ZIP PK\\x03\\x04 >= 1MB', () async {
    final dir = await Directory.systemTemp.createTemp('apk_integrity_test_');
    try {
      final missing = File('${dir.path}/missing.apk');
      expect(await UpdateCheckerService.isValidApkFile(missing), isFalse);

      final htmlFile = File('${dir.path}/error.apk');
      await htmlFile.writeAsString('<html>404 Not Found</html>');
      expect(await UpdateCheckerService.isValidApkFile(htmlFile), isFalse);

      final fakeLargeBadHeader = File('${dir.path}/bad_header.apk');
      final badBytes = List<int>.filled(1024 * 1024 + 16, 0x41);
      await fakeLargeBadHeader.writeAsBytes(badBytes);
      expect(
        await UpdateCheckerService.isValidApkFile(fakeLargeBadHeader),
        isFalse,
      );

      final validApk = File('${dir.path}/valid.apk');
      final goodBytes = List<int>.filled(1024 * 1024 + 16, 0x00);
      goodBytes[0] = 0x50;
      goodBytes[1] = 0x4B;
      goodBytes[2] = 0x03;
      goodBytes[3] = 0x04;
      await validApk.writeAsBytes(goodBytes);
      expect(await UpdateCheckerService.isValidApkFile(validApk), isTrue);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
