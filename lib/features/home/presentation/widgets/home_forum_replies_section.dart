import 'package:flutter/material.dart';

import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../theme/app_theme.dart';
import '../../../mentari/domain/models/mentari_interactive_models.dart';

class HomeForumRepliesSection extends StatelessWidget {
  final List<MentariForumReplyNotificationModel> replies;
  final void Function(MentariForumReplyNotificationModel reply) onOpenReply;
  final void Function(MentariForumReplyNotificationModel reply) onDismiss;

  const HomeForumRepliesSection({
    super.key,
    required this.replies,
    required this.onOpenReply,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final visible = replies.take(10).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.mark_chat_unread_rounded, size: 16, color: colors.accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Balasan Forum (${replies.length})',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < visible.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _ForumReplyHomeCard(
            reply: visible[i],
            onOpen: () => onOpenReply(visible[i]),
            onDismiss: () => onDismiss(visible[i]),
          ),
        ],
      ],
    );
  }
}

class _ForumReplyHomeCard extends StatelessWidget {
  final MentariForumReplyNotificationModel reply;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  const _ForumReplyHomeCard({
    required this.reply,
    required this.onOpen,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, reply.id.hashCode.abs());
    final isLecturer = reply.roleLabel == 'Dosen';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        reply.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: colors.accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isLecturer
                            ? colors.warningMuted
                            : colors.accentMuted,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        reply.roleLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: isLecturer
                              ? AppTheme.accentGold
                              : colors.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                tooltip: 'Tandai dibaca',
                onPressed: onDismiss,
                icon: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
          Text(
            '${reply.courseName} • ${reply.sectionTitle}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            reply.contentPreview,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: colors.textPrimary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              ),
              onPressed: onOpen,
              icon: const Icon(Icons.visibility_outlined, size: 15),
              label: const Text(
                'Lihat Diskusi',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
