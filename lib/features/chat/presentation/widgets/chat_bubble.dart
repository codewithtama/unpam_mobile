import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/chat_models.dart';
import '../providers/chat_provider.dart';
import 'chat_message_cards.dart';

enum BubbleGroupPos { standalone, first, middle, last }

BubbleGroupPos computeBubbleGroupPos(List<ChatMessageModel> messages, int index) {
  final current = messages[index];
  bool sameGroup(ChatMessageModel a, ChatMessageModel b) {
    if (a.senderId != b.senderId) return false;
    final da = a.createdAt.toLocal();
    final db = b.createdAt.toLocal();
    if (da.year != db.year || da.month != db.month || da.day != db.day) {
      return false;
    }
    return a.createdAt.difference(b.createdAt).inMinutes.abs() <= 3;
  }

  final hasPrev = index > 0 && sameGroup(messages[index - 1], current);
  final hasNext =
      index + 1 < messages.length && sameGroup(current, messages[index + 1]);
  if (hasPrev && hasNext) return BubbleGroupPos.middle;
  if (hasPrev) return BubbleGroupPos.last;
  if (hasNext) return BubbleGroupPos.first;
  return BubbleGroupPos.standalone;
}

class SwipeToReplyWrapper extends StatefulWidget {
  final bool enabled;
  final VoidCallback onReply;
  final Widget child;

  const SwipeToReplyWrapper({
    super.key,
    required this.enabled,
    required this.onReply,
    required this.child,
  });

  @override
  State<SwipeToReplyWrapper> createState() => _SwipeToReplyWrapperState();
}

class _SwipeToReplyWrapperState extends State<SwipeToReplyWrapper> {
  double _dragOffset = 0;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final colors = context.appColors;
    return GestureDetector(
      onHorizontalDragUpdate: (details) {
        if (details.delta.dx > 0 || _dragOffset > 0) {
          setState(() {
            _dragOffset = (_dragOffset + details.delta.dx).clamp(0.0, 56.0);
          });
        }
      },
      onHorizontalDragEnd: (_) {
        if (_dragOffset >= 36.0) {
          HapticFeedback.lightImpact();
          widget.onReply();
        }
        if (_dragOffset != 0) {
          setState(() => _dragOffset = 0);
        }
      },
      onHorizontalDragCancel: () {
        if (_dragOffset != 0) {
          setState(() => _dragOffset = 0);
        }
      },
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_dragOffset > 6)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Icon(
                Icons.reply_rounded,
                size: 20,
                color: colors.accent,
              ),
            ),
          Transform.translate(
            offset: Offset(_dragOffset, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

class ChatBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMine;
  final bool isGroupRoom;
  final BubbleGroupPos groupPos;
  final String? imageUrl;
  final String? authToken;
  final VoidCallback? onLongPress;
  final VoidCallback? onTapReply;
  final ValueChanged<int>? onVotePoll;
  final VoidCallback? onRetry;
  final VoidCallback? onApplyApiKey;
  final VoidCallback? onOpenDocument;

  const ChatBubble({
    super.key,
    required this.message,
    required this.isMine,
    this.isGroupRoom = false,
    this.groupPos = BubbleGroupPos.standalone,
    this.imageUrl,
    this.authToken,
    this.onLongPress,
    this.onTapReply,
    this.onVotePoll,
    this.onRetry,
    this.onApplyApiKey,
    this.onOpenDocument,
  });

  PastelCardTone _bubbleTone(BuildContext context) {
    if (message.isPollMessage) return PastelCardTone.of(context, 3);
    if (message.isApiKeyGrant) return PastelCardTone.of(context, 1);
    if (isMine) return PastelCardTone.of(context, 2);
    if (!isGroupRoom) return PastelCardTone.of(context, 1);
    const incomingTones = [0, 1, 3];
    return PastelCardTone.of(
      context,
      incomingTones[message.senderId.abs() % incomingTones.length],
    );
  }

  BorderRadius _bubbleRadius() {
    const r = Radius.circular(18);
    const tail = Radius.circular(4);
    const mid = Radius.circular(6);
    if (isMine) {
      return switch (groupPos) {
        BubbleGroupPos.standalone =>
          const BorderRadius.only(topLeft: r, topRight: r, bottomLeft: r, bottomRight: tail),
        BubbleGroupPos.first =>
          const BorderRadius.only(topLeft: r, topRight: r, bottomLeft: r, bottomRight: mid),
        BubbleGroupPos.middle =>
          const BorderRadius.only(topLeft: r, topRight: mid, bottomLeft: r, bottomRight: mid),
        BubbleGroupPos.last =>
          const BorderRadius.only(topLeft: r, topRight: mid, bottomLeft: r, bottomRight: tail),
      };
    }
    return switch (groupPos) {
      BubbleGroupPos.standalone =>
        const BorderRadius.only(topLeft: r, topRight: r, bottomLeft: tail, bottomRight: r),
      BubbleGroupPos.first =>
        const BorderRadius.only(topLeft: r, topRight: r, bottomLeft: mid, bottomRight: r),
      BubbleGroupPos.middle =>
        const BorderRadius.only(topLeft: mid, topRight: r, bottomLeft: mid, bottomRight: r),
      BubbleGroupPos.last =>
        const BorderRadius.only(topLeft: mid, topRight: r, bottomLeft: tail, bottomRight: r),
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = _bubbleTone(context);
    final bubbleBg = message.isDeleted
        ? Color.lerp(tone.background, AppTheme.dangerRed, 0.16)!
        : tone.background;
    final metaColor = colors.textMuted;
    final showSenderHeader = !isMine &&
        (groupPos == BubbleGroupPos.standalone ||
            groupPos == BubbleGroupPos.first);
    final showGroupAvatar = isGroupRoom &&
        !isMine &&
        (groupPos == BubbleGroupPos.standalone ||
            groupPos == BubbleGroupPos.last);
    final bottomGap = (groupPos == BubbleGroupPos.first ||
            groupPos == BubbleGroupPos.middle)
        ? 3.0
        : 10.0;
    final dt = message.createdAt;
    final timeStr =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

    final bubble = Container(
      constraints: BoxConstraints(
        maxWidth:
            MediaQuery.sizeOf(context).width * (isGroupRoom && !isMine ? 0.72 : 0.78),
      ),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
      decoration: BoxDecoration(
        color: bubbleBg,
        borderRadius: _bubbleRadius(),
        border: message.isDeleted
            ? Border.all(color: AppTheme.dangerRed, width: 1.5)
            : null,
      ),
      child: Column(
        crossAxisAlignment:
            isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showSenderHeader)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      message.senderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: message.isAdminSender
                            ? AppTheme.successGreen
                            : tone.accent,
                      ),
                    ),
                  ),
                  if (message.isAdminSender) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colors.successMuted,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Text(
                        'Admin',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.successGreen,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (message.replyToId != null && message.replyToContent != null) ...[
            GestureDetector(
              onTap: onTapReply,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 140),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Color.lerp(tone.background, tone.accent, 0.10)!,
                    borderRadius: BorderRadius.circular(10),
                    border: Border(
                      left: BorderSide(
                        color: tone.accent,
                        width: 3,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message.replyToSenderName ?? 'Pengguna',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: tone.accent,
                        ),
                      ),
                      Text(
                        message.replyToContent!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (message.isApiKeyGrant && message.apiKeyGrant != null)
            ApiKeyGrantCard(
              grant: message.apiKeyGrant!,
              onApply: onApplyApiKey,
            )
          else if (message.isPollMessage && message.pollPayload != null)
            PollMessageCard(
              poll: message.pollPayload!,
              onVote: onVotePoll,
            )
          else if (message.isDocumentMessage && message.documentPayload != null)
            DocumentMessageCard(
              document: message.documentPayload!,
              caption: message.content != message.documentPayload!.originalName
                  ? message.content
                  : null,
              onTap: onOpenDocument,
            )
          else if (message.isImageMessage && imageUrl != null)
            ChatImageBubble(
              imageUrl: imageUrl!,
              authToken: authToken,
              caption: message.content,
            )
          else
            ExpandableMessageText(
              text: message.content,
              isMine: isMine,
              mentions: message.mentions,
              isSelfMentioned: message.mentionsUser(
                userId: context.read<ChatProvider>().session?.userId,
                nim: context.read<ChatProvider>().session?.nim,
                name: context.read<ChatProvider>().session?.name,
              ),
              onMentionTap: (entry) {
                ThePamsToast.info(
                  context,
                  entry.isEveryone
                      ? 'Mention semua anggota grup'
                      : (entry.nim.isNotEmpty
                          ? '${entry.name} (NIM ${entry.nim})'
                          : entry.name),
                );
              },
            ),
          const SizedBox(height: 4),
          if (message.reactions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Wrap(
                spacing: 4,
                children: message.reactions.entries
                    .map(
                      (e) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceAlt,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: colors.border),
                        ),
                        child: Text(
                          '${e.key} ${e.value}',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (message.isDeleted) ...[
                const Icon(
                  Icons.block_rounded,
                  size: 11,
                  color: AppTheme.dangerRed,
                ),
                const SizedBox(width: 3),
                const Text(
                  'dihapus • ',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.dangerRed,
                  ),
                ),
              ],
              if (message.editedAt != null)
                Text(
                  'diedit • ',
                  style: TextStyle(fontSize: 10, color: metaColor),
                ),
              Text(
                timeStr,
                style: TextStyle(fontSize: 10, color: metaColor),
              ),
              if (isMine) ...[
                const SizedBox(width: 4),
                if (message.sendStatus == ChatSendStatus.sending)
                  Icon(
                    Icons.schedule_rounded,
                    size: 13,
                    color: metaColor,
                  )
                else if (message.sendStatus == ChatSendStatus.failed)
                  GestureDetector(
                    onTap: onRetry,
                    child: const Icon(
                      Icons.error_outline_rounded,
                      size: 14,
                      color: AppTheme.dangerRed,
                    ),
                  )
                else ...[
                  Icon(
                    message.isReadByOthers
                        ? Icons.done_all_rounded
                        : Icons.done_rounded,
                    size: 14,
                    color: message.isReadByOthers ? tone.accent : metaColor,
                  ),
                  if (isGroupRoom && message.readCount > 0) ...[
                    const SizedBox(width: 2),
                    Text(
                      '${message.readCount}',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: tone.accent,
                      ),
                    ),
                  ],
                ],
              ],
            ],
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: bottomGap),
      child: Align(
        alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
        child: GestureDetector(
          onLongPress: onLongPress,
          child: isGroupRoom && !isMine
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (showGroupAvatar)
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Color.lerp(
                            tone.background,
                            tone.accent,
                            0.16,
                          )!,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          message.senderName.trim().isNotEmpty
                              ? message.senderName
                                  .trim()
                                  .characters
                                  .first
                                  .toUpperCase()
                              : '?',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: tone.accent,
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 30),
                    const SizedBox(width: 6),
                    bubble,
                  ],
                )
              : bubble,
        ),
      ),
    );
  }
}

class ExpandableMessageText extends StatefulWidget {
  final String text;
  final bool isMine;
  final List<ChatMentionEntry> mentions;
  final bool isSelfMentioned;
  final ValueChanged<ChatMentionEntry>? onMentionTap;
  static const int collapseThreshold = 350;

  const ExpandableMessageText({
    super.key,
    required this.text,
    this.isMine = false,
    this.mentions = const [],
    this.isSelfMentioned = false,
    this.onMentionTap,
  });

  @override
  State<ExpandableMessageText> createState() => _ExpandableMessageTextState();
}

class _ExpandableMessageTextState extends State<ExpandableMessageText> {
  bool _expanded = false;
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    final colors = context.appColors;
    final isLong = widget.text.length > ExpandableMessageText.collapseThreshold;
    final displayed = (!isLong || _expanded)
        ? widget.text
        : '${widget.text.substring(0, 320)}...';

    final baseStyle = TextStyle(
      fontSize: 13.5,
      color: colors.textPrimary,
      height: 1.4,
    );
    final mentionStyle = baseStyle.copyWith(
      fontWeight: FontWeight.w800,
      color: colors.accent,
      backgroundColor: (!widget.isMine && widget.isSelfMentioned)
          ? colors.accentMuted
          : null,
    );

    final entryByLowerToken = <String, ChatMentionEntry>{};
    for (final m in widget.mentions) {
      entryByLowerToken['@${m.name.toLowerCase()}'] = m;
    }

    final RegExp mentionRegex;
    if (widget.mentions.isNotEmpty) {
      final escaped = widget.mentions
          .map((m) => RegExp.escape('@${m.name}'))
          .toList(growable: false)
        ..sort((a, b) => b.length.compareTo(a.length));
      mentionRegex = RegExp(
        '(?:(?<=^)|(?<=\\s))(?:${escaped.join('|')}|@[A-Za-z0-9_.-]+)(?=\\s|\$|[.,!?:;])',
      );
    } else {
      mentionRegex = RegExp(
        r'(?:(?<=^)|(?<=\s))@[A-Za-z0-9_.-]+(?=\s|$|[.,!?:;])',
      );
    }

    final spans = <InlineSpan>[];
    var lastEnd = 0;
    for (final m in mentionRegex.allMatches(displayed)) {
      if (m.start > lastEnd) {
        spans.add(TextSpan(text: displayed.substring(lastEnd, m.start)));
      }
      final token = m.group(0)!;
      final matchedEntry = entryByLowerToken[token.toLowerCase()];
      TapGestureRecognizer? recognizer;
      if (widget.onMentionTap != null && matchedEntry != null) {
        recognizer = TapGestureRecognizer()
          ..onTap = () => widget.onMentionTap!(matchedEntry);
        _recognizers.add(recognizer);
      }
      spans.add(
        TextSpan(
          text: token,
          style: mentionStyle,
          recognizer: recognizer,
        ),
      );
      lastEnd = m.end;
    }
    if (lastEnd < displayed.length) {
      spans.add(TextSpan(text: displayed.substring(lastEnd)));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(style: baseStyle, children: spans),
        ),
        if (isLong) ...[
          const SizedBox(height: 4),
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Text(
              _expanded ? 'Ringkas' : 'Baca selengkapnya',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: colors.accent,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
