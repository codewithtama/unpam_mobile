import 'dart:convert';
import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';
import 'package:unpam_mobile/core/services/notification_service.dart';
import 'package:unpam_mobile/features/updater/domain/models/app_update_info.dart';
import 'package:unpam_mobile/features/updater/domain/models/github_release.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';

enum CodePushResult {
  unavailable,
  upToDate,
  patchDownloadedRestartRequired,
  restartRequired,
  failed,
}

class UpdateCheckerService {
  final Dio _dio = Dio();
  final ShorebirdUpdater _shorebirdUpdater;
  static const String _repoOwner = 'codewithtama';
  static const String _repoName = 'unpam_mobile';
  static const String _prefSnoozeUntil = 'ota_snooze_until_ms';
  static const String _prefSkippedVersion = 'ota_skipped_version';

  static final RegExp _semverTagPattern = RegExp(r'^v?\d+\.\d+\.\d+');

  /// Memeriksa & mengunduh patch minor Shorebird secara senyap (tanpa unduh APK penuh).
  Future<CodePushResult> checkAndApplyCodePushPatch() async {
    if (!_shorebirdUpdater.isAvailable) {
      return CodePushResult.unavailable;
    }
    try {
      final status = await _shorebirdUpdater.checkForUpdate();
      if (status == UpdateStatus.restartRequired) {
        return CodePushResult.restartRequired;
      }
      if (status == UpdateStatus.outdated) {
        await _shorebirdUpdater.update();
        return CodePushResult.patchDownloadedRestartRequired;
      }
      return CodePushResult.upToDate;
    } catch (err) {
      AppLogger.warn('UpdateCheckerService', err);
      return CodePushResult.failed;
    }
  }

  /// Mengembalikan nomor patch Code Push yang sedang aktif (atau `null` bila belum ada).
  Future<int?> readCurrentPatchNumber() async {
    if (!_shorebirdUpdater.isAvailable) return null;
    try {
      final patch = await _shorebirdUpdater.readCurrentPatch();
      return patch?.number;
    } catch (_) {
      return null;
    }
  }

  /// Hanya mengambil bagian catatan rilis versi terbaru (`## Versi X.Y.Z ...`)
  /// agar pop-up OTA tidak menampilkan seluruh riwayat versi lama.
  static String extractLatestReleaseSection(String rawBody) {
    final trimmed = rawBody.trim();
    if (trimmed.isEmpty) {
      return 'Peningkatan performa dan perbaikan bug.';
    }
    final lines = trimmed.split('\n');
    final buffer = <String>[];
    var versionHeadersSeen = 0;
    for (final line in lines) {
      if (RegExp(r'^##\s+Versi\s+').hasMatch(line.trim())) {
        versionHeadersSeen++;
        if (versionHeadersSeen == 2) break;
      }
      if (versionHeadersSeen == 1) {
        buffer.add(line);
      }
    }
    if (buffer.isNotEmpty) {
      return buffer.join('\n').trim();
    }
    return trimmed;
  }

  UpdateCheckerService({ShorebirdUpdater? shorebirdUpdater})
      : _shorebirdUpdater = shorebirdUpdater ?? ShorebirdUpdater() {
    _dio.options = BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 15),
      headers: {
        'Accept': 'application/vnd.github.v3+json',
        'User-Agent': 'UNPAM-Mobile-App',
      },
    );
  }

  /// Menentukan apakah prompt update otomatis perlu ditampilkan ke pengguna.
  Future<bool> shouldPromptSilently(AppUpdateInfo info) async {
    if (!info.hasUpdate) return false;
    final prefs = await SharedPreferences.getInstance();
    final skipped = prefs.getString(_prefSkippedVersion) ?? '';
    if (skipped.isNotEmpty &&
        !AppUpdateInfo.isNewerVersion(info.latestVersion, skipped)) {
      return false;
    }
    final snoozeUntilMs = prefs.getInt(_prefSnoozeUntil) ?? 0;
    if (snoozeUntilMs > DateTime.now().millisecondsSinceEpoch) {
      return false;
    }
    return true;
  }

  Future<void> snoozeUpdatePrompt({
    Duration duration = const Duration(hours: 24),
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final until = DateTime.now().add(duration).millisecondsSinceEpoch;
    await prefs.setInt(_prefSnoozeUntil, until);
  }

  Future<void> skipUpdateVersion(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefSkippedVersion, version.trim());
  }

  /// Memeriksa ketersediaan pembaruan dari GitHub Releases
  Future<AppUpdateInfo?> checkForUpdate() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = packageInfo.version;

      Map<String, dynamic>? data;

      // 1. Coba endpoint rilis terbaru utama
      try {
        const url = 'https://api.github.com/repos/$_repoOwner/$_repoName/releases/latest';
        final response = await _dio.get<Map<String, dynamic>>(url);
        if (response.statusCode == 200 && response.data != null) {
          data = response.data;
        }
      } catch (e) {
        // 2. Fallback ke endpoint daftar rilis jika endpoint /latest dibatasi atau gagal
        try {
          const fallbackUrl = 'https://api.github.com/repos/$_repoOwner/$_repoName/releases?per_page=10';
          final fallbackResp = await _dio.get<List<dynamic>>(fallbackUrl);
          if (fallbackResp.statusCode == 200 &&
              fallbackResp.data != null &&
              fallbackResp.data!.isNotEmpty) {
            for (final item in fallbackResp.data!) {
              if (item is! Map<String, dynamic>) continue;
              if (item['draft'] == true || item['prerelease'] == true) continue;
              final tag = item['tag_name']?.toString().trim() ?? '';
              if (!_semverTagPattern.hasMatch(tag)) continue;
              if (data == null ||
                  AppUpdateInfo.isNewerVersion(
                    tag,
                    data['tag_name']?.toString() ?? '',
                  )) {
                data = item;
              }
            }
          }
        } catch (err) {
          AppLogger.warn('UpdateCheckerService', err);
        }
      }

      if (data != null) {
        final tagName = data['tag_name']?.toString() ?? '';
        final releaseTitle = data['name']?.toString() ?? 'Pembaruan Aplikasi';
        final rawBody = data['body']?.toString() ?? 'Peningkatan performa dan perbaikan bug.';
        final changelog = extractLatestReleaseSection(rawBody);
        final publishedStr = data['published_at']?.toString();
        DateTime? publishedAt;
        if (publishedStr != null) {
          publishedAt = DateTime.tryParse(publishedStr);
        }

        // Cari file APK paling optimal sesuai arsitektur CPU perangkat (Split-per-ABI)
        String apkUrl = '';
        int apkSize = 0;
        final assets = data['assets'] as List<dynamic>? ?? [];
        final deviceAbis = await _getDeviceSupportedAbis();
        final bestAsset = GitHubRelease.selectBestApkAsset(assets, deviceAbis);
        if (bestAsset != null) {
          apkUrl = bestAsset['browser_download_url']?.toString() ?? '';
          apkSize = (bestAsset['size'] as num?)?.toInt() ?? 0;
        }

        // Jika rilis baru dibuat namun APK belum selesai di-attach pada assets, resolve URL unduhan resmi
        if (apkUrl.isEmpty && tagName.isNotEmpty) {
          apkUrl = await _resolveFallbackApkUrl(tagName);
        }

        final hasUpdate = AppUpdateInfo.isNewerVersion(tagName, currentVersion);

        return AppUpdateInfo(
          currentVersion: currentVersion,
          latestVersion: tagName,
          releaseTitle: releaseTitle,
          changelog: changelog,
          apkDownloadUrl: apkUrl,
          apkSizeBytes: apkSize,
          publishedAt: publishedAt,
          hasUpdate: hasUpdate,
        );
      } else {
        // 3. Fallback ketiga: parsing feed publik releases.atom (tanpa batasan rate-limit GitHub API)
        try {
          const atomUrl = 'https://github.com/$_repoOwner/$_repoName/releases.atom';
          final atomResp = await _dio.get<String>(
            atomUrl,
            options: Options(
              responseType: ResponseType.plain,
              headers: {'Accept': 'application/atom+xml, text/xml, */*'},
            ),
          );
          if (atomResp.statusCode == 200 && atomResp.data != null) {
            final content = atomResp.data!;
            final matches = RegExp(r'/releases/tag/([^"]+)').allMatches(content);
            String tagName = '';
            for (final m in matches) {
              final candidate = m.group(1)?.trim() ?? '';
              if (_semverTagPattern.hasMatch(candidate)) {
                tagName = candidate;
                break;
              }
            }
            if (tagName.isNotEmpty) {
              final titleMatch = RegExp(r'<entry>[\s\S]*?<title>(.*?)</title>').firstMatch(content);
              final releaseTitle = titleMatch?.group(1)?.trim() ?? 'Pembaruan The PAMs $tagName';
              final hasUpdate = AppUpdateInfo.isNewerVersion(tagName, currentVersion);
              final apkUrl = await _resolveFallbackApkUrl(tagName);

              return AppUpdateInfo(
                currentVersion: currentVersion,
                latestVersion: tagName,
                releaseTitle: releaseTitle,
                changelog: 'Versi terbaru $tagName telah dirilis di GitHub. Ketuk untuk mengunduh dan memperbarui aplikasi.',
                apkDownloadUrl: apkUrl,
                apkSizeBytes: 0,
                publishedAt: DateTime.now(),
                hasUpdate: hasUpdate,
              );
            }
          }
        } catch (err) {
          AppLogger.warn('UpdateCheckerService', err);
        }
      }
    } catch (_) {
      // Offline atau repository belum memiliki rilis
      return null;
    }
    return null;
  }

  Future<String> _resolveFallbackApkUrl(String tagName) async {
    final candidates = [
      'https://github.com/$_repoOwner/$_repoName/releases/download/$tagName/app-release.apk',
      'https://github.com/$_repoOwner/$_repoName/releases/download/$tagName/app-arm64-v8a-release.apk',
    ];
    for (final url in candidates) {
      try {
        final res = await _dio.head<void>(
          url,
          options: Options(
            followRedirects: true,
            maxRedirects: 5,
            validateStatus: (s) => s != null && s >= 200 && s < 400,
          ),
        );
        if (res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 400) {
          return url;
        }
      } catch (_) {}
    }
    return candidates.first;
  }

  /// Memvalidasi bahwa file hasil unduhan adalah arsip APK/ZIP sah (`PK\x03\x04`)
  /// dan bukan halaman error HTML / JSON / file `.part` yang korup.
  static Future<bool> isValidApkFile(
    File file, {
    int minBytes = 1024 * 1024,
  }) async {
    try {
      if (!await file.exists()) return false;
      final size = await file.length();
      if (size < minBytes) return false;
      final raf = await file.open(mode: FileMode.read);
      try {
        final header = await raf.read(4);
        if (header.length < 4) return false;
        return header[0] == 0x50 &&
            header[1] == 0x4B &&
            header[2] == 0x03 &&
            header[3] == 0x04;
      } finally {
        await raf.close();
      }
    } catch (_) {
      return false;
    }
  }

  static bool shouldResetPartialDownload({
    int? statusCode,
    required int existingBytes,
    required int rangeFailures,
  }) {
    if (existingBytes <= 0) return false;
    if (statusCode == 416 || statusCode == 400 || statusCode == 403) {
      return true;
    }
    return rangeFailures >= 2;
  }

  /// Mengunduh APK pembaruan dengan fitur resumable (Range request),
  /// toleransi screen-off (auto-retry & reconnect), dan background notification.
  Future<OpenResult> downloadAndInstallApk({
    required String downloadUrl,
    required void Function(int received, int total) onProgress,
    void Function(String statusMessage)? onStatusChanged,
    CancelToken? cancelToken,
  }) async {
    Directory? targetDir;
    if (Platform.isAndroid) {
      try {
        // Gunakan getExternalStorageDirectory() (context.getExternalFilesDir(null))
        // agar canonical path dikenali oleh open_filex sebagai app-specific dir
        // dan tidak memicu penolakan izin MANAGE_EXTERNAL_STORAGE pada Android 11+ (API 30+)
        targetDir = await getExternalStorageDirectory();
      } catch (err) {
        AppLogger.warn('UpdateCheckerService', err);
      }
    }
    targetDir ??= await getApplicationSupportDirectory();

    final savePath = '${targetDir.path}/unpam_update.apk';
    final tempPath = '$savePath.part';
    final urlMetaPath = '$savePath.url';

    final finalFile = File(savePath);
    final tempFile = File(tempPath);
    final urlMetaFile = File(urlMetaPath);

    // Hapus file final lama jika ada agar tidak konflik
    if (await finalFile.exists()) {
      try {
        await finalFile.delete();
      } catch (err) {
        AppLogger.warn('UpdateCheckerService', err);
      }
    }

    // Bersihkan .part lama jika URL/versi unduhan berbeda agar tidak korup
    try {
      final previousUrl = await urlMetaFile.exists()
          ? (await urlMetaFile.readAsString()).trim()
          : '';
      if (previousUrl != downloadUrl && await tempFile.exists()) {
        await tempFile.delete();
      }
      await urlMetaFile.writeAsString(downloadUrl, flush: true);
    } catch (err) {
      AppLogger.warn('UpdateCheckerService', err);
    }

    final notifService = NotificationService();
    const int maxRetries = 5;
    int retryCount = 0;
    int rangeFailureCount = 0;
    bool disableRange = false;
    bool isCompleted = false;
    int totalBytes = 0;

    // Timeout khusus pengunduhan berkas biner agar tahan saat layar ponsel mati / sleep
    final downloadDio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(minutes: 5),
        sendTimeout: const Duration(seconds: 30),
        followRedirects: true,
        maxRedirects: 10,
        headers: {
          'Accept': '*/*',
          'User-Agent': 'UNPAM-Mobile-App',
        },
        validateStatus: (s) => s != null && s >= 200 && s < 400,
      ),
    );

    while (!isCompleted && retryCount < maxRetries) {
      if (cancelToken?.isCancelled ?? false) {
        await notifService.cancelDownloadNotification();
        throw DioException(
          requestOptions: RequestOptions(path: downloadUrl),
          type: DioExceptionType.cancel,
          error: 'Pengunduhan dibatalkan oleh pengguna.',
        );
      }

      int existingBytes = 0;
      if (!disableRange && await tempFile.exists()) {
        existingBytes = await tempFile.length();
      }

      // Jika kita sudah mengetahui totalBytes dan existingBytes sudah genap sesuai ukuran, selesai
      if (totalBytes > 0 && existingBytes >= totalBytes) {
        isCompleted = true;
        break;
      }

      IOSink? sink;
      try {
        final Map<String, dynamic> headers = {'Accept': '*/*'};
        if (!disableRange && existingBytes > 0) {
          headers['Range'] = 'bytes=$existingBytes-';
        }

        final response = await downloadDio.get<ResponseBody>(
          downloadUrl,
          options: Options(
            responseType: ResponseType.stream,
            headers: headers,
          ),
          cancelToken: cancelToken,
        );

        final statusCode = response.statusCode ?? 200;
        final responseBody = response.data;
        if (responseBody == null) {
          throw const SocketException('Stream respon server kosong');
        }

        // Baca Content-Range atau Content-Length untuk mengetahui ukuran berkas total
        final contentRange = response.headers.value('content-range');
        if (contentRange != null && contentRange.contains('/')) {
          final totalStr = contentRange.split('/').last.trim();
          final parsed = int.tryParse(totalStr);
          if (parsed != null && parsed > 0) {
            totalBytes = parsed;
          }
        }
        if (totalBytes <= 0) {
          final lenStr = response.headers.value('content-length');
          if (lenStr != null) {
            final len = int.tryParse(lenStr) ?? 0;
            totalBytes = (statusCode == 206) ? (existingBytes + len) : len;
          }
        }

        int currentReceived = existingBytes;
        final activeSink = (statusCode == 206 && existingBytes > 0)
            ? tempFile.openWrite(mode: FileMode.append)
            : tempFile.openWrite(mode: FileMode.write);
        sink = activeSink;

        if (statusCode != 206 || existingBytes <= 0) {
          existingBytes = 0;
          currentReceived = 0;
        }

        onProgress(currentReceived, totalBytes > 0 ? totalBytes : currentReceived);
        if (totalBytes > 0) {
          notifService.updateDownloadProgress(
            receivedBytes: currentReceived,
            totalBytes: totalBytes,
          );
        }

        await for (final chunk in responseBody.stream) {
          if (cancelToken?.isCancelled ?? false) {
            await activeSink.flush();
            await activeSink.close();
            sink = null;
            await notifService.cancelDownloadNotification();
            throw DioException(
              requestOptions: RequestOptions(path: downloadUrl),
              type: DioExceptionType.cancel,
              error: 'Pengunduhan dibatalkan oleh pengguna.',
            );
          }

          activeSink.add(chunk);
          currentReceived += chunk.length;

          onProgress(currentReceived, totalBytes > 0 ? totalBytes : currentReceived);
          if (totalBytes > 0) {
            notifService.updateDownloadProgress(
              receivedBytes: currentReceived,
              totalBytes: totalBytes,
            );
          }
        }

        await activeSink.flush();
        await activeSink.close();
        sink = null;

        // Verifikasi integritas ukuran berkas setelah stream selesai
        final downloadedSize = await tempFile.length();
        if (totalBytes > 0 && downloadedSize < totalBytes) {
          throw SocketException('Unduhan belum lengkap ($downloadedSize dari $totalBytes bytes)');
        }

        isCompleted = true;
      } catch (e) {
        if (sink != null) {
          try {
            await sink.flush();
            await sink.close();
          } catch (err) {
            AppLogger.warn('UpdateCheckerService', err);
          }
          sink = null;
        }

        if (cancelToken?.isCancelled ?? false) {
          await notifService.cancelDownloadNotification();
          rethrow;
        }

        retryCount++;
        if (retryCount >= maxRetries) {
          await notifService.cancelDownloadNotification();
          rethrow;
        }

        final statusCode = e is DioException ? e.response?.statusCode : null;
        if (existingBytes > 0 && !disableRange) {
          rangeFailureCount++;
        }
        if (shouldResetPartialDownload(
          statusCode: statusCode,
          existingBytes: existingBytes,
          rangeFailures: rangeFailureCount,
        )) {
          disableRange = true;
          totalBytes = 0;
          if (await tempFile.exists()) {
            try {
              await tempFile.delete();
            } catch (_) {}
          }
          onStatusChanged?.call('Mengulang unduhan bersih dari awal...');
        } else {
          final reason = statusCode != null
              ? 'HTTP $statusCode'
              : (e is DioException && e.type == DioExceptionType.connectionTimeout
                  ? 'Timeout'
                  : 'Koneksi terputus');
          final percent = totalBytes > 0 && await tempFile.exists()
              ? ' (${((await tempFile.length() / totalBytes) * 100).toInt()}%)'
              : '';
          onStatusChanged?.call('Menyambung kembali ($reason)$percent...');
        }

        // Backoff bergradasi (1s, 2s, 3s...) sebelum mencoba menyambung kembali
        await Future.delayed(Duration(milliseconds: 1000 * retryCount.clamp(1, 3)));
      }
    }

    await notifService.cancelDownloadNotification();

    if (!isCompleted || !await tempFile.exists() || await tempFile.length() == 0) {
      return OpenResult(
        type: ResultType.fileNotFound,
        message: 'Gagal menyelesaikan pengunduhan berkas APK.',
      );
    }

    // Pindahkan dari file sementara (.part) ke file target (.apk)
    try {
      await tempFile.rename(savePath);
    } catch (_) {
      await tempFile.copy(savePath);
      await tempFile.delete();
    }

    final finalDownloadedFile = File(savePath);
    if (!await finalDownloadedFile.exists() || await finalDownloadedFile.length() == 0) {
      return OpenResult(
        type: ResultType.fileNotFound,
        message: 'File APK tidak ditemukan atau kosong setelah diunduh',
      );
    }

    if (!await isValidApkFile(finalDownloadedFile)) {
      try {
        if (await finalDownloadedFile.exists()) await finalDownloadedFile.delete();
        if (await tempFile.exists()) await tempFile.delete();
        if (await urlMetaFile.exists()) await urlMetaFile.delete();
      } catch (_) {}
      return OpenResult(
        type: ResultType.error,
        message: 'File APK yang terunduh rusak atau bukan arsip APK yang sah. Silakan coba unduh ulang.',
      );
    }

    // Membuka installer Android APK menggunakan Package Archive MIME type
    final result = await OpenFilex.open(
      savePath,
      type: 'application/vnd.android.package-archive',
    );

    return result;
  }

  Future<List<String>> _getDeviceSupportedAbis() async {
    if (Platform.isAndroid) {
      try {
        final info = await DeviceInfoPlugin().androidInfo;
        return info.supportedAbis;
      } catch (err) {
        AppLogger.warn('UpdateCheckerService', err);
      }
    }
    return const [];
  }

  /// Mengambil seluruh riwayat pembaruan langsung dari GitHub Releases API
  Future<List<GitHubRelease>> fetchReleaseHistory({bool forceRefresh = false}) async {
    final prefs = await SharedPreferences.getInstance();
    const cacheKey = 'cached_github_releases_list';

    // 1. Coba ambil data live dari GitHub REST API jika bukan mode offline murni
    try {
      const url = 'https://api.github.com/repos/$_repoOwner/$_repoName/releases?per_page=100';
      final response = await _dio.get<List<dynamic>>(url);

      if (response.statusCode == 200 && response.data != null) {
        final deviceAbis = await _getDeviceSupportedAbis();
        final List<GitHubRelease> releases = [];
        for (final item in response.data!) {
          if (item is Map<String, dynamic>) {
            final release = GitHubRelease.fromJson(item, supportedAbis: deviceAbis);
            if (!release.isDraft) {
              releases.add(release);
            }
          }
        }

        // Urutkan rilis berdasarkan tanggal terbaru
        releases.sort((a, b) {
          final timeA = a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          final timeB = b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          return timeB.compareTo(timeA);
        });

        // Simpan hasil ke cache lokal untuk akses offline
        try {
          final jsonString = jsonEncode(releases.map((e) => e.toJson()).toList());
          await prefs.setString(cacheKey, jsonString);
        } catch (err) {
          AppLogger.warn('UpdateCheckerService', err);
        }

        return releases;
      }
    } catch (_) {
      // Jaringan bermasalah atau rate limit GitHub, lanjut ke fallback cache
    }

    // 2. Fallback: Baca dari cache lokal
    final cached = prefs.getString(cacheKey);
    if (cached != null && cached.isNotEmpty) {
      try {
        final deviceAbis = await _getDeviceSupportedAbis();
        final List<dynamic> list = jsonDecode(cached) as List<dynamic>;
        final releases = list.map((e) => GitHubRelease.fromJson(e as Map<String, dynamic>, supportedAbis: deviceAbis)).toList();
        if (releases.isNotEmpty) return releases;
      } catch (err) {
        AppLogger.warn('UpdateCheckerService', err);
      }
    }

    // 3. Jika offline dan belum ada riwayat rilis asli tersimpan, kembalikan daftar kosong (tanpa data palsu)
    return const [];
  }
}
