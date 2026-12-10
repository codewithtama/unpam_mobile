import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
import 'package:unpam_mobile/features/updater/data/update_checker_service.dart';
import 'package:unpam_mobile/features/updater/domain/models/app_update_info.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

class UpdateDialog extends StatefulWidget {
  final AppUpdateInfo updateInfo;
  final UpdateCheckerService updateService;

  const UpdateDialog({
    super.key,
    required this.updateInfo,
    required this.updateService,
  });

  static Future<void>? show({
    required BuildContext context,
    required AppUpdateInfo updateInfo,
    required UpdateCheckerService updateService,
  }) {
    if (!updateInfo.hasUpdate) return null;
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => UpdateDialog(
        updateInfo: updateInfo,
        updateService: updateService,
      ),
    );
  }

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _isDownloading = false;
  double _progress = 0.0;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _errorMessage;
  String? _statusMessage;
  bool _downloadFinished = false;
  CancelToken? _cancelToken;

  @override
  void dispose() {
    _cancelToken?.cancel('Dialog dismissed');
    super.dispose();
  }

  Future<void> _startDownload() async {
    setState(() {
      _isDownloading = true;
      _errorMessage = null;
      _statusMessage = null;
      _progress = 0.0;
      _cancelToken = CancelToken();
    });

    try {
      final res = await widget.updateService.downloadAndInstallApk(
        downloadUrl: widget.updateInfo.apkDownloadUrl,
        cancelToken: _cancelToken,
        onProgress: (received, total) {
          if (mounted && total > 0) {
            setState(() {
              _receivedBytes = received;
              _totalBytes = total;
              _progress = (received / total).clamp(0.0, 1.0);
              _statusMessage = null;
            });
          }
        },
        onStatusChanged: (status) {
          if (mounted) {
            setState(() {
              _statusMessage = status;
            });
          }
        },
      );

      if (mounted) {
        setState(() {
          _isDownloading = false;
          _downloadFinished = true;
        });

        if (res.type != ResultType.done) {
          // Jika sistem Android memblokir installer otomatis
          setState(() {
            _errorMessage =
                'Gagal membuka installer otomatis (${res.message}). Anda dapat mengunduh APK secara langsung melalui browser.';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _errorMessage = 'Pengunduhan gagal: $e';
        });
      }
    }
  }

  Future<void> _openDownloadInBrowser() async {
    final uri = Uri.parse(widget.updateInfo.apkDownloadUrl);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('Error launching browser update URL: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final info = widget.updateInfo;
    String? dateStr;
    if (info.publishedAt != null) {
      try {
        dateStr = DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(info.publishedAt!);
      } catch (_) {
        dateStr = DateFormat('dd MMM yyyy, HH:mm').format(info.publishedAt!);
      }
    }

    return AlertDialog(
      backgroundColor: colors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.border),
      ),
      contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      titlePadding: EdgeInsets.zero,
      title: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: colors.surfaceAlt,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border(bottom: BorderSide(color: colors.border)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: colors.accentMuted,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const ThePamsLottie(
                assetPath: ThePamsLottieAssets.updateApp,
                size: 52,
                repeat: true,
                fallbackIcon: Icons.system_update_rounded,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pembaruan Tersedia!',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'v${info.currentVersion}  ➔  ${info.latestVersion}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.accent,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    info.releaseTitle,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                if (info.formattedApkSize.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: colors.surfaceAlt,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: colors.border),
                    ),
                    child: Text(
                      info.formattedApkSize,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: colors.textMuted,
                      ),
                    ),
                  ),
              ],
            ),
            if (dateStr != null) ...[
              const SizedBox(height: 2),
              Text(
                'Dirilis pada $dateStr WIB',
                style: TextStyle(fontSize: 11, color: colors.textMuted),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Apa yang baru di versi ini:',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              constraints: const BoxConstraints(maxHeight: 180),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surfaceAlt,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              child: SingleChildScrollView(
                child: Text(
                  info.changelog.trim().isNotEmpty
                      ? info.changelog.trim()
                      : 'Peningkatan stabilitas dan perbaikan bug.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 14, color: colors.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Tips: Jika muncul pesan "paket tidak valid", hapus (uninstall) versi lama di HP terlebih dahulu.',
                    style: TextStyle(fontSize: 10.5, color: colors.textMuted),
                  ),
                ),
              ],
            ),

            if (_isDownloading) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: _progress > 0 ? _progress : null,
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
                backgroundColor: colors.surfaceAlt,
                color: colors.accent,
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${(_progress * 100).toInt()}% Mengunduh...',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: colors.accent,
                    ),
                  ),
                  if (_totalBytes > 0)
                    Text(
                      '${(_receivedBytes / (1024 * 1024)).toStringAsFixed(1)} / ${(_totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB',
                      style: TextStyle(fontSize: 11, color: colors.textMuted),
                    ),
                ],
              ),
              if (_statusMessage != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const SizedBox(
                      width: 12,
                      height: 12,
                      child: ThePamsMiniLoader(size: 12, assetPath: ThePamsLottieAssets.runRex),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.accentGold,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],

            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.dangerMuted,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Color.lerp(colors.surface, AppTheme.dangerRed, 0.3)!,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 16, color: AppTheme.dangerRed),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(fontSize: 11.5, color: AppTheme.dangerRed),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      actions: [
        if (!_isDownloading) ...[
          TextButton(
            onPressed: () async {
              await widget.updateService
                  .skipUpdateVersion(widget.updateInfo.latestVersion);
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(
              'Lewati',
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          ),
          TextButton(
            onPressed: () async {
              await widget.updateService.snoozeUpdatePrompt();
              if (context.mounted) Navigator.pop(context);
            },
            child: Text('Nanti Saja', style: TextStyle(color: colors.textMuted)),
          ),
          if (_errorMessage != null)
            TextButton.icon(
              onPressed: _openDownloadInBrowser,
              icon: const Icon(Icons.open_in_browser_rounded, size: 16),
              label: const Text('Buka Browser'),
            ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.accent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            onPressed: _downloadFinished ? _startDownload : _startDownload,
            icon: Icon(
              _downloadFinished ? Icons.install_mobile_rounded : Icons.download_rounded,
              size: 16,
            ),
            label: Text(
              _downloadFinished ? 'Pasang Ulang' : 'Perbarui Sekarang',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
        ] else ...[
          TextButton(
            onPressed: () {
              _cancelToken?.cancel('Dibatalkan pengguna');
              setState(() => _isDownloading = false);
            },
            child: const Text('Batalkan', style: TextStyle(color: AppTheme.dangerRed)),
          ),
        ],
      ],
    );
  }
}
