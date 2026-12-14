import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../theme/app_theme.dart';
import '../../domain/models/chat_models.dart';
import '../providers/chat_provider.dart';

class AdminUserDetailSheet extends StatefulWidget {
  final AdminDashboardUser user;
  final VoidCallback onToggleBlock;
  final VoidCallback onToggleMute;

  const AdminUserDetailSheet({
    super.key,
    required this.user,
    required this.onToggleBlock,
    required this.onToggleMute,
  });

  @override
  State<AdminUserDetailSheet> createState() => _AdminUserDetailSheetState();
}

class _AdminUserDetailSheetState extends State<AdminUserDetailSheet> {
  bool _loading = true;
  String? _error;
  AdminUserDetailData? _detail;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res =
        await context.read<ChatProvider>().fetchAdminUserDetail(widget.user.id);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _detail = res.data;
      _error = res.error;
    });
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '-';
    final local = dt.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  String _riskLabel(String code) => switch (code) {
        'MULTI_ACCOUNT_IP' =>
          'Terdeteksi beberapa akun NIM dari IP yang sama dalam 24 jam terakhir',
        'UNVERIFIED_BIODATA' =>
          'Biodata akademik belum tersinkronisasi dari portal',
        'NON_ACTIVE_STUDENT' => 'Status mahasiswa bukan Aktif',
        'BLOCKED_ACCOUNT' => 'Akun sedang diblokir dari aplikasi',
        _ => code,
      };

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final detail = _detail;
    final displayName = detail?.name ?? widget.user.name;
    final displayNim = detail?.nim ?? widget.user.nim;
    final isOnline = detail?.isOnline ?? widget.user.isOnline;
    final isBlocked = detail?.isBlocked ?? widget.user.isBlocked;
    final isMuted = detail?.isMuted ??
        (widget.user.mutedUntil != null &&
            widget.user.mutedUntil!.isAfter(DateTime.now()));
    final verified = detail?.biodataVerified ?? false;
    final initials = displayName.trim().isNotEmpty
        ? displayName.trim().characters.first.toUpperCase()
        : '?';

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      builder: (ctx, scrollController) => Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: colors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor:
                      isBlocked ? AppTheme.dangerRed : colors.accent,
                  child: Text(
                    initials,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'NIM $displayNim',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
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
                    color: verified ? colors.accentMuted : colors.canvas,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: verified ? colors.accent : colors.border,
                    ),
                  ),
                  child: Text(
                    verified ? 'Terverifikasi' : 'Belum Verif',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: verified ? colors.accent : colors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colors.border),
          Expanded(
            child: _loading
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: colors.accent),
                        const SizedBox(height: 12),
                        Text(
                          'Memuat detail profil mahasiswa...',
                          style: TextStyle(
                            color: colors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                    children: [
                      if (_error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colors.canvas,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.dangerRed),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                color: AppTheme.dangerRed,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                    color: colors.textPrimary,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: _loadDetail,
                                child: const Text('Coba Lagi'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (detail != null && detail.hasRiskFlags) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colors.canvas,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.dangerRed),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(
                                    Icons.shield_outlined,
                                    size: 18,
                                    color: AppTheme.dangerRed,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Sinyal Anti-Fraud',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.dangerRed,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              for (final flag in detail.riskFlags)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    '• ${_riskLabel(flag)}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                ),
                              if (detail.sharedIpAccounts.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: detail.sharedIpAccounts
                                      .map(
                                        (acc) => Chip(
                                          label: Text(
                                            '${acc.nim} (${acc.name})',
                                            style:
                                                const TextStyle(fontSize: 11),
                                          ),
                                          backgroundColor: colors.surface,
                                          side:
                                              BorderSide(color: colors.border),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      Text(
                        'Biodata Akademik',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.canvas,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colors.border),
                        ),
                        child: Column(
                          children: [
                            _DetailInfoRow(
                              label: 'Program Studi',
                              value: detail?.prodi ?? '-',
                            ),
                            if (detail?.fakultas != null &&
                                detail!.fakultas!.isNotEmpty)
                              _DetailInfoRow(
                                label: 'Fakultas',
                                value: detail.fakultas!,
                              ),
                            _DetailInfoRow(
                              label: 'Semester',
                              value: detail?.semester ?? '-',
                            ),
                            _DetailInfoRow(
                              label: 'Kelas',
                              value: detail?.kelas ?? '-',
                            ),
                            _DetailInfoRow(
                              label: 'Shift',
                              value: detail?.shift ?? '-',
                            ),
                            _DetailInfoRow(
                              label: 'Status Mahasiswa',
                              value: detail?.studentStatus ?? '-',
                            ),
                            _DetailInfoRow(
                              label: 'Email',
                              value: detail?.emailMasked ?? '-',
                            ),
                            _DetailInfoRow(
                              label: 'No. HP',
                              value: detail?.phoneMasked ?? '-',
                              isLast: true,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Aktivitas & Telemetri',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.canvas,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colors.border),
                        ),
                        child: Column(
                          children: [
                            _DetailInfoRow(
                              label: 'Status Kehadiran',
                              value: isOnline
                                  ? 'Online sekarang'
                                  : 'Terakhir aktif ${_formatDate(detail?.lastSeenAt ?? widget.user.lastSeenAt)}',
                            ),
                            _DetailInfoRow(
                              label: 'Aktivitas Terakhir',
                              value: detail?.currentActivity ??
                                  widget.user.currentActivity ??
                                  '-',
                            ),
                            if ((detail?.currentCourse ??
                                    widget.user.currentCourse) !=
                                null)
                              _DetailInfoRow(
                                label: 'Mata Kuliah',
                                value: detail?.currentCourse ??
                                    widget.user.currentCourse!,
                              ),
                            _DetailInfoRow(
                              label: 'Perangkat',
                              value: detail?.deviceModel ?? '-',
                            ),
                            _DetailInfoRow(
                              label: 'Versi Aplikasi',
                              value: detail?.appVersion ?? '-',
                            ),
                            _DetailInfoRow(
                              label: 'IP Terakhir',
                              value: detail?.lastIp ?? '-',
                            ),
                            _DetailInfoRow(
                              label: 'Akun di IP Sama (24j)',
                              value: '${detail?.sharedIpNimCount ?? 0} akun',
                            ),
                            _DetailInfoRow(
                              label: 'Statistik Pesan',
                              value:
                                  '${detail?.totalMessages ?? 0} total (${detail?.deletedMessages ?? 0} dihapus)',
                            ),
                            _DetailInfoRow(
                              label: 'Bergabung Sejak',
                              value: _formatDate(detail?.createdAt),
                              isLast: true,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          if (!widget.user.isAdmin) ...[
            Divider(height: 1, color: colors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: widget.onToggleMute,
                      icon: Icon(
                        isMuted
                            ? Icons.volume_up_rounded
                            : Icons.volume_off_rounded,
                      ),
                      label: Text(isMuted ? 'Unmute Chat' : 'Mute 1 Jam'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor:
                            isBlocked ? colors.accent : AppTheme.dangerRed,
                      ),
                      onPressed: widget.onToggleBlock,
                      icon: Icon(
                        isBlocked
                            ? Icons.lock_open_rounded
                            : Icons.block_rounded,
                      ),
                      label: Text(isBlocked ? 'Buka Blokir' : 'Blokir'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailInfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isLast;

  const _DetailInfoRow({
    required this.label,
    required this.value,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 132,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: colors.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
