import 'package:flutter/material.dart';

import '../../domain/models/chat_models.dart';

/// Custom [TextEditingController] for `@mention` with:
/// - Word-boundary & multi-word query detection (up to 2 spaces)
/// - Solid `TextSpan` highlighting (no `WidgetSpan` to avoid cursor desync)
/// - Atomic backspace deletion for tracked mention tokens
class MentionTextEditingController extends TextEditingController {
  Color mentionColor;
  final List<ChatMentionEntry> _activeMentions = [];

  MentionTextEditingController({
    super.text,
    this.mentionColor = const Color(0xFF2563EB),
  });

  List<ChatMentionEntry> get activeMentions {
    final currentText = text;
    final seen = <String>{};
    final result = <ChatMentionEntry>[];
    for (final m in _activeMentions) {
      final token = '@${m.name}';
      if (!currentText.contains(token)) continue;
      final key = '${m.nim}|${m.name.toLowerCase()}';
      if (seen.add(key)) {
        result.add(m);
      }
    }
    return result;
  }

  void clearMentions() {
    _activeMentions.clear();
  }

  /// Extracts an active `@query` before [cursorOffset], or `null` if none.
  /// Enforces word-boundary before `@` so emails (`a@b.com`) never trigger,
  /// and supports up to 2 spaces for multi-word name searches.
  static String? extractMentionQuery(String text, int cursorOffset) {
    if (text.isEmpty || cursorOffset <= 0) return null;
    final safeOffset = cursorOffset.clamp(0, text.length);
    final prefix = text.substring(0, safeOffset);
    final atIndex = prefix.lastIndexOf('@');
    if (atIndex < 0) return null;

    if (atIndex > 0) {
      final beforeAt = prefix[atIndex - 1];
      if (!RegExp(r'\s').hasMatch(beforeAt)) {
        return null;
      }
    }

    final query = prefix.substring(atIndex + 1);
    if (query.contains('\n') || query.contains('@') || query.length > 30) {
      return null;
    }
    final spaceCount = ' '.allMatches(query).length;
    if (spaceCount > 2) return null;
    return query;
  }

  void insertMention(ChatMentionCandidate candidate) {
    final currentText = text;
    final sel = selection;
    final offset = sel.isValid ? sel.baseOffset : currentText.length;
    final safeOffset = offset.clamp(0, currentText.length);
    final prefix = currentText.substring(0, safeOffset);
    final suffix = currentText.substring(safeOffset);
    final atIndex = prefix.lastIndexOf('@');
    if (atIndex < 0) return;

    final inserted = '@${candidate.name} ';
    final updated = '${prefix.substring(0, atIndex)}$inserted$suffix';
    final newCursor = atIndex + inserted.length;

    _activeMentions.add(candidate.toEntry());
    super.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: newCursor),
    );
  }

  @override
  set value(TextEditingValue newValue) {
    final oldValue = value;
    if (newValue.text.length == oldValue.text.length - 1 &&
        oldValue.selection.isCollapsed &&
        newValue.selection.isCollapsed &&
        newValue.selection.baseOffset == oldValue.selection.baseOffset - 1) {
      final deletedIndex = newValue.selection.baseOffset;
      final tokens = activeMentions
          .map((m) => '@${m.name}')
          .toList(growable: false)
        ..sort((a, b) => b.length.compareTo(a.length));

      for (final token in tokens) {
        final start = deletedIndex - token.length + 1;
        if (start >= 0 &&
            start + token.length <= oldValue.text.length &&
            oldValue.text.substring(start, start + token.length) == token) {
          final updated = oldValue.text.substring(0, start) +
              oldValue.text.substring(start + token.length);
          super.value = TextEditingValue(
            text: updated,
            selection: TextSelection.collapsed(offset: start),
          );
          return;
        }
      }
    }
    super.value = newValue;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final currentText = text;
    final mentions = activeMentions;
    if (currentText.isEmpty || mentions.isEmpty) {
      return TextSpan(text: currentText, style: style);
    }

    final escapedTokens = mentions
        .map((m) => RegExp.escape('@${m.name}'))
        .toList(growable: false)
      ..sort((a, b) => b.length.compareTo(a.length));

    final pattern = RegExp(
      '(?:(?<=^)|(?<=\\s))(?:${escapedTokens.join('|')})(?=\\s|\$|[.,!?:;])',
    );

    final matches = pattern.allMatches(currentText).toList(growable: false);
    if (matches.isEmpty) {
      return TextSpan(text: currentText, style: style);
    }

    final mentionStyle = (style ?? const TextStyle()).copyWith(
      color: mentionColor,
      fontWeight: FontWeight.w700,
    );

    final children = <InlineSpan>[];
    var cursor = 0;
    for (final m in matches) {
      if (m.start > cursor) {
        children.add(
          TextSpan(text: currentText.substring(cursor, m.start), style: style),
        );
      }
      children.add(TextSpan(text: m.group(0), style: mentionStyle));
      cursor = m.end;
    }
    if (cursor < currentText.length) {
      children.add(TextSpan(text: currentText.substring(cursor), style: style));
    }
    return TextSpan(style: style, children: children);
  }
}
