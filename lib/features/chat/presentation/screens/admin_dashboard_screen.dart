import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/pams_segmented_tabs.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/chat_models.dart';
import '../providers/chat_provider.dart';
import '../widgets/admin_dashboard_tiles.dart';
import '../widgets/admin_user_detail_sheet.dart';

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
      builder: (ctx) => AdminUserDetailSheet(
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
                                    child: AdminStatCard(
                                      label: 'Online Sekarang',
                                      value: '${data?.onlineCount ?? 0}',
                                      toneIndex: 1,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: AdminStatCard(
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
                                    child: AdminStatCard(
                                      label: 'Aktif Hari Ini',
                                      value: '${data?.activeTodayCount ?? 0}',
                                      toneIndex: 3,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: AdminStatCard(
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
                              PamsSegmentedTabs(
                                tabs: const [
                                  PamsSegmentedTabItem(label: 'Semua'),
                                  PamsSegmentedTabItem(label: 'Online'),
                                  PamsSegmentedTabItem(label: 'Di Mentari'),
                                ],
                                selectedIndex: _filterIndex,
                                onSelected: (idx) =>
                                    setState(() => _filterIndex = idx),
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
                                child: AdminUserActivityTile(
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

