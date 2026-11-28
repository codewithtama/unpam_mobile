import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../theme/app_theme.dart';
import '../../data/portal_ai_text.dart';
import '../../domain/models/academic_extra_models.dart';
import '../../domain/models/thesis_model.dart';
import '../providers/academic_portal_provider.dart';
import '../widgets/portal_ai_assist.dart';
import '../widgets/portal_state_views.dart';

class ThesisScreen extends StatefulWidget {
  final String? sectionTitle;

  const ThesisScreen({super.key, this.sectionTitle});

  @override
  State<ThesisScreen> createState() => _ThesisScreenState();
}

class _ThesisScreenState extends State<ThesisScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  int _exploreTab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = context.read<AcademicPortalProvider>();
      if (!p.thesis.hasData) p.fetchThesis();
      if (!p.thesisExploration.hasData) p.fetchThesisExploration();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() {
    final p = context.read<AcademicPortalProvider>();
    return Future.wait([
      p.fetchThesis(forceRefresh: true),
      p.fetchThesisExploration(page: 1),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final provider = context.watch<AcademicPortalProvider>();
    final thesisResource = provider.thesis;
    final thesis = thesisResource.data;

    return PortalPageScaffold(
      title: widget.sectionTitle ?? 'UAPS & Tugas Akhir',
      subtitle: 'Bimbingan proposal, skripsi, & sidang UAPS',
      isLoading: thesisResource.isLoading && !thesisResource.hasData,
      onRefresh: _refresh,
      aiContext: PortalAiContext(
        pageTitle: 'Tugas Akhir',
        label: 'Tugas Akhir & Skripsi',
        buildPageText: () => PortalAiText.thesis(thesis),
      ),
      body: Builder(
        builder: (context) {
          if (thesis == null) {
            if (thesisResource.isLoading) {
              return const PortalLoadingView(
                message: 'Memuat data tugas akhir...',
              );
            }
            return PortalErrorView(
              icon: Icons.menu_book_rounded,
              title: 'Gagal Memuat Tugas Akhir',
              message: thesisResource.error,
              onRetry: _refresh,
            );
          }

          if (!thesis.hasActiveThesis) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                if (thesisResource.error != null)
                  PortalSyncBanner(
                    message: thesisResource.error!,
                    onRetry: _refresh,
                  ),
                LiquidGlassSurface(
                  borderRadius: 18,
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.accentMuted,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.school_rounded,
                          size: 28,
                          color: colors.accent,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Belum Mengambil Tugas Akhir',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Kamu belum terdaftar bimbingan semester ini. Jelajahi topik penelitian dosen & calon pembimbing di bawah.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colors.textMuted,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _buildExplorationSection(context, provider, colors),
              ],
            );
          }

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              if (thesisResource.error != null)
                PortalSyncBanner(
                  message: thesisResource.error!,
                  onRetry: _refresh,
                ),
              _buildHeaderCard(context, thesis),
              const SizedBox(height: 14),
              _buildSupervisorsCard(thesis.supervisors, colors),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Riwayat Bimbingan',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                    ),
                  ),
                  Text(
                    '${thesis.guidanceHistory.length} Sesi Pertemuan',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colors.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (thesis.guidanceHistory.isEmpty)
                LiquidGlassSurface(
                  borderRadius: 16,
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'Belum ada catatan log bimbingan.',
                      style: TextStyle(color: colors.textMuted, fontSize: 13),
                    ),
                  ),
                )
              else
                ...thesis.guidanceHistory.map(
                  (item) => _buildGuidanceTile(item, colors),
                ),
              const SizedBox(height: 22),
              _buildExplorationSection(context, provider, colors),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeaderCard(BuildContext context, ThesisResponse thesis) {
    final isDark = context.isDarkMode;
    final status =
        thesis.detail?.status ?? (thesis.isProposal ? 'Proposal' : 'Skripsi');
    final judul = thesis.detail?.judul ?? 'Belum ada judul penelitian';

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
            color: AppTheme.primaryBlue.withValues(alpha: isDark ? 0.28 : 0.22),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.menu_book_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      thesis.isProposal
                          ? 'Proposal Penelitian'
                          : 'Tugas Akhir / Skripsi',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      status,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Judul Penelitian',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  judul,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
                if (thesis.detail?.abstrak != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    thesis.detail!.abstrak!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSupervisorsCard(
    ThesisSupervisors? supervisors,
    AppColorTokens colors,
  ) {
    return LiquidGlassSurface(
      borderRadius: 16,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.supervisor_account_rounded,
                size: 20,
                color: colors.accent,
              ),
              const SizedBox(width: 8),
              Text(
                'Dosen Pembimbing',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildSupervisorRow(
            'Pembimbing 1',
            supervisors?.pembimbing1 ?? 'Belum ditentukan',
            colors,
          ),
          Divider(height: 18, color: colors.border),
          _buildSupervisorRow(
            'Pembimbing 2',
            supervisors?.pembimbing2 ?? 'Belum ditentukan',
            colors,
          ),
        ],
      ),
    );
  }

  Widget _buildSupervisorRow(
    String role,
    String name,
    AppColorTokens colors,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            role,
            style: TextStyle(fontSize: 12, color: colors.textMuted),
          ),
        ),
        Expanded(
          child: Text(
            name,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGuidanceTile(ThesisGuidanceItem item, AppColorTokens colors) {
    return LiquidGlassSurface(
      borderRadius: 16,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.accentMuted,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Pertemuan ${item.pertemuanKe}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colors.accent,
                  ),
                ),
              ),
              if (item.tanggal != null)
                Text(
                  item.tanggal!,
                  style: TextStyle(fontSize: 11.5, color: colors.textMuted),
                ),
            ],
          ),
          if (item.materiBimbingan != null &&
              item.materiBimbingan!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              item.materiBimbingan!,
              style: TextStyle(fontSize: 13, color: colors.textPrimary),
            ),
          ],
          if (item.catatan != null && item.catatan!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surfaceAlt,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.comment_outlined,
                    size: 14,
                    color: colors.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      item.catatan!,
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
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

  Widget _buildExplorationSection(
    BuildContext context,
    AcademicPortalProvider provider,
    AppColorTokens colors,
  ) {
    final expRes = provider.thesisExploration;
    final bundle = expRes.data;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.explore_rounded, size: 19, color: colors.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Eksplorasi Tugas Akhir & Pembimbing',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (expRes.isLoading && bundle == null)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: ThePamsMiniLoader(
                size: 38,
                assetPath: ThePamsLottieAssets.runRex,
              ),
            ),
          )
        else if (bundle == null)
          LiquidGlassSurface(
            borderRadius: 16,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Data eksplorasi tugas akhir belum termuat.',
                    style: TextStyle(fontSize: 12.5, color: colors.textMuted),
                  ),
                ),
                TextButton(
                  onPressed: () => provider.fetchThesisExploration(page: 1),
                  child: const Text('Muat Ulang'),
                ),
              ],
            ),
          )
        else ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildExploreTabChip(
                  index: 0,
                  label:
                      'Rekomendasi Penelitian (${bundle.researchPage?.items.length ?? 0})',
                  colors: colors,
                ),
                const SizedBox(width: 8),
                _buildExploreTabChip(
                  index: 1,
                  label: 'Dosen Pembimbing (${bundle.advisors.length})',
                  colors: colors,
                ),
                const SizedBox(width: 8),
                _buildExploreTabChip(
                  index: 2,
                  label: 'Jalur & Perubahan',
                  colors: colors,
                ),
              ],
            ),
          ),
          if (_exploreTab != 2) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              decoration: InputDecoration(
                hintText: _exploreTab == 0
                    ? 'Cari judul penelitian, skema, atau dosen...'
                    : 'Cari nama dosen pembimbing atau NIDN...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                isDense: true,
                filled: true,
                fillColor: colors.surfaceAlt,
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
          ],
          const SizedBox(height: 12),
          if (_exploreTab == 0)
            _buildResearchList(provider, bundle, expRes.isLoading, colors)
          else if (_exploreTab == 1)
            _buildAdvisorDirectory(bundle.advisors, colors)
          else
            _buildThesisTypesAndChanges(bundle, colors),
        ],
      ],
    );
  }

  Widget _buildExploreTabChip({
    required int index,
    required String label,
    required AppColorTokens colors,
  }) {
    final selected = _exploreTab == index;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: selected ? Colors.white : colors.textPrimary,
        ),
      ),
      selected: selected,
      selectedColor: colors.accent,
      backgroundColor: colors.surfaceAlt,
      side: BorderSide(color: selected ? colors.accent : colors.border),
      showCheckmark: false,
      onSelected: (_) => setState(() => _exploreTab = index),
    );
  }

  Widget _buildResearchList(
    AcademicPortalProvider provider,
    ThesisExplorationBundle bundle,
    bool isLoadingMore,
    AppColorTokens colors,
  ) {
    final page = bundle.researchPage;
    final allItems = page?.items ?? const <ResearchRecommendationItem>[];
    final q = _searchQuery.toLowerCase();
    final filtered = q.isEmpty
        ? allItems
        : allItems.where((item) {
            return item.title.toLowerCase().contains(q) ||
                item.schemeName.toLowerCase().contains(q) ||
                item.members.any(
                  (m) =>
                      m.name.toLowerCase().contains(q) ||
                      m.nidn.toLowerCase().contains(q),
                );
          }).toList();

    if (filtered.isEmpty) {
      return LiquidGlassSurface(
        borderRadius: 16,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const ThePamsLottie(
              assetPath: ThePamsLottieAssets.empty,
              size: 110,
            ),
            const SizedBox(height: 8),
            Text(
              q.isEmpty
                  ? 'Belum ada rekomendasi topik penelitian dosen.'
                  : 'Tidak ada topik penelitian yang cocok dengan "$q".',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: colors.textMuted),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        for (final item in filtered)
          LiquidGlassSurface(
            borderRadius: 16,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.accentMuted,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    item.schemeName,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colors.accent,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  item.title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                    height: 1.35,
                  ),
                ),
                if (item.members.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: item.members.map((m) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceAlt,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.border),
                        ),
                        child: Text(
                          '${m.isLeader ? "Ketua" : "Anggota"}: ${m.name}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight:
                                m.isLeader ? FontWeight.w700 : FontWeight.w500,
                            color: colors.textPrimary,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        if (page != null && page.hasMore && q.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: isLoadingMore
                    ? null
                    : () => provider.fetchThesisExploration(
                          page: page.currentPage + 1,
                          appendResearch: true,
                        ),
                child: isLoadingMore
                    ? const ThePamsMiniLoader(size: 20)
                    : Text(
                        'Muat Halaman ${page.currentPage + 1} dari ${page.lastPage}',
                      ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAdvisorDirectory(
    List<ThesisAdvisorOption> advisors,
    AppColorTokens colors,
  ) {
    final q = _searchQuery.toLowerCase();
    final filtered = q.isEmpty
        ? advisors
        : advisors.where((a) {
            return a.name.toLowerCase().contains(q) ||
                a.nidn.toLowerCase().contains(q);
          }).toList();

    if (filtered.isEmpty) {
      return LiquidGlassSurface(
        borderRadius: 16,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const ThePamsLottie(
              assetPath: ThePamsLottieAssets.empty,
              size: 110,
            ),
            const SizedBox(height: 8),
            Text(
              q.isEmpty
                  ? 'Daftar dosen pembimbing belum tersedia.'
                  : 'Tidak ditemukan dosen dengan kata kunci "$q".',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: colors.textMuted),
            ),
          ],
        ),
      );
    }

    final visible = q.isEmpty ? filtered.take(40).toList() : filtered;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (q.isEmpty && filtered.length > 40)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Menampilkan 40 dari ${filtered.length} dosen — ketik nama atau NIDN di kolom cari.',
              style: TextStyle(fontSize: 11.5, color: colors.textMuted),
            ),
          ),
        for (final advisor in visible)
          LiquidGlassSurface(
            borderRadius: 14,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: colors.accentMuted,
                  child: Icon(
                    Icons.person_rounded,
                    size: 19,
                    color: colors.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        advisor.name,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'NIDN: ${advisor.nidn.isNotEmpty ? advisor.nidn : "-"}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildThesisTypesAndChanges(
    ThesisExplorationBundle bundle,
    AppColorTokens colors,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LiquidGlassSurface(
          borderRadius: 16,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Jalur Tugas Akhir Tersedia',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              if (bundle.thesisTypes.isEmpty)
                Text(
                  'Daftar jalur tugas akhir belum tersedia.',
                  style: TextStyle(fontSize: 12.5, color: colors.textMuted),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: bundle.thesisTypes.map((t) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colors.accentMuted,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        t.degreeLevel.isNotEmpty
                            ? '${t.name} • ${t.degreeLevel}'
                            : t.name,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colors.accent,
                        ),
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LiquidGlassSurface(
          borderRadius: 16,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Perubahan Pembimbing',
                      style: TextStyle(
                        fontSize: 13.5,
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
                      color: bundle.hasChangePermission
                          ? AppTheme.successGreen.withValues(alpha: 0.14)
                          : colors.surfaceAlt,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      bundle.hasChangePermission
                          ? 'Izin Aktif'
                          : 'Belum Ada Izin',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: bundle.hasChangePermission
                            ? AppTheme.successGreen
                            : colors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (bundle.advisorChanges.isEmpty)
                Text(
                  'Belum ada riwayat pengajuan perubahan dosen pembimbing.',
                  style: TextStyle(fontSize: 12.5, color: colors.textMuted),
                )
              else
                for (final rec in bundle.advisorChanges)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.surfaceAlt,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${rec.oldAdvisor} → ${rec.newAdvisor}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Status: ${rec.status}${rec.reason.isNotEmpty ? " • ${rec.reason}" : ""}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}
