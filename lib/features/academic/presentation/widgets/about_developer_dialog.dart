import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';

/// Dialog informasi aplikasi, versi terpasang, serta identitas & kontak pengembang.
class AboutDeveloperDialog extends StatefulWidget {
  static const String developerName = 'codewithtama';
  static const String developerEmail = 'tamavons12@gmail.com';

  const AboutDeveloperDialog({super.key});

  @override
  State<AboutDeveloperDialog> createState() => _AboutDeveloperDialogState();
}

class _AboutDeveloperDialogState extends State<AboutDeveloperDialog> {
  String? _versionLabel;

  @override
  void initState() {
    super.initState();
    _loadPackageInfo();
  }

  Future<void> _loadPackageInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      final label = info.buildNumber.isNotEmpty
          ? 'v${info.version} (Build ${info.buildNumber})'
          : 'v${info.version}';
      setState(() => _versionLabel = label);
    } catch (_) {
      // Abaikan jika PackageInfo belum tersedia di lingkungan pengujian.
    }
  }

  Future<void> _copyEmail() async {
    await Clipboard.setData(
      const ClipboardData(text: AboutDeveloperDialog.developerEmail),
    );
    if (mounted) {
      ThePamsToast.success(context, 'Email pengembang disalin.');
    }
  }

  Future<void> _sendFeedbackEmail() async {
    final versionSuffix = _versionLabel != null ? ' ($_versionLabel)' : '';
    final uri = Uri(
      scheme: 'mailto',
      path: AboutDeveloperDialog.developerEmail,
      queryParameters: {
        'subject': 'Masukan The PAMs Mobile$versionSuffix',
      },
    );
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        await _copyEmail();
      }
    } catch (_) {
      await _copyEmail();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.accentMuted,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.school_rounded,
              color: context.appColors.accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tentang The PAMs Mobile',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                if (_versionLabel != null)
                  Text(
                    _versionLabel!,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: colors.textMuted,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Aplikasi perkuliahan dan akademik terpadu untuk mahasiswa Universitas Pamulang. Terhubung langsung dengan Satu UNPAM, My UNPAM, dan Mentari.',
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 16,
                      color: context.appColors.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pengembang',
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.textMuted,
                            ),
                          ),
                          Text(
                            AboutDeveloperDialog.developerName,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _copyEmail,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Icon(
                          Icons.email_outlined,
                          size: 16,
                          color: context.appColors.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Email',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colors.textMuted,
                                ),
                              ),
                              Text(
                                AboutDeveloperDialog.developerEmail,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.copy_rounded,
                          size: 15,
                          color: colors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: _sendFeedbackEmail,
          icon: const Icon(Icons.mail_outline_rounded, size: 17),
          label: const Text('Kirim Masukan'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
      ],
    );
  }
}
