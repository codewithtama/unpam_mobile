import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/responsive_layout.dart';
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

  Future<void> _showUserActionsSheet(AdminDashboardUser user) async {
    final colors = context.appColors;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                user.name,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
              subtitle: Text('NIM ${user.nim}'),
            ),
            Divider(height: 1, color: colors.border),
            if (!user.isAdmin) ...[
              ListTile(
                leading: Icon(
                  user.isBlocked ? Icons.lock_open_rounded : Icons.block_rounded,
                  color: user.isBlocked ? AppTheme.successGreen : AppTheme.dangerRed,
                ),
                title: Text(
                  user.isBlocked
                      ? 'Buka Blokir (Unblock)'
                      : 'Blokir dari Aplikasi',
                  style: TextStyle(
                    color: user.isBlocked ? AppTheme.successGreen : AppTheme.dangerRed,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _toggleBlockUser(user);
                },
              ),
              ListTile(
                leading: Icon(Icons.volume_off_rounded, color: colors.textMuted),
                title: const Text('Mute / Unmute Chat (1 Jam)'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _toggleMute(user);
                },
              ),
            ],
          ],
        ),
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
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: colors.accent),
                  const SizedBox(height: 10),
                  Text(
                    'Memuat data pengguna...',
                    style: TextStyle(color: colors.textMuted, fontSize: 13),
                  ),
                ],
              ),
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
              : RefreshIndicator(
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
                                      accent: Colors.teal,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _StatCard(
                                      label: 'Di Mentari',
                                      value: '${data?.activeMentariCount ?? 0}',
                                      accent: colors.accent,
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
                                      accent: colors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _StatCard(
                                      label: 'Total User',
                                      value: '${data?.totalUsers ?? 0}',
                                      accent: colors.textMuted,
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
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(color: colors.border),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  _FilterChip(
                                    label: 'Semua',
                                    selected: _filterIndex == 0,
                                    onTap: () =>
                                        setState(() => _filterIndex = 0),
                                  ),
                                  const SizedBox(width: 8),
                                  _FilterChip(
                                    label: 'Online',
                                    selected: _filterIndex == 1,
                                    onTap: () =>
                                        setState(() => _filterIndex = 1),
                                  ),
                                  const SizedBox(width: 8),
                                  _FilterChip(
                                    label: 'Di Mentari',
                                    selected: _filterIndex == 2,
                                    onTap: () =>
                                        setState(() => _filterIndex = 2),
                                  ),
                                ],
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
                                  onTap: () => _showUserActionsSheet(u),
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
  final Color accent;

  const _StatCard({
    required this.label,
    required this.value,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: accent,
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? colors.accent : colors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? colors.accent : colors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : colors.textPrimary,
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
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: user.isBlocked ? AppTheme.dangerRed : colors.border,
        ),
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
              color: user.isOnline ? Colors.teal : colors.textMuted,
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
