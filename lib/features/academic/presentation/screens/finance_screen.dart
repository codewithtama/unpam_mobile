import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../theme/app_theme.dart';
import '../../data/portal_ai_text.dart';
import '../../domain/models/finance_model.dart';
import '../providers/finance_provider.dart';
import '../widgets/portal_ai_assist.dart';
import '../widgets/portal_state_views.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<FinanceProvider>();
      if (provider.semesters.isEmpty || !provider.hasData) provider.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final data = provider.financeData;
    final semesterLabel =
        provider.selectedSemesterItem?.displayName ?? 'Ringkasan Tagihan Kuliah';

    return PortalPageScaffold(
      title: 'Keuangan',
      subtitle: semesterLabel,
      isLoading: provider.isLoading,
      onRefresh: provider.refresh,
      body: _buildBody(context, provider, data),
      aiContext: PortalAiContext(
        pageTitle: 'Keuangan',
        label: 'Keuangan',
        buildPageText: () => PortalAiText.finance(provider.financeData),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    FinanceProvider provider,
    FinanceResponse? data,
  ) {
    final colors = context.appColors;

    if (data == null) {
      if (provider.isLoading) {
        return const PortalLoadingView(message: 'Memuat data keuangan...');
      }
      return PortalErrorView(
        icon: Icons.account_balance_rounded,
        title: 'Gagal Memuat Keuangan',
        message: provider.errorMessage,
        onRetry: provider.refresh,
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        if (provider.errorMessage != null)
          PortalSyncBanner(
            message: provider.errorMessage!,
            onRetry: provider.refresh,
          ),
        _buildSemesterSelectorCard(context, provider),
        const SizedBox(height: 14),
        _buildFinanceSummaryCard(context, data),
        const SizedBox(height: 18),
        _buildSectionHeader(
          context,
          icon: Icons.receipt_long_rounded,
          iconColor: colors.accent,
          title: 'Tagihan Perkuliahan',
          countLabel: '${data.billings.length} Tagihan',
        ),
        const SizedBox(height: 10),
        if (data.billings.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                'Tidak ada tagihan perkuliahan di semester ini.',
                style: TextStyle(color: colors.textMuted, fontSize: 13),
              ),
            ),
          )
        else
          ...data.billings.map((item) => _buildBillingItemCard(context, item)),
        if (data.otherBillings.isNotEmpty) ...[
          const SizedBox(height: 18),
          _buildSectionHeader(
            context,
            icon: Icons.featured_play_list_rounded,
            iconColor: AppTheme.accentGold,
            title: 'Tagihan Lainnya',
            countLabel: '${data.otherBillings.length} Tagihan',
          ),
          const SizedBox(height: 10),
          ...data.otherBillings
              .map((item) => _buildBillingItemCard(context, item)),
        ],
        if (data.spBillings.isNotEmpty) ...[
          const SizedBox(height: 18),
          _buildSectionHeader(
            context,
            icon: Icons.schedule_rounded,
            iconColor: colors.accent,
            title: 'Tagihan Semester Pendek (SP)',
            countLabel: '${data.spBillings.length} Tagihan',
          ),
          const SizedBox(height: 10),
          ...data.spBillings
              .map((item) => _buildBillingItemCard(context, item)),
        ],
      ],
    );
  }

  Widget _buildSectionHeader(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String countLabel,
  }) {
    final colors = context.appColors;
    return Row(
      children: [
        Icon(icon, color: iconColor, size: 19),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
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
            countLabel,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: colors.accent,
            ),
          ),
        ),
      ],
    );
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ThePamsToast.success(context, '$label berhasil disalin');
  }

  Widget _buildSemesterSelectorCard(
    BuildContext context,
    FinanceProvider provider,
  ) {
    final colors = context.appColors;
    final selectedItem = provider.selectedSemesterItem;
    final displayName = selectedItem?.displayName ?? provider.selectedSemesterId;
    final semesters = provider.semesters;

    return LiquidGlassSurface(
      borderRadius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.accentMuted,
              borderRadius: BorderRadius.circular(11),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.calendar_month_rounded,
              color: colors.accent,
              size: 19,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tahun Akademik / Semester',
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  displayName,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Ganti Semester',
            color: colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            onSelected: provider.selectSemester,
            itemBuilder: (ctx) {
              if (semesters.isEmpty) {
                return [
                  PopupMenuItem<String>(
                    value: provider.selectedSemesterId,
                    child: Text(provider.selectedSemesterId),
                  ),
                ];
              }

              return semesters.map((sem) {
                final isSelected =
                    sem.idSemesterRegistrasi == provider.selectedSemesterId;
                return PopupMenuItem<String>(
                  value: sem.idSemesterRegistrasi,
                  child: Row(
                    children: [
                      Icon(
                        isSelected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked,
                        size: 18,
                        color: isSelected ? colors.accent : colors.textMuted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          sem.displayName,
                          style: TextStyle(
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isSelected
                                ? colors.accent
                                : colors.textPrimary,
                            fontSize: 13,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (sem.isActive) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.successGreen.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Aktif',
                            style: TextStyle(
                              fontSize: 10,
                              color: AppTheme.successGreen,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }).toList();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colors.accentMuted,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Ubah',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colors.accent,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 17,
                    color: colors.accent,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFinanceSummaryCard(BuildContext context, FinanceResponse data) {
    final isDark = context.isDarkMode;
    final total = data.totalBillingAmount;
    final lunas = data.totalPaidAmount;
    final belumLunas = data.totalUnpaidAmount;
    final progress = data.paidPercentage.clamp(0.0, 1.0);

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Ringkasan Biaya Kuliah',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              Text(
                '${(progress * 100).round()}%',
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            data.semester?.namaSemesterRegistrasi ?? 'Progres Pelunasan Semester',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.82),
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.22),
              valueColor: AlwaysStoppedAnimation<Color>(
                progress >= 1.0 ? const Color(0xFF4ADE80) : Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _buildSummaryColumn(
                    label: 'Total Tagihan',
                    amount: data.formatCurrency(total),
                    color: Colors.white,
                  ),
                ),
                Container(
                  width: 1,
                  height: 30,
                  color: Colors.white.withValues(alpha: 0.2),
                ),
                Expanded(
                  child: _buildSummaryColumn(
                    label: 'Sudah Dibayar',
                    amount: data.formatCurrency(lunas),
                    color: const Color(0xFF4ADE80),
                  ),
                ),
                Container(
                  width: 1,
                  height: 30,
                  color: Colors.white.withValues(alpha: 0.2),
                ),
                Expanded(
                  child: _buildSummaryColumn(
                    label: 'Sisa Tagihan',
                    amount: data.formatCurrency(belumLunas),
                    color: belumLunas > 0
                        ? const Color(0xFFFCA5A5)
                        : Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryColumn({
    required String label,
    required String amount,
    required Color color,
  }) {
    return Column(
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 10.5,
            color: Colors.white.withValues(alpha: 0.78),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          amount,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: color,
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _buildBillingItemCard(BuildContext context, BillingItem item) {
    final colors = context.appColors;
    final isPaid = item.isPaid;

    return LiquidGlassSurface(
      borderRadius: 18,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.keterangan,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () =>
                          _copyToClipboard(item.noTagihan, 'No. Tagihan'),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'No: ${item.noTagihan}',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textMuted,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Icon(
                            Icons.copy_rounded,
                            size: 13,
                            color: colors.accent,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (isPaid ? AppTheme.successGreen : AppTheme.dangerRed)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isPaid
                          ? Icons.check_circle_rounded
                          : Icons.schedule_rounded,
                      size: 13,
                      color: isPaid ? AppTheme.successGreen : AppTheme.dangerRed,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      item.status,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color:
                            isPaid ? AppTheme.successGreen : AppTheme.dangerRed,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: colors.border),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nominal Tagihan',
                    style: TextStyle(fontSize: 11, color: colors.textMuted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.formattedTotal,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: colors.accent,
                    ),
                  ),
                ],
              ),
              if (isPaid)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      item.namaTempatBayar ?? 'Lunas',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                    if (item.formattedTanggalBayar != null)
                      Text(
                        item.formattedTanggalBayar!,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: colors.textMuted,
                        ),
                      ),
                  ],
                )
              else
                const Text(
                  'Bayar via Bank BNI / Loket',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.accentGold,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
