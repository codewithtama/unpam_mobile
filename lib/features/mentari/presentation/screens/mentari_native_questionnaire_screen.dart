import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/mentari_interactive_models.dart';
import '../../domain/models/mentari_module_model.dart';
import '../providers/mentari_provider.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
class MentariNativeQuestionnaireScreen extends StatefulWidget {
  final MentariModuleModel module;
  final String courseTitle;
  final String sectionTitle;
  final String? courseCode;
  final String? kodeSection;
  final bool autoStartAiSolve;

  const MentariNativeQuestionnaireScreen({
    super.key,
    required this.module,
    required this.courseTitle,
    required this.sectionTitle,
    this.courseCode,
    this.kodeSection,
    this.autoStartAiSolve = false,
  });

  @override
  State<MentariNativeQuestionnaireScreen> createState() =>
      _MentariNativeQuestionnaireScreenState();
}

class _MentariNativeQuestionnaireScreenState
    extends State<MentariNativeQuestionnaireScreen> {
  final TextEditingController _feedbackController = TextEditingController();
  List<MentariQuestionnaireItemModel> _items = [];
  bool _isLoading = true;
  bool _loadFailed = false;
  bool _isSubmitting = false;
  bool _isCompleted = false;

  @override
  void initState() {
    super.initState();
    _loadQuestionnaire();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<ChatProvider>().reportActivity(
              activity: 'Kuesioner',
              course: widget.courseTitle,
              section: widget.sectionTitle,
            );
      } on ProviderNotFoundException {
        // Ignored in isolated widget tests without ChatProvider.
      }
    });
  }

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  Future<void> _loadQuestionnaire() async {
    setState(() {
      _isLoading = true;
      _loadFailed = false;
    });
    try {
      final provider = context.read<MentariProvider>();
      final bundle = await provider.service.loadQuestionnaire(
        widget.module,
        sectionTitle: widget.sectionTitle,
        courseTitle: widget.courseTitle,
        courseCode: widget.courseCode,
        kodeSection: widget.kodeSection,
      );
      if (!mounted) return;
      setState(() {
        _items = bundle.items;
        _isCompleted =
            bundle.isCompleted || provider.isModuleCompleted(widget.module);
        if (_feedbackController.text.isEmpty) {
          _feedbackController.text = bundle.feedbackNote.isNotEmpty
              ? bundle.feedbackNote
              : 'Materi ${widget.sectionTitle} pada mata kuliah ${widget.courseTitle} sangat jelas, terstruktur, dan membantu pemahaman konsep perkuliahan.';
        }
        _isLoading = false;
      });

      if (widget.autoStartAiSolve && !_isCompleted && mounted) {
        await _autoFillAndSubmitWithAi();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadFailed = true;
      });
      ThePamsToast.error(context, 'Gagal memuat kuesioner: $e');
    }
  }

  void _selectAllValue(String value) {
    setState(() {
      _items = _items.map((e) => e.copyWith(selectedValue: value)).toList();
    });
  }

  Future<void> _autoFillAndSubmitWithAi() async {
    if (_isSubmitting) return;
    _selectAllValue('1');
    if (_feedbackController.text.trim().isEmpty) {
      _feedbackController.text =
          'Materi ${widget.sectionTitle} pada ${widget.courseTitle} tersampaikan dengan sangat baik dan mudah dipahami.';
    }
    await _submitQuestionnaire(autoCloseOnSuccess: true);
  }

  Future<void> _submitQuestionnaire({bool autoCloseOnSuccess = false}) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final provider = context.read<MentariProvider>();
      final answers = <String, String>{
        for (final item in _items) item.id: item.selectedValue,
      };

      await provider.service.submitQuestionnaire(
        widget.module,
        courseCode: widget.courseCode,
        kodeSection: widget.kodeSection,
        sectionTitle: widget.sectionTitle,
        answers: answers,
        feedbackNote: _feedbackController.text.trim(),
      );
      provider.markModuleCompleted(widget.module.id);

      if (!mounted) return;
      setState(() {
        _isCompleted = true;
        _isSubmitting = false;
      });

      ThePamsToast.success(context, 'Kuesioner ${widget.sectionTitle} berhasil dikirim! Status E-Learning pertemuan diperbarui.', assetPath: ThePamsLottieAssets.submit);

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ThePamsToast.error(context, 'Gagal mengirim kuesioner: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return LiquidGlassScaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.module.name,
              style:
                  const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
            ),
            Text(
              '${widget.sectionTitle} • ${widget.courseTitle}',
              style: const TextStyle(fontSize: 11, color: Color(0xFFDCE4FC)),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.aiThinking))
          : _loadFailed
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Kuesioner gagal dimuat.',
                    style: TextStyle(color: colors.textPrimary),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _loadQuestionnaire,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Coba lagi'),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                // Top Native AI Auto-Fill Banner
                Container(
                  color: colors.surface,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: colors.successMuted,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.fact_check_rounded,
                              color: AppTheme.successGreen,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Kuesioner Pemahaman & Presensi E-Learning',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                Text(
                                  _isCompleted
                                      ? 'Status: Sudah Terkirim & Selesai'
                                      : 'Wajib diisi untuk mengaktifkan badge E-Learning - Selesai',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: _isCompleted
                                        ? AppTheme.successGreen
                                        : colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: colors.border),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      ..._items.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final item = entry.value;
                        final isYes = item.selectedValue == '1';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${idx + 1}. ${item.statement}',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: colors.textPrimary,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () {
                                        setState(() {
                                          _items[idx] = item.copyWith(
                                            selectedValue: '1',
                                          );
                                        });
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                          horizontal: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isYes
                                              ? colors.successMuted
                                              : colors.surfaceAlt,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: isYes
                                                ? AppTheme.successGreen
                                                : colors.border,
                                            width: isYes ? 1.5 : 1,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              isYes
                                                  ? Icons.check_circle_rounded
                                                  : Icons
                                                      .radio_button_unchecked,
                                              size: 17,
                                              color: isYes
                                                  ? AppTheme.successGreen
                                                  : colors.textMuted,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              'Ya / Sangat Paham',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: isYes
                                                    ? AppTheme.successGreen
                                                    : colors.textPrimary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () {
                                        setState(() {
                                          _items[idx] = item.copyWith(
                                            selectedValue: '0',
                                          );
                                        });
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                          horizontal: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: !isYes
                                              ? colors.warningMuted
                                              : colors.surfaceAlt,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: !isYes
                                                ? AppTheme.accentGold
                                                : colors.border,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              !isYes
                                                  ? Icons.check_circle_rounded
                                                  : Icons
                                                      .radio_button_unchecked,
                                              size: 17,
                                              color: !isYes
                                                  ? AppTheme.accentGold
                                                  : colors.textMuted,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              'Perlu Pendalaman',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: colors.textPrimary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
                      Container(
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Catatan Refleksi Pertemuan (Opsional)',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _feedbackController,
                              maxLines: 3,
                              style: TextStyle(
                                fontSize: 13,
                                color: colors.textPrimary,
                              ),
                              decoration: const InputDecoration(
                                hintText:
                                    'Tuliskan kesan atau rangkuman singkat pemahaman materi...',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    border: Border(top: BorderSide(color: colors.border)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.appColors.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _isSubmitting ? null : _submitQuestionnaire,
                        icon: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send_rounded, size: 18),
                        label: Text(
                          _isSubmitting
                              ? 'Mengirim kuesioner...'
                              : _isCompleted
                              ? 'Perbarui Kuesioner Pertemuan'
                              : 'Submit Kuesioner Sekarang',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
