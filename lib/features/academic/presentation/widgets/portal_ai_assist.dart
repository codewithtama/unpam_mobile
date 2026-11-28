import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../ai_assistant/presentation/providers/ai_provider.dart';
import '../../../ai_assistant/presentation/screens/ai_assistant_screen.dart';
import '../../../ai_assistant/presentation/screens/ai_paraphrase_screen.dart';
import '../../../../../theme/app_theme.dart';
import '../../../auth/presentation/widgets/biometric_vault_sheet.dart';
import '../../../portal/presentation/dialogs/ai_tools_menu_sheet.dart';
import '../../../portal/presentation/dialogs/forum_draft_dialog.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
class PortalAiContext {
  final String pageTitle;
  final String label;
  final String Function() buildPageText;

  const PortalAiContext({
    required this.pageTitle,
    required this.label,
    required this.buildPageText,
  });
}

/// Wrapper AI 100% Native Inline (TANPA Floating Button / Pill Melayang).
/// Menyediakan toolbar AI native yang menyatu di bagian atas halaman akademik
/// dan dapat dibuka/ditutup dari tombol bintang AI di AppBar.
class PortalAiAssist extends StatefulWidget {
  final PortalAiContext aiContext;
  final Widget child;

  const PortalAiAssist({
    super.key,
    required this.aiContext,
    required this.child,
  });

  @override
  State<PortalAiAssist> createState() => PortalAiAssistState();
}

class PortalAiAssistState extends State<PortalAiAssist> {
  bool _showInlineAiBar = false;

  void openTools() => _showTools();

  String _buildPrompt() {
    final text = widget.aiContext.buildPageText().trim();
    final clipped =
        text.length > 1800 ? '${text.substring(0, 1800)}...' : text;
    final buffer = StringBuffer()
      ..writeln(
        'Saya sedang membuka halaman My UNPAM (SIAKAD): "${widget.aiContext.pageTitle}".',
      );
    if (clipped.isEmpty) {
      buffer.writeln(
        'Data halaman belum dimuat. Tolong berikan panduan akademik yang relevan.',
      );
    } else {
      buffer
        ..writeln(
          '\nBerikut data yang tampil di layar saya:\n"""\n$clipped\n"""',
        )
        ..writeln(
          '\nTolong telaah data di atas: berikan ringkasan, hal penting yang perlu saya perhatikan, dan saran yang tepat serta ringkas.',
        );
    }
    return buffer.toString();
  }

  Future<void> _reviewPageInNativeChat() async {
    HapticFeedback.lightImpact();
    final aiProv = context.read<AiProvider>();
    aiProv.setSelectedCourse(widget.aiContext.pageTitle);
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => AiAssistantScreen(initialPrompt: _buildPrompt()),
      ),
    );
  }

  void _openParaphrase() {
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AiParaphraseScreen(courseName: widget.aiContext.pageTitle),
      ),
    );
  }

  void _showTools() {
    AiToolsMenuSheet.show(
      context: context,
      isMyUnpam: true,
      pageTitle: '${widget.aiContext.label} • ${widget.aiContext.pageTitle}',
      isSplitAiActive: _showInlineAiBar,
      onToggleSplitAi: () {
        setState(() => _showInlineAiBar = !_showInlineAiBar);
      },
      onOpenForumDraft: () {
        final prompt = _buildPrompt();
        ForumDraftDialog.show(
          context: context,
          pageTitle: widget.aiContext.pageTitle,
          initialDraft: prompt,
          onInject: (draft) async {
            await Clipboard.setData(ClipboardData(text: draft));
            if (!mounted) return false;
            ThePamsToast.success(context, 'Draf berhasil disalin ke clipboard');
            return true;
          },
        );
      },
      onOpenQuizSolver: _reviewPageInNativeChat,
      onOpenQuestionnaire: _reviewPageInNativeChat,
      onAskPageAi: _reviewPageInNativeChat,
      onOpenParaphrase: _openParaphrase,
      onOpenBiometricVault: () => BiometricVaultSheet.show(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final aiModelName = context.watch<AiProvider>().activeModel.shortName;

    return Column(
      children: [
        if (_showInlineAiBar)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppTheme.accentGold.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    size: 16,
                    color: AppTheme.accentGold,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'The PAMs AI • $aiModelName',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                      Text(
                        'Bantu jelaskan isi halaman ${widget.aiContext.pageTitle}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: _openParaphrase,
                  child: const Text(
                    'Parafrase',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 4),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryLight,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _reviewPageInNativeChat,
                  icon: const Icon(Icons.psychology_alt_rounded, size: 15),
                  label: const Text(
                    'Analisa AI',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        Expanded(child: widget.child),
      ],
    );
  }
}
