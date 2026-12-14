import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../domain/models/chat_models.dart';
import 'chat_bubble.dart';

class ChatImageBubble extends StatelessWidget {
  final String imageUrl;
  final String? authToken;
  final String caption;

  const ChatImageBubble({
    super.key,
    required this.imageUrl,
    required this.authToken,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final headers = authToken != null && authToken!.isNotEmpty
        ? {'Authorization': 'Bearer $authToken'}
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () {
            showDialog<void>(
              context: context,
              builder: (ctx) => Dialog(
                backgroundColor: colors.canvas,
                insetPadding: const EdgeInsets.all(12),
                child: Stack(
                  children: [
                    InteractiveViewer(
                      child: Image.network(
                        imageUrl,
                        headers: headers,
                        fit: BoxFit.contain,
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: IconButton.filled(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              imageUrl,
              headers: headers,
              width: 220,
              cacheWidth: 520,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: 220,
                height: 120,
                color: colors.surfaceAlt,
                alignment: Alignment.center,
                child: Icon(
                  Icons.broken_image_outlined,
                  color: colors.textMuted,
                ),
              ),
            ),
          ),
        ),
        if (caption.trim().isNotEmpty && caption.trim() != 'Mengirim gambar')
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: ExpandableMessageText(text: caption),
          ),
      ],
    );
  }
}

class ApiKeyGrantCard extends StatelessWidget {
  final ApiKeyGrantPayload grant;
  final VoidCallback? onApply;

  const ApiKeyGrantCard({
    super.key,
    required this.grant,
    this.onApply,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.accent),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.vpn_key_rounded, size: 16, color: colors.accent),
              const SizedBox(width: 6),
              Text(
                'API Key ${grant.providerId.toUpperCase()}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            grant.maskedKey,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.textMuted,
            ),
          ),
          if (grant.note != null && grant.note!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              grant.note!,
              style: TextStyle(fontSize: 11.5, color: colors.textPrimary),
            ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onApply,
              style: FilledButton.styleFrom(
                backgroundColor: colors.accent,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.download_done_rounded, size: 16),
              label: const Text('Pasang API Key'),
            ),
          ),
        ],
      ),
    );
  }
}

class DocumentMessageCard extends StatelessWidget {
  final ChatDocumentPayload document;
  final String? caption;
  final VoidCallback? onTap;

  const DocumentMessageCard({
    super.key,
    required this.document,
    this.caption,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final ext = document.extensionLabel;
    final sizeText = document.formattedSize;
    final iconData = switch (ext) {
      'PDF' => Icons.picture_as_pdf_rounded,
      'DOC' || 'DOCX' => Icons.description_rounded,
      'XLS' || 'XLSX' => Icons.table_chart_rounded,
      'PPT' || 'PPTX' => Icons.slideshow_rounded,
      'ZIP' => Icons.folder_zip_rounded,
      _ => Icons.insert_drive_file_rounded,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: colors.accentMuted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(iconData, color: colors.accent, size: 20),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        document.originalName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sizeText.isNotEmpty ? '$ext • $sizeText' : ext,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.download_rounded,
                  size: 18,
                  color: colors.accent,
                ),
              ],
            ),
          ),
        ),
        if (caption != null && caption!.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            caption!,
            style: TextStyle(
              fontSize: 13.5,
              color: colors.textPrimary,
              height: 1.35,
            ),
          ),
        ],
      ],
    );
  }
}

class PollMessageCard extends StatelessWidget {
  final ChatPollPayload poll;
  final ValueChanged<int>? onVote;

  const PollMessageCard({
    super.key,
    required this.poll,
    this.onVote,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final total = poll.totalVotes;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: colors.accentMuted,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'POLLING',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: colors.accent,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            poll.question,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < poll.options.length; i++) ...[
            Builder(
              builder: (context) {
                final count = i < poll.counts.length ? poll.counts[i] : 0;
                final ratio = total > 0 ? (count / total).clamp(0.0, 1.0) : 0.0;
                final pct = total > 0 ? (ratio * 100).round() : 0;
                final selected = poll.myVote == i;
                final fillBg = selected
                    ? Color.lerp(colors.surface, colors.accent, 0.22)!
                    : Color.lerp(colors.surface, colors.accent, 0.10)!;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    onTap: onVote == null ? null : () => onVote!(i),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected ? colors.accent : colors.border,
                          width: selected ? 1.5 : 1.0,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: ratio,
                              child: ColoredBox(color: fillBg),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  selected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  size: 16,
                                  color: selected
                                      ? colors.accent
                                      : colors.textMuted,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    poll.options[i],
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: colors.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '$pct% ($count)',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: colors.textMuted,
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
              },
            ),
          ],
          const SizedBox(height: 2),
          Text(
            '$total suara • Ketuk opsi untuk memilih',
            style: TextStyle(
              fontSize: 11,
              color: colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
