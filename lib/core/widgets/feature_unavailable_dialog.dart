import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'the_pams_loading.dart';

/// Dialog notifikasi di tengah layar untuk layanan yang sementara belum tersedia
/// (misalnya layanan kampus yang masih bergantung pada portal web SSO).
class FeatureUnavailableDialog extends StatelessWidget {
  final String? featureName;

  const FeatureUnavailableDialog({super.key, this.featureName});

  static Future<void> show(
    BuildContext context, {
    String? featureName,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => FeatureUnavailableDialog(featureName: featureName),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final cleanName = featureName?.trim() ?? '';
    final message = cleanName.isNotEmpty
        ? 'Layanan "$cleanName" saat ini belum tersedia di aplikasi dan akan segera hadir pada pembaruan berikutnya.'
        : 'Fitur ini saat ini belum tersedia di aplikasi dan akan segera hadir pada pembaruan berikutnya.';

    return Dialog(
      backgroundColor: colors.surface,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ThePamsLottie(
              assetPath: ThePamsLottieAssets.underMaintenance,
              size: 172,
              repeat: true,
              fallbackIcon: Icons.hourglass_top_rounded,
            ),
            const SizedBox(height: 8),
            Text(
              'Fitur Belum Tersedia',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: colors.textMuted,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: colors.accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text(
                  'Mengerti',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
