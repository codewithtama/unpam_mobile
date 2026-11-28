import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/services/file_download_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../theme/app_theme.dart';
import '../../data/portal_ai_text.dart';
import '../../domain/models/academic_document_model.dart';
import '../providers/academic_portal_provider.dart';
import '../widgets/portal_ai_assist.dart';
import '../widgets/portal_state_views.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
class AcademicDocumentsScreen extends StatefulWidget {
  const AcademicDocumentsScreen({super.key});

  @override
  State<AcademicDocumentsScreen> createState() =>
      _AcademicDocumentsScreenState();
}

class _AcademicDocumentsScreenState extends State<AcademicDocumentsScreen> {
  String _selectedCategory = 'all';
  String _searchQuery = '';
  String? _downloadingDocId;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = context.read<AcademicPortalProvider>();
      if (!p.documents.hasData) p.fetchDocuments();
      if (!p.documentCategories.hasData) p.fetchDocumentCategories();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() => Future.wait([
        context.read<AcademicPortalProvider>().fetchDocuments(forceRefresh: true),
        context
            .read<AcademicPortalProvider>()
            .fetchDocumentCategories(forceRefresh: true),
      ]);

  String _sanitizeFileName(String name, String ext) {
    final cleaned = name
        .replaceAll(RegExp(r'[^\w\s\-.]'), '')
        .replaceAll(RegExp(r'\s+'), '_')
        .trim();
    final safeBase = cleaned.isEmpty ? 'dokumen_unpam' : cleaned;
    final lower = safeBase.toLowerCase();
    final safeExt = ext.isEmpty || ext == 'link' || ext == 'drive' ? 'pdf' : ext;
    return lower.endsWith('.$safeExt') ? safeBase : '$safeBase.$safeExt';
  }

  Future<void> _openDocument(AcademicDocumentItem doc) async {
    if (_downloadingDocId != null) return;

    final targetUrl = doc.normalizedUrl;
    final uri = Uri.tryParse(targetUrl);
    if (uri == null || !uri.hasScheme) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Tautan dokumen tidak valid.');
      return;
    }

    // Dokumen surat resmi My UNPAM (type_url == "1") & berkas langsung di my.unpam.ac.id
    // diunduh via Dio dengan Bearer Token + Cookie sesi agar tidak ditolak 401.
    final shouldDownloadInApp =
        doc.requiresAuth || (!doc.isGoogleDrive && (doc.isPdf || doc.fileExtension == 'docx'));

    if (shouldDownloadInApp) {
      setState(() => _downloadingDocId = doc.idDokumen);
      try {
        final storage = context.read<StorageService>();
        final result = await FileDownloadService().downloadAndOpenFile(
          url: targetUrl,
          customFileName: _sanitizeFileName(doc.namaDokumen, doc.fileExtension),
          bearerToken: doc.requiresAuth ? storage.getMyUnpamToken() : null,
          userAgent: storage.getRuntimeUserAgent(),
          referer: 'https://my.unpam.ac.id/',
        );

        if (!mounted) return;
        if (!result.isSuccess) {
          ThePamsToast.error(context, result.errorMessage ??
                    'Gagal mengunduh dokumen. Pastikan sesi My UNPAM masih aktif.', assetPath: ThePamsLottieAssets.unduhPdf);
        }
      } catch (e) {
        if (mounted) {
          ThePamsToast.error(context, 'Gagal mengunduh dokumen: $e', assetPath: ThePamsLottieAssets.unduhPdf);
        }
      } finally {
        if (mounted) {
          setState(() => _downloadingDocId = null);
        }
      }
      return;
    }

    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        ThePamsToast.error(context, 'Gagal membuka tautan dokumen.');
      }
    } catch (e) {
      if (mounted) {
        ThePamsToast.error(context, 'Gagal membuka dokumen: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final provider = context.watch<AcademicPortalProvider>();
    final docsResource = provider.documents;
    final catsResource = provider.documentCategories;
    final allDocs = docsResource.data;
    final categories = catsResource.data ?? const [];

    final filteredDocs = (allDocs ?? const []).where((doc) {
      if (_selectedCategory != 'all' &&
          doc.idDokumenKategori != _selectedCategory) {
        return false;
      }
      if (_searchQuery.isNotEmpty &&
          !doc.namaDokumen.toLowerCase().contains(_searchQuery.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();

    return PortalPageScaffold(
      title: 'Dokumen Akademik',
      subtitle: 'Surat resmi, panduan, & arsip kampus',
      isLoading: docsResource.isLoading && !docsResource.hasData,
      onRefresh: _refresh,
      aiContext: PortalAiContext(
        pageTitle: 'Dokumen',
        label: 'Dokumen Akademik',
        buildPageText: () => PortalAiText.documents(allDocs),
      ),
      body: Builder(
        builder: (context) {
          if (allDocs == null) {
            if (docsResource.isLoading) {
              return const PortalLoadingView(
                message: 'Memuat berkas dokumen...',
              );
            }
            return PortalErrorView(
              icon: Icons.folder_shared_rounded,
              title: 'Gagal Memuat Dokumen',
              message: docsResource.error,
              onRetry: _refresh,
            );
          }

          if (allDocs.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppTheme.accentGold.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.folder_shared_rounded,
                        size: 48,
                        color: AppTheme.accentGold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Belum Ada Dokumen',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Daftar dokumen akademik kampus belum tersedia.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13.5, color: colors.textMuted),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              if (docsResource.error != null)
                PortalSyncBanner(
                  message: docsResource.error!,
                  onRetry: _refresh,
                ),
              _buildSearchBar(colors),
              const SizedBox(height: 14),
              _buildCategoryChips(categories, colors),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Daftar Surat & Panduan',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                  Text(
                    '${filteredDocs.length} Berkas',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colors.textMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (filteredDocs.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 36,
                    horizontal: 16,
                  ),
                  alignment: Alignment.center,
                  child: Column(
                    children: [
                      Icon(
                        Icons.search_off_rounded,
                        size: 40,
                        color: colors.textMuted,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tidak ada dokumen yang sesuai pencarian',
                        style: TextStyle(color: colors.textMuted, fontSize: 13),
                      ),
                    ],
                  ),
                )
              else
                ...filteredDocs.map(
                  (doc) => _buildDocTile(doc, categories, colors),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSearchBar(AppColorTokens colors) {
    return LiquidGlassSurface(
      borderRadius: 16,
      child: TextField(
        controller: _searchController,
        style: TextStyle(color: colors.textPrimary, fontSize: 13.5),
        onChanged: (val) => setState(() => _searchQuery = val.trim()),
        decoration: InputDecoration(
          hintText: 'Cari surat keterangan, izin ujian, panduan...',
          hintStyle: TextStyle(fontSize: 13, color: colors.textMuted),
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
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }

  Widget _buildCategoryChips(
    List<AcademicDocumentCategory> categories,
    AppColorTokens colors,
  ) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildChip('Semua', 'all', colors),
          ...categories.map(
            (c) => _buildChip(c.namaKategori, c.idKategori, colors),
          ),
        ],
      ),
    );
  }

  Widget _buildChip(String label, String value, AppColorTokens colors) {
    final isSelected = _selectedCategory == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (_) => setState(() => _selectedCategory = value),
        selectedColor: colors.accent,
        backgroundColor: colors.surface,
        side: BorderSide(
          color: isSelected ? colors.accent : colors.border,
        ),
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : colors.textPrimary,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildDocTile(
    AcademicDocumentItem doc,
    List<AcademicDocumentCategory> categories,
    AppColorTokens colors,
  ) {
    final categoryName = categories
        .cast<AcademicDocumentCategory?>()
        .firstWhere(
          (c) => c?.idKategori == doc.idDokumenKategori,
          orElse: () => null,
        )
        ?.namaKategori;

    final bool isDownloading = _downloadingDocId == doc.idDokumen;
    final IconData fileIcon = doc.isGoogleDrive
        ? Icons.cloud_outlined
        : (doc.isPdf ? Icons.picture_as_pdf_rounded : Icons.description_rounded);
    final Color fileColor = doc.isGoogleDrive
        ? AppTheme.successGreen
        : (doc.isPdf ? AppTheme.dangerRed : AppTheme.primaryBlue);

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _openDocument(doc),
      child: LiquidGlassSurface(
        borderRadius: 18,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: fileColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(fileIcon, color: fileColor, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  doc.namaDokumen,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        doc.displayBadge,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                    if (categoryName != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.accentMuted,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          categoryName,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: colors.accent,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          isDownloading
              ? const Padding(
                  padding: EdgeInsets.all(10),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: ThePamsMiniLoader(size: 20, assetPath: ThePamsLottieAssets.unduhPdf),
                  ),
                )
              : IconButton(
                  icon: Icon(
                    doc.isGoogleDrive
                        ? Icons.open_in_new_rounded
                        : Icons.download_rounded,
                    color: colors.accent,
                  ),
                  tooltip: doc.isGoogleDrive
                      ? 'Buka di Google Drive'
                      : 'Unduh & Buka Dokumen',
                  onPressed: () => _openDocument(doc),
                ),
        ],
      ),
      ),
    );
  }
}
