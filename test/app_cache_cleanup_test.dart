import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/constants/api_constants.dart';
import 'package:unpam_mobile/core/services/app_cache_cleanup_service.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';

void main() {
  group('AppCacheCleanupService Tests', () {
    test('Clears portal cache and temp files while keeping AI keys intact', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.saveCachedJson(ApiConstants.myUnpamCachedKhsKey, '{"ok":true}');
      await storage.saveGeminiApiKey('AIzaSyTestKey1234567890');

      final tempDir = await Directory.systemTemp.createTemp('pams_cache_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final sampleFile = File('${tempDir.path}/temp_krs.pdf');
      await sampleFile.writeAsBytes(List<int>.filled(2048, 65));

      final result = await AppCacheCleanupService.clearCache(
        storage: storage,
        clearWebView: false,
        tempDirOverride: tempDir,
      );

      expect(result.deletedFiles, 1);
      expect(result.freedBytes, 2048);
      expect(await sampleFile.exists(), isFalse);
      expect(storage.getCachedJson(ApiConstants.myUnpamCachedKhsKey), isNull);
      expect(storage.getGeminiApiKey(), 'AIzaSyTestKey1234567890');
    });
  });
}
