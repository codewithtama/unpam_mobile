import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/ai_model_config.dart';
import '../providers/ai_provider.dart';

import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
/// Bottom sheet pemilihan mesin AI & konfigurasi API Key yang lega, multi-baris,
/// mendukung tombol Tempel 1-ketuk, tema Light/Dark, dan tidak pernah tertutup keyboard.
class AiModelConfigSheet extends StatefulWidget {
  final AiModelOption? initialEditingOption;

  const AiModelConfigSheet({
    super.key,
    this.initialEditingOption,
  });

  static Future<void> show(
    BuildContext context, {
    AiModelOption? initialEditingOption,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.appColors.surface,
      builder: (_) => AiModelConfigSheet(
        initialEditingOption: initialEditingOption,
      ),
    );
  }

  /// Menghitung jumlah baris kunci API non-kosong pada teks input.
  static int countValidKeys(String raw) {
    return raw
        .split(RegExp(r'[\r\n,]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .length;
  }

  @override
  State<AiModelConfigSheet> createState() => _AiModelConfigSheetState();
}

class _AiModelConfigSheetState extends State<AiModelConfigSheet> {
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _keyFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  AiModelOption? _editingOption;
  String _providerQuery = '';
  bool _obscure = false;
  bool _isSaving = false;
  String? _statusMessage;
  bool? _isSuccess;

  @override
  void initState() {
    super.initState();
    _editingOption = widget.initialEditingOption;
    if (_editingOption != null) {
      final aiProv = context.read<AiProvider>();
      _keyController.text =
          aiProv.getApiKeyForProvider(_editingOption!.provider);
    }
    _keyFocusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (!_keyFocusNode.hasFocus) return;
    Future.delayed(const Duration(milliseconds: 220), () {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _keyFocusNode.removeListener(_onFocusChanged);
    _keyController.dispose();
    _searchController.dispose();
    _keyFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _openKeyEditor(AiModelOption option, AiProvider aiProv) {
    _keyController.text = aiProv.getApiKeyForProvider(option.provider);
    setState(() {
      _editingOption = option;
      _obscure = false;
      _statusMessage = null;
      _isSuccess = null;
    });
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final clip = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (clip.isEmpty) {
      setState(() {
        _statusMessage = 'Clipboard kosong. Salin API Key terlebih dahulu.';
        _isSuccess = false;
      });
      return;
    }

    final existing = _keyController.text.trim();
    final updated = existing.isEmpty ? clip : '$existing\n$clip';
    setState(() {
      _keyController.text = updated;
      _keyController.selection = TextSelection.fromPosition(
        TextPosition(offset: _keyController.text.length),
      );
      _statusMessage = null;
      _isSuccess = null;
    });
  }

  Future<void> _handleSave(
    AiModelOption option,
    AiProvider aiProv, {
    bool activate = true,
  }) async {
    FocusScope.of(context).unfocus();
    final text = _keyController.text.trim();
    setState(() {
      _isSaving = true;
      _statusMessage = 'Menguji & memverifikasi kunci ${option.shortName}...';
      _isSuccess = null;
    });

    final res = await aiProv.validateAndSaveProviderApiKeyDetailed(
      option,
      text,
    );

    if (!mounted) return;
    setState(() {
      _isSaving = false;
      _statusMessage = res.message;
      _isSuccess = res.ok;
    });

    if (res.ok && text.isNotEmpty) {
      if (activate) {
        await aiProv.setActiveModel(option.id);
      }
      await Future.delayed(const Duration(milliseconds: 550));
      if (mounted) {
        setState(() => _editingOption = null);
      }
    }
  }

  Future<void> _handleTestChat(AiModelOption option, AiProvider aiProv) async {
    FocusScope.of(context).unfocus();
    final text = _keyController.text.trim();
    setState(() {
      _isSaving = true;
      _statusMessage = 'Mengirim tes chat ke ${option.shortName}...';
      _isSuccess = null;
    });

    final res = await aiProv.testProviderKeyDetailed(option, text);
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      _statusMessage = res.message;
      _isSuccess = res.ok;
    });
  }

  Future<void> _handleDelete(AiModelOption option, AiProvider aiProv) async {
    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);
    await aiProv.removeProviderApiKey(option.provider);
    _keyController.clear();
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      _editingOption = null;
      _statusMessage = null;
      _isSuccess = null;
    });
  }

  IconData _iconForProvider(AiProviderType provider) {
    switch (provider) {
      case AiProviderType.gemini:
        return Icons.auto_awesome;
      case AiProviderType.groq:
        return Icons.flash_on_rounded;
      case AiProviderType.deepseek:
        return Icons.psychology_rounded;
      case AiProviderType.claude:
        return Icons.forum_rounded;
      case AiProviderType.qwen:
        return Icons.language_rounded;
      case AiProviderType.openai:
        return Icons.bolt_rounded;
      case AiProviderType.openrouter:
        return Icons.hub_rounded;
      case AiProviderType.bazaarlink:
        return Icons.link_rounded;
      case AiProviderType.kimi:
        return Icons.nights_stay_rounded;
      case AiProviderType.freeCloud:
        return Icons.cloud_done_rounded;
      case AiProviderType.cloudflare:
        return Icons.cloud_queue_rounded;
      case AiProviderType.nvidiaNim:
        return Icons.memory_rounded;
      default:
        return Icons.auto_awesome_mosaic_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final aiProv = context.watch<AiProvider>();
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom;
    final maxAllowedHeight =
        (media.size.height - bottomInset - media.padding.top - 12)
            .clamp(240.0, media.size.height * 0.90);

    final activeOption = _editingOption ?? aiProv.activeModel;
    final isEditing = _editingOption != null;
    final hasKey = aiProv.hasKeyForModel(activeOption);

    return AnimatedPadding(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: AdaptiveContentFrame(
        maxWidth: 640,
        child: Container(
          constraints: BoxConstraints(maxHeight: maxAllowedHeight),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(color: colors.border),
              left: BorderSide(color: colors.border),
              right: BorderSide(color: colors.border),
            ),
          ),
          child: SafeArea(
            top: false,
            bottom: bottomInset == 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag Handle
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),

                // Sticky Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 10),
                  child: Row(
                    children: [
                      if (isEditing)
                        IconButton(
                          tooltip: 'Kembali ke daftar AI',
                          onPressed: () {
                            FocusScope.of(context).unfocus();
                            setState(() {
                              _editingOption = null;
                              _statusMessage = null;
                              _isSuccess = null;
                            });
                          },
                          icon: Icon(
                            Icons.arrow_back_rounded,
                            color: colors.textPrimary,
                          ),
                        )
                      else
                        Container(
                          width: 38,
                          height: 38,
                          margin: const EdgeInsets.only(right: 12),
                          decoration: BoxDecoration(
                            color: colors.accentMuted,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.psychology_alt_rounded,
                            color: colors.accent,
                            size: 21,
                          ),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isEditing
                                  ? 'Kunci API ${activeOption.shortName}'
                                  : 'Pilih Model & Mesin AI',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              isEditing
                                  ? 'Tempel 1 atau beberapa kunci (1 kunci per baris)'
                                  : 'Pasang 1 atau banyak AI sekaligus (Gemini, Groq, OpenRouter, dll.)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup',
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(
                          Icons.close_rounded,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: colors.border),

                // Scrollable Body
                Flexible(
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    child: isEditing
                        ? _buildKeyEditorBody(
                            context,
                            option: activeOption,
                            hasKey: hasKey,
                          )
                        : _buildModelListBody(context, aiProv),
                  ),
                ),

                // Sticky Bottom Action Bar saat mode edit API Key (selalu menempel di atas keyboard)
                if (isEditing) ...[
                  Divider(height: 1, color: colors.border),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Row(
                      children: [
                        if (hasKey) ...[
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.dangerRed,
                              side: BorderSide(
                                color: Color.lerp(
                                  colors.surface,
                                  AppTheme.dangerRed,
                                  0.4,
                                )!,
                              ),
                              minimumSize: const Size(0, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _isSaving
                                ? null
                                : () => _handleDelete(activeOption, aiProv),
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                            ),
                            label: const Text(
                              'Hapus',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.accent,
                            side: BorderSide(
                              color: Color.lerp(
                                colors.surface,
                                colors.accent,
                                0.4,
                              )!,
                            ),
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _isSaving
                              ? null
                              : () => _handleTestChat(activeOption, aiProv),
                          icon: const Icon(Icons.play_arrow_rounded, size: 18),
                          label: const Text(
                            'Tes',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (activeOption.id != aiProv.activeModel.id) ...[
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: colors.textPrimary,
                              side: BorderSide(color: colors.border),
                              minimumSize: const Size(0, 48),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _isSaving
                                ? null
                                : () => _handleSave(
                                      activeOption,
                                      aiProv,
                                      activate: false,
                                    ),
                            child: const Text(
                              'Simpan',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colors.accent,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              minimumSize: const Size(0, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _isSaving
                                ? null
                                : () => _handleSave(activeOption, aiProv),
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.aiThinking),
                                  )
                                : const Icon(Icons.check_rounded, size: 18),
                            label: Text(
                              _isSaving
                                  ? 'Memverifikasi...'
                                  : 'Simpan & Aktifkan',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeyEditorBody(
    BuildContext context, {
    required AiModelOption option,
    required bool hasKey,
  }) {
    final colors = context.appColors;
    final keyCount = AiModelConfigSheet.countValidKeys(_keyController.text);
    final hasText = _keyController.text.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Status & Docs Link ringkas
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: hasKey ? colors.successMuted : colors.accentMuted,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasKey
                  ? Color.lerp(colors.surface, AppTheme.successGreen, 0.30)!
                  : Color.lerp(colors.surface, colors.accent, 0.22)!,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    hasKey
                        ? Icons.check_circle_rounded
                        : Icons.info_outline_rounded,
                    size: 18,
                    color: hasKey ? AppTheme.successGreen : colors.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      hasKey
                          ? 'Kunci API ${option.shortName} aktif dan tersimpan aman di perangkat.'
                          : 'Masukkan API Key resmi ${option.shortName}. Anda dapat menempel banyak kunci sekaligus (1 per baris) untuk rotasi kuota otomatis.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
              if (option.apiKeyDocsUrl.isNotEmpty) ...[
                const SizedBox(height: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () async {
                    final uri = Uri.parse(option.apiKeyDocsUrl);
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.open_in_new_rounded,
                          size: 14,
                          color: colors.accent,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            'Buka ${option.shortName} Console untuk ambil API Key',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.accent,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Toolbar di atas kotak input (Badge counter + Tempel + Bersihkan + Eye)
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: keyCount > 0 ? colors.successMuted : colors.surfaceAlt,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  keyCount == 0
                      ? 'Belum ada kunci'
                      : (keyCount == 1
                          ? '1 kunci siap'
                          : '$keyCount kunci • rotasi aktif'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: keyCount > 0
                        ? AppTheme.successGreen
                        : colors.textMuted,
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: colors.accent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _isSaving ? null : _pasteFromClipboard,
                    icon: const Icon(Icons.content_paste_rounded, size: 16),
                    label: const Text(
                      'Tempel',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (hasText)
                    IconButton(
                      tooltip: 'Bersihkan Input',
                      visualDensity: VisualDensity.compact,
                      onPressed: _isSaving
                          ? null
                          : () {
                              _keyController.clear();
                              setState(() {
                                _statusMessage = null;
                                _isSuccess = null;
                              });
                            },
                      icon: const Icon(
                        Icons.clear_rounded,
                        size: 19,
                        color: AppTheme.dangerRed,
                      ),
                    ),
                  IconButton(
                    tooltip: _obscure ? 'Tampilkan Kunci' : 'Sembunyikan Kunci',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 19,
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Kotak Input API Key Besar & Lega (Anti-Sempit)
        TextField(
          key: const Key('ai_api_key_textfield'),
          controller: _keyController,
          focusNode: _keyFocusNode,
          obscureText: _obscure,
          minLines: _obscure ? 1 : 4,
          maxLines: _obscure ? 1 : 7,
          keyboardType:
              _obscure ? TextInputType.visiblePassword : TextInputType.multiline,
          textInputAction:
              _obscure ? TextInputAction.done : TextInputAction.newline,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => setState(() {}),
          style: TextStyle(
            fontSize: 13.5,
            fontFamily: 'monospace',
            height: 1.5,
            color: colors.textPrimary,
          ),
          decoration: InputDecoration(
            hintText: _obscure
                ? 'Tempel kunci API ${option.shortName} di sini...'
                : 'Contoh:\nAIzaSy...\nAIzaSy... (opsional baris ke-2 untuk cadangan kuota)',
            hintStyle: TextStyle(
              fontSize: 12.5,
              fontFamily: 'monospace',
              color: colors.textMuted,
              height: 1.45,
            ),
            filled: true,
            fillColor: colors.surfaceAlt,
            contentPadding: const EdgeInsets.all(16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: colors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: colors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: colors.accent, width: 1.8),
            ),
          ),
        ),

        if (_statusMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _isSuccess == true
                  ? colors.successMuted
                  : (_isSuccess == false
                      ? colors.dangerMuted
                      : colors.accentMuted),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                if (_isSaving)
                  const SizedBox(
                    width: 15,
                    height: 15,
                    child: ThePamsMiniLoader(size: 15, assetPath: ThePamsLottieAssets.aiThinking),
                  )
                else
                  Icon(
                    _isSuccess == true
                        ? Icons.check_circle_rounded
                        : Icons.error_outline_rounded,
                    size: 17,
                    color: _isSuccess == true
                        ? AppTheme.successGreen
                        : AppTheme.dangerRed,
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _statusMessage!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _isSuccess == true
                          ? AppTheme.successGreen
                          : (_isSuccess == false
                              ? AppTheme.dangerRed
                              : colors.textPrimary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildModelListBody(BuildContext context, AiProvider aiProv) {
    final colors = context.appColors;
    final installed = aiProv.availableModels
        .where(
          (m) =>
              m.provider != AiProviderType.freeCloud &&
              aiProv.hasKeyForModel(m),
        )
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: installed.isNotEmpty
                ? colors.successMuted
                : colors.accentMuted,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: installed.isNotEmpty
                  ? Color.lerp(colors.surface, AppTheme.successGreen, 0.30)!
                  : Color.lerp(colors.surface, colors.accent, 0.22)!,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                installed.isNotEmpty
                    ? Icons.check_circle_rounded
                    : Icons.layers_rounded,
                size: 18,
                color: installed.isNotEmpty
                    ? AppTheme.successGreen
                    : colors.accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  installed.isNotEmpty
                      ? '${installed.length} AI Terpasang (${installed.map((e) => e.shortName).join(", ")}). Anda bisa menambah AI lain lagi — jika satu penuh, aplikasi otomatis berpindah ke AI lain.'
                      : 'Anda bisa memasang lebih dari 1 AI sekaligus (Gemini, Groq, OpenRouter, dll.). Ketuk tombol Pasang di sebelah kanan.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (installed.length >= 2)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: aiProv.roundRobinAllEnabled
                  ? Color.lerp(colors.surface, colors.accentMuted, 0.45)!
                  : colors.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: aiProv.roundRobinAllEnabled
                    ? Color.lerp(colors.surface, colors.accent, 0.45)!
                    : colors.border,
              ),
            ),
            child: SwitchListTile.adaptive(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              value: aiProv.roundRobinAllEnabled,
              onChanged: (v) => aiProv.setRoundRobinAllEnabled(v),
              title: Text(
                'Putar Semua AI Terpasang (Bergiliran)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              subtitle: Text(
                aiProv.roundRobinAllEnabled
                    ? '${installed.length} AI terpasang dipakai bergiliran tiap permintaan agar kuota merata (tidak hanya Groq/Gemini).'
                    : 'Mati: prioritaskan ${aiProv.activeModel.shortName} sebagai AI utama.',
                style: TextStyle(fontSize: 11, color: colors.textMuted),
              ),
            ),
          ),
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: colors.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.border),
          ),
          child: SwitchListTile.adaptive(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            value: aiProv.autoFailoverEnabled,
            onChanged: (v) => aiProv.setAutoFailoverEnabled(v),
            title: Text(
              'Pindah Otomatis jika AI Penuh/Error',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            subtitle: Text(
              aiProv.autoFailoverEnabled
                  ? 'Aktif: jika AI utama gagal, otomatis pindah ke AI lain.'
                  : 'Mati: tetap pakai AI terpilih & tampilkan error asli API key.',
              style: TextStyle(fontSize: 11, color: colors.textMuted),
            ),
          ),
        ),
        if (installed.length >= 2)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: aiProv.roundRobinAllEnabled
                  ? Color.lerp(colors.surface, colors.accentMuted, 0.45)!
                  : colors.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: aiProv.roundRobinAllEnabled
                    ? Color.lerp(colors.surface, colors.accent, 0.45)!
                    : colors.border,
              ),
            ),
            child: SwitchListTile.adaptive(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              value: aiProv.roundRobinAllEnabled,
              onChanged: (v) => aiProv.setRoundRobinAllEnabled(v),
              title: Text(
                'Putar Semua AI Terpasang (Bergiliran)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              subtitle: Text(
                aiProv.roundRobinAllEnabled
                    ? '${installed.length} AI terpasang dipakai bergiliran tiap permintaan agar kuota merata (tidak hanya Groq/Gemini).'
                    : 'Mati: prioritaskan ${aiProv.activeModel.shortName} sebagai AI utama.',
                style: TextStyle(fontSize: 11, color: colors.textMuted),
              ),
            ),
          ),
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          child: TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _providerQuery = v.trim().toLowerCase()),
            style: TextStyle(fontSize: 13, color: colors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Cari provider AI (Gemini, NVIDIA, Kimi, Mistral...)',
              hintStyle: TextStyle(fontSize: 12.5, color: colors.textMuted),
              prefixIcon: Icon(Icons.search_rounded, size: 18, color: colors.textMuted),
              suffixIcon: _providerQuery.isNotEmpty
                  ? IconButton(
                      icon: Icon(Icons.close_rounded, size: 16, color: colors.textMuted),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _providerQuery = '');
                      },
                    )
                  : null,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              filled: true,
              fillColor: colors.surfaceAlt,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: colors.border),
              ),
            ),
          ),
        ),
        ...aiProv.availableModels.where((opt) {
          if (_providerQuery.isEmpty) return true;
          return opt.name.toLowerCase().contains(_providerQuery) ||
              opt.shortName.toLowerCase().contains(_providerQuery) ||
              opt.description.toLowerCase().contains(_providerQuery);
        }).map((opt) {
          final isSelected = opt.id == aiProv.activeModel.id;
          final hasKey = aiProv.hasKeyForModel(opt);
          final isCustomProvider = opt.provider != AiProviderType.freeCloud;
          final tone = PastelCardTone.of(context, opt.id.hashCode.abs());

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: isSelected
                  ? Color.lerp(colors.surface, colors.accentMuted, 0.55)!
                  : tone.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected
                    ? colors.accent
                    : (isCustomProvider && hasKey
                        ? Color.lerp(
                            colors.surface,
                            AppTheme.successGreen,
                            0.45,
                          )!
                        : colors.border),
                width: isSelected ? 1.6 : 1.0,
              ),
            ),
            child: ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              leading: CircleAvatar(
                radius: 19,
                backgroundColor:
                    isSelected ? colors.accent : colors.accentMuted,
                child: Icon(
                  _iconForProvider(opt.provider),
                  size: 18,
                  color: isSelected ? Colors.white : colors.accent,
                ),
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      opt.name,
                      style: TextStyle(
                        fontWeight:
                            isSelected ? FontWeight.w800 : FontWeight.w700,
                        fontSize: 13,
                        color: isSelected ? colors.accent : colors.textPrimary,
                      ),
                    ),
                  ),
                  if (isCustomProvider && hasKey)
                    Container(
                      margin: const EdgeInsets.only(left: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.successMuted,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Terpasang',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.successGreen,
                        ),
                      ),
                    ),
                ],
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  opt.description,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colors.textMuted,
                    height: 1.3,
                  ),
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isCustomProvider)
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () => _openKeyEditor(opt, aiProv),
                      child: Text(
                        hasKey ? 'Ubah' : 'Pasang',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: hasKey ? AppTheme.successGreen : colors.accent,
                        ),
                      ),
                    ),
                  Icon(
                    isSelected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 20,
                    color: isSelected ? colors.accent : colors.textMuted,
                  ),
                ],
              ),
              onTap: () async {
                if (isCustomProvider && !hasKey) {
                  _openKeyEditor(opt, aiProv);
                  return;
                }
                await aiProv.setActiveModel(opt.id);
                if (context.mounted) Navigator.pop(context);
              },
            ),
          );
        }),
      ],
    );
  }
}
