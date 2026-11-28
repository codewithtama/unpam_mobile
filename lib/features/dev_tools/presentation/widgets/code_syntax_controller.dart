import 'package:flutter/material.dart';
import '../../domain/models/code_playground_model.dart';

/// TextEditingController dengan live syntax highlighting 15 bahasa,
/// dukungan 4 tema editor pro, dan riwayat Undo/Redo ringan (60 FPS).
class CodeSyntaxTextController extends TextEditingController {
  String languageId;
  EditorThemePreset themePreset;
  final List<String> _undoStack = [];
  final List<String> _redoStack = [];
  bool _isRestoringHistory = false;

  CodeSyntaxTextController({
    super.text,
    this.languageId = 'python',
    this.themePreset = EditorThemePreset.githubDark,
  }) {
    _undoStack.add(text);
  }

  static final RegExp _tokenRegex = RegExp(
    r'(//[^\n]*|#[^\n]*|--[^\n]*|/\*[\s\S]*?\*/|<!--[\s\S]*?-->)|'
    r'("(?:\\.|[^"\\])*"|'
    r"'(?:\\.|[^'\\])*'|"
    r'`(?:\\.|[^`\\])*`)|'
    r'\b(\d+(?:\.\d+)?)\b|'
    r'(<\/?[a-zA-Z][a-zA-Z0-9-]*)|'
    r'\b([a-zA-Z_][a-zA-Z0-9_]*)\b',
  );

  static const Set<String> _keywords = {
    // Python / JS / TS / Dart / Java / C / C++ / PHP / Go / Rust / Kotlin / C# / Bash
    'def', 'class', 'return', 'if', 'else', 'elif', 'for', 'while', 'do',
    'in', 'not', 'and', 'or', 'import', 'from', 'as', 'try', 'catch',
    'except', 'finally', 'throw', 'raise', 'with', 'pass', 'break',
    'continue', 'switch', 'case', 'default', 'true', 'false', 'True',
    'False', 'None', 'null', 'void', 'int', 'double', 'float', 'bool',
    'boolean', 'char', 'long', 'string', 'String', 'var', 'let', 'const',
    'final', 'static', 'public', 'private', 'protected', 'new', 'this',
    'super', 'extends', 'implements', 'async', 'await', 'function',
    'echo', 'include', 'using', 'namespace', 'std', 'struct', 'vector',
    'printf', 'cout', 'cin', 'endl', 'print', 'println', 'swap', 'auto',
    'interface', 'type', 'enum', 'package', 'func', 'go', 'chan', 'make',
    'defer', 'fn', 'mut', 'pub', 'impl', 'match', 'val', 'fun', 'when',
    'object', 'done', 'then', 'fi', 'export', 'readonly', 'override',
    // SQL (upper & lower)
    'SELECT', 'FROM', 'WHERE', 'INSERT', 'INTO', 'VALUES', 'UPDATE',
    'SET', 'DELETE', 'CREATE', 'TABLE', 'DROP', 'JOIN', 'LEFT', 'RIGHT',
    'INNER', 'ON', 'GROUP', 'BY', 'ORDER', 'ASC', 'DESC', 'LIMIT', 'AS',
    'COUNT', 'AVG', 'SUM', 'ROUND', 'INTEGER', 'TEXT', 'REAL',
    'select', 'where', 'insert', 'into', 'values', 'update',
    'set', 'delete', 'create', 'table', 'join', 'group', 'order', 'by',
  };

  bool get canUndo => _undoStack.length > 1;
  bool get canRedo => _redoStack.isNotEmpty;

  void recordSnapshot(String currentText) {
    if (_isRestoringHistory) return;
    if (_undoStack.isNotEmpty && _undoStack.last == currentText) return;
    _undoStack.add(currentText);
    if (_undoStack.length > 60) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  void resetHistory(String newText) {
    _isRestoringHistory = true;
    text = newText;
    selection = TextSelection.collapsed(offset: newText.length);
    _undoStack
      ..clear()
      ..add(newText);
    _redoStack.clear();
    _isRestoringHistory = false;
  }

  bool undo() {
    if (!canUndo) return false;
    _isRestoringHistory = true;
    final current = _undoStack.removeLast();
    _redoStack.add(current);
    final prev = _undoStack.last;
    text = prev;
    selection = TextSelection.collapsed(offset: prev.length);
    _isRestoringHistory = false;
    return true;
  }

  bool redo() {
    if (!canRedo) return false;
    _isRestoringHistory = true;
    final next = _redoStack.removeLast();
    _undoStack.add(next);
    text = next;
    selection = TextSelection.collapsed(offset: next.length);
    _isRestoringHistory = false;
    return true;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final baseStyle = style ?? TextStyle(color: themePreset.text);
    final source = text;
    if (source.isEmpty) {
      return TextSpan(style: baseStyle, text: source);
    }

    final spans = <TextSpan>[];
    var cursor = 0;

    for (final match in _tokenRegex.allMatches(source)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: source.substring(cursor, match.start)));
      }
      final token = match.group(0)!;
      if (match.group(1) != null) {
        spans.add(
          TextSpan(
            text: token,
            style: TextStyle(
              color: themePreset.comment,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      } else if (match.group(2) != null) {
        spans.add(
          TextSpan(
            text: token,
            style: TextStyle(color: themePreset.string),
          ),
        );
      } else if (match.group(3) != null) {
        spans.add(
          TextSpan(
            text: token,
            style: TextStyle(color: themePreset.number),
          ),
        );
      } else if (match.group(4) != null) {
        spans.add(
          TextSpan(
            text: token,
            style: TextStyle(
              color: themePreset.tag,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      } else if (match.group(5) != null) {
        if (_keywords.contains(token)) {
          spans.add(
            TextSpan(
              text: token,
              style: TextStyle(
                color: themePreset.keyword,
                fontWeight: FontWeight.w700,
              ),
            ),
          );
        } else {
          spans.add(TextSpan(text: token));
        }
      } else {
        spans.add(TextSpan(text: token));
      }
      cursor = match.end;
    }

    if (cursor < source.length) {
      spans.add(TextSpan(text: source.substring(cursor)));
    }
    return TextSpan(style: baseStyle, children: spans);
  }
}
