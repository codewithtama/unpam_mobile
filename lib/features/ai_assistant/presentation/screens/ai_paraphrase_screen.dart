import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:unpam_mobile/core/widgets/campus_curved_header.dart';
import 'package:unpam_mobile/core/widgets/liquid_glass.dart';
import 'package:unpam_mobile/core/widgets/pastel_card_tone.dart';
import 'package:unpam_mobile/core/widgets/responsive_layout.dart';
import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_message_model.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/paraphrase_model.dart';
import 'package:unpam_mobile/features/ai_assistant/presentation/providers/ai_provider.dart';
import 'package:unpam_mobile/theme/app_theme.dart';
import '../widgets/ai_model_config_sheet.dart';
import 'ai_assistant_screen.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
class AiParaphraseScreen extends StatefulWidget {
  final String? initialText;
  final String? courseName;

  const AiParaphraseScreen({
    super.key,
    this.initialText,
    this.courseName,
  });

  @override
  State<AiParaphraseScreen> createState() => _AiParaphraseScreenState();
}

class _AiParaphraseScreenState extends State<AiParaphraseScreen> {
  late final TextEditingController _inputController;
  final ScrollController _scrollController = ScrollController();
  ParaphraseMode _selectedMode = ParaphraseMode.academic;
  bool _includeCitation = false;
  bool _isLoading = false;
  String? _errorMessage;
  ParaphraseResult? _result;
  bool _showComparison = false;

  @override
  void initState() {
    super.initState();
    _inputController = TextEditingController(text: widget.initialText ?? '');
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _openModelConfig() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surface,
      builder: (_) => const AiModelConfigSheet(),
    );
  }

  void _scrollToResult() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.trim().isNotEmpty) {
      setState(() {
        _inputController.text = data.text!.trim();
      });
      if (mounted) {
        ThePamsToast.success(context, 'Teks berhasil ditempel dari clipboard.');
      }
    } else {
      if (mounted) {
        ThePamsToast.error(context, 'Clipboard kosong.');
      }
    }
  }

  void _insertSampleText() {
    setState(() {
      _inputController.text =
          'Kecerdasan buatan atau artificial intelligence merupakan salah satu teknologi yang berkembang sangat cepat di masa sekarang. Banyak mahasiswa dan akademisi memanfaatkan AI untuk mencari informasi materi perkuliahan secara instan dan efisien. Namun demikian, ketergantungan yang berlebihan tanpa adanya verifikasi kritis dapat memicu penurunan kemampuan berpikir analitis.';
    });
  }

  Future<void> _runParaphrase() async {
    final text = _inputController.text.trim();
    if (text.isEmpty) {
      ThePamsToast.info(context, 'Masukkan teks atau paragraf yang ingin diparafrase.');
      return;
    }

    final words = ParaphraseResult.countWords(text);
    if (words < 4) {
      ThePamsToast.info(context, 'Teks terlalu pendek. Minimal 4 kata untuk hasil optimal.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final aiProvider = context.read<AiProvider>();
      final res = await aiProvider.paraphraseText(
        text: text,
        mode: _selectedMode,
        includeCitationAdvice: _includeCitation,
        courseName: widget.courseName,
      );

      if (mounted) {
        setState(() {
          _result = res;
          _isLoading = false;
        });
        _scrollToResult();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
          _isLoading = false;
        });
        _scrollToResult();
      }
    }
  }

  void _copyResultToClipboard(String content) {
    Clipboard.setData(ClipboardData(text: content));
    ThePamsToast.success(context, 'Hasil parafrase berhasil disalin ke papan klip!');
  }

  void _sendToAiChat(String content) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AiAssistantScreen(
          initialPrompt:
              'Tolong kaji dan berikan masukan mendalam untuk draf tulisan berikut:\n\n$content',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final activeAiName = context.watch<AiProvider>().activeModel.shortName;
    final inputWords = ParaphraseResult.countWords(_inputController.text);
    final inputChars = _inputController.text.length;

    return LiquidGlassScaffold(
      body: Column(
        children: [
          CampusCurvedHeader(
            title: 'Parafrase Akademik',
            subtitle: 'Rapikan & ubah kalimat tugas secara ilmiah',
            showBackButton: true,
            actions: [
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: _openModelConfig,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.headerChipBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: colors.headerTextMuted,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        activeAiName,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Panduan Penggunaan',
                icon: const Icon(
                  Icons.help_outline_rounded,
                  color: Colors.white,
                ),
                onPressed: () => _showGuideDialog(context),
              ),
            ],
          ),
          Expanded(
            child: AdaptiveContentFrame(
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeaderBanner(colors),
                    const SizedBox(height: 16),
                    _buildModeSelector(colors),
                    const SizedBox(height: 16),
                    _buildInputCard(inputWords, inputChars, colors),
                    const SizedBox(height: 12),
                    _buildOptionsRow(colors),
                    const SizedBox(height: 16),
                    _buildSubmitButton(colors),
                    const SizedBox(height: 16),
                    if (_isLoading)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: ThePamsLottieLoader(
                          assetPath: ThePamsLottieAssets.aiThinking,
                          message: 'AI sedang menyusun parafrase akademis...',
                          size: 112,
                        ),
                      ),
                    if (_errorMessage != null) _buildErrorCard(colors),
                    if (_result != null) _buildResultCard(colors),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderBanner(AppColorTokens colors) {
    final tone = PastelCardTone.of(context, 2);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: colors.accent,
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.auto_fix_high_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Parafrase & Anti-Plagiarisme',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Ubah susunan kalimat tugas & esai agar bernalar ilmiah, mengalir alami, dan lolos uji orisinalitas Turnitin.',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.textMuted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeSelector(AppColorTokens colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pilih Gaya Parafrase',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ParaphraseMode.values.map((mode) {
            final isSelected = _selectedMode == mode;
            return ChoiceChip(
              showCheckmark: false,
              avatar: Icon(
                _getModeIcon(mode),
                size: 16,
                color: isSelected ? Colors.white : colors.accent,
              ),
              label: Text(mode.title),
              selected: isSelected,
              selectedColor: colors.accent,
              backgroundColor: colors.surface,
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : colors.textPrimary,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 12.5,
              ),
              side: BorderSide(
                color: isSelected ? colors.accent : colors.border,
              ),
              onSelected: (selected) {
                if (selected) {
                  setState(() => _selectedMode = mode);
                }
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: colors.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 16, color: colors.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _selectedMode.description,
                  style: TextStyle(fontSize: 11.5, color: colors.textMuted),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  IconData _getModeIcon(ParaphraseMode mode) {
    switch (mode) {
      case ParaphraseMode.academic:
        return Icons.school_rounded;
      case ParaphraseMode.humanizer:
        return Icons.fingerprint_rounded;
      case ParaphraseMode.concise:
        return Icons.compress_rounded;
      case ParaphraseMode.expansive:
        return Icons.auto_stories_rounded;
    }
  }

  Widget _buildInputCard(
    int inputWords,
    int inputChars,
    AppColorTokens colors,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Teks / Paragraf Asli',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: colors.accent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: const Size(48, 36),
                    ),
                    onPressed: _pasteFromClipboard,
                    icon: const Icon(Icons.content_paste_rounded, size: 14),
                    label: const Text(
                      'Tempel',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: const Size(48, 36),
                    ),
                    onPressed: () {
                      setState(() {
                        _inputController.clear();
                        _result = null;
                        _errorMessage = null;
                      });
                    },
                    icon: const Icon(
                      Icons.clear_rounded,
                      size: 14,
                      color: AppTheme.dangerRed,
                    ),
                    label: const Text(
                      'Hapus',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.dangerRed,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _inputController,
            minLines: 4,
            maxLines: 10,
            onChanged: (_) => setState(() {}),
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: colors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText:
                  'Ketik atau tempel draf tugas, rangkuman materi, atau isi forum diskusi di sini...',
              hintStyle: TextStyle(fontSize: 13, color: colors.textMuted),
              contentPadding: const EdgeInsets.all(10),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
            ),
          ),
          Divider(height: 14, color: colors.border),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$inputWords kata  •  $inputChars karakter',
                style: TextStyle(fontSize: 11, color: colors.textMuted),
              ),
              InkWell(
                onTap: _insertSampleText,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    'Gunakan Contoh',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: colors.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOptionsRow(AppColorTokens colors) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
      ),
      child: SwitchListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        title: Text(
          'Sertakan Rekomendasi Format Sitasi APA',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
        subtitle: Text(
          'Tambahkan contoh referensi rujukan standar penulisan ilmiah.',
          style: TextStyle(fontSize: 11, color: colors.textMuted),
        ),
        value: _includeCitation,
        activeThumbColor: colors.accent,
        onChanged: (val) => setState(() => _includeCitation = val),
      ),
    );
  }

  Widget _buildSubmitButton(AppColorTokens colors) {
    return SizedBox(
      height: 50,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: colors.accent,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        onPressed: _isLoading ? null : _runParaphrase,
        icon: _isLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: ThePamsMiniLoader(size: 18, assetPath: ThePamsLottieAssets.aiThinking),
              )
            : const Icon(
                Icons.auto_awesome_rounded,
                size: 18,
                color: Colors.white,
              ),
        label: Text(
          _isLoading ? 'Sedang Memproses Parafrase...' : 'Mulai Parafrase Cerdas',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _buildErrorCard(AppColorTokens colors) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.dangerMuted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Color.lerp(colors.surface, AppTheme.dangerRed, 0.35)!,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppTheme.dangerRed,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Gagal Melakukan Parafrase',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.dangerRed,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _errorMessage ?? 'Terjadi kesalahan sistem.',
                  style: TextStyle(fontSize: 12, color: colors.textPrimary),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: colors.accent,
                      ),
                      onPressed: _runParaphrase,
                      child: const Text(
                        'Coba Lagi',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: colors.textPrimary,
                      ),
                      onPressed: _openModelConfig,
                      child: const Text(
                        'Atur / Tes AI',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultCard(AppColorTokens colors) {
    final res = _result!;
    final diff = res.resultWordCount - res.originalWordCount;
    final diffLabel = diff == 0
        ? 'Sama panjang'
        : diff > 0
            ? '+$diff kata'
            : '$diff kata';

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: PastelCardTone.of(context, 1).background,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(17)),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      color: colors.accent,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Hasil Parafrase',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.accent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        res.mode.title,
                        style: const TextStyle(
                          fontSize: 10,
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (res.providerLabel != null ||
                        res.responseDurationMs != null) ...[
                      const SizedBox(width: 6),
                      Builder(
                        builder: (context) {
                          final dur = AiMessage.formatResponseSeconds(
                            res.responseDurationMs,
                          );
                          final meta = [
                            if (res.providerLabel != null &&
                                res.providerLabel!.trim().isNotEmpty)
                              res.providerLabel!.trim(),
                            if (dur != null) dur,
                          ].join(' • ');
                          if (meta.isEmpty) return const SizedBox.shrink();
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.accentMuted,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: Color.lerp(
                                  colors.accentMuted,
                                  colors.accent,
                                  0.25,
                                )!,
                              ),
                            ),
                            child: Text(
                              meta,
                              style: TextStyle(
                                fontSize: 10,
                                color: colors.accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.border),
                  ),
                  child: Text(
                    '${res.originalWordCount} ➔ ${res.resultWordCount} kata ($diffLabel)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              res.paraphrasedText,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.6,
                color: colors.textPrimary,
                letterSpacing: 0.15,
              ),
            ),
          ),
          if (res.citationAdvice != null && res.citationAdvice!.isNotEmpty) ...[
            Divider(height: 1, color: colors.border),
            Container(
              padding: const EdgeInsets.all(14),
              color: colors.surfaceAlt,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.bookmark_added_rounded,
                        size: 16,
                        color: colors.accent,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Rekomendasi Format Sitasi (APA 7th Edition):',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    res.citationAdvice!,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      fontStyle: FontStyle.italic,
                      color: colors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_showComparison) ...[
            Divider(height: 1, color: colors.border),
            Container(
              padding: const EdgeInsets.all(14),
              color: colors.surfaceAlt,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Perbandingan Teks Asli:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    res.originalText,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
          Divider(height: 1, color: colors.border),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.textPrimary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    side: BorderSide(color: colors.border),
                  ),
                  onPressed: () {
                    setState(() => _showComparison = !_showComparison);
                  },
                  icon: Icon(
                    _showComparison
                        ? Icons.visibility_off_rounded
                        : Icons.compare_arrows_rounded,
                    size: 16,
                  ),
                  label: Text(
                    _showComparison ? 'Tutup Perbandingan' : 'Bandingkan Asli',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.textPrimary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    side: BorderSide(color: colors.border),
                  ),
                  onPressed: () => _sendToAiChat(res.paraphrasedText),
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                  label: const Text(
                    'Bahas di Chat',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onPressed: () => _copyResultToClipboard(res.paraphrasedText),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text(
                    'Salin Hasil',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showGuideDialog(BuildContext context) {
    final colors = context.appColors;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Icon(Icons.menu_book_rounded, color: colors.accent),
            const SizedBox(width: 8),
            const Expanded(child: Text('Panduan Parafrase')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Etika & Manfaat Parafrase Akademik:',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '1. Parafrase bertujuan menyampaikan kembali gagasan penulis lain menggunakan kalimat Anda sendiri tanpa mengubah makna aslinya.\n'
                '2. Hindari hanya mengganti satu atau dua kata (synonym replacement). AI ini merombak struktur kalimat secara konseptual.\n'
                '3. Tetap cantumkan sumber rujukan atau nama penulis asli pada daftar pustaka tugas Anda agar sesuai kaidah integritas akademik.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }
}
