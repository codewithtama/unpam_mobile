import 'package:flutter/material.dart';

import '../../../../theme/app_theme.dart';
import '../../domain/models/chat_models.dart';

List<ChatMentionCandidate> buildMentionCandidates({
  required String query,
  required bool isAdmin,
  required int? currentUserId,
  required List<ChatMessageModel> messages,
  required List<ChatMentionCandidate> remote,
}) {
  final q = query.trim().toLowerCase();
  final seen = <String>{};
  final candidates = <ChatMentionCandidate>[];

  void addIfMatch(ChatMentionCandidate c) {
    final key = c.isEveryone
        ? '__everyone__'
        : (c.nim.isNotEmpty ? c.nim : c.name.toLowerCase());
    if (seen.contains(key)) return;
    if (q.isEmpty ||
        c.name.toLowerCase().contains(q) ||
        c.nim.toLowerCase().contains(q)) {
      seen.add(key);
      candidates.add(c);
    }
  }

  if (isAdmin) {
    addIfMatch(
      const ChatMentionCandidate(
        nim: '',
        name: 'semua',
        role: 'admin',
        isEveryone: true,
      ),
    );
  }

  addIfMatch(
    const ChatMentionCandidate(
      nim: 'admin',
      name: 'Admin',
      role: 'admin',
      isOnline: true,
    ),
  );

  for (final r in remote) {
    if (r.userId != currentUserId && r.name.trim().isNotEmpty) {
      addIfMatch(r);
    }
  }

  for (final m in messages.reversed) {
    if (m.senderId != currentUserId && m.senderName.trim().isNotEmpty) {
      addIfMatch(
        ChatMentionCandidate(
          userId: m.senderId,
          nim: m.senderNim,
          name: m.senderName.trim(),
          role: m.senderRole,
        ),
      );
    }
  }

  return candidates.take(12).toList(growable: false);
}

class MentionSuggestionPanel extends StatelessWidget {
  final List<ChatMentionCandidate> candidates;
  final String query;
  final ValueChanged<ChatMentionCandidate> onSelect;

  const MentionSuggestionPanel({
    super.key,
    required this.candidates,
    required this.query,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      constraints: const BoxConstraints(maxHeight: 200),
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: candidates.length,
        separatorBuilder: (_, __) => Divider(height: 1, color: colors.border),
        itemBuilder: (_, idx) {
          final c = candidates[idx];
          final initial = c.isEveryone
              ? '@'
              : (c.name.trim().isNotEmpty
                  ? c.name.trim().characters.first.toUpperCase()
                  : '?');
          final subtitle = c.isEveryone
              ? 'Semua anggota grup'
              : (c.isAdmin
                  ? 'Admin'
                  : (c.nim.isNotEmpty ? 'NIM ${c.nim}' : 'Mahasiswa'));
          return InkWell(
            onTap: () => onSelect(c),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: colors.accentMuted,
                        child: Text(
                          initial,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: colors.accent,
                          ),
                        ),
                      ),
                      if (c.isOnline)
                        Positioned(
                          right: -1,
                          bottom: -1,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: AppTheme.successGreen,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: colors.surface,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _HighlightedName(
                          name: c.name,
                          query: query,
                          baseColor: colors.textPrimary,
                          highlightColor: colors.accent,
                        ),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.north_west_rounded,
                    size: 16,
                    color: colors.textMuted,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HighlightedName extends StatelessWidget {
  final String name;
  final String query;
  final Color baseColor;
  final Color highlightColor;

  const _HighlightedName({
    required this.name,
    required this.query,
    required this.baseColor,
    required this.highlightColor,
  });

  @override
  Widget build(BuildContext context) {
    final q = query.trim();
    final baseStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: baseColor,
    );
    if (q.isEmpty) {
      return Text(name, style: baseStyle);
    }
    final idx = name.toLowerCase().indexOf(q.toLowerCase());
    if (idx < 0) {
      return Text(name, style: baseStyle);
    }
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          if (idx > 0) TextSpan(text: name.substring(0, idx)),
          TextSpan(
            text: name.substring(idx, idx + q.length),
            style: baseStyle.copyWith(
              fontWeight: FontWeight.w800,
              color: highlightColor,
            ),
          ),
          if (idx + q.length < name.length)
            TextSpan(text: name.substring(idx + q.length)),
        ],
      ),
    );
  }
}
