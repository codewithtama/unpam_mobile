import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/chat_models.dart';
import '../providers/chat_provider.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  Timer? _refreshTimer;
  AdminDashboardData? _data;
  bool _isLoading = true;
  bool _isFetching = false;
  String? _error;
  int _filterIndex = 0; // 0 = Semua, 1 = Online, 2 = Di Mentari
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDashboard();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _loadDashboard(silent: true),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _loadDashboard(silent: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadDashboard({bool silent = false}) async {
    if (_isFetching) return;
    _isFetching = true;
    if (!silent && mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final result = await context.read<ChatProvider>().fetchAdminDashboard();
      if (!mounted) return;
      setState(() {
        _data = result;
        _isLoading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (!silent || _data == null) {
        setState(() {
          _isLoading = false;
          _error = e.toString();
        });
      }
    } finally {
      _isFetching = false;
    }
  }

  Future<void> _toggleBlockUser(AdminDashboardUser user) async {
    final chat = context.read<ChatProvider>();
    if (user.isBlocked) {
      final err = await chat.setUserBlocked(user.id, blocked: false);
      if (!mounted) return;
      if (err != null) {
        ThePamsToast.error(context, err);
      } else {
        ThePamsToast.success(context, 'Blokir ${user.name} dibuka.');
        _loadDashboard(silent: true);
      }
      return;
    }

    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Blokir ${user.name}?'),
        content: TextField(
          controller: reasonCtrl,
          decoration: const InputDecoration(
            labelText: 'Alasan blokir (opsional)',
            hintText: 'Mis. Spam / penyalahgunaan aplikasi',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Blokir'),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || !mounted) return;

    final err = await chat.setUserBlocked(
      user.id,
      blocked: true,
      reason: reason,
    );
    if (!mounted) return;
    if (err != null) {
      ThePamsToast.error(context, err);
    } else {
      ThePamsToast.success(context, '${user.name} diblokir dari aplikasi.');
      _loadDashboard(silent: true);
    }
  }

  void _showUserDetailSheet(AdminDashboardUser user) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.appColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _AdminUserDetailSheet(
        user: user,
        onToggleBlock: () {
          Navigator.of(ctx).pop();
          _toggleBlockUser(user);
        },
        onToggleMute: () {
          Navigator.of(ctx).pop();
          _toggleMute(user);
        },
      ),
    );
  }

  Future<void> _toggleMute(AdminDashboardUser user) async {
    final isMuted =
        user.mutedUntil != null && user.mutedUntil!.isAfter(DateTime.now());
    final err = await context.read<ChatProvider>().muteUser(
          user.id,
          durationMinutes: isMuted ? 0 : 60,
        );
    if (!mounted) return;
    if (err != null) {
      ThePamsToast.error(context, err);
    } else {
      ThePamsToast.success(
        context,
        isMuted
            ? '${user.name} berhasil di-unmute.'
            : '${user.name} di-mute 1 jam.',
      );
      _loadDashboard(silent: true);
    }
  }

  Future<void> _confirmExitAdminMode() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Mode Admin?'),
        content: const Text(
          'Anda akan kembali ke mode pengguna biasa dan fitur Admin akan disembunyikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final err = await context.read<ChatProvider>().demoteAdmin();
    if (!mounted) return;
    if (err != null) {
      ThePamsToast.error(context, err);
    } else {
      ThePamsToast.success(context, 'Berhasil keluar dari Mode Admin.');
      Navigator.of(context).pop();
    }
  }

  List<AdminDashboardUser> _filteredUsers(List<AdminDashboardUser> users) {
    final q = _searchQuery.trim().toLowerCase();
    return users.where((u) {
      if (_filterIndex == 1 && !u.isOnline) return false;
      if (_filterIndex == 2 && !u.isInMentari) return false;
      if (q.isEmpty) return true;
      return u.name.toLowerCase().contains(q) ||
          u.nim.toLowerCase().contains(q) ||
          (u.currentCourse?.toLowerCase().contains(q) ?? false) ||
          (u.currentSection?.toLowerCase().contains(q) ?? false) ||
          (u.currentActivity?.toLowerCase().contains(q) ?? false);
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final data = _data;
    final filtered =
        data != null ? _filteredUsers(data.users) : const <AdminDashboardUser>[];

    return LiquidGlassScaffold(
      body: Column(
        children: [
          CampusCurvedHeader(
            title: 'Dashboard Admin',
            subtitle: 'Pantau aktivitas & moderasi pengguna',
            showBackButton: true,
            actions: [
              IconButton(
                tooltip: 'Keluar Mode Admin',
                onPressed: _confirmExitAdminMode,
                icon: const Icon(Icons.logout_rounded),
              ),
              IconButton(
                tooltip: 'Muat ulang',
                onPressed: () => _loadDashboard(),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          Expanded(
            child: AdaptiveContentFrame(
              child: _isLoading && data == null
          ? const ShimmerSkeletonList(
              message: 'Memuat data pengguna...',
              itemCount: 5,
              showHeaderCard: true,
            )
          : _error != null && data == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.textMuted),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => _loadDashboard(),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : ThePamsRefreshIndicator(
                  color: colors.accent,
                  onRefresh: () => _loadDashboard(),
                  child: CustomScrollView(
                    cacheExtent: 500,
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: _StatCard(
                                      label: 'Online Sekarang',
                                      value: '${data?.onlineCount ?? 0}',
                                      toneIndex: 1,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _StatCard(
                                      label: 'Di Mentari',
                                      value: '${data?.activeMentariCount ?? 0}',
                                      toneIndex: 2,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: _StatCard(
                                      label: 'Aktif Hari Ini',
                                      value: '${data?.activeTodayCount ?? 0}',
                                      toneIndex: 3,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _StatCard(
                                      label: 'Total User',
                                      value: '${data?.totalUsers ?? 0}',
                                      toneIndex: 0,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _searchController,
                                onChanged: (v) =>
                                    setState(() => _searchQuery = v),
                                decoration: InputDecoration(
                                  hintText: 'Cari nama, NIM, matkul, pertemuan...',
                                  prefixIcon: const Icon(Icons.search_rounded),
                                  isDense: true,
                                  filled: true,
                                  fillColor: colors.surface,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide(color: colors.border),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide(color: colors.border),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: colors.surfaceAlt,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: _FilterChip(
                                        label: 'Semua',
                                        selected: _filterIndex == 0,
                                        onTap: () =>
                                            setState(() => _filterIndex = 0),
                                      ),
                                    ),
                                    Expanded(
                                      child: _FilterChip(
                                        label: 'Online',
                                        selected: _filterIndex == 1,
                                        onTap: () =>
                                            setState(() => _filterIndex = 1),
                                      ),
                                    ),
                                    Expanded(
                                      child: _FilterChip(
                                        label: 'Di Mentari',
                                        selected: _filterIndex == 2,
                                        onTap: () =>
                                            setState(() => _filterIndex = 2),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (filtered.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(
                            child: Text(
                              'Tidak ada pengguna yang cocok.',
                              style: TextStyle(color: colors.textMuted),
                            ),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                          sliver: SliverList.builder(
                            itemCount: filtered.length,
                            itemBuilder: (ctx, idx) {
                              final u = filtered[idx];
                              return RepaintBoundary(
                                key: ValueKey(u.id),
                                child: _UserActivityTile(
                                  user: u,
                                  onTap: () => _showUserDetailSheet(u),
                                  onToggleMute: () => _toggleMute(u),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final int toneIndex;

  const _StatCard({
    required this.label,
    required this.value,
    required this.toneIndex,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, toneIndex);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: tone.accent,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? colors.accent : colors.surfaceAlt,
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected ? Colors.white : colors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _UserActivityTile extends StatelessWidget {
  final AdminDashboardUser user;
  final VoidCallback onTap;
  final VoidCallback onToggleMute;

  const _UserActivityTile({
    required this.user,
    required this.onTap,
    required this.onToggleMute,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isMuted =
        user.mutedUntil != null && user.mutedUntil!.isAfter(DateTime.now());
    final lastSeenStr = user.lastSeenAt != null
        ? DateFormat('dd/MM HH:mm').format(user.lastSeenAt!)
        : '-';

    final parts = <String>[
      if (user.currentActivity != null && user.currentActivity!.isNotEmpty)
        user.currentActivity!,
      if (user.currentSection != null && user.currentSection!.isNotEmpty)
        user.currentSection!,
    ];
    final activityLine = parts.isNotEmpty
        ? (user.currentCourse != null && user.currentCourse!.isNotEmpty
            ? '${parts.join(' • ')} — ${user.currentCourse}'
            : parts.join(' • '))
        : 'Belum ada aktivitas';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: user.isBlocked
            ? Border.all(color: AppTheme.dangerRed, width: 1.5)
            : null,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: user.isOnline ? AppTheme.successGreen : colors.textMuted,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        user.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      user.nim,
                      style: TextStyle(fontSize: 11.5, color: colors.textMuted),
                    ),
                    if (user.isBlocked) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: colors.dangerMuted,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'DIBLOKIR',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.dangerRed,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  activityLine,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: user.isInMentari ? colors.accent : colors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  user.isOnline
                      ? 'Online sekarang'
                      : 'Terakhir aktif: $lastSeenStr',
                  style: TextStyle(fontSize: 10.5, color: colors.textMuted),
                ),
              ],
            ),
          ),
          if (!user.isAdmin)
            IconButton(
              tooltip: isMuted ? 'Unmute' : 'Mute 1 Jam',
              onPressed: onToggleMute,
              icon: Icon(
                isMuted ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                size: 19,
                color: isMuted ? AppTheme.dangerRed : colors.textMuted,
              ),
            ),
        ],
          ),
        ),
      ),
    );
  }
}

class _AdminUserDetailSheet extends StatefulWidget {
  final AdminDashboardUser user;
  final VoidCallback onToggleBlock;
  final VoidCallback onToggleMute;

  const _AdminUserDetailSheet({
    required this.user,
    required this.onToggleBlock,
    required this.onToggleMute,
  });

  @override
  State<_AdminUserDetailSheet> createState() => _AdminUserDetailSheetState();
}

class _AdminUserDetailSheetState extends State<_AdminUserDetailSheet> {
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
