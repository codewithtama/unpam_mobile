import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';
import '../../../ai_assistant/presentation/providers/ai_provider.dart';
import '../../../mentari/data/code_screenshot_renderer.dart';
import '../../data/code_runner_service.dart';
import '../../data/code_snippet_repository.dart';
import '../../domain/models/code_playground_model.dart';
import '../widgets/code_syntax_controller.dart';
import '../widgets/html_live_preview_card.dart';

part 'code_playground_sheets.dart';
part 'code_playground_ai_sheets.dart';

/// Code Playground Ultra — Mobile IDE Pro 15 Bahasa, 4 Tema Editor,
/// Find & Replace, Auto-Format, Import/Export File Asli, Zen Fullscreen Mode,
/// HTML Live Preview, SQL Table Grid, Run History, Carbon PNG, & AI Code Suite.
class CodePlaygroundScreen extends StatefulWidget {
  final String? initialLanguageId;
  final String? initialCode;

  const CodePlaygroundScreen({
    super.key,
    this.initialLanguageId,
    this.initialCode,
  });

  @override
  State<CodePlaygroundScreen> createState() => _CodePlaygroundScreenState();
}

class _CodePlaygroundScreenState extends State<CodePlaygroundScreen> {
  void _updateState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  static const String _prefPrefix = 'thepams_playground_code_';
  static const String _prefLastLangKey = 'thepams_playground_last_lang';
  static const String _prefThemeKey = 'thepams_playground_editor_theme';

  final CodeRunnerService _runner = CodeRunnerService();
  late final CodeSyntaxTextController _codeController;
  final TextEditingController _stdinController = TextEditingController();
  final TextEditingController _findController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  final FocusNode _codeFocusNode = FocusNode();
  final ScrollController _outputVerticalCtrl = ScrollController();
  final ScrollController _outputHorizontalCtrl = ScrollController();

  late CodeSnippetRepository _snippetRepo;
  PlaygroundLanguage _language = PlaygroundLanguage.presets.first;
  EditorThemePreset _editorTheme = EditorThemePreset.githubDark;
  String? _activeSnippetId;
  String? _activeSnippetTitle;
  double _fontSize = 13.0;

  CodeExecutionResult? _result;
  final List<CodeRunHistoryEntry> _runHistory = [];
  String? _runError;
  int _htmlRunRevision = 0;
  bool _hasRunHtml = false;
  bool _showSqlTable = true;
  bool _showFindReplace = false;
  bool _isZenFullscreen = false;
  bool _isRunning = false;
  bool _isRenderingCarbon = false;
  bool _isAskingAi = false;
  bool _showStdin = false;

  static const List<({String label, String insert, int cursorBack})> _symbols =
      [
    (label: 'Tab', insert: '    ', cursorBack: 0),
    (label: '{}', insert: '{}', cursorBack: 1),
    (label: '()', insert: '()', cursorBack: 1),
    (label: '[]', insert: '[]', cursorBack: 1),
    (label: ';', insert: ';', cursorBack: 0),
    (label: '""', insert: '""', cursorBack: 1),
    (label: '=', insert: ' = ', cursorBack: 0),
    (label: '<<', insert: ' << ', cursorBack: 0),
    (label: '->', insert: '->', cursorBack: 0),
    (label: '</>', insert: '<></>', cursorBack: 4),
  ];

  @override
  void initState() {
    super.initState();
    final prefs = context.read<StorageService>().rawPreferences;
    _snippetRepo = CodeSnippetRepository(prefs);
    _editorTheme = EditorThemePreset.byId(prefs.getString(_prefThemeKey));

    final savedLangId = widget.initialLanguageId ??
        prefs.getString(_prefLastLangKey) ??
        'python';
    _language = PlaygroundLanguage.byId(savedLangId);

    final String initialText;
    if (widget.initialCode != null && widget.initialCode!.trim().isNotEmpty) {
      initialText = widget.initialCode!;
    } else {
      final savedCode = prefs.getString('$_prefPrefix${_language.id}');
      initialText = (savedCode != null && savedCode.trim().isNotEmpty)
          ? savedCode
          : _language.starterCode;
    }

    _codeController = CodeSyntaxTextController(
      text: initialText,
      languageId: _language.id,
      themePreset: _editorTheme,
    );
  }

  @override
  void dispose() {
    _codeController.dispose();
    _stdinController.dispose();
    _findController.dispose();
    _replaceController.dispose();
    _codeFocusNode.dispose();
    _outputVerticalCtrl.dispose();
    _outputHorizontalCtrl.dispose();
    super.dispose();
  }

  void _saveCurrentDraft() {
    final prefs = context.read<StorageService>().rawPreferences;
    unawaited(prefs.setString(_prefLastLangKey, _language.id));
    unawaited(
      prefs.setString('$_prefPrefix${_language.id}', _codeController.text),
    );
  }

  void _cycleEditorTheme() {
    final idx =
        EditorThemePreset.all.indexWhere((t) => t.id == _editorTheme.id);
    final next =
        EditorThemePreset.all[(idx + 1) % EditorThemePreset.all.length];
    final prefs = context.read<StorageService>().rawPreferences;
    setState(() {
      _editorTheme = next;
      _codeController.themePreset = next;
    });
    unawaited(prefs.setString(_prefThemeKey, next.id));
    ThePamsToast.info(context, 'Tema editor: ${next.name}');
  }

  void _selectLanguage(PlaygroundLanguage next, {String? overrideCode}) {
    if (next.id == _language.id && overrideCode == null) return;
    _saveCurrentDraft();
    final prefs = context.read<StorageService>().rawPreferences;
    final savedForNext = prefs.getString('$_prefPrefix${next.id}');
    final nextCode = overrideCode ??
        ((savedForNext != null && savedForNext.trim().isNotEmpty)
            ? savedForNext
            : next.starterCode);
    setState(() {
      _language = next;
      _activeSnippetId = null;
      _activeSnippetTitle = null;
      _result = null;
      _runError = null;
      _hasRunHtml = false;
      _codeController.languageId = next.id;
      _codeController.resetHistory(nextCode);
    });
    unawaited(prefs.setString(_prefLastLangKey, next.id));
    if (overrideCode != null) {
      unawaited(prefs.setString('$_prefPrefix${next.id}', overrideCode));
    }
  }

  void _formatCode() {
    final formatted = CodeFormatterUtils.autoIndent(
      _codeController.text,
      languageId: _language.id,
    );
    if (formatted == _codeController.text) {
      ThePamsToast.info(context, 'Kode sudah rapi');
      return;
    }
    setState(() {
      _codeController.recordSnapshot(_codeController.text);
      _codeController.text = formatted;
      _codeController.recordSnapshot(formatted);
    });
    _saveCurrentDraft();
    ThePamsToast.success(context, 'Indentasi kode dirapikan');
  }

  void _resetTemplate() {
    setState(() {
      _activeSnippetId = null;
      _activeSnippetTitle = null;
      _codeController.resetHistory(_language.starterCode);
      _result = null;
      _runError = null;
      _hasRunHtml = false;
    });
    _saveCurrentDraft();
    ThePamsToast.info(context, 'Template ${_language.label} dipulihkan');
  }

  void _insertSymbol(String text, int cursorBack) {
    final value = _codeController.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final updated = value.text.replaceRange(start, end, text);
    final newOffset =
        (start + text.length - cursorBack).clamp(0, updated.length);
    _codeController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: newOffset),
    );
    _codeController.recordSnapshot(updated);
    _codeFocusNode.requestFocus();
    _saveCurrentDraft();
    setState(() {});
  }

  void _replaceMatches({required bool all}) {
    final query = _findController.text;
    if (query.isEmpty) return;
    final src = _codeController.text;
    if (!src.contains(query)) {
      ThePamsToast.info(context, 'Teks "$query" tidak ditemukan');
      return;
    }
    final replacement = _replaceController.text;
    final updated = all
        ? src.replaceAll(query, replacement)
        : src.replaceFirst(query, replacement);
    setState(() {
      _codeController.recordSnapshot(src);
      _codeController.text = updated;
      _codeController.recordSnapshot(updated);
    });
    _saveCurrentDraft();
    ThePamsToast.success(
      context,
      all ? 'Semua kecocokan diganti' : '1 kecocokan diganti',
    );
  }

  Future<void> _importCodeFile() async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.any);
      if (files.isEmpty) return;
      final fileInfo = files.first;
      final path = fileInfo.path;
      if (path == null) return;
      final content = await File(path).readAsString();
      if (!mounted) return;
      final detected = PlaygroundLanguage.fromFileName(fileInfo.name);
      final targetLang = detected ?? _language;
      setState(() {
        _language = targetLang;
        _activeSnippetId = null;
        _activeSnippetTitle = fileInfo.name;
        _result = null;
        _runError = null;
        _hasRunHtml = false;
        _codeController.languageId = targetLang.id;
        _codeController.resetHistory(content);
      });
      _saveCurrentDraft();
      ThePamsToast.success(
        context,
        'File ${fileInfo.name} dimuat (${targetLang.label})',
      );
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal membaca file kode: $e');
    }
  }

  Future<void> _exportSourceFile() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final name = (_activeSnippetTitle ?? _language.fileName)
          .replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
      final path = '${dir.path}/$name';
      await File(path).writeAsString(_codeController.text, flush: true);
      if (!mounted) return;
      ThePamsToast.success(
        context,
        'File $name tersimpan',
        assetPath: ThePamsLottieAssets.unduhPdf,
      );
      await OpenFilex.open(path);
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal mengekspor file: $e');
    }
  }

  Future<void> _runCode() async {
    if (_isRunning) return;
    FocusScope.of(context).unfocus();
    _saveCurrentDraft();

    if (_isZenFullscreen) {
      setState(() => _isZenFullscreen = false);
    }

    if (_language.isWebPreview) {
      setState(() {
        _hasRunHtml = true;
        _htmlRunRevision++;
        _runError = null;
      });
      ThePamsToast.success(context, 'Pratinjau Web diperbarui');
      return;
    }

    setState(() {
      _isRunning = true;
      _runError = null;
    });

    try {
      final source = _codeController.text;
      final res = await _runner.execute(
        language: _language,
        sourceCode: source,
        stdin: _showStdin ? _stdinController.text : '',
      );
      if (!mounted) return;
      setState(() {
        _result = res;
        _runHistory.insert(
          0,
          CodeRunHistoryEntry(
            languageId: _language.id,
            code: source,
            result: res,
            executedAt: DateTime.now(),
          ),
        );
        if (_runHistory.length > 10) {
          _runHistory.removeLast();
        }
      });
      if (res.isSuccess) {
        ThePamsToast.success(context, 'Kode berhasil dijalankan');
      } else {
        ThePamsToast.error(
          context,
          'Ada error pada kode (${res.statusDescription})',
        );
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      setState(() => _runError = msg);
      ThePamsToast.error(context, msg);
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }



  Widget _buildEditorCard({required bool fullscreen}) {
    final t = _editorTheme;
    final lineCount = '\n'.allMatches(_codeController.text).length + 1;
    final charCount = _codeController.text.length;
    final findQuery = _findController.text;
    final matchCount = findQuery.isEmpty
        ? 0
        : RegExp(RegExp.escape(findQuery))
            .allMatches(_codeController.text)
            .length;

    return Container(
      decoration: BoxDecoration(
        color: t.background,
        borderRadius: BorderRadius.circular(fullscreen ? 0 : 18),
        border: fullscreen ? null : Border.all(color: t.border),
        boxShadow: fullscreen
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Editor Header Toolbar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            color: t.chromeBackground,
            child: Row(
              children: [
                const _WindowDot(Color(0xFFFF5F56)),
                const SizedBox(width: 5),
                const _WindowDot(Color(0xFFFFBD2E)),
                const SizedBox(width: 5),
                const _WindowDot(Color(0xFF27C93F)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _activeSnippetTitle ?? _language.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: t.gutterText,
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                _EditorToolButton(
                  icon: Icons.undo_rounded,
                  enabled: _codeController.canUndo,
                  activeColor: t.text,
                  mutedColor: t.gutterText,
                  onTap: () {
                    if (_codeController.undo()) {
                      _saveCurrentDraft();
                      setState(() {});
                    }
                  },
                ),
                _EditorToolButton(
                  icon: Icons.redo_rounded,
                  enabled: _codeController.canRedo,
                  activeColor: t.text,
                  mutedColor: t.gutterText,
                  onTap: () {
                    if (_codeController.redo()) {
                      _saveCurrentDraft();
                      setState(() {});
                    }
                  },
                ),
                _EditorToolButton(
                  icon: Icons.search_rounded,
                  enabled: true,
                  activeColor:
                      _showFindReplace ? AppTheme.primaryLight : t.text,
                  mutedColor: t.gutterText,
                  onTap: () =>
                      setState(() => _showFindReplace = !_showFindReplace),
                ),
                _EditorToolButton(
                  icon: Icons.format_indent_increase_rounded,
                  enabled: true,
                  activeColor: t.text,
                  mutedColor: t.gutterText,
                  onTap: _formatCode,
                ),
                _EditorToolButton(
                  icon: Icons.palette_outlined,
                  enabled: true,
                  activeColor: t.text,
                  mutedColor: t.gutterText,
                  onTap: _cycleEditorTheme,
                ),
                _EditorToolButton(
                  icon: Icons.text_decrease_rounded,
                  enabled: _fontSize > 11,
                  activeColor: t.text,
                  mutedColor: t.gutterText,
                  onTap: () =>
                      setState(() => _fontSize = (_fontSize - 1).clamp(11, 18)),
                ),
                _EditorToolButton(
                  icon: Icons.text_increase_rounded,
                  enabled: _fontSize < 18,
                  activeColor: t.text,
                  mutedColor: t.gutterText,
                  onTap: () =>
                      setState(() => _fontSize = (_fontSize + 1).clamp(11, 18)),
                ),
                _EditorToolButton(
                  icon: fullscreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                  enabled: true,
                  activeColor: t.text,
                  mutedColor: t.gutterText,
                  onTap: () =>
                      setState(() => _isZenFullscreen = !_isZenFullscreen),
                ),
              ],
            ),
          ),

          // Find & Replace Bar
          if (_showFindReplace)
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(
                color: t.chromeBackground,
                border: Border(top: BorderSide(color: t.border)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _findController,
                          onChanged: (_) => setState(() {}),
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: t.text,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Cari teks...',
                            hintStyle: TextStyle(color: t.gutterText),
                            isDense: true,
                            filled: true,
                            fillColor: t.symbolBg,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(color: t.border),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$matchCount cocok',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: t.gutterText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _replaceController,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: t.text,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Ganti dengan...',
                            hintStyle: TextStyle(color: t.gutterText),
                            isDense: true,
                            filled: true,
                            fillColor: t.symbolBg,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(color: t.border),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                        ),
                        onPressed: () => _replaceMatches(all: false),
                        child:
                            const Text('Ganti', style: TextStyle(fontSize: 12)),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                        ),
                        onPressed: () => _replaceMatches(all: true),
                        child:
                            const Text('Semua', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ),
            ),

          // Editor Code Area + Line Numbers
          if (fullscreen)
            Expanded(
              child: _buildCodeAreaScroll(t, lineCount, fullscreen: true),
            )
          else
            _buildCodeAreaScroll(t, lineCount, fullscreen: false),

          // Quick Symbol Strip
          Container(
            height: 40,
            color: t.chromeBackground,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _symbols.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, idx) {
                final sym = _symbols[idx];
                return Center(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _insertSymbol(sym.insert, sym.cursorBack),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: t.symbolBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: t.border),
                      ),
                      child: Text(
                        sym.label,
                        style: TextStyle(
                          color: t.text,
                          fontFamily: 'monospace',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // VS Code-Style Status Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: t.chromeBackground,
              border: Border(top: BorderSide(color: t.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '$lineCount baris • $charCount kar • ${_language.label} • ${t.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      color: t.gutterText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () {
                    Clipboard.setData(
                      ClipboardData(text: _codeController.text),
                    );
                    ThePamsToast.success(context, 'Kode disalin');
                  },
                  child: Text(
                    'Salin',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: t.keyword,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCodeAreaScroll(
    EditorThemePreset t,
    int lineCount, {
    required bool fullscreen,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(
                lineCount.clamp(fullscreen ? 22 : 8, 400),
                (i) => Text(
                  '${i + 1}',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: _fontSize,
                    height: 1.5,
                    color: t.gutterText,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: TextField(
              controller: _codeController,
              focusNode: _codeFocusNode,
              onChanged: (val) {
                _codeController.recordSnapshot(val);
                _saveCurrentDraft();
                setState(() {});
              },
              minLines: fullscreen ? 22 : 8,
              maxLines: fullscreen ? null : 15,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.multiline,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: _fontSize,
                height: 1.5,
                color: t.text,
              ),
              cursorColor: AppTheme.primaryLight,
              decoration: InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                hintText: '// Tulis atau tempel kode di sini...',
                hintStyle: TextStyle(
                  color: t.gutterText,
                  fontFamily: 'monospace',
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final width = MediaQuery.sizeOf(context).width;
    final hPad = AppBreakpoints.horizontalPaddingFor(width);

    if (_isZenFullscreen) {
      return Scaffold(
        backgroundColor: _editorTheme.background,
        body: SafeArea(
          child: Stack(
            children: [
              _buildEditorCard(fullscreen: true),
              Positioned(
                right: 14,
                bottom: 52,
                child: FloatingActionButton.extended(
                  onPressed: _isRunning ? null : _runCode,
                  backgroundColor: colors.accent,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label:
                      Text(_language.isWebPreview ? 'Pratinjau' : 'Jalankan'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        LiquidGlassScaffold(
          body: Column(
            children: [
              CampusCurvedHeader(
                title: 'Code Playground',
                subtitle: _activeSnippetTitle != null
                    ? 'File: $_activeSnippetTitle'
                    : '15 bahasa, HTML Preview, Carbon PNG & AI',
                showBackButton: true,
                actions: [
                  IconButton(
                    tooltip: 'Riwayat Eksekusi',
                    onPressed: _openRunHistorySheet,
                    icon: const Icon(
                      Icons.history_rounded,
                      color: Colors.white,
                      size: 21,
                    ),
                  ),
                  IconButton(
                    tooltip: 'File, Import/Export & Template',
                    onPressed: _openFilesAndTemplatesSheet,
                    icon: const Icon(
                      Icons.folder_outlined,
                      color: Colors.white,
                      size: 21,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Pulihkan Template',
                    onPressed: _resetTemplate,
                    icon: const Icon(
                      Icons.restart_alt_rounded,
                      color: Colors.white,
                      size: 21,
                    ),
                  ),
                ],
              ),
              Expanded(
                child: AdaptiveContentFrame(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 28),
                    children: [
                      // 1. Pemilih 15 Bahasa (1-ketuk)
                      SizedBox(
                        height: 38,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: PlaygroundLanguage.presets.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (_, idx) {
                            final lang = PlaygroundLanguage.presets[idx];
                            final selected = lang.id == _language.id;
                            return ChoiceChip(
                              label: Text(
                                lang.label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: selected
                                      ? Colors.white
                                      : colors.textPrimary,
                                ),
                              ),
                              selected: selected,
                              selectedColor: colors.accent,
                              backgroundColor: colors.surface,
                              side: BorderSide(
                                color: selected ? colors.accent : colors.border,
                              ),
                              showCheckmark: false,
                              onSelected: (_) => _selectLanguage(lang),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 2. Editor Pro
                      _buildEditorCard(fullscreen: false),
                      const SizedBox(height: 10),

                      // 3. Toggle Input stdin (Khusus non-HTML)
                      if (!_language.isWebPreview) ...[
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setState(() => _showStdin = !_showStdin),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Icon(
                                  _showStdin
                                      ? Icons.expand_less_rounded
                                      : Icons.expand_more_rounded,
                                  size: 18,
                                  color: colors.textMuted,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Tambah Input Program (stdin) — opsional',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_showStdin) ...[
                          const SizedBox(height: 6),
                          TextField(
                            controller: _stdinController,
                            minLines: 2,
                            maxLines: 4,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12.5,
                              color: colors.textPrimary,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Masukkan input baris per baris...',
                              isDense: true,
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 12),

                      // 4. Tiga Tombol Aksi Utama
                      Row(
                        children: [
                          Expanded(
                            flex: 5,
                            child: ElevatedButton.icon(
                              onPressed: _isRunning ? null : _runCode,
                              icon: _isRunning
                                  ? const ThePamsMiniLoader(size: 18)
                                  : Icon(
                                      _language.isWebPreview
                                          ? Icons.web_rounded
                                          : Icons.play_arrow_rounded,
                                      size: 20,
                                    ),
                              label: Text(
                                _isRunning
                                    ? 'Menjalankan...'
                                    : _language.isWebPreview
                                        ? 'Pratinjau'
                                        : 'Jalankan',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 4,
                            child: OutlinedButton.icon(
                              onPressed: _isRenderingCarbon
                                  ? null
                                  : _openCarbonPreview,
                              icon: _isRenderingCarbon
                                  ? const ThePamsMiniLoader(size: 16)
                                  : const Icon(
                                      Icons.photo_camera_outlined,
                                      size: 17,
                                    ),
                              label: const Text('Carbon'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 46,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                              ),
                              onPressed:
                                  _isAskingAi ? null : _openAiActionsSheet,
                              child: _isAskingAi
                                  ? const ThePamsMiniLoader(size: 18)
                                  : Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 19,
                                      color: colors.accent,
                                    ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // 5. Panel Hasil
                      if (_language.isWebPreview)
                        _hasRunHtml
                            ? HtmlLivePreviewCard(
                                htmlCode: _codeController.text,
                                runRevision: _htmlRunRevision,
                              )
                            : LiquidGlassSurface(
                                borderRadius: 16,
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  'Tekan tombol Pratinjau untuk merender HTML/CSS/JS secara langsung (offline) lengkap dengan JS Console.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: colors.textMuted,
                                  ),
                                ),
                              )
                      else
                        _buildOutputCard(colors),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_isAskingAi)
          const Positioned.fill(
            child: ThePamsAiThinkingOverlay(
              title: 'AI sedang memproses kode...',
              subtitle: 'Menyiapkan solusi & blok kode siap terapkan',
            ),
          ),
      ],
    );
  }

  Widget _buildOutputCard(AppColorTokens colors) {
    final res = _result;
    final hasErr = _runError != null || (res?.hasError == true);
    final sqlTable = (!hasErr && _language.id == 'sql' && res != null)
        ? SqlTableParser.tryParse(res.stdout)
        : null;

    final statusColor = _isRunning
        ? colors.accent
        : hasErr
            ? AppTheme.dangerRed
            : res != null
                ? AppTheme.successGreen
                : colors.textMuted;

    final statusText = _isRunning
        ? 'Menjalankan kode...'
        : _runError != null
            ? 'Gagal'
            : res != null
                ? (res.isSuccess ? 'Sukses' : res.statusDescription)
                : 'Siap dijalankan';

    return LiquidGlassSurface(
      borderRadius: 16,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Output Terminal',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
              const Spacer(),
              if (sqlTable != null) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _showSqlTable = !_showSqlTable),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: colors.accentMuted,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _showSqlTable ? 'Teks' : 'Tabel',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: colors.accent,
                      ),
                    ),
                  ),
                ),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  res != null && res.formattedMetrics.isNotEmpty
                      ? '$statusText • ${res.formattedMetrics}'
                      : statusText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 88, maxHeight: 280),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: _isRunning
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: ThePamsMiniLoader(
                        size: 32,
                        assetPath: ThePamsLottieAssets.runRex,
                      ),
                    ),
                  )
                : (sqlTable != null && _showSqlTable)
                    ? Scrollbar(
                        controller: _outputVerticalCtrl,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: _outputVerticalCtrl,
                          child: SingleChildScrollView(
                            controller: _outputHorizontalCtrl,
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              headingRowHeight: 34,
                              dataRowMinHeight: 32,
                              dataRowMaxHeight: 40,
                              columnSpacing: 18,
                              horizontalMargin: 8,
                              columns: sqlTable.columns
                                  .map(
                                    (c) => DataColumn(
                                      label: Text(
                                        c,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: colors.accent,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                              rows: sqlTable.rows
                                  .map(
                                    (r) => DataRow(
                                      cells: r
                                          .map(
                                            (cell) => DataCell(
                                              SelectableText(
                                                cell,
                                                style: TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 12,
                                                  color: colors.textPrimary,
                                                ),
                                              ),
                                            ),
                                          )
                                          .toList(),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                        ),
                      )
                    : Scrollbar(
                        controller: _outputVerticalCtrl,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: _outputVerticalCtrl,
                          physics: const ClampingScrollPhysics(),
                          child: SingleChildScrollView(
                            controller: _outputHorizontalCtrl,
                            scrollDirection: Axis.horizontal,
                            child: SelectionArea(
                              child: Text(
                                _runError ??
                                    (res == null
                                        ? 'Tekan tombol Jalankan untuk melihat hasil eksekusi kode.'
                                        : res.combinedOutput.isEmpty
                                            ? '(Program selesai tanpa output)'
                                            : res.combinedOutput),
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12.5,
                                  height: 1.45,
                                  color: hasErr
                                      ? AppTheme.dangerRed
                                      : colors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
          ),
          if (hasErr && !_isRunning) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed:
                    _isAskingAi ? null : () => _runAiRequest(mode: 'fix'),
                icon: Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: colors.accent,
                ),
                label: const Text('Perbaiki Error dengan AI'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WindowDot extends StatelessWidget {
  final Color color;

  const _WindowDot(this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _EditorToolButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final Color activeColor;
  final Color mutedColor;
  final VoidCallback onTap;

  const _EditorToolButton({
    required this.icon,
    required this.enabled,
    required this.activeColor,
    required this.mutedColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.all(4.5),
        child: Icon(
          icon,
          size: 16,
          color: enabled ? activeColor : mutedColor.withValues(alpha: 0.45),
        ),
      ),
    );
  }
}
