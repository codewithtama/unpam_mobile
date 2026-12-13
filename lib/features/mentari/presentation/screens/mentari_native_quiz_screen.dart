import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../theme/app_theme.dart';
import '../../../ai_assistant/presentation/providers/ai_provider.dart';
import '../../../ai_assistant/presentation/widgets/ai_model_config_sheet.dart';
import '../../domain/models/mentari_interactive_models.dart';
import '../../domain/models/mentari_module_model.dart';
import '../providers/mentari_provider.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
class MentariNativeQuizScreen extends StatefulWidget {
  final MentariModuleModel module;
  final String courseTitle;
  final String sectionTitle;
  final bool autoStartAiSolve;

  const MentariNativeQuizScreen({
    super.key,
    required this.module,
    required this.courseTitle,
    required this.sectionTitle,
    this.autoStartAiSolve = false,
  });

  /// Mencocokkan jawaban AI ke soal secara ketat berdasarkan ID unik soal, lalu
  /// nomor soal asli (`question.number`), lalu posisi eksak `results[position]`.
  /// Menghindari bug off-by-one (`idx == position`) yang menggeser Soal #2..#N.
  static Map<String, dynamic>? matchSolutionForQuestion({
    required MentariQuizQuestionModel question,
    required int position,
    required List<Map<String, dynamic>> results,
  }) {
    if (results.isEmpty) return null;
    for (final r in results) {
      final rid = r['id']?.toString();
      if (rid != null && rid.isNotEmpty && rid == question.id) {
        return r;
      }
    }
    if (position >= 0 && position < results.length) {
      final positional = results[position];
      final posIdx = (positional['index'] as num?)?.toInt();
      if (posIdx == null || posIdx == question.number || posIdx == position + 1) {
        return positional;
      }
    }
    for (final r in results) {
      final idx = (r['index'] as num?)?.toInt();
      if (idx != null && idx == question.number) {
        return r;
      }
    }
    return position >= 0 && position < results.length ? results[position] : null;
  }

  @override
  State<MentariNativeQuizScreen> createState() =>
      _MentariNativeQuizScreenState();
}

class _MentariNativeQuizScreenState extends State<MentariNativeQuizScreen> {
  List<MentariQuizQuestionModel> _questions = [];
  int _currentIndex = 0;
  bool _isLoading = true;
  bool _isSolvingWithAi = false;
  bool _isSubmitting = false;
  bool _isSavingAnswer = false;
  bool _isAlreadyFinished = false;
  double? _existingGrade;
  String? _blockMessage;
  String? _lastSaveStatus;
  String? _lastSolvedAiName;
  Timer? _timer;
  int _remainingSeconds = 0;
  bool _warnedLowTime = false;

  @override
  void initState() {
    super.initState();
    _remainingSeconds =
        (widget.module.quizDurationMinutes * 60).clamp(0, 86400);
    _loadQuestions();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<ChatProvider>().reportActivity(
              activity: 'Kuis / Ujian',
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
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    if (_remainingSeconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_remainingSeconds > 0) {
        setState(() => _remainingSeconds--);
        if (_remainingSeconds == 15 && !_warnedLowTime) {
          _warnedLowTime = true;
          ThePamsToast.info(
            context,
            'Sisa waktu tinggal 15 detik! Segera tekan Selesai & Kirim agar jawaban tercatat.',
          );
        }
      } else {
        t.cancel();
        if (!_isAlreadyFinished &&
            !_isSubmitting &&
            _questions.any((q) => q.selectedOptionId != null)) {
          ThePamsToast.error(
            context,
            'Waktu kuis habis. Segera tekan Selesai & Kirim untuk mengamankan jawaban yang sudah terisi.',
          );
        }
      }
    });
  }

  Future<void> _loadQuestions() async {
    setState(() {
      _isLoading = true;
      _blockMessage = null;
      _isAlreadyFinished = false;
    });
    try {
      final provider = context.read<MentariProvider>();
      final bundle = await provider.service.loadQuizSession(widget.module);
      if (!mounted) return;

      setState(() {
        _questions = bundle.questions;
        _remainingSeconds = bundle.timeLeftSeconds.clamp(0, 86400);
        _isAlreadyFinished = bundle.isAlreadyFinished;
        _existingGrade = bundle.existingGrade;
        _blockMessage = bundle.blockMessage;
        _isLoading = false;
      });

      if (_questions.isNotEmpty) {
        _startTimer();
        if (widget.autoStartAiSolve && mounted) {
          await _autoSolveAndSubmitWithAi();
        }
      }
    } on CloudflareChallengeException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      final cleared = await CloudflareClearanceModal.show(
        context,
        targetUrl: e.targetUrl,
        portalTitle: 'Mentari LMS',
      );
      if (cleared == true && mounted) {
        context.read<MentariProvider>().service.webFetcher?.resetSession();
        await _loadQuestions();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _blockMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _selectOption(int questionIndex, String optionId) async {
    if (questionIndex < 0 || questionIndex >= _questions.length) return;
    final question = _questions[questionIndex];
    String? optionText;
    for (final opt in question.options) {
      if (opt.id == optionId) {
        optionText = opt.text;
        break;
      }
    }
    setState(() {
      _questions[questionIndex] = question.copyWith(selectedOptionId: optionId);
      _isSavingAnswer = true;
      _lastSaveStatus = 'Menyimpan ke Mentari...';
    });

    try {
      final saved =
          await context.read<MentariProvider>().service.saveSingleQuizAnswer(
                quizUserSoalId: question.id,
                optionId: optionId,
                questionText: question.questionText,
                optionText: optionText,
              );
      if (!mounted) return;
      setState(() {
        _isSavingAnswer = false;
        _lastSaveStatus = saved
            ? 'Tersimpan ke server Mentari'
            : 'Belum tersinkron (akan dikirim saat submit)';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSavingAnswer = false;
        _lastSaveStatus =
            'Gagal sinkron otomatis (akan dikirim ulang saat submit)';
      });
    }
  }

  Future<void> _copyCurrentQuestion() async {
    if (_questions.isEmpty) return;
    final q = _questions[_currentIndex];
    final buf = StringBuffer()
      ..writeln('${q.number}. ${q.questionText}')
      ..writeln();
    for (final opt in q.options) {
      buf.writeln('${opt.label}. ${opt.text}');
    }
    await Clipboard.setData(ClipboardData(text: buf.toString().trim()));
    if (!mounted) return;
    ThePamsToast.success(context, 'Soal & opsi jawaban berhasil disalin.');
  }

  Future<({int solvedCount, int failedCount, int saveFailedCount, String? firstError})>
      _solveWithAi({
    bool bypassCache = false,
  }) async {
    if (_questions.isEmpty || _isSolvingWithAi) {
      return (
        solvedCount: 0,
        failedCount: 0,
        saveFailedCount: 0,
        firstError: null,
      );
    }
    setState(() => _isSolvingWithAi = true);

    var solvedCount = 0;
    var failedCount = 0;
    var saveFailedCount = 0;
    String? firstError;

    try {
      final aiProv = context.read<AiProvider>();
      final mentariService = context.read<MentariProvider>().service;
      final payload = <Map<String, dynamic>>[];
      var hasUnloadedImage = false;
      for (final q in _questions) {
        Uint8List? qImgBytes;
        String? qMimeType;
        if (q.imageUrls.isNotEmpty) {
          final fetched = await mentariService.fetchImageBytesForAi(
            q.imageUrls.first,
          );
          if (fetched != null) {
            qImgBytes = fetched.bytes;
            qMimeType = fetched.mimeType;
          } else {
            hasUnloadedImage = true;
          }
        }
        payload.add({
          'id': q.id,
          'index': q.number,
          'question': q.questionText,
          'options': q.options.map((o) => o.text).toList(),
          if (qImgBytes != null) 'imageBytes': qImgBytes,
          if (qMimeType != null) 'mimeType': qMimeType,
        });
      }
      if (!mounted) {
        return (
          solvedCount: 0,
          failedCount: 0,
          saveFailedCount: 0,
          firstError: null,
        );
      }
      if (hasUnloadedImage) {
        firstError ??=
            'Ada gambar soal yang gagal diunduh untuk Vision AI; periksa ulang sebelum kirim.';
      }

      final results = await aiProv.solveQuizQuestions(
        questions: payload,
        courseName: widget.courseTitle,
        sectionTitle: widget.sectionTitle,
        bypassCache: bypassCache,
      );

      if (!mounted) {
        return (
          solvedCount: 0,
          failedCount: 0,
          saveFailedCount: 0,
          firstError: null,
        );
      }

      final toSave = <(String, String, String, String)>[];
      setState(() {
        for (var i = 0; i < _questions.length; i++) {
          final q = _questions[i];
          final match = MentariNativeQuizScreen.matchSolutionForQuestion(
            question: q,
            position: i,
            results: results,
          );
          if (match != null && q.options.isNotEmpty) {
            final isFallback = match['isFallback'] == true;
            final rawBestIndex = (match['bestOptionIndex'] as num?)?.toInt();
            final sourceLabel = (match['sourceLabel'] ?? '').toString().trim();
            final confidence = (match['confidence'] as num?)?.toInt();
            final reason = (match['reason'] ??
                    match['explanation'] ??
                    'Direkomendasikan berdasarkan analisis materi perkuliahan.')
                .toString();

            if (isFallback || rawBestIndex == null || rawBestIndex < 0) {
              failedCount++;
              firstError ??=
                  (match['errorDetail'] ?? reason).toString().trim();
              _questions[i] = q.copyWith(
                aiSourceLabel:
                    sourceLabel.isNotEmpty ? sourceLabel : 'AI belum merespons',
                aiConfidence: 0,
                aiExplanation: reason,
              );
              continue;
            }

            final clamped = rawBestIndex.clamp(0, q.options.length - 1);
            final recommendedOpt = q.options[clamped];
            final recommendedId = recommendedOpt.id;

            solvedCount++;
            if (sourceLabel.isNotEmpty) {
              _lastSolvedAiName = sourceLabel;
            }
            _questions[i] = q.copyWith(
              aiRecommendedOptionId: recommendedId,
              selectedOptionId: recommendedId,
              aiSourceLabel: sourceLabel.isNotEmpty ? sourceLabel : null,
              aiConfidence: confidence,
              aiExplanation: reason,
            );
            toSave.add((
              q.id,
              recommendedId,
              q.questionText,
              recommendedOpt.text,
            ));
          }
        }
      });

      for (var idx = 0; idx < toSave.length; idx++) {
        final item = toSave[idx];
        if (mounted) {
          setState(() {
            _isSavingAnswer = true;
            _lastSaveStatus =
                'Menyimpan jawaban AI (${idx + 1}/${toSave.length}) ke Mentari...';
          });
        }
        final saved = await mentariService.saveSingleQuizAnswer(
          quizUserSoalId: item.$1,
          optionId: item.$2,
          questionText: item.$3,
          optionText: item.$4,
        );
        if (!saved) saveFailedCount++;
      }

      if (!mounted) {
        return (
          solvedCount: solvedCount,
          failedCount: failedCount,
          saveFailedCount: saveFailedCount,
          firstError: firstError,
        );
      }
      setState(() {
        _isSavingAnswer = false;
        if (saveFailedCount > 0) {
          _lastSaveStatus =
              '$saveFailedCount jawaban gagal tersimpan ke Mentari — periksa koneksi sebelum kirim!';
        } else {
          _lastSaveStatus = failedCount == 0
              ? 'Seluruh $solvedCount jawaban AI berhasil disimpan ke Mentari.'
              : '$solvedCount soal terjawab, $failedCount soal belum terjawab oleh AI.';
        }
      });

      if (saveFailedCount > 0) {
        ThePamsToast.error(
          context,
          '$saveFailedCount jawaban gagal disinkronkan ke server Mentari. Tekan Kirim untuk mencoba sinkron ulang.',
        );
      } else if (failedCount > 0) {
        ThePamsToast.error(context, firstError ??
                  'Sebagian soal belum bisa dijawab AI. Periksa koneksi internet atau pengaturan kunci AI Anda.');
      } else {
        ThePamsToast.success(context, bypassCache
                  ? 'AI selesai menganalisis ulang seluruh soal dari awal.'
                  : 'The PAMs AI selesai menganalisis soal & menyimpan pilihan ke Mentari.');
      }
    } catch (e) {
      failedCount = _questions.length;
      const errMsg = 'AI sedang tidak dapat dihubungi. Coba lagi sebentar.';
      firstError = errMsg;
      if (!mounted) {
        return (
          solvedCount: solvedCount,
          failedCount: failedCount,
          saveFailedCount: saveFailedCount,
          firstError: firstError,
        );
      }
      ThePamsToast.error(context, errMsg);
    } finally {
      if (mounted) setState(() => _isSolvingWithAi = false);
    }

    return (
      solvedCount: solvedCount,
      failedCount: failedCount,
      saveFailedCount: saveFailedCount,
      firstError: firstError,
    );
  }

  Future<void> _autoSolveAndSubmitWithAi() async {
    if (_questions.isEmpty || _isSolvingWithAi || _isSubmitting) return;
    final outcome = await _solveWithAi();
    if (!mounted) return;
    // Jangan kirim otomatis bila ada soal yang gagal dijawab AI, gagal disimpan ke server,
    // atau mengandung gambar soal yang perlu dilihat mahasiswa agar nilai tidak jatuh ke 0!
    if (outcome.failedCount > 0 || outcome.saveFailedCount > 0) {
      ThePamsToast.error(
        context,
        outcome.saveFailedCount > 0
            ? 'Pengiriman otomatis dibatalkan karena sebagian jawaban gagal tersimpan ke Mentari. Silakan periksa & kirim manual.'
            : 'Pengiriman otomatis dibatalkan karena sebagian soal belum terjawab AI. Silakan periksa terlebih dahulu.',
      );
      return;
    }
    if (outcome.firstError != null) {
      ThePamsToast.info(
        context,
        outcome.firstError!,
      );
      return;
    }
    final answeredCount =
        _questions.where((q) => q.selectedOptionId != null).length;
    if (answeredCount == 0) return;

    setState(() => _isSubmitting = true);
    try {
      final answers = <String, String>{};
      for (final q in _questions) {
        if (q.selectedOptionId != null) {
          answers[q.id] = q.selectedOptionId!;
        }
      }
      final provider = context.read<MentariProvider>();
      final grade = await provider.service.submitQuizAndFetchGrade(
        widget.module,
        answers,
        submittedQuestions: _questions,
      );
      provider.markModuleCompleted(widget.module.id);

      if (!mounted) return;
      _timer?.cancel();
      ThePamsToast.success(context, grade != null
                ? '${widget.module.name} selesai otomatis! Nilai Anda: ${grade.toStringAsFixed(0)}'
                : '${widget.module.name} berhasil diselesaikan & dikirim otomatis oleh AI!', assetPath: ThePamsLottieAssets.submit);
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal memfinalisasi kuis otomatis: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _submitQuiz() async {
    final answeredCount =
        _questions.where((q) => q.selectedOptionId != null).length;
    if (answeredCount == 0) {
      ThePamsToast.error(
        context,
        'Belum ada jawaban terpilih! Pilih minimal 1 jawaban (atau tekan Jawab Otomatis AI) agar nilai tidak menjadi 0.',
      );
      return;
    }
    final unansweredCount = _questions.length - answeredCount;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Kirim Jawaban Kuis?',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: Text(
          unansweredCount > 0
              ? 'Anda baru menjawab $answeredCount dari ${_questions.length} soal pada ${widget.module.name}.\n\nMasih ada $unansweredCount soal kosong yang akan dihitung salah/0 jika dikirim sekarang.'
              : 'Anda telah menjawab $answeredCount dari ${_questions.length} soal pada ${widget.module.name}.\n\nKirim permanen ke server Mentari sekarang?',
          style: const TextStyle(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Periksa Kembali'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.appColors.accent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kirim Sekarang'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _isSubmitting = true);
    try {
      final answers = <String, String>{};
      for (final q in _questions) {
        if (q.selectedOptionId != null) {
          answers[q.id] = q.selectedOptionId!;
        }
      }

      final provider = context.read<MentariProvider>();
      final grade = await provider.service.submitQuizAndFetchGrade(
        widget.module,
        answers,
        submittedQuestions: _questions,
      );
      provider.markModuleCompleted(widget.module.id);

      if (!mounted) return;
      _timer?.cancel();
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: AppTheme.successGreen),
              SizedBox(width: 8),
              Text('Kuis Terkirim!', style: TextStyle(fontSize: 17)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${widget.module.name} berhasil disubmit ke server Mentari.',
                style: const TextStyle(fontSize: 13.5),
              ),
              if (grade != null) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: context.appColors.successMuted,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'Nilai Akhir Anda',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        grade.toStringAsFixed(grade % 1 == 0 ? 0 : 1),
                        style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.successGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Selesai'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal mengirim kuis: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _openAiModelSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surface,
      builder: (_) => const AiModelConfigSheet(),
    );
  }

  String _formatTimer(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final m = (safe ~/ 60).toString().padLeft(2, '0');
    final s = (safe % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final selectedAiName = context.watch<AiProvider>().activeModel.shortName;
    final aiModelName = _lastSolvedAiName ?? selectedAiName;
    final currentQuestion =
        _questions.isNotEmpty ? _questions[_currentIndex] : null;
    final answeredCount =
        _questions.where((q) => q.selectedOptionId != null).length;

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
        actions: [
          Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => _openAiModelSheet(context),
              child: Container(
                margin: const EdgeInsets.only(right: 4),
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: colors.headerChipBg,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      selectedAiName,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 15,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_questions.isNotEmpty)
            Container(
              margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _remainingSeconds < 60
                    ? AppTheme.dangerRed
                    : colors.headerChipBg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.timer_outlined,
                    size: 15,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _formatTimer(_remainingSeconds),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          IconButton(
            tooltip: 'Verifikasi Cloudflare',
            icon: const Icon(Icons.verified_user_outlined, size: 20),
            onPressed: () async {
              final mentariService = context.read<MentariProvider>().service;
              final cleared = await CloudflareClearanceModal.show(
                context,
                targetUrl: ApiConstants.mentariBaseUrl,
                portalTitle: 'Mentari LMS',
              );
              if (cleared == true && mounted) {
                mentariService.webFetcher?.resetSession();
                await _loadQuestions();
              }
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          _buildBody(colors, aiModelName, currentQuestion, answeredCount),
          if (_isSolvingWithAi)
            ThePamsAiThinkingOverlay(
              title: '$selectedAiName sedang menganalisis ${widget.module.name}...',
              subtitle:
                  'Menyusun jawaban terbaik untuk ${_questions.length} soal. Mohon tunggu sebentar.',
            ),
        ],
      ),
    );
  }

  Widget _buildBody(
    AppColorTokens colors,
    String aiModelName,
    MentariQuizQuestionModel? currentQuestion,
    int answeredCount,
  ) {
    if (_isLoading) {
      return const ThePamsLottieLoader(
        message: 'Memuat soal kuis dari Mentari...',
        size: 148,
      );
    }

    if (_isAlreadyFinished) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ThePamsLottie(
                  assetPath: (_existingGrade != null && _existingGrade! >= 80)
                      ? ThePamsLottieAssets.celebration
                      : ThePamsLottieAssets.checkBlue,
                  size: (_existingGrade != null && _existingGrade! >= 80)
                      ? 136
                      : 108,
                  repeat: false,
                  fallbackIcon: Icons.verified_rounded,
                  fallbackColor: AppTheme.successGreen,
                ),
                const SizedBox(height: 8),
                Text(
                  '${widget.module.name} Sudah Selesai',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                if (_existingGrade != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Nilai Anda: ${_existingGrade!.toStringAsFixed(_existingGrade! % 1 == 0 ? 0 : 1)} / 100',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.successGreen,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Kembali ke Mata Kuliah'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_blockMessage != null || _questions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 46,
                  color: AppTheme.accentGold,
                ),
                const SizedBox(height: 12),
                Text(
                  _blockMessage ?? 'Belum ada soal tersedia pada kuis ini.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _loadQuestions,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Coba Muat Ulang'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        // Top question pill navigator + inline AI bar
        Container(
          color: PastelCardTone.of(context, 2).background,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            children: [
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _questions.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (ctx, idx) {
                    final q = _questions[idx];
                    final isCurrent = idx == _currentIndex;
                    final isAnswered = q.selectedOptionId != null;
                    return InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => setState(() => _currentIndex = idx),
                      child: Container(
                        width: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? AppTheme.primaryLight
                              : (isAnswered
                                  ? colors.successMuted
                                  : colors.surfaceAlt),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isCurrent
                                ? AppTheme.primaryLight
                                : (isAnswered
                                    ? AppTheme.successGreen
                                    : colors.border),
                          ),
                        ),
                        child: Text(
                          '${idx + 1}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: isCurrent
                                ? Colors.white
                                : (isAnswered
                                    ? AppTheme.successGreen
                                    : colors.textPrimary),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '$answeredCount/${_questions.length} • $aiModelName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _copyCurrentQuestion,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text(
                      'Salin',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Analisis Ulang dari Awal',
                    visualDensity: VisualDensity.compact,
                    onPressed: (_isSolvingWithAi || _isSubmitting)
                        ? null
                        : () => _solveWithAi(bypassCache: true),
                    icon: Icon(
                      Icons.refresh_rounded,
                      size: 19,
                      color: colors.accent,
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryLight,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    onPressed: (_isSolvingWithAi || _isSubmitting)
                        ? null
                        : () => _solveWithAi(),
                    icon: _isSolvingWithAi
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.aiThinking),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 15),
                    label: Text(
                      _isSolvingWithAi
                          ? 'Menganalisis...'
                          : 'Jawab Otomatis (AI)',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              if (_lastSaveStatus != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      _isSavingAnswer
                          ? Icons.sync_rounded
                          : Icons.cloud_done_outlined,
                      size: 13,
                      color: _isSavingAnswer
                          ? AppTheme.accentGold
                          : AppTheme.successGreen,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _lastSaveStatus!,
                      style: TextStyle(fontSize: 11, color: colors.textMuted),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        Divider(height: 1, color: colors.border),

        if (_questions.isNotEmpty)
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _questions.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, qIdx) {
                final q = _questions[qIdx];
                final tone = PastelCardTone.of(context, qIdx);
                return Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: tone.background,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Soal ${qIdx + 1} dari ${_questions.length}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: tone.accent,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        q.questionText,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                          height: 1.45,
                        ),
                      ),
                      if (q.imageUrls.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        for (final imgUrl in q.imageUrls)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.network(
                                imgUrl,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: colors.surfaceAlt,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: colors.border),
                                  ),
                                  child: Text(
                                    'Gambar soal tidak dapat dimuat ($imgUrl)',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: colors.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                      const SizedBox(height: 12),
                      ...q.options.map((opt) {
                        final isSelected = q.selectedOptionId == opt.id;
                        final isAiRec = q.aiRecommendedOptionId == opt.id;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _selectOption(qIdx, opt.id),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? tone.accent
                                    : Color.lerp(
                                        tone.background,
                                        colors.surface,
                                        0.78,
                                      )!,
                                borderRadius: BorderRadius.circular(12),
                                border: isAiRec && !isSelected
                                    ? Border.all(
                                        color: AppTheme.accentGold,
                                        width: 1.5,
                                      )
                                    : null,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      opt.text,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: isSelected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isSelected
                                            ? Colors.white
                                            : colors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (isAiRec) ...[
                                    const SizedBox(width: 8),
                                    Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 16,
                                      color: isSelected
                                          ? Colors.white
                                          : AppTheme.accentGold,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                );
              },
            ),
          ),

        // Bottom Prev / Next / Submit bar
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
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _submitQuiz,
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: ThePamsMiniLoader(
                          size: 36,
                          assetPath: ThePamsLottieAssets.submit,
                        ),
                      )
                    : Text(
                        'Kirim Jawaban (${_questions.where((q) => q.selectedOptionId != null).length}/${_questions.length})',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
