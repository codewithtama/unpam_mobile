import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../../ai_assistant/presentation/screens/ai_assistant_screen.dart';
import '../../../ai_assistant/presentation/screens/ai_paraphrase_screen.dart';
import '../../../network_lab/presentation/screens/network_lab_screen.dart';

class AiQuickBar extends StatelessWidget {
  const AiQuickBar({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      children: [
        Row(
          children: [
        Expanded(
          child: _AiQuickChip(
            icon: Icons.auto_awesome_rounded,
            label: 'AI Assistant',
            accentColor: colors.accent,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AiAssistantScreen()),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _AiQuickChip(
            icon: Icons.edit_note_rounded,
            label: 'AI Parafrase',
            accentColor: AppTheme.accentGold,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AiParaphraseScreen()),
            ),
          ),
        ),
          ],
        ),
        const SizedBox(height: 10),
        _AiQuickChip(
          icon: Icons.hub_rounded,
          label: 'Muse Network Lab',
          accentColor: colors.accent,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const NetworkLabScreen()),
          ),
        ),
      ],
    );
  }
}

class _AiQuickChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accentColor;
  final VoidCallback onTap;

  const _AiQuickChip({
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: accentColor),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Banner pengingat di Beranda ketika pengguna belum memasang API key AI.
class AiApiKeyReminderBanner extends StatelessWidget {
  final VoidCallback onConfigureTap;
  final VoidCallback onDismissTap;

  const AiApiKeyReminderBanner({
    super.key,
    required this.onConfigureTap,
    required this.onDismissTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: colors.accentMuted,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.key_rounded,
              color: colors.accent,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pasang API Key AI',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Masukkan API key Gemini / Groq / OpenRouter agar semua fitur AI berjalan maksimal.',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.3,
                    color: colors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          FilledButton(
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            onPressed: onConfigureTap,
            child: const Text(
              'Atur Key',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
            tooltip: 'Tutup sementara',
            icon: Icon(Icons.close_rounded, size: 16, color: colors.textMuted),
            onPressed: onDismissTap,
          ),
        ],
      ),
    );
  }
}
