import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/feature_unavailable_dialog.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../theme/app_theme.dart';
import '../../data/portal_ai_text.dart';
import '../../domain/models/seminar_certificate_model.dart';
import '../providers/academic_portal_provider.dart';
import '../widgets/portal_ai_assist.dart';
import '../widgets/portal_state_views.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
class SeminarCertificateScreen extends StatefulWidget {
  const SeminarCertificateScreen({super.key});

  @override
  State<SeminarCertificateScreen> createState() =>
      _SeminarCertificateScreenState();
}

class _SeminarCertificateScreenState extends State<SeminarCertificateScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<AcademicPortalProvider>();
      if (!provider.certificates.hasData) {
        provider.fetchCertificates();
      }
    });
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ThePamsToast.success(context, '$label berhasil disalin');
  }

  void _showCertificateDialog(SeminarCertificateItem item) {
    final colors = context.appColors;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.border),
        ),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colors.accentMuted,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.workspace_premium_rounded,
                color: colors.accent,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Detail Sertifikat',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.namaEvent,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            _buildDialogRow(
              colors,
              'Jenis Kegiatan',
              item.jenisEvent ?? 'Seminar',
            ),
            _buildDialogRow(
              colors,
              'Tanggal Pelaksanaan',
              item.formattedDate,
            ),
            _buildDialogRow(
              colors,
              'Status Sertifikat',
              item.isVerified ? 'Terverifikasi (Approved)' : 'Pending',
              isSuccess: item.isVerified,
            ),
            const SizedBox(height: 10),
            Text(
              'Nomor Barcode / ID Sertifikat:',
              style: TextStyle(fontSize: 11.5, color: colors.textMuted),
            ),
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: colors.surfaceAlt,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item.nomorBarcode,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () =>
                        _copyToClipboard(item.nomorBarcode, 'Nomor Barcode'),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.copy_rounded,
                        size: 16,
                        color: colors.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogRow(
    AppColorTokens colors,
    String label,
    String value, {
    bool isSuccess = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, color: colors.textMuted),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isSuccess ? AppTheme.successGreen : colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AcademicPortalProvider>();
    final resource = provider.certificates;
    final count = resource.data?.length ?? 0;

    return PortalPageScaffold(
      title: 'Sertifikat & Seminar',
      subtitle: count > 0
          ? '$count kegiatan tercatat di portofolio'
          : 'Portofolio Seminar & Kegiatan',
      isLoading: resource.isLoading,
      onRefresh: () => provider.fetchCertificates(forceRefresh: true),
      body: _buildBody(context, provider, resource),
      aiContext: PortalAiContext(
        pageTitle: 'Seminar & Sertifikat',
        label: 'Sertifikat',
        buildPageText: () => PortalAiText.certificates(provider.certificates.data),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AcademicPortalProvider provider,
    PortalResource<List<SeminarCertificateItem>> resource,
  ) {
    final colors = context.appColors;
    final certificates = resource.data;
    Future<void> retry() => provider.fetchCertificates(forceRefresh: true);

    if (certificates == null) {
      if (resource.isLoading) {
        return const PortalLoadingView(message: 'Memuat riwayat seminar...');
      }
      return PortalErrorView(
        icon: Icons.card_membership_rounded,
        title: 'Gagal Memuat Sertifikat',
        message: resource.error,
        onRetry: retry,
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        if (resource.error != null)
          PortalSyncBanner(message: resource.error!, onRetry: retry),
        _buildHeroSummaryCard(context, certificates),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: Text(
                'Daftar Kegiatan',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colors.accentMuted,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${certificates.length} Sertifikat',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: colors.accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (certificates.isEmpty)
          _buildEmptyCertificates(context)
        else
          ...certificates.map((item) => _buildCertificateCard(context, item)),
      ],
    );
  }

  Widget _buildHeroSummaryCard(
    BuildContext context,
    List<SeminarCertificateItem> certificates,
  ) {
    final isDark = context.isDarkMode;
    final verifiedCount = certificates.where((c) => c.isVerified).length;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF1A2D6B), Color(0xFF2845C7)]
              : const [Color(0xFF355CEB), Color(0xFF2845C7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF355CEB).withValues(alpha: 0.22),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.workspace_premium_rounded,
              size: 28,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Portofolio Sertifikat',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$verifiedCount dari ${certificates.length} sertifikat kegiatan telah terverifikasi.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.84),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => FeatureUnavailableDialog.show(
                    context,
                    featureName: 'Event Management UNPAM',
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.event_available_rounded,
                          size: 15,
                          color: Color(0xFF2845C7),
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Buka Portal Event (EMS)',
                          style: TextStyle(
                            color: Color(0xFF2845C7),
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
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
    );
  }

  Widget _buildCertificateCard(
    BuildContext context,
    SeminarCertificateItem item,
  ) {
    final colors = context.appColors;
    final isVerified = item.isVerified;

    return InkWell(
      onTap: () => _showCertificateDialog(item),
      borderRadius: BorderRadius.circular(18),
      child: LiquidGlassSurface(
        borderRadius: 18,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: colors.accentMuted,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    item.jenisEvent ?? 'Seminar',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colors.accent,
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: (isVerified
                            ? AppTheme.successGreen
                            : AppTheme.accentGold)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isVerified
                            ? Icons.check_circle_rounded
                            : Icons.access_time_rounded,
                        size: 12,
                        color: isVerified
                            ? AppTheme.successGreen
                            : AppTheme.accentGold,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isVerified ? 'Terverifikasi' : 'Pending',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: isVerified
                              ? AppTheme.successGreen
                              : AppTheme.accentGold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              item.namaEvent,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
                height: 1.3,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 11),
            Divider(height: 1, color: colors.border),
            const SizedBox(height: 9),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 13,
                      color: colors.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      item.formattedDate,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Icon(
                      Icons.qr_code_2_rounded,
                      size: 14,
                      color: colors.accent,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      item.shortBarcode,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: colors.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyCertificates(BuildContext context) {
    final colors = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(
          children: [
            Icon(
              Icons.workspace_premium_outlined,
              size: 50,
              color: colors.textMuted,
            ),
            const SizedBox(height: 12),
            Text(
              'Belum ada sertifikat seminar',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Sertifikat kegiatan atau seminar akan muncul di sini',
              style: TextStyle(fontSize: 12, color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
