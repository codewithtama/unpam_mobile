import 'dart:io';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../../theme/app_theme.dart';
import '../../data/my_unpam_session.dart';
import 'portal_ai_assist.dart';
import 'sso_auth_modal.dart';

Future<void> reconnectPortal(
  BuildContext context,
  Future<void> Function() onConnected,
) async {
  final success = await SsoAuthModal.show(context);
  if (success != true || !context.mounted) return;
  ThePamsToast.success(context, 'Akun Satu UNPAM & My UNPAM berhasil terhubung');
  await onConnected();
}

Future<void> downloadAndOpenPortalPdf(
  BuildContext context, {
  required Future<File> Function() download,
  required String label,
}) async {
  ThePamsToast.info(
    context,
    'Mengunduh PDF $label dari My UNPAM...',
    assetPath: ThePamsLottieAssets.unduhPdf,
    duration: const Duration(seconds: 2),
  );
  try {
    final file = await download();
    if (!context.mounted) return;
    ThePamsToast.success(context, 'PDF $label berhasil diunduh');
    await OpenFilex.open(file.path);
  } catch (e) {
    if (!context.mounted) return;
    ThePamsToast.error(
      context,
      e.toString().replaceFirst('Exception: ', ''),
    );
  }
}

/// Kerangka halaman akademik terpadu dengan [CampusCurvedHeader] Royal Cobalt
/// (seragam dengan halaman Jadwal Kuliah & Ruang Kelas E-Learning) serta frame responsif.
class PortalPageScaffold extends StatefulWidget {
  final String title;
  final String? subtitle;
  final bool isLoading;
  final Future<void> Function() onRefresh;
  final Widget body;
  final PortalAiContext? aiContext;
  final List<Widget> extraActions;

  const PortalPageScaffold({
    super.key,
    required this.title,
    this.subtitle,
    required this.isLoading,
    required this.onRefresh,
    required this.body,
    this.aiContext,
    this.extraActions = const [],
  });

  @override
  State<PortalPageScaffold> createState() => _PortalPageScaffoldState();
}

class _PortalPageScaffoldState extends State<PortalPageScaffold> {
  final GlobalKey<PortalAiAssistState> _aiKey = GlobalKey<PortalAiAssistState>();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final session = context.watch<MyUnpamSession>();
    final busy = widget.isLoading || session.isRefreshing;

    return LiquidGlassScaffold(
      body: Column(
        children: [
          CampusCurvedHeader(
            title: widget.title,
            subtitle: widget.subtitle,
            showBackButton: true,
            actions: [
              ...widget.extraActions,
              IconButton(
                tooltip: 'Perbarui',
                onPressed: busy ? null : widget.onRefresh,
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: ThePamsMiniLoader(size: 18, assetPath: ThePamsLottieAssets.refresh),
                      )
                    : const Icon(
                        Icons.refresh_rounded,
                        color: Colors.white,
                        size: 21,
                      ),
              ),
              IconButton(
                tooltip: 'Hubungkan ulang akun',
                onPressed: () => reconnectPortal(context, widget.onRefresh),
                icon: const Icon(
                  Icons.link_rounded,
                  color: Colors.white,
                  size: 21,
                ),
              ),
            ],
          ),
          if (session.isRefreshing)
            const LinearProgressIndicator(
              minHeight: 2.5,
              color: AppTheme.accentGold,
              backgroundColor: Colors.transparent,
            ),
          Expanded(
            child: AdaptiveContentFrame(
              child: _wrapWithAi(
                ThePamsRefreshIndicator(
                  color: colors.accent,
                  onRefresh: widget.onRefresh,
                  child: widget.body,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _wrapWithAi(Widget content) {
    final ai = widget.aiContext;
    if (ai == null) return content;
    return PortalAiAssist(
      key: _aiKey,
      aiContext: ai,
      child: content,
    );
  }
}

class PortalLoadingView extends StatelessWidget {
  final String message;

  const PortalLoadingView({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final refreshing = context.watch<MyUnpamSession>().isRefreshing;
    return ShimmerSkeletonList(
      message: refreshing ? 'Menyegarkan data portal...' : message,
      itemCount: 4,
      showHeaderCard: true,
    );
  }
}

class PortalErrorView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Future<void> Function() onRetry;

  const PortalErrorView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final session = context.watch<MyUnpamSession>();
    final needsLogin = session.needsLogin;

    final lowerMsg = (message ?? '').toLowerCase();
    final isCloudflareError = session.lastRefreshBlockedByCloudflare ||
        lowerMsg.contains('cloudflare') ||
        lowerMsg.contains('verifikasi keamanan');
    final isSessionRefreshError = lowerMsg.contains('menyegarkan sesi') ||
        (lowerMsg.contains('sesi') && lowerMsg.contains('habis'));
    final showReconnect = needsLogin || isSessionRefreshError;
    final isOfflineError = !isCloudflareError &&
        !isSessionRefreshError &&
        (lowerMsg.contains('internet') ||
            lowerMsg.contains('koneksi') ||
            lowerMsg.contains('timeout') ||
            lowerMsg.contains('socket') ||
            lowerMsg.contains('offline'));

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 64, 24, 24),
      children: [
        Center(
          child: ThePamsLottie(
            assetPath: needsLogin
                ? ThePamsLottieAssets.login
                : (isOfflineError
                    ? ThePamsLottieAssets.offline
                    : ThePamsLottieAssets.error404),
            size: 200,
            repeat: true,
            fallbackIcon: needsLogin ? Icons.lock_person_rounded : icon,
            fallbackColor: needsLogin ? colors.accent : AppTheme.dangerRed,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          needsLogin ? 'Hubungkan Akun Satu UNPAM' : title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          message ?? 'Terjadi kendala saat memuat data dari My UNPAM.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: colors.textMuted,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 22),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            if (isCloudflareError)
              ElevatedButton.icon(
                onPressed: () async {
                  final cleared = await CloudflareClearanceModal.show(
                    context,
                    targetUrl: ApiConstants.myUnpamBaseUrl,
                    portalTitle: 'My UNPAM',
                  );
                  if (cleared == true && context.mounted) {
                    await session.syncCookies();
                    session.markConnected();
                    await onRetry();
                  }
                },
                icon: const Icon(Icons.verified_user_rounded, size: 18),
                label: const Text('Verifikasi Cloudflare'),
              ),
            if (showReconnect)
              ElevatedButton.icon(
                onPressed: () => reconnectPortal(context, onRetry),
                icon: const Icon(Icons.link_rounded, size: 18),
                label: Text(
                  needsLogin ? 'Hubungkan Akun' : 'Hubungkan Ulang Akun',
                ),
              ),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ],
    );
  }
}

class PortalSyncBanner extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;

  const PortalSyncBanner({
    super.key,
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final needsLogin = context.watch<MyUnpamSession>().needsLogin;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppTheme.accentGold.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.accentGold.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: 18,
            color: AppTheme.accentGold,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Menampilkan data tersimpan. $message',
              style: TextStyle(
                fontSize: 11.5,
                color: colors.textPrimary,
                height: 1.3,
              ),
            ),
          ),
          TextButton(
            onPressed:
                needsLogin ? () => reconnectPortal(context, onRetry) : onRetry,
            child: Text(needsLogin ? 'Hubungkan' : 'Coba lagi'),
          ),
        ],
      ),
    );
  }
}
