import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/campus_info_model.dart';
import '../providers/academic_portal_provider.dart';
import '../widgets/portal_state_views.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
class CampusInfoScreen extends StatefulWidget {
  const CampusInfoScreen({super.key});

  @override
  State<CampusInfoScreen> createState() => _CampusInfoScreenState();
}

class _CampusInfoScreenState extends State<CampusInfoScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<AcademicPortalProvider>();
      if (!provider.campusInfo.hasData) {
        provider.fetchCampusInfo();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() =>
      context.read<AcademicPortalProvider>().fetchCampusInfo(forceRefresh: true);

  Future<void> _openUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ThePamsToast.error(context, 'Gagal membuka tautan edaran kampus.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final resource = context.watch<AcademicPortalProvider>().campusInfo;
    final items = resource.data ?? const <CampusInfoItem>[];
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? items
        : items
            .where((item) =>
                item.judul.toLowerCase().contains(q) ||
                item.pesan.toLowerCase().contains(q))
            .toList();

    return PortalPageScaffold(
      title: 'Informasi & Edaran Kampus',
      subtitle: 'Pengumuman & edaran resmi Universitas Pamulang',
      isLoading: resource.isLoading && !resource.hasData,
      onRefresh: _refresh,
      body: Builder(
        builder: (context) {
          if (!resource.hasData) {
            if (resource.isLoading) {
              return const PortalLoadingView(
                message: 'Memuat informasi resmi Universitas Pamulang...',
              );
            }
            return PortalErrorView(
              icon: Icons.campaign_rounded,
              title: 'Gagal Memuat Informasi Kampus',
              message: resource.error,
              onRetry: _refresh,
            );
          }

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              if (resource.error != null)
                PortalSyncBanner(message: resource.error!, onRetry: _refresh),
              LiquidGlassSurface(
                borderRadius: 16,
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v),
                  style: TextStyle(color: colors.textPrimary, fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: 'Cari edaran, ketentuan, kode etik...',
                    hintStyle: TextStyle(color: colors.textMuted, fontSize: 13),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: colors.textMuted,
                      size: 20,
                    ),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Text(
                      'Tidak ada informasi kampus yang cocok.',
                      style: TextStyle(color: colors.textMuted, fontSize: 13),
                    ),
                  ),
                )
              else
                ...filtered.map(
                  (info) => LiquidGlassSurface(
                    borderRadius: 18,
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GlassAppIconBadge(
                              icon: Icons.campaign_rounded,
                              color: colors.accent,
                              size: 40,
                              iconSize: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    info.judul,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: colors.textPrimary,
                                      height: 1.3,
                                    ),
                                  ),
                                  if (info.pesan.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      info.pesan,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colors.textMuted,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (info.url.startsWith('http')) ...[
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => _openUrl(info.url),
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 16,
                              ),
                              label: const Text(
                                'Buka Dokumen',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
