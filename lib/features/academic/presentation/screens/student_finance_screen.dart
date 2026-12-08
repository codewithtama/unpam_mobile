import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/student_finance_model.dart';
import '../providers/academic_portal_provider.dart';
import '../widgets/portal_state_views.dart';
import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';

enum _FinanceFilter { all, unpaid, paid }

class StudentFinanceScreen extends StatefulWidget {
  const StudentFinanceScreen({super.key});

  @override
  State<StudentFinanceScreen> createState() => _StudentFinanceScreenState();
}

class _StudentFinanceScreenState extends State<StudentFinanceScreen> {
  _FinanceFilter _filter = _FinanceFilter.all;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<AcademicPortalProvider>();
      if (!provider.finance.hasData) {
        provider.fetchFinance();
      }
    });
  }

  void _copyBillNumber(String billNo) {
    if (billNo.isEmpty) return;
    Clipboard.setData(ClipboardData(text: billNo));
    ThePamsToast.success(context, 'Nomor tagihan $billNo disalin');
  }

  List<StudentBillItem> _applyFilter(List<StudentBillItem> items) {
    switch (_filter) {
      case _FinanceFilter.all:
        return items;
      case _FinanceFilter.unpaid:
        return items.where((b) => !b.isPaid).toList();
      case _FinanceFilter.paid:
        return items.where((b) => b.isPaid).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AcademicPortalProvider>();
    final resource = provider.finance;

    return PortalPageScaffold(
      title: 'Keuangan & Tagihan',
      subtitle: resource.data?.semesterName ?? 'Ringkasan pembayaran kuliah',
      isLoading: resource.isLoading,
      onRefresh: () => provider.fetchFinance(forceRefresh: true),
      body: _buildBody(context, provider, resource),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AcademicPortalProvider provider,
    PortalResource<StudentFinanceResponse> resource,
  ) {
    final colors = context.appColors;
    final data = resource.data;
    Future<void> retry() => provider.fetchFinance(forceRefresh: true);

    if (data == null) {
      if (resource.isLoading) {
        return const PortalLoadingView(
          message: 'Memuat ringkasan keuangan & tagihan...',
        );
      }
      return PortalErrorView(
        icon: Icons.account_balance_wallet_outlined,
        title: 'Gagal Memuat Keuangan',
        message: resource.error,
        onRetry: retry,
      );
    }

    final mainBills = _applyFilter(data.tagihan);
    final otherBills = _applyFilter(data.tagihanLainnya);
    final spBills = _applyFilter(data.tagihanSp);
    final hasVisible =
        mainBills.isNotEmpty || otherBills.isNotEmpty || spBills.isNotEmpty;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        if (resource.error != null)
          PortalSyncBanner(message: resource.error!, onRetry: retry),
        _FinanceSummaryCard(data: data),
        const SizedBox(height: 14),
        _FilterSegmentBar(
          selected: _filter,
          allCount: data.allBills.length,
          unpaidCount: data.unpaidCount,
          paidCount: data.paidCount,
          onChanged: (next) => setState(() => _filter = next),
        ),
        const SizedBox(height: 14),
        if (!hasVisible)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 36,
                  color: colors.accent,
                ),
                const SizedBox(height: 10),
                Text(
                  _filter == _FinanceFilter.unpaid
                      ? 'Tidak ada tagihan yang belum lunas.'
                      : 'Tidak ada data tagihan pada filter ini.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: colors.textMuted,
                  ),
                ),
              ],
            ),
          )
        else ...[
          if (mainBills.isNotEmpty) ...[
            _SectionLabel(
              title: 'Tagihan Utama (${mainBills.length})',
              colors: colors,
            ),
            const SizedBox(height: 8),
            ...mainBills.map(
              (b) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _BillCard(
                  bill: b,
                  onCopy: () => _copyBillNumber(b.noTagihan),
                ),
              ),
            ),
          ],
          if (otherBills.isNotEmpty) ...[
            const SizedBox(height: 8),
            _SectionLabel(
              title: 'Tagihan Lainnya (${otherBills.length})',
              colors: colors,
            ),
            const SizedBox(height: 8),
            ...otherBills.map(
              (b) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _BillCard(
                  bill: b,
                  onCopy: () => _copyBillNumber(b.noTagihan),
                ),
              ),
            ),
          ],
          if (spBills.isNotEmpty) ...[
            const SizedBox(height: 8),
            _SectionLabel(
              title: 'Tagihan Semester Pendek (${spBills.length})',
              colors: colors,
            ),
            const SizedBox(height: 8),
            ...spBills.map(
              (b) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _BillCard(
                  bill: b,
                  onCopy: () => _copyBillNumber(b.noTagihan),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _FinanceSummaryCard extends StatelessWidget {
  final StudentFinanceResponse data;

  const _FinanceSummaryCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pastelBg = isDark ? colors.surfaceAlt : const Color(0xFFEEF5FF);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: pastelBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: colors.accentMuted,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.account_balance_wallet_rounded,
                  size: 20,
                  color: colors.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.semesterName,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    Text(
                      '${data.paidCount} dari ${data.allBills.length} tagihan lunas',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: (data.isAllPaid
                          ? AppTheme.successGreen
                          : AppTheme.accentGold)
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  data.isAllPaid ? 'Lunas Semua' : '${data.unpaidCount} Belum Lunas',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: data.isAllPaid
                        ? AppTheme.successGreen
                        : AppTheme.accentGold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Sisa Tagihan',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            StudentFinanceResponse.formatRupiah(data.unpaidAmount),
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: data.isAllPaid ? AppTheme.successGreen : colors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: data.paidProgress,
              minHeight: 7,
              backgroundColor: colors.border.withValues(alpha: 0.5),
              valueColor: AlwaysStoppedAnimation<Color>(
                data.isAllPaid ? AppTheme.successGreen : colors.accent,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MiniStat(
                  label: 'Total Tagihan',
                  value: StudentFinanceResponse.formatRupiah(data.totalAmount),
                  valueColor: colors.textPrimary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniStat(
                  label: 'Sudah Dibayar',
                  value: StudentFinanceResponse.formatRupiah(data.paidAmount),
                  valueColor: AppTheme.successGreen,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _MiniStat({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: colors.textMuted),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterSegmentBar extends StatelessWidget {
  final _FinanceFilter selected;
  final int allCount;
  final int unpaidCount;
  final int paidCount;
  final ValueChanged<_FinanceFilter> onChanged;

  const _FilterSegmentBar({
    required this.selected,
    required this.allCount,
    required this.unpaidCount,
    required this.paidCount,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    Widget tab(_FinanceFilter value, String label) {
      final active = selected == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(value),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: active ? colors.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : colors.textMuted,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          tab(_FinanceFilter.all, 'Semua ($allCount)'),
          tab(_FinanceFilter.unpaid, 'Belum ($unpaidCount)'),
          tab(_FinanceFilter.paid, 'Lunas ($paidCount)'),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String title;
  final AppColorTokens colors;

  const _SectionLabel({required this.title, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w800,
        color: colors.textPrimary,
      ),
    );
  }
}

class _BillCard extends StatelessWidget {
  final StudentBillItem bill;
  final VoidCallback onCopy;

  const _BillCard({required this.bill, required this.onCopy});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final statusColor =
        bill.isPaid ? AppTheme.successGreen : AppTheme.accentGold;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(18),
      ),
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
                      bill.keterangan,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      bill.formattedAmount,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: colors.accent,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  bill.isPaid ? 'LUNAS' : 'BELUM LUNAS',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          if (bill.noTagihan.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.receipt_long_rounded,
                    size: 15,
                    color: colors.textMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No. Tagihan: ${bill.noTagihan}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: onCopy,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.copy_rounded,
                            size: 14,
                            color: colors.accent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Salin',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: colors.accent,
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
          if (bill.isPaid) ...[
            const SizedBox(height: 8),
            Text(
              [
                if (bill.namaTempatBayar?.isNotEmpty == true)
                  bill.namaTempatBayar!,
                if (bill.channel?.isNotEmpty == true) bill.channel!,
                if (bill.tanggalBayar?.isNotEmpty == true)
                  bill.formattedPaymentDate,
              ].join(' • '),
              style: TextStyle(
                fontSize: 11.5,
                color: colors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
