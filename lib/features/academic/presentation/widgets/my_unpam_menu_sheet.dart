import 'package:flutter/material.dart';
import '../../../../core/widgets/feature_unavailable_dialog.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../theme/app_theme.dart';
import '../../../ai_assistant/presentation/screens/ai_paraphrase_screen.dart';
import '../../../auth/presentation/widgets/biometric_vault_sheet.dart';
import '../../../dev_tools/presentation/screens/code_playground_screen.dart';
import '../screens/academic_documents_screen.dart';
import '../screens/academic_grades_screen.dart';
import '../screens/attendance_screen.dart';
import '../screens/campus_info_screen.dart';
import '../screens/course_projects_screen.dart';
import '../screens/exam_card_screen.dart';
import '../screens/finance_screen.dart';
import '../screens/khs_screen.dart';
import '../screens/krs_screen.dart';
import '../screens/lecture_schedule_screen.dart';
import '../screens/satu_unpam_hub_screen.dart';
import '../screens/seminar_certificate_screen.dart';
import '../screens/student_profile_screen.dart';
import '../screens/thesis_screen.dart';

/// Menu layanan resmi mengikuti struktur sidebar `my.unpam.ac.id`:
/// BERANDA -> AKADEMIK (KRS, Jadwal Kuliah, Kartu Ujian, KHS, Rangkuman Nilai)
/// -> PRESENSI -> UAPS (6 submenu) -> KEUANGAN -> RIWAYAT SEMINAR -> DOKUMEN.
class MyUnpamMenuSheet extends StatelessWidget {
  final VoidCallback? onOpenHome;
  final VoidCallback? onOpenAiTools;

  const MyUnpamMenuSheet({
    super.key,
    this.onOpenHome,
    this.onOpenAiTools,
  });

  static Future<void> show(
    BuildContext context, {
    VoidCallback? onOpenHome,
    VoidCallback? onOpenAiTools,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MyUnpamMenuSheet(
        onOpenHome: onOpenHome,
        onOpenAiTools: onOpenAiTools,
      ),
    );
  }

  void _open(BuildContext context, Widget screen) {
    Navigator.of(context).pop();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return AdaptiveContentFrame(
      maxWidth: 640,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.84,
        minChildSize: 0.5,
        maxChildSize: 0.94,
        builder: (_, scrollController) => Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: colors.accentMuted,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.apps_rounded,
                        size: 20,
                        color: colors.accent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Menu Lainnya',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: colors.textPrimary,
                            ),
                          ),
                          Text(
                            'Layanan My UNPAM, Akademik, & AI',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close_rounded, color: colors.textMuted),
                    ),
                  ],
                ),
              ),
              Divider(color: colors.border, height: 1),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: EdgeInsets.fromLTRB(
                    14,
                    12,
                    14,
                    MediaQuery.of(context).padding.bottom + 20,
                  ),
                  children: [
                    // 1. BERANDA (pill Royal Cobalt)
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        Navigator.of(context).pop();
                        onOpenHome?.call();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: colors.accentMuted,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: colors.accent.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.grid_view_rounded,
                              size: 22,
                              color: colors.accent,
                            ),
                            const SizedBox(width: 14),
                            Text(
                              'BERANDA',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                                color: colors.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),

                    // 2. AKADEMIK (expandable, default terbuka)
                    _MyUnpamExpandableGroup(
                      icon: Icons.school_outlined,
                      title: 'AKADEMIK',
                      initiallyExpanded: true,
                      children: [
                        _MyUnpamSubItem(
                          title: 'KRS',
                          onTap: () => _open(context, const KrsScreen()),
                        ),
                        _MyUnpamSubItem(
                          title: 'JADWAL KULIAH',
                          onTap: () =>
                              _open(context, const LectureScheduleScreen()),
                        ),
                        _MyUnpamSubItem(
                          title: 'KARTU UJIAN',
                          onTap: () => _open(context, const ExamCardScreen()),
                        ),
                        _MyUnpamSubItem(
                          title: 'KHS',
                          onTap: () => _open(context, const KhsScreen()),
                        ),
                        _MyUnpamSubItem(
                          title: 'RANGKUMAN NILAI',
                          onTap: () =>
                              _open(context, const AcademicGradesScreen()),
                        ),
                      ],
                    ),

                    // 3. PRESENSI (Presensi Kuliah + Pengajuan Izin & Proyek)
                    _MyUnpamExpandableGroup(
                      icon: Icons.qr_code_scanner_rounded,
                      title: 'PRESENSI',
                      initiallyExpanded: false,
                      children: [
                        _MyUnpamSubItem(
                          title: 'PRESENSI KULIAH',
                          onTap: () => _open(context, const AttendanceScreen()),
                        ),
                        _MyUnpamSubItem(
                          title: 'PENGAJUAN IZIN & PROYEK',
                          onTap: () =>
                              _open(context, const CourseProjectsScreen()),
                        ),
                      ],
                    ),

                    // 4. UAPS (6 submenu persis struktur resmi My UNPAM)
                    _MyUnpamExpandableGroup(
                      icon: Icons.menu_book_rounded,
                      title: 'UAPS',
                      initiallyExpanded: false,
                      children: [
                        _MyUnpamSubItem(
                          title: 'REKOMENDASI PEMBIMBING',
                          onTap: () => _open(
                            context,
                            const ThesisScreen(
                              sectionTitle: 'Rekomendasi Pembimbing',
                            ),
                          ),
                        ),
                        _MyUnpamSubItem(
                          title: 'SIDANG PRA UAPS',
                          onTap: () => _open(
                            context,
                            const ThesisScreen(sectionTitle: 'Sidang Pra UAPS'),
                          ),
                        ),
                        _MyUnpamSubItem(
                          title: 'DATA UAPS',
                          onTap: () => _open(
                            context,
                            const ThesisScreen(sectionTitle: 'Data UAPS'),
                          ),
                        ),
                        _MyUnpamSubItem(
                          title: 'BIMBINGAN',
                          onTap: () => _open(
                            context,
                            const ThesisScreen(sectionTitle: 'Bimbingan UAPS'),
                          ),
                        ),
                        _MyUnpamSubItem(
                          title: 'SIDANG UAPS',
                          onTap: () => _open(
                            context,
                            const ThesisScreen(sectionTitle: 'Sidang UAPS'),
                          ),
                        ),
                        _MyUnpamSubItem(
                          title: 'PERBAIKAN SIDANG UAPS',
                          onTap: () => _open(
                            context,
                            const ThesisScreen(
                              sectionTitle: 'Perbaikan Sidang UAPS',
                            ),
                          ),
                        ),
                      ],
                    ),

                    // 5. KEUANGAN
                    _MyUnpamDirectItem(
                      icon: Icons.account_balance_rounded,
                      title: 'KEUANGAN',
                      onTap: () => _open(context, const FinanceScreen()),
                    ),

                    // 6. RIWAYAT SEMINAR
                    _MyUnpamDirectItem(
                      icon: Icons.manage_search_rounded,
                      title: 'RIWAYAT SEMINAR',
                      onTap: () =>
                          _open(context, const SeminarCertificateScreen()),
                    ),

                    // 7. DOKUMEN
                    _MyUnpamDirectItem(
                      icon: Icons.bookmark_border_rounded,
                      title: 'DOKUMEN',
                      onTap: () =>
                          _open(context, const AcademicDocumentsScreen()),
                    ),

                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Divider(color: colors.border, height: 1),
                    ),

                    // Layanan Pendukung Kampus & AI
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                      child: Text(
                        'Layanan Tambahan',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                    _MyUnpamDirectItem(
                      icon: Icons.badge_outlined,
                      title: 'BIODATA & KTM',
                      onTap: () => _open(context, const StudentProfileScreen()),
                    ),
                    _MyUnpamDirectItem(
                      icon: Icons.campaign_outlined,
                      title: 'INFORMASI KAMPUS',
                      onTap: () => _open(context, const CampusInfoScreen()),
                    ),
                    _MyUnpamDirectItem(
                      icon: Icons.apps_rounded,
                      title: 'SATU UNPAM HUB',
                      onTap: () => _open(context, const SatuUnpamHubScreen()),
                    ),
                    if (onOpenAiTools != null)
                      _MyUnpamDirectItem(
                        icon: Icons.auto_awesome_rounded,
                        title: 'THE PAMS AI ASSISTANT',
                        onTap: () {
                          Navigator.of(context).pop();
                          onOpenAiTools!.call();
                        },
                      ),
                    _MyUnpamDirectItem(
                      icon: Icons.spellcheck_rounded,
                      title: 'AI PARAFRASE AKADEMIK',
                      onTap: () => _open(context, const AiParaphraseScreen()),
                    ),
                    _MyUnpamDirectItem(
                      icon: Icons.terminal_rounded,
                      title: 'CODE PLAYGROUND & CARBON',
                      onTap: () => _open(context, const CodePlaygroundScreen()),
                    ),
                    _MyUnpamDirectItem(
                      icon: Icons.fingerprint_rounded,
                      title: 'BIOMETRIC VAULT',
                      onTap: () {
                        Navigator.of(context).pop();
                        BiometricVaultSheet.show(context);
                      },
                    ),
                    _MyUnpamDirectItem(
                      icon: Icons.workspace_premium_outlined,
                      title: 'PORTAL WISUDA UNPAM',
                      onTap: () => FeatureUnavailableDialog.show(
                        context,
                        featureName: 'Portal Wisuda UNPAM',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MyUnpamExpandableGroup extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool initiallyExpanded;
  final List<Widget> children;

  const _MyUnpamExpandableGroup({
    required this.icon,
    required this.title,
    required this.initiallyExpanded,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        childrenPadding: const EdgeInsets.only(bottom: 4),
        leading: Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: colors.accentMuted,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 19, color: colors.accent),
        ),
        iconColor: colors.accent,
        collapsedIconColor: colors.textMuted,
        title: Text(
          title,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.35,
            color: colors.textPrimary,
          ),
        ),
        children: children,
      ),
    );
  }
}

class _MyUnpamSubItem extends StatelessWidget {
  final String title;
  final VoidCallback onTap;

  const _MyUnpamSubItem({
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(48, 11, 16, 11),
        child: Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: colors.accent.withValues(alpha: 0.65),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.25,
                  color: colors.textPrimary,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: colors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

class _MyUnpamDirectItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const _MyUnpamDirectItem({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: colors.accentMuted,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19, color: colors.accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.35,
                  color: colors.textPrimary,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: colors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
