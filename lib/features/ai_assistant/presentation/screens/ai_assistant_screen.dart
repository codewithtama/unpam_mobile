import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:unpam_mobile/core/widgets/campus_curved_header.dart';
import 'package:unpam_mobile/core/widgets/liquid_glass.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_message_model.dart';
import 'package:unpam_mobile/features/ai_assistant/presentation/providers/ai_provider.dart';
import 'package:unpam_mobile/theme/app_theme.dart';
import '../widgets/ai_message_content_view.dart';
import '../widgets/ai_model_config_sheet.dart';
import 'ai_paraphrase_screen.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
class AiAssistantScreen extends StatefulWidget {
  final String? initialPrompt;
  final bool openModelSelectorOnStart;

  const AiAssistantScreen({
    super.key,
    this.initialPrompt,
    this.openModelSelectorOnStart = false,
  });

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiThinkingIndicator extends StatefulWidget {
  const _AiThinkingIndicator();

  @override
  State<_AiThinkingIndicator> createState() => _AiThinkingIndicatorState();
}

class _AiThinkingIndicatorState extends State<_AiThinkingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _dotScale(double t, double shift) {
    final wave = math.sin((t * math.pi * 2) + shift);
    return 0.75 + ((wave + 1) * 0.17);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: colors.accentMuted,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.psychology_alt_rounded,
                  color: colors.accent,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'The PAMs AI sedang merangkai jawaban terbaik...',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: _controller,
                builder: (_, __) {
                  final t = _controller.value;
                  return Row(
                    children: [
                      _buildDot(_dotScale(t, 0), colors.accent),
                      const SizedBox(width: 4),
                      _buildDot(_dotScale(t, math.pi / 1.9), colors.accent),
                      const SizedBox(width: 4),
                      _buildDot(_dotScale(t, math.pi / 0.95), colors.accent),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDot(double scale, Color color) {
    return Transform.scale(
      scale: scale,
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _imagePicker = ImagePicker();

  Uint8List? _selectedImageBytes;
  String? _selectedImageMime;

  @override
  void initState() {
    super.initState();
    if (widget.initialPrompt != null && widget.initialPrompt!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleSend(widget.initialPrompt);
      });
    } else if (widget.openModelSelectorOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showModelSelectorDialog(context);
      });
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _pickScreenshot() async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 80,
      );

      if (picked != null) {
        final bytes = await picked.readAsBytes();
        setState(() {
          _selectedImageBytes = bytes;
          _selectedImageMime = picked.mimeType ?? 'image/jpeg';
        });
      }
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal memilih screenshot: $e');
    }
  }

  void _handleSend([String? presetText]) {
    final text = presetText ?? _textController.text.trim();
    final hasImg =
        _selectedImageBytes != null && _selectedImageBytes!.isNotEmpty;
    if (text.isEmpty && !hasImg) return;

    final selectedCourse = context.read<AiProvider>().selectedCourseName;
    final courses = (selectedCourse != null && selectedCourse.isNotEmpty)
        ? [selectedCourse]
        : null;

    final imgBytes = _selectedImageBytes;
    final imgMime = _selectedImageMime;

    setState(() {
      _selectedImageBytes = null;
      _selectedImageMime = null;
    });

    context.read<AiProvider>().sendMessage(
          text,
          availableCourses: courses,
          imageBytes: imgBytes,
          mimeType: imgMime,
        );
    _textController.clear();
    _scrollToBottom();
  }

  void _showCourseSelectorSheet(BuildContext context, AiProvider aiProv) {
    final colors = context.appColors;
    const commonCourses = [
      'Pemrograman Mobile',
      'Basis Data',
      'Kecerdasan Buatan',
      'Rekayasa Perangkat Lunak',
      'Jaringan Komputer',
      'Struktur Data & Algoritma',
      'Pemrograman Web',
      'Sistem Operasi',
      'Etika Profesi & Keorganisasian',
    ];
    final activeFocus = aiProv.selectedCourseName;
    final allCourses = <String>{
      if (activeFocus != null && activeFocus.isNotEmpty) activeFocus,
      ...commonCourses,
    }.toList();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Row(
                  children: [
                    Text(
                      'Fokus Mata Kuliah',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      title: const Text('Semua Mata Kuliah (Umum)'),
                      trailing: activeFocus == null
                          ? Icon(Icons.check_rounded, color: colors.accent)
                          : null,
                      onTap: () {
                        aiProv.setSelectedCourse(null);
                        Navigator.pop(sheetCtx);
                      },
                    ),
                    ...allCourses.map(
                      (c) => ListTile(
                        title: Text(c),
                        trailing: activeFocus == c
                            ? Icon(Icons.check_rounded, color: colors.accent)
                            : null,
                        onTap: () {
                          aiProv.setSelectedCourse(c);
                          Navigator.pop(sheetCtx);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final aiProv = context.watch<AiProvider>();
    final activeFocus = aiProv.selectedCourseName;

    return LiquidGlassScaffold(
      body: Column(
        children: [
          CampusCurvedHeader(
            title: 'The PAMs AI',
            showBackButton: true,
            showThemeToggle: false,
            actions: [
              InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _showModelSelectorDialog(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.headerChipBg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: colors.headerTextMuted,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        aiProv.activeModel.shortName,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ],
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Menu AI',
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: Colors.white,
                  size: 22,
                ),
                onSelected: (value) {
                  switch (value) {
                    case 'model':
                      _showModelSelectorDialog(context);
                      break;
                    case 'course':
                      _showCourseSelectorSheet(context, aiProv);
                      break;
                    case 'paraphrase':
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AiParaphraseScreen(),
                        ),
                      );
                      break;
                    case 'split':
                      Navigator.pop(context, 'open_split_screen');
                      break;
                    case 'clear':
                      aiProv.clearChat();
                      ThePamsToast.info(
                        context,
                        'Riwayat percakapan dibersihkan.',
                      );
                      break;
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'model',
                    child: Text('Pilih / Tes Model AI'),
                  ),
                  PopupMenuItem(
                    value: 'course',
                    child: Text('Fokus Mata Kuliah'),
                  ),
                  PopupMenuItem(
                    value: 'paraphrase',
                    child: Text('Parafrase Akademik'),
                  ),
                  PopupMenuItem(
                    value: 'split',
                    child: Text('Tanya Sambil Buka Halaman'),
                  ),
                  PopupMenuItem(
                    value: 'clear',
                    child: Text('Bersihkan Chat'),
                  ),
                ],
              ),
            ],
          ),

          if (activeFocus != null && activeFocus.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(bottom: BorderSide(color: colors.border)),
              ),
              child: Row(
                children: [
                  Icon(Icons.school_outlined, size: 15, color: colors.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Fokus MK: $activeFocus',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  InkWell(
                    onTap: () => aiProv.setSelectedCourse(null),
                    child: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),

          // Messages List
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              itemCount: aiProv.messages.length,
              itemBuilder: (ctx, index) {
                final msg = aiProv.messages[index];
                return _buildMessageItem(ctx, msg, aiProv, colors);
              },
            ),
          ),

          // Loading Indicator
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: aiProv.isLoading
                ? const Padding(
                    key: ValueKey('ai_loading_indicator'),
                    padding: EdgeInsets.fromLTRB(16, 6, 16, 10),
                    child: _AiThinkingIndicator(),
                  )
                : const SizedBox.shrink(key: ValueKey('ai_loading_empty')),
          ),

          // Preview Thumbnail jika screenshot dipilih
          if (_selectedImageBytes != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: colors.surfaceAlt,
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      _selectedImageBytes!,
                      width: 50,
                      height: 50,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Screenshot Soal Terlampir',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          'Tekan kirim agar AI membaca teks dan menjawab soal pada gambar',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.cancel_rounded,
                      color: AppTheme.dangerRed,
                      size: 20,
                    ),
                    tooltip: 'Hapus Screenshot',
                    onPressed: () => setState(() {
                      _selectedImageBytes = null;
                      _selectedImageMime = null;
                    }),
                  ),
                ],
              ),
            ),

          // Bottom Input Bar
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Lampirkan Screenshot Soal',
                    icon: Icon(
                      Icons.add_photo_alternate_rounded,
                      color: colors.accent,
                      size: 24,
                    ),
                    onPressed: aiProv.isLoading ? null : _pickScreenshot,
                  ),
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _handleSend(),
                      style: TextStyle(color: colors.textPrimary, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: _selectedImageBytes != null
                            ? 'Tulis pertanyaan...'
                            : 'Tanyakan sesuatu...',
                        hintStyle: TextStyle(
                          color: colors.textMuted,
                          fontSize: 13.5,
                        ),
                        filled: true,
                        fillColor: colors.surfaceAlt,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11,
                        ),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(color: colors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(color: colors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(
                            color: colors.accent,
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 42,
                    height: 42,
                    child: Material(
                      color: colors.accent,
                      shape: const CircleBorder(),
                      child: IconButton(
                        icon: const Icon(
                          Icons.send_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                        onPressed:
                            aiProv.isLoading ? null : () => _handleSend(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageItem(
    BuildContext context,
    AiMessage msg,
    AiProvider aiProv,
    AppColorTokens colors,
  ) {
    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.8,
          ),
          decoration: BoxDecoration(
            color: colors.accent,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(4),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (msg.imageBytes != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    msg.imageBytes!,
                    width: 200,
                    height: 130,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 6),
              ],
              Text(
                msg.content,
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    final durationText = AiMessage.formatResponseSeconds(msg.responseDurationMs);
    final metaParts = <String>[
      if (msg.providerLabel != null && msg.providerLabel!.trim().isNotEmpty)
        msg.providerLabel!.trim(),
      if (durationText != null) durationText,
    ];
    final metaLabel = metaParts.join(' • ');

    // Assistant Message Bubble
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.88,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(4),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(16),
          ),
          border: Border.all(color: colors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: colors.accentMuted,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.auto_awesome_rounded,
                                size: 14,
                                color: colors.accent,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'The PAMs AI',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: colors.accent,
                              ),
                            ),
                          ],
                        ),
                        if (metaLabel.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.accentMuted,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Color.lerp(
                                  colors.accentMuted,
                                  colors.accent,
                                  0.22,
                                )!,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  (msg.responseDurationMs ?? 9999) < 1500
                                      ? Icons.bolt_rounded
                                      : Icons.schedule_rounded,
                                  size: 11,
                                  color: colors.accent,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  metaLabel,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: colors.accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (msg.id != 'welcome_msg')
                    IconButton(
                      icon: Icon(
                        Icons.copy_rounded,
                        size: 16,
                        color: colors.textMuted,
                      ),
                      tooltip: 'Salin Jawaban',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: msg.content));
                        ThePamsToast.success(
                          context,
                          'Teks berhasil disalin ke clipboard!',
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              AiMessageContentView(
                content: msg.content,
                baseTextStyle: TextStyle(
                  fontSize: 13.5,
                  color: colors.textPrimary,
                  height: 1.45,
                ),
                inlineCodeBackground: colors.accentMuted,
                inlineCodeColor: colors.accent,
              ),
              if (msg.quizItems != null && msg.quizItems!.isNotEmpty) ...[
                const SizedBox(height: 12),
                ...msg.quizItems!.asMap().entries.map((entry) {
                  return _buildQuizCard(
                    msg.id,
                    entry.key,
                    entry.value,
                    aiProv,
                    colors,
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuizCard(
    String messageId,
    int qIdx,
    QuizItem quiz,
    AiProvider aiProv,
    AppColorTokens colors,
  ) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.accent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Soal ${qIdx + 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            quiz.question,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          ...quiz.options.asMap().entries.map((optEntry) {
            final optIdx = optEntry.key;
            final optText = optEntry.value;
            final isSelected = quiz.userSelectedIndex == optIdx;
            final isAnswered = quiz.isAnswered;
            final isCorrect = optIdx == quiz.correctIndex;

            Color bgColor = colors.surface;
            Color borderColor = colors.border;
            Color textColor = colors.textPrimary;

            if (isAnswered) {
              if (isCorrect) {
                bgColor = colors.successMuted;
                borderColor = AppTheme.successGreen;
                textColor = AppTheme.successGreen;
              } else if (isSelected && !isCorrect) {
                bgColor = colors.dangerMuted;
                borderColor = AppTheme.dangerRed;
                textColor = AppTheme.dangerRed;
              }
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                onTap: isAnswered
                    ? null
                    : () {
                        aiProv.answerQuizOption(
                          messageId: messageId,
                          questionIndex: qIdx,
                          selectedIndex: optIdx,
                        );
                      },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderColor, width: 1.2),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isAnswered
                            ? (isCorrect
                                ? Icons.check_circle_rounded
                                : (isSelected
                                    ? Icons.cancel_rounded
                                    : Icons.radio_button_unchecked))
                            : Icons.radio_button_unchecked,
                        size: 16,
                        color: textColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          optText,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.normal,
                            color: textColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          if (quiz.isAnswered) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colors.accentMuted,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '💡 Pembahasan: ${quiz.explanation}',
                style: TextStyle(
                  fontSize: 11.5,
                  color: colors.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showModelSelectorDialog(BuildContext context) {
    AiModelConfigSheet.show(context);
  }
}
