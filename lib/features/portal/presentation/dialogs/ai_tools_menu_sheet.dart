import 'package:flutter/material.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../theme/app_theme.dart';

/// Bottom sheet menu yang menampilkan seluruh kapabilitas The PAMs AI Tools & Fitur Cerdas.
class AiToolsMenuSheet extends StatelessWidget {
  final bool isMyUnpam;
  final String pageTitle;
  final bool isSplitAiActive;
  final VoidCallback onToggleSplitAi;
  final VoidCallback onOpenForumDraft;
  final VoidCallback onOpenQuizSolver;
  final VoidCallback onOpenQuestionnaire;
  final VoidCallback onAskPageAi;
  final VoidCallback onOpenParaphrase;
  final VoidCallback onOpenBiometricVault;

  const AiToolsMenuSheet({
    super.key,
    required this.isMyUnpam,
    required this.pageTitle,
    required this.isSplitAiActive,
    required this.onToggleSplitAi,
    required this.onOpenForumDraft,
    required this.onOpenQuizSolver,
    required this.onOpenQuestionnaire,
    required this.onAskPageAi,
    required this.onOpenParaphrase,
    required this.onOpenBiometricVault,
  });

  static Future<void> show({
    required BuildContext context,
    required bool isMyUnpam,
    required String pageTitle,
    required bool isSplitAiActive,
    required VoidCallback onToggleSplitAi,
    required VoidCallback onOpenForumDraft,
    required VoidCallback onOpenQuizSolver,
    required VoidCallback onOpenQuestionnaire,
    required VoidCallback onAskPageAi,
    required VoidCallback onOpenParaphrase,
    required VoidCallback onOpenBiometricVault,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surface,
      builder: (ctx) => AiToolsMenuSheet(
        isMyUnpam: isMyUnpam,
        pageTitle: pageTitle,
        isSplitAiActive: isSplitAiActive,
        onToggleSplitAi: onToggleSplitAi,
        onOpenForumDraft: onOpenForumDraft,
        onOpenQuizSolver: onOpenQuizSolver,
        onOpenQuestionnaire: onOpenQuestionnaire,
        onAskPageAi: onAskPageAi,
        onOpenParaphrase: onOpenParaphrase,
        onOpenBiometricVault: onOpenBiometricVault,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return AdaptiveContentFrame(
      maxWidth: 640,
      child: SafeArea(
        top: false,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 12, 10),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: colors.accentMuted,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.auto_awesome_rounded,
                        color: colors.accent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Bantuan Pintar AI The PAMs',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${isMyUnpam ? "My UNPAM" : "Mentari"} • $pageTitle',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: colors.textMuted,
                        size: 22,
                      ),
                      onPressed: () => Navigator.pop(context),
                      tooltip: 'Tutup',
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: colors.border),
              Flexible(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildAiToolTile(
                        colors: colors,
                        icon: Icons.vertical_split_rounded,
                        iconColor: AppTheme.accentGold,
                        title: isSplitAiActive
                            ? 'Sembunyikan Bar Bantuan AI'
                            : 'Tampilkan Bar Bantuan AI',
                        subtitle:
                            'Tanya AI langsung tanpa keluar dari halaman yang sedang Anda buka',
                        onTap: () {
                          Navigator.pop(context);
                          onToggleSplitAi();
                        },
                      ),
                      _buildAiToolTile(
                        colors: colors,
                        icon: Icons.forum_rounded,
                        iconColor: colors.accent,
                        title: 'Bantu Jawab Forum Diskusi',
                        subtitle:
                            'Pahami topik dari dosen dan siapkan jawaban diskusi yang rapi dan sopan',
                        onTap: () {
                          Navigator.pop(context);
                          onOpenForumDraft();
                        },
                      ),
                      _buildAiToolTile(
                        colors: colors,
                        icon: Icons.fact_check_rounded,
                        iconColor: AppTheme.successGreen,
                        title: 'Bantu Jawab Kuis (Pretest & Posttest)',
                        subtitle:
                            'Bantu cari jawaban soal pilihan ganda lengkap dengan penjelasannya',
                        onTap: () {
                          Navigator.pop(context);
                          onOpenQuizSolver();
                        },
                      ),
                      _buildAiToolTile(
                        colors: colors,
                        icon: Icons.assignment_turned_in_rounded,
                        iconColor: const Color(0xFF0D9488),
                        title: 'Bantu Isi Kuesioner Dosen',
                        subtitle:
                            'Isi kuesioner evaluasi perkuliahan dengan cepat dan praktis',
                        onTap: () {
                          Navigator.pop(context);
                          onOpenQuestionnaire();
                        },
                      ),
                      _buildAiToolTile(
                        colors: colors,
                        icon: Icons.chat_bubble_outline_rounded,
                        iconColor: AppTheme.accentGold,
                        title: 'Tanya AI Tentang Halaman Ini',
                        subtitle:
                            'Minta AI merangkum atau menjelaskan isi halaman yang sedang dibuka',
                        onTap: () {
                          Navigator.pop(context);
                          onAskPageAi();
                        },
                      ),
                      _buildAiToolTile(
                        colors: colors,
                        icon: Icons.auto_fix_high_rounded,
                        iconColor: colors.accent,
                        title: 'Rapikan & Ubah Kalimat Tugas',
                        subtitle:
                            'Susun ulang kalimat tugas agar lebih rapi, alami, dan tidak sama dengan teman',
                        onTap: () {
                          Navigator.pop(context);
                          onOpenParaphrase();
                        },
                      ),
                      _buildAiToolTile(
                        colors: colors,
                        icon: Icons.fingerprint_rounded,
                        iconColor: AppTheme.successGreen,
                        title: 'Masuk Cepat dengan Sidik Jari',
                        subtitle:
                            'Simpan akun dengan aman agar bisa masuk cukup pakai sidik jari',
                        onTap: () {
                          Navigator.pop(context);
                          onOpenBiometricVault();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAiToolTile({
    required AppColorTokens colors,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Color.lerp(colors.surface, iconColor, 0.14)!,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: colors.textMuted,
              height: 1.3,
            ),
          ),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          size: 18,
          color: colors.textMuted,
        ),
        onTap: onTap,
      ),
    );
  }
}
