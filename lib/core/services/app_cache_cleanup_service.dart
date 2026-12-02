import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../utils/app_logger.dart';
import 'storage_service.dart';

class CacheCleanupResult {
  final int deletedFiles;
  final int freedBytes;

  const CacheCleanupResult({
    required this.deletedFiles,
    required this.freedBytes,
  });

  String get formattedFreedSize {
    if (freedBytes < 1024) return '$freedBytes B';
    final kb = freedBytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB';
  }
}

/// Membersihkan cache lokal aplikasi (cache JSON portal, cache HTTP & localStorage
/// WebView, serta file sementara di direktori temp) tanpa menghapus API key AI,
/// Biometric Vault, atau snippet Code Playground pengguna.
abstract final class AppCacheCleanupService {
  static Future<CacheCleanupResult> clearCache({
    required StorageService storage,
    bool clearWebView = true,
    Directory? tempDirOverride,
  }) async {
    await storage.clearPortalCache();

    if (clearWebView) {
      try {
        final ctrl = WebViewController();
        await ctrl.clearCache();
        await ctrl.clearLocalStorage();
      } catch (err) {
        AppLogger.warn('AppCacheCleanupService', err, context: 'webview');
      }
    }

    Directory? tempDir = tempDirOverride;
    if (tempDir == null) {
      try {
        tempDir = await getTemporaryDirectory();
      } catch (err) {
        AppLogger.warn('AppCacheCleanupService', err, context: 'tempDir');
      }
    }

    if (tempDir == null || !await tempDir.exists()) {
      return const CacheCleanupResult(deletedFiles: 0, freedBytes: 0);
    }

    return clearDirectoryContents(tempDir);
  }

  static Future<CacheCleanupResult> clearDirectoryContents(Directory dir) async {
    if (!await dir.exists()) {
      return const CacheCleanupResult(deletedFiles: 0, freedBytes: 0);
    }

    var deleted = 0;
    var freed = 0;

    try {
      final entities = await dir.list(followLinks: false).toList();
      for (final entity in entities) {
        try {
          if (entity is File) {
            final len = await entity.length();
            await entity.delete();
            deleted++;
            freed += len;
          } else if (entity is Directory) {
            final sub = await _dirSizeAndCount(entity);
            await entity.delete(recursive: true);
            deleted += sub.count;
            freed += sub.bytes;
          }
        } catch (err) {
          AppLogger.warn('AppCacheCleanupService', err, context: 'deleteEntity');
        }
      }
    } catch (err) {
      AppLogger.warn('AppCacheCleanupService', err, context: 'listTemp');
    }

    return CacheCleanupResult(deletedFiles: deleted, freedBytes: freed);
  }

  static Future<({int count, int bytes})> _dirSizeAndCount(Directory dir) async {
    var count = 0;
    var bytes = 0;
    try {
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          count++;
          bytes += await entity.length();
        }
      }
    } catch (err) {
      AppLogger.warn('AppCacheCleanupService', err, context: 'dirSize');
    }
    return (count: count, bytes: bytes);
  }
}
