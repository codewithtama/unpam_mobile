import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/feature_unavailable_dialog.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../core/widgets/unpam_app_logo.dart';
import '../../../../theme/app_theme.dart';
import '../../../mentari/presentation/providers/mentari_provider.dart';
import '../../../mentari/presentation/screens/mentari_home_screen.dart';
import '../../data/my_unpam_session.dart';
import '../../data/satu_unpam_service.dart';
import '../../domain/models/satu_unpam_app_model.dart';
import '../providers/academic_portal_provider.dart';
import '../widgets/sso_auth_modal.dart';
import 'academic_hub_screen.dart';
import 'seminar_certificate_screen.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
class SatuUnpamHubScreen extends StatefulWidget {
  final ValueChanged<int>? onSwitchTab;

  const SatuUnpamHubScreen({super.key, this.onSwitchTab});

  @override
  State<SatuUnpamHubScreen> createState() => _SatuUnpamHubScreenState();
}

class _SatuUnpamHubScreenState extends State<SatuUnpamHubScreen> {
  int _activeTab = 0; // 0 = Aplikasi Digital, 1 = Sesi Perangkat
  String _selectedCategory = 'Semua';
  String _searchQuery = '';
  bool _isLoading = false;
  List<SatuUnpamAppItem> _apps = SatuUnpamAppItem.defaultApps;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final storage = context.read<StorageService>();
      final svc = SatuUnpamService(storage);
      setState(() => _apps = svc.getCachedApps());
      _loadApps(forceRefresh: false);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadApps({required bool forceRefresh}) async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    try {
      final svc = SatuUnpamService(context.read<StorageService>());
      final fetched = await svc.fetchApps(forceRefresh: forceRefresh);
      if (mounted) {
        setState(() => _apps = fetched);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _tokenStatusText(String? token) {
    if (token == null || token.trim().isEmpty) return 'Belum terhubung';
    final parts = token.trim().split('.');
    if (parts.length != 3) return 'Sesi aktif';
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final exp = payload is Map ? payload['exp'] : null;
      if (exp is! num) return 'Sesi aktif';
      final expiry = DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000);
      final diff = expiry.difference(DateTime.now());
      if (diff.isNegative) return 'Kedaluwarsa';
      if (diff.inDays > 0) return 'Aktif (${diff.inDays}h ${diff.inHours % 24}j lagi)';
      if (diff.inHours > 0) return 'Aktif (${diff.inHours}j ${diff.inMinutes % 60}m lagi)';
      return 'Aktif (${diff.inMinutes}m lagi)';
    } catch (_) {
      return 'Sesi aktif';
    }
  }

  void _openApp(SatuUnpamAppItem app) {
    final code = app.code.trim().toLowerCase();
    if (code == 'myunpam') {
      if (widget.onSwitchTab != null) {
        Navigator.of(context).pop();
        widget.onSwitchTab!(4);
      } else {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => LiquidGlassScaffold(
              appBar: AppBar(title: const Text('My UNPAM')),
              body: const AcademicHubScreen(isEmbedded: false),
            ),
          ),
        );
      }
      return;
    }

    if (code == 'elearning' || code == 'mentari') {
      if (widget.onSwitchTab != null) {
        Navigator.of(context).pop();
        widget.onSwitchTab!(3);
      } else {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const LiquidGlassScaffold(
              body: MentariHomeScreen(),
            ),
          ),
        );
      }
      return;
    }

    if (code == 'ems') {
      showModalBottomSheet<void>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (ctx) {
          final colors = ctx.appColors;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      UnpamAppLogo(
                        assetPath: app.assetLogoPath,
                        fallbackIcon: app.fallbackIcon,
                        fallbackColor: app.accentColor,
                        size: 40,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Event Management System (EMS)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.card_membership_rounded,
                      color: AppTheme.primaryBlue,
                    ),
                    title: const Text(
                      'Sertifikat Seminar',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Lihat & unduh sertifikat kegiatan/PKKMB langsung di aplikasi',
                      style: TextStyle(fontSize: 12),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const SeminarCertificateScreen(),
                        ),
                      );
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.hourglass_top_rounded,
                      color: AppTheme.accentGold,
                    ),
                    title: const Text(
                      'Portal EMS',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      'Segera hadir di pembaruan berikutnya',
                      style: TextStyle(fontSize: 12),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _openInAppSso(app);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      );
      return;
    }

    _openInAppSso(app);
  }

  void _openInAppSso(SatuUnpamAppItem app) {
    FeatureUnavailableDialog.show(context, featureName: app.name);
  }

  Future<void> _refreshSsoSession() async {
    final ok = await SsoAuthModal.show(context);
    if (ok == true && mounted) {
      await _loadApps(forceRefresh: true);
    }
  }

  Future<void> _signOutAll() async {
    final confirmed = await ThePamsConfirmDialog.show(
      context,
      assetPath: ThePamsLottieAssets.delete,
      title: 'Keluar Semua Sesi?',
      message:
          'Sesi Satu UNPAM, My UNPAM, dan Mentari di perangkat ini akan dihapus.',
      confirmLabel: 'Keluar',
      cancelLabel: 'Batal',
      confirmColor: AppTheme.dangerRed,
      fallbackIcon: Icons.logout_rounded,
    );
    if (confirmed != true || !mounted) return;
    await context.read<MyUnpamSession>().signOut();
    if (!mounted) return;
    await context.read<MentariProvider>().disconnectSession();
    if (!mounted) return;
    context.read<AcademicPortalProvider>().clear();
    setState(() {});
    ThePamsToast.info(context, 'Semua sesi UNPAM telah dikeluarkan.');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final portal = context.watch<AcademicPortalProvider>();
    final session = context.watch<MyUnpamSession>();
    final storage = context.read<StorageService>();

    final biodata =
        portal.biodata.data ?? session.buildFallbackBiodataFromJwt();
    final studentName = biodata?.namaMahasiswa.trim().isNotEmpty == true
        ? biodata!.namaMahasiswa.trim().toUpperCase()
        : 'MAHASISWA UNPAM';

    final dateText = DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(DateTime.now());

    final filteredApps = _apps
        .where(
          (a) =>
              a.matchesCategory(_selectedCategory) &&
              a.matchesQuery(_searchQuery),
        )
        .toList();

    return LiquidGlassScaffold(
      body: Column(
        children: [
          CampusCurvedHeader(
            title: 'Satu UNPAM Hub',
            subtitle: 'SSO Integrated System & sesi perangkat',
            showBackButton: true,
            actions: [
              IconButton(
                tooltip: 'Sinkronisasi Aplikasi',
                onPressed: () => _loadApps(forceRefresh: true),
                icon: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: ThePamsMiniLoader(size: 18, assetPath: ThePamsLottieAssets.refresh),
                      )
                    : const Icon(Icons.refresh_rounded, color: Colors.white),
              ),
            ],
          ),
          Expanded(
            child: AdaptiveContentFrame(
              child: ThePamsRefreshIndicator(
                color: colors.accent,
                onRefresh: () => _loadApps(forceRefresh: true),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                  children: [
                    // Segmented Switch: Aplikasi Digital | Sesi Perangkat
                    Row(
                      children: [
                        Expanded(
                          child: _HubTabButton(
                            icon: Icons.grid_view_rounded,
                            label: 'Aplikasi Digital',
                            selected: _activeTab == 0,
                            colors: colors,
                            onTap: () => setState(() => _activeTab = 0),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _HubTabButton(
                            icon: Icons.devices_rounded,
                            label: 'Sesi Perangkat',
                            selected: _activeTab == 1,
                            colors: colors,
                            onTap: () => setState(() => _activeTab = 1),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    if (_activeTab == 0) ...[
                      Text(
                        dateText,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      // Search Bar
                      LiquidGlassSurface(
                        borderRadius: 16,
                        child: TextField(
                          controller: _searchController,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13.5,
                          ),
                          onChanged: (v) => setState(() => _searchQuery = v),
                          decoration: InputDecoration(
                            hintText: 'Halo $studentName, mau buka aplikasi apa?',
                            hintStyle: TextStyle(
                              fontSize: 12.5,
                              color: colors.textMuted,
                            ),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              color: colors.textMuted,
                              size: 20,
                            ),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: Icon(
                                      Icons.clear_rounded,
                                      size: 18,
                                      color: colors.textMuted,
                                    ),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 13),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Category Chips
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: SatuUnpamAppItem.categories.map((cat) {
                            final selected = _selectedCategory == cat;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(cat),
                                selected: selected,
                                onSelected: (_) =>
                                    setState(() => _selectedCategory = cat),
                                selectedColor: colors.accent,
                                backgroundColor: colors.surface,
                                side: BorderSide(
                                  color: selected ? colors.accent : colors.border,
                                ),
                                labelStyle: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: selected
                                      ? Colors.white
                                      : colors.textPrimary,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 14),

                      if (filteredApps.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 42),
                          child: Column(
                            children: [
                              Icon(
                                Icons.search_off_rounded,
                                size: 44,
                                color: colors.textMuted,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Aplikasi tidak ditemukan',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: colors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Coba pilih kategori Semua atau ubah kata kunci.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        ...filteredApps.map((app) => _buildAppCard(app, colors)),
                    ] else ...[
                      _buildSessionsTab(
                        colors: colors,
                        storage: storage,
                        studentName: studentName,
                        nim: biodata?.nim ?? '-',
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppCard(SatuUnpamAppItem app, AppColorTokens colors) {
    final visibleTags = app.tags.take(3).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _openApp(app),
        child: LiquidGlassSurface(
          borderRadius: 18,
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UnpamAppLogo(
                assetPath: app.assetLogoPath,
                fallbackIcon: app.fallbackIcon,
                fallbackColor: app.accentColor,
                size: 52,
                padding: 7,
                borderRadius: 14,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            app.name,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: app.isNativeIntegrated
                                ? AppTheme.successGreen.withValues(alpha: 0.14)
                                : colors.surfaceAlt,
                            borderRadius: BorderRadius.circular(8),
                            border: app.isNativeIntegrated
                                ? null
                                : Border.all(color: colors.border),
                          ),
                          child: Text(
                            app.isNativeIntegrated
                                ? 'Tersedia'
                                : 'Segera Hadir',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: app.isNativeIntegrated
                                  ? AppTheme.successGreen
                                  : colors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      app.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: colors.textMuted,
                      ),
                    ),
                    if (visibleTags.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: visibleTags.map((tag) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceAlt,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: colors.border),
                            ),
                            child: Text(
                              tag.toUpperCase(),
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: colors.textMuted,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSessionsTab({
    required AppColorTokens colors,
    required StorageService storage,
    required String studentName,
    required String nim,
  }) {
    final satuStatus = _tokenStatusText(storage.getSatuUnpamToken());
    final myStatus = _tokenStatusText(storage.getMyUnpamToken());
    final mentariStatus = _tokenStatusText(storage.getMentariToken());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LiquidGlassSurface(
          borderRadius: 18,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Builder(
                    builder: (ctx) {
                      final photo =
                          ctx.watch<AcademicPortalProvider>().studentPhotoBytes;
                      if (photo != null && photo.isNotEmpty) {
                        return CircleAvatar(
                          radius: 22,
                          backgroundImage: MemoryImage(photo),
                        );
                      }
                      return const UnpamAppLogo(
                        assetPath: UnpamAppLogo.satuUnpam,
                        fallbackIcon: Icons.shield_rounded,
                        fallbackColor: AppTheme.primaryBlue,
                        size: 42,
                        padding: 7,
                        containerColor: AppTheme.primaryDark,
                      );
                    },
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          studentName,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'NIM $nim • Perangkat Android ini',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildSessionRow(
                logoPath: UnpamAppLogo.satuUnpam,
                fallbackIcon: Icons.vpn_key_rounded,
                title: 'Satu UNPAM (SSO Utama)',
                status: satuStatus,
                connected: storage.getSatuUnpamToken()?.isNotEmpty == true,
                colors: colors,
                darkLogoBg: true,
              ),
              Divider(height: 20, color: colors.border),
              _buildSessionRow(
                logoPath: UnpamAppLogo.myUnpam,
                fallbackIcon: Icons.school_rounded,
                title: 'My UNPAM (Akademik & Keuangan)',
                status: myStatus,
                connected: storage.getMyUnpamToken()?.isNotEmpty == true,
                colors: colors,
              ),
              Divider(height: 20, color: colors.border),
              _buildSessionRow(
                logoPath: UnpamAppLogo.mentari,
                fallbackIcon: Icons.wb_sunny_rounded,
                title: 'Mentari LMS (E-Learning)',
                status: mentariStatus,
                connected: storage.getMentariToken()?.isNotEmpty == true,
                colors: colors,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryBlue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _refreshSsoSession,
                icon: const Icon(Icons.sync_lock_rounded, size: 18),
                label: const Text(
                  'Perbarui Sesi SSO',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.dangerRed,
                  side: BorderSide(
                    color: AppTheme.dangerRed.withValues(alpha: 0.45),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _signOutAll,
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text(
                  'Keluar Sesi',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSessionRow({
    required String logoPath,
    required IconData fallbackIcon,
    required String title,
    required String status,
    required bool connected,
    required AppColorTokens colors,
    bool darkLogoBg = false,
  }) {
    final badgeColor = connected ? AppTheme.successGreen : AppTheme.accentGold;
    return Row(
      children: [
        UnpamAppLogo(
          assetPath: logoPath,
          fallbackIcon: fallbackIcon,
          fallbackColor: AppTheme.primaryBlue,
          size: 36,
          padding: 6,
          borderRadius: 10,
          containerColor: darkLogoBg ? AppTheme.primaryDark : null,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                status,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: badgeColor,
                ),
              ),
            ],
          ),
        ),
        Icon(
          connected ? Icons.check_circle_rounded : Icons.error_outline_rounded,
          color: badgeColor,
          size: 20,
        ),
      ],
    );
  }
}

class _HubTabButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final AppColorTokens colors;
  final VoidCallback onTap;

  const _HubTabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? colors.accent : colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? colors.accent : colors.border,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 17,
              color: selected ? Colors.white : colors.textMuted,
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : colors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
