import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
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
              borderRadius: BorderRadius.circular(18),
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
            ...mainBills.asMap().entries.map(
                  (entry) => _BillCard(
                    bill: entry.value,
                    toneIndex: entry.key,
                    categoryLabel: 'Tagihan #${entry.value.nomorUrut > 0 ? entry.value.nomorUrut : entry.key + 1}',
                    onCopy: () => _copyBillNumber(entry.value.noTagihan),
                  ),
                ),
          ],
          if (otherBills.isNotEmpty) ...[
            const SizedBox(height: 6),
            _SectionLabel(
              title: 'Tagihan Lainnya (${otherBills.length})',
              colors: colors,
            ),
            const SizedBox(height: 8),
            ...otherBills.asMap().entries.map(
                  (entry) => _BillCard(
                    bill: entry.value,
                    toneIndex: entry.key + 2,
                    categoryLabel: 'Tagihan Lainnya',
                    onCopy: () => _copyBillNumber(entry.value.noTagihan),
                  ),
                ),
          ],
          if (spBills.isNotEmpty) ...[
            const SizedBox(height: 6),
            _SectionLabel(
              title: 'Tagihan Semester Pendek (${spBills.length})',
              colors: colors,
            ),
            const SizedBox(height: 8),
            ...spBills.asMap().entries.map(
                  (entry) => _BillCard(
                    bill: entry.value,
                    toneIndex: entry.key + 4,
                    categoryLabel: 'Semester Pendek',
                    onCopy: () => _copyBillNumber(entry.value.noTagihan),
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

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: colors.accentMuted,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.account_balance_wallet_rounded,
                  size: 24,
                  color: colors.accent,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.semesterName,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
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
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: data.isAllPaid
                      ? colors.successMuted
                      : colors.warningMuted,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  data.isAllPaid
                      ? 'Lunas Semua'
                      : '${data.unpaidCount} Belum Lunas',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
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
              color:
                  data.isAllPaid ? AppTheme.successGreen : colors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: data.paidProgress,
              minHeight: 7,
              backgroundColor: Color.lerp(colors.surface, colors.border, 0.5)!,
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
        borderRadius: BorderRadius.circular(12),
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
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: active ? colors.accent : colors.surfaceAlt,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: active ? Colors.white : colors.textMuted,
                ),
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
  final int toneIndex;
  final String categoryLabel;
  final VoidCallback onCopy;

  const _BillCard({
    required this.bill,
    required this.toneIndex,
    required this.categoryLabel,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, toneIndex);
    final statusColor =
        bill.isPaid ? AppTheme.successGreen : AppTheme.accentGold;
    final statusIcon = bill.isPaid
        ? Icons.check_circle_rounded
        : Icons.schedule_rounded;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Color.lerp(tone.background, tone.accent, 0.08)!,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.receipt_long_rounded,
                        size: 16,
                        color: tone.accent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          categoryLabel,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: bill.isPaid
                        ? colors.successMuted
                        : colors.warningMuted,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 12, color: statusColor),
                      const SizedBox(width: 4),
                      Text(
                        bill.isPaid ? 'Lunas' : 'Belum Lunas',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bill.keterangan,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  bill.formattedAmount,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: tone.accent,
                  ),
                ),
                if (bill.noTagihan.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Divider(height: 1, color: colors.border),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.confirmation_number_outlined,
                        size: 15,
                        color: colors.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          bill.noTagihan,
                          style: TextStyle(
                            fontSize: 12,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: onCopy,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Color.lerp(
                              tone.background,
                              tone.accent,
                              0.12,
                            )!,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.copy_rounded,
                                size: 13,
                                color: tone.accent,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Salin VA',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: tone.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (bill.isPaid) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.account_balance_rounded,
                        size: 14,
                        color: colors.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          [
                            if (bill.namaTempatBayar?.isNotEmpty == true)
                              bill.namaTempatBayar!,
                            if (bill.channel?.isNotEmpty == true)
                              bill.channel!,
                            if (bill.tanggalBayar?.isNotEmpty == true)
                              bill.formattedPaymentDate,
                          ].join(' • '),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
