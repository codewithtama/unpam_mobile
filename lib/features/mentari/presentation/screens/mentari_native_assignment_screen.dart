import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/services/file_download_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../theme/app_theme.dart';
import '../../../academic/presentation/providers/academic_portal_provider.dart';
import '../../../ai_assistant/presentation/providers/ai_provider.dart';
import '../../data/mentari_service.dart';
import '../../data/unpam_docx_generator.dart';
import '../../domain/models/mentari_interactive_models.dart';
import '../../domain/models/mentari_module_model.dart';
import '../providers/mentari_provider.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
import 'package:unpam_mobile/core/widgets/the_pams_loading.dart';
class MentariNativeAssignmentScreen extends StatefulWidget {
  final MentariModuleModel module;
  final String courseTitle;
  final String sectionTitle;
  final String? modulePdfUrl;
  final String? sectionDescription;
  final bool autoStartAiSolve;

  const MentariNativeAssignmentScreen({
    super.key,
    required this.module,
    required this.courseTitle,
    required this.sectionTitle,
    this.modulePdfUrl,
    this.sectionDescription,
    this.autoStartAiSolve = false,
  });

  static const Duration pdfCacheTtl = Duration(days: 7);

  static String? readPdfCacheValue(
    StorageService storage,
    String prefix,
    String keyId, {
    DateTime? now,
  }) {
    if (keyId.trim().isEmpty) return null;
    final raw = storage.getCachedJson('$prefix${keyId.trim()}');
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final expiresAt = (map['expiresAt'] as num?)?.toInt() ?? 0;
      final digest = (map['digest'] ?? '').toString();
      final currentMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
      if (expiresAt > currentMs && digest.isNotEmpty) {
        return digest;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> writePdfCacheValue(
    StorageService storage,
    String prefix,
    String keyId,
    String digest, {
    DateTime? now,
  }) async {
    if (keyId.trim().isEmpty || digest.trim().isEmpty) return;
    final current = now ?? DateTime.now();
    await storage.saveCachedJson(
      '$prefix${keyId.trim()}',
      jsonEncode({
        'digest': digest,
        'createdAt': current.millisecondsSinceEpoch,
        'expiresAt': current.add(pdfCacheTtl).millisecondsSinceEpoch,
      }),
    );
  }

  @override
  State<MentariNativeAssignmentScreen> createState() =>
      _MentariNativeAssignmentScreenState();
}

class _MentariNativeAssignmentScreenState
    extends State<MentariNativeAssignmentScreen> {
  final TextEditingController _promptController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _answerController = TextEditingController();
  final TextEditingController _linkController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _nimController = TextEditingController();
  final TextEditingController _classController = TextEditingController();
  final TextEditingController _prodiController = TextEditingController();
  final TextEditingController _lecturerController = TextEditingController();

  final String _formatStyle = 'makalah';
  bool _isDownloading = false;
  bool _isGeneratingAi = false;
  bool _isReadingPdf = false;
  bool _isGeneratingDocx = false;
  bool _isUploadingFile = false;
  bool _isSubmitting = false;
  bool _isSubmitted = false;
  String? _generatedDocxPath;
  String? _extractedModuleDigest;
  String? _extractedTaskText;
  String? _existingSubmissionId;
  String? _remoteQuestionHtml;
  String? _remoteQuestionFileUrl;
  final List<({String id, String name})> _uploadedFiles = [];

  String get _cleanInstructions {
    final raw = (widget.module.description != null &&
            widget.module.description!.trim().isNotEmpty)
        ? widget.module.description!
        : (_remoteQuestionHtml ?? '');
    final cleaned = MentariQuizQuestionModel.stripHtml(raw);
    if (cleaned.isNotEmpty) return cleaned;
    return 'Kerjakan penugasan terstruktur pada ${widget.sectionTitle} sesuai arahan dosen pengampu mata kuliah ${widget.courseTitle}.';
  }

  @override
  void initState() {
    super.initState();
    _isSubmitted = widget.module.isCompleted;
    _promptController.text = _cleanInstructions;
    _titleController.text = 'Jawaban ${widget.module.name}';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<ChatProvider>().reportActivity(
              activity: 'Tugas',
              course: widget.courseTitle,
              section: widget.sectionTitle,
            );
      } on ProviderNotFoundException {
        // Ignored in isolated widget tests without ChatProvider.
      }
      _hydrateStudentMetadata();
      _loadAssignmentDetail();
      if (widget.autoStartAiSolve && !_isSubmitted) {
        _autoSolveAndSubmitWithAi();
      }
    });
  }

  void _hydrateStudentMetadata() {
    final biodata = context.read<AcademicPortalProvider>().biodata.data;
    if (biodata != null) {
      if (_nameController.text.isEmpty) {
        _nameController.text = biodata.namaMahasiswa;
      }
      if (_nimController.text.isEmpty) {
        _nimController.text = biodata.nim;
      }
      if (_prodiController.text.isEmpty) {
        final prodiName = biodata.programStudi?.namaProdi ?? '';
        _prodiController.text =
            prodiName.isNotEmpty ? prodiName : 'TEKNIK INFORMATIKA S-1';
      }
      if (_classController.text.isEmpty &&
          biodata.idKelas != null &&
          biodata.idKelas!.isNotEmpty) {
        _classController.text = biodata.idKelas!;
      }
    }
    if (_classController.text.isEmpty) {
      _classController.text = 'Reguler UNPAM';
    }
  }

  @override
  void dispose() {
    _promptController.dispose();
    _titleController.dispose();
    _answerController.dispose();
    _linkController.dispose();
    _nameController.dispose();
    _nimController.dispose();
    _classController.dispose();
    _prodiController.dispose();
    _lecturerController.dispose();
    super.dispose();
  }

  Future<void> _loadAssignmentDetail() async {
    final subSectionId = widget.module.rawId.trim();
    if (subSectionId.isEmpty) return;
    try {
      final detail =
          await context.read<MentariProvider>().service.fetchAssignmentDetail(
                subSectionId,
              );
      if (!mounted || detail == null) return;
      setState(() {
        _existingSubmissionId = detail.submissionId;
        if (detail.isSubmitted) {
          _isSubmitted = true;
        }
        if (detail.questionHtml != null && detail.questionHtml!.isNotEmpty) {
          _remoteQuestionHtml = detail.questionHtml;
          if (_promptController.text.trim().startsWith('Kerjakan penugasan')) {
            _promptController.text =
                MentariQuizQuestionModel.stripHtml(detail.questionHtml!);
          }
        }
        if (detail.questionFileUrl != null &&
            detail.questionFileUrl!.isNotEmpty) {
          _remoteQuestionFileUrl = detail.questionFileUrl;
        }
        if (detail.title != null &&
            detail.title!.isNotEmpty &&
            _titleController.text.trim() == 'Jawaban ${widget.module.name}') {
          _titleController.text = detail.title!;
        }
        if (detail.contentHtml != null &&
            detail.contentHtml!.isNotEmpty &&
            _answerController.text.trim().isEmpty) {
          _answerController.text =
              MentariQuizQuestionModel.stripHtml(detail.contentHtml!);
        }
        if (detail.link != null &&
            detail.link!.isNotEmpty &&
            _linkController.text.trim().isEmpty) {
          _linkController.text = detail.link!;
        }
        if (detail.submittedFiles.isNotEmpty && _uploadedFiles.isEmpty) {
          _uploadedFiles.addAll(detail.submittedFiles);
        }
      });
    } catch (_) {}
  }

  Future<void> _readPdfContext({bool silentIfNone = false}) async {
    if (_isReadingPdf) return;
    final taskPdfUrl =
        (widget.module.fileUrl ?? _remoteQuestionFileUrl ?? '').trim();
    final modPdfUrl = (widget.modulePdfUrl ?? '').trim();
    if (taskPdfUrl.isEmpty && modPdfUrl.isEmpty) {
      if (!silentIfNone && mounted) {
        ThePamsToast.info(
          context,
          'Tidak ada lampiran PDF soal maupun modul pada pertemuan ini.',
        );
      }
      return;
    }

    setState(() => _isReadingPdf = true);
    try {
      final storage = context.read<StorageService>();
      final mentari = context.read<MentariProvider>();
      final aiProv = context.read<AiProvider>();

      if (taskPdfUrl.isNotEmpty && _extractedTaskText == null) {
        var cachedTask = MentariNativeAssignmentScreen.readPdfCacheValue(
          storage,
          'thepams_tugas_pdf_v1_',
          taskPdfUrl,
        );
        if (cachedTask == null) {
          final pdfBytes = await mentari.service.fetchDocumentBytes(taskPdfUrl);
          cachedTask = await aiProv.extractPdfTextWithAi(
            pdfBytes: pdfBytes,
            instruction:
                'Salin seluruh butir soal, instruksi pengerjaan, dan ketentuan tugas dari dokumen PDF ini secara lengkap dan akurat dalam Bahasa Indonesia tanpa mengubah makna.',
            courseName: widget.courseTitle,
          );
          await MentariNativeAssignmentScreen.writePdfCacheValue(
            storage,
            'thepams_tugas_pdf_v1_',
            taskPdfUrl,
            cachedTask,
          );
        }
        if (cachedTask.isNotEmpty) {
          _extractedTaskText = cachedTask;
          if (!silentIfNone || _promptController.text.trim().length < 120) {
            _promptController.text = cachedTask;
          }
        }
      }

      if (modPdfUrl.isNotEmpty && _extractedModuleDigest == null) {
        var cachedMod = MentariNativeAssignmentScreen.readPdfCacheValue(
          storage,
          'thepams_mod_ctx_v1_',
          modPdfUrl,
        );
        if (cachedMod == null) {
          final pdfBytes = await mentari.service.fetchDocumentBytes(modPdfUrl);
          cachedMod = await aiProv.extractPdfTextWithAi(
            pdfBytes: pdfBytes,
            instruction:
                'Rangkum definisi inti, kerangka teori, rumus/klasifikasi, dan poin-poin akademik terpenting dari modul perkuliahan ini dalam Bahasa Indonesia yang padat untuk referensi tugas kuliah.',
            courseName: widget.courseTitle,
          );
          await MentariNativeAssignmentScreen.writePdfCacheValue(
            storage,
            'thepams_mod_ctx_v1_',
            modPdfUrl,
            cachedMod,
          );
        }
        if (cachedMod.isNotEmpty) {
          _extractedModuleDigest = cachedMod;
        }
      }

      if (!silentIfNone && mounted) {
        ThePamsToast.success(
          context,
          'Isi PDF soal & referensi modul pertemuan berhasil dibaca.',
        );
      }
    } catch (e) {
      if (!silentIfNone && mounted) {
        ThePamsToast.error(context, 'Gagal membaca PDF: $e');
      }
    } finally {
      if (mounted) setState(() => _isReadingPdf = false);
    }
  }

  Future<void> _generateAnswerWithAi() async {
    if (_isGeneratingAi) return;
    setState(() => _isGeneratingAi = true);
    try {
      await _readPdfContext(silentIfNone: true);
      final instruction = _promptController.text.trim();
      if (instruction.isEmpty) {
        if (mounted) {
          ThePamsToast.info(
            context,
            'Masukkan atau baca instruksi soal tugas terlebih dahulu.',
          );
        }
        return;
      }

      if (!mounted) return;
      final aiProv = context.read<AiProvider>();
      final formatGuide = switch (_formatStyle) {
        'soal' =>
          'Susun sebagai JAWABAN SOAL BERNOMOR (1., 2., 3., dst.) yang menjawab setiap pertanyaan secara sistematis, lengkap, dan disertai contoh relevan.',
        'studikasus' =>
          'Susun dengan struktur: ## IDENTIFIKASI PERMASALAHAN, ## LANDASAN TEORI MODUL, ## ANALISIS DAN SOLUSI IMPLEMENTATIF, dan ## KESIMPULAN.',
        _ =>
          'Susun dengan struktur makalah akademis: ## PENDAHULUAN, ## LANDASAN TEORI, ## PEMBAHASAN, ## KESIMPULAN, dan ## REFERENSI MATERI.',
      };

      const systemPrompt =
          'Anda adalah asisten akademik mahasiswa Universitas Pamulang (UNPAM) yang menulis jawaban tugas mandiri berkualitas tinggi, orisinal, bernalar tajam, dan menggunakan Bahasa Indonesia baku yang natural.\n'
          'ATURAN FORMAT KETAT:\n'
          '1. Gunakan penanda "## JUDUL BAGIAN" hanya untuk judul bab/bagian utama.\n'
          '2. Jangan menyertakan halaman cover atau biodata mahasiswa di dalam isi teks (karena cover dibuat otomatis secara terpisah).\n'
          '3. Jangan gunakan tabel Markdown atau blok kode pagar (```); gunakan paragraf mengalir dan daftar bernomor/poin standar.\n'
          '4. Utamakan kesesuaian konsep, istilah, dan teori dengan ringkasan Modul Perkuliahan yang diberikan.';

      final desc = (widget.sectionDescription ?? '').trim();
      final userPromptParts = <String>[
        'Mata Kuliah: ${widget.courseTitle}',
        'Pertemuan: ${widget.sectionTitle}',
        'Judul Tugas: ${widget.module.name}',
        if (desc.isNotEmpty) 'Deskripsi Pertemuan: $desc',
        if (_extractedModuleDigest != null &&
            _extractedModuleDigest!.isNotEmpty)
          'Ringkasan Modul Resmi Pertemuan:\n$_extractedModuleDigest',
        'Gaya Penyusunan:\n$formatGuide',
        'Instruksi / Soal Tugas:\n$instruction',
      ];

      final draft = await aiProv.generateStructuredAssignment(
        systemPrompt: systemPrompt,
        userPrompt: userPromptParts.join('\n\n'),
      );
      if (!mounted) return;
      setState(() {
        _answerController.text = draft.trim();
      });

      ThePamsToast.success(context, 'The PAMs AI berhasil menyusun jawaban tugas lengkap! Anda dapat langsung mengirimkannya.');
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal menyusun jawaban AI: $e');
    } finally {
      if (mounted) setState(() => _isGeneratingAi = false);
    }
  }

  Future<void> _exportAndOpenDocx({bool openAfterSave = true}) async {
    if (_isGeneratingDocx) return;
    if (_answerController.text.trim().isEmpty) {
      await _generateAnswerWithAi();
    }
    final bodyText = _answerController.text.trim();
    if (!mounted || bodyText.isEmpty) return;

    setState(() => _isGeneratingDocx = true);
    try {
      final meta = UnpamDocxMeta(
        studentName: _nameController.text.trim().isNotEmpty
            ? _nameController.text.trim()
            : 'Mahasiswa UNPAM',
        studentNim: _nimController.text.trim().isNotEmpty
            ? _nimController.text.trim()
            : '-',
        classCode: _classController.text.trim().isNotEmpty
            ? _classController.text.trim()
            : '-',
        taskTitle: widget.module.name,
        prodiName: _prodiController.text.trim().isNotEmpty
            ? _prodiController.text.trim()
            : 'TEKNIK INFORMATIKA S-1',
        lecturerName: _lecturerController.text.trim(),
        courseName: widget.courseTitle,
        sectionName: widget.sectionTitle,
      );

      final file = await UnpamDocxGenerator.generateAndSaveDocx(
        meta: meta,
        bodyText: bodyText,
        formatStyle: _formatStyle,
      );
      if (!mounted) return;
      setState(() {
        _generatedDocxPath = file.path;
        _isGeneratingDocx = false;
      });

      ThePamsToast.success(context, 'Dokumen Word (.docx) lengkap Cover UNPAM tersimpan: ${file.uri.pathSegments.last}');

      if (openAfterSave) {
        await OpenFilex.open(file.path);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isGeneratingDocx = false);
      ThePamsToast.error(context, 'Gagal membuat file .docx: $e');
    }
  }

  Future<void> _autoSolveAndSubmitWithAi() async {
    if (_isGeneratingAi || _isSubmitting) return;
    if (_answerController.text.trim().isEmpty) {
      await _generateAnswerWithAi();
    }
    if (!mounted || _answerController.text.trim().isEmpty) return;
    await _exportAndOpenDocx(openAfterSave: false);
    if (!mounted) return;
    await _submitAssignment(skipConfirmation: true);
  }

  Future<void> _pickAndUploadAttachment() async {
    if (_isUploadingFile) return;
    try {
      final files = await FilePicker.pickFiles(type: FileType.any);
      if (files.isEmpty || !mounted) return;
      final picked = files.first;
      final path = picked.path;
      if (path == null) return;

      setState(() => _isUploadingFile = true);
      final provider = context.read<MentariProvider>();
      final uploaded = await provider.service.uploadForumFile(File(path));
      if (!mounted) return;
      if (uploaded.filePath.isNotEmpty) {
        setState(() {
          _uploadedFiles.add((id: uploaded.filePath, name: uploaded.fileName));
        });
        ThePamsToast.success(
          context,
          'Lampiran ${uploaded.fileName} berhasil diunggah',
          assetPath: ThePamsLottieAssets.upload,
        );
      } else {
        ThePamsToast.error(context, 'Gagal mengunggah lampiran ke Mentari');
      }
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal memilih/unggah file: $e');
    } finally {
      if (mounted) setState(() => _isUploadingFile = false);
    }
  }

  Future<void> _submitAssignment({bool skipConfirmation = false}) async {
    final answer = _answerController.text.trim();
    final link = _linkController.text.trim();
    if (answer.isEmpty && link.isEmpty && _uploadedFiles.isEmpty) {
      ThePamsToast.info(
        context,
        'Klik "Susun Jawaban AI", isi jawaban, atau lampirkan file terlebih dahulu.',
      );
      return;
    }

    if (!skipConfirmation) {
      final summaryParts = <String>[
        if (answer.isNotEmpty) 'teks jawaban',
        if (_uploadedFiles.isNotEmpty) '${_uploadedFiles.length} file lampiran',
        if (link.isNotEmpty) 'tautan eksternal',
      ];
      final proceed = await ThePamsConfirmDialog.show(
        context,
        assetPath: ThePamsLottieAssets.submit,
        title: _isSubmitted ? 'Perbarui Pengumpulan?' : 'Kirim Jawaban Tugas/UAS?',
        message:
            'Pastikan ${summaryParts.join(', ')} sudah benar sebelum dikirim ke Mentari.',
        confirmLabel: _isSubmitted ? 'Ya, Perbarui' : 'Ya, Kirim',
        cancelLabel: 'Batal',
        confirmColor: context.appColors.accent,
        fallbackIcon: Icons.send_rounded,
      );
      if (proceed != true || !mounted) return;
    }

    setState(() => _isSubmitting = true);
    try {
      final provider = context.read<MentariProvider>();
      final fileIds = _uploadedFiles.map((f) => f.id).toList();

      // Jika sudah membuat .docx tapi belum diunggah ke server, otomatis unggah dulu
      if (_generatedDocxPath != null && fileIds.isEmpty) {
        final uploadedDocx =
            await provider.service.uploadForumFile(File(_generatedDocxPath!));
        if (uploadedDocx.filePath.isNotEmpty) {
          fileIds.add(uploadedDocx.filePath);
        }
      }

      await provider.service.submitAssignment(
        widget.module,
        title: _titleController.text.trim(),
        content: answer,
        fileIds: fileIds,
        fileLink: link.isNotEmpty ? link : null,
        fileName: _generatedDocxPath?.split(RegExp(r'[/\\]')).last,
        existingSubmissionId: _existingSubmissionId,
      );
      provider.markModuleCompleted(widget.module.id);

      if (!mounted) return;
      setState(() {
        _isSubmitted = true;
        _isSubmitting = false;
      });

      ThePamsToast.success(context, 'Penugasan terstruktur berhasil dikirim ke Mentari dan ditandai selesai!', assetPath: ThePamsLottieAssets.submit);

      if (widget.autoStartAiSolve && mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ThePamsToast.error(context, 'Gagal mengirim tugas: $e');
    }
  }

  Future<void> _downloadAttachment() async {
    final rawUrl =
        (widget.module.fileUrl ?? _remoteQuestionFileUrl ?? '').trim();
    if (rawUrl.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final service = context.read<MentariProvider>().service;
    setState(() => _isDownloading = true);
    try {
      final file = await service.downloadAttachment(rawUrl);
      await _saveAndOpenDownloadedBytes(
        bytes: file.bytes,
        suggestedName: widget.module.fileName ?? file.fileName,
        extension: file.extension,
        messenger: messenger,
      );
    } on CloudflareChallengeException catch (e) {
      if (!mounted) return;
      setState(() => _isDownloading = false);
      await _downloadViaWebViewFallback(e.targetUrl, messenger);
      return;
    } catch (e) {
      if (!mounted) return;
      final errText = e is StateError ? e.message : e.toString();
      if (errText.contains('HTTP 403')) {
        setState(() => _isDownloading = false);
        await _downloadViaWebViewFallback(rawUrl, messenger);
        return;
      }
      final msg = e is StateError ? e.message : 'Gagal mengunduh lampiran: $e';
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  Future<void> _downloadViaWebViewFallback(
    String targetUrl,
    ScaffoldMessengerState messenger,
  ) async {
    final webFile = await CloudflareClearanceModal.downloadViaWebView(
      context,
      targetUrl: targetUrl,
    );
    if (webFile == null || !mounted) return;
    final ext = MentariService.sniffFileExtension(webFile.bytes) ?? '.pdf';
    await _saveAndOpenDownloadedBytes(
      bytes: webFile.bytes,
      suggestedName: widget.module.fileName ?? webFile.fileName,
      extension: ext,
      messenger: messenger,
    );
  }

  Future<void> _saveAndOpenDownloadedBytes({
    required List<int> bytes,
    required String? suggestedName,
    required String extension,
    required ScaffoldMessengerState messenger,
  }) async {
    var base = (suggestedName ?? '').trim();
    if (base.isEmpty) base = widget.module.name.trim();
    final dot = base.lastIndexOf('.');
    if (dot > 0 && base.length - dot <= 6) base = base.substring(0, dot);
    final name = '$base$extension';
    final saved = await FileDownloadService().persistBytesToFile(bytes, name);
    final opened = await OpenFilex.open(saved.path);
    if (!mounted) return;
    final noApp = opened.type == ResultType.noAppToOpen;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          noApp
              ? 'Tersimpan di ${saved.path}, tapi tidak ada aplikasi untuk membukanya.'
              : 'Tersimpan: $name',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final hasAttachment = (widget.module.fileUrl ?? '').trim().isNotEmpty;

    return LiquidGlassScaffold(
      body: Column(
        children: [
          CampusCurvedHeader(
            title: widget.module.name,
            subtitle: '${widget.sectionTitle} â€¢ ${widget.courseTitle}',
            showBackButton: true,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Kartu Instruksi & 1-Click AI Solver
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? colors.surfaceAlt
                        : const Color(0xFFEEF5FF),
                    borderRadius: BorderRadius.circular(20),
                  ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: context.appColors.warningMuted,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.assignment_rounded,
                        color: AppTheme.accentGold,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.module.name,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: colors.textPrimary,
                            ),
                          ),
                          Text(
                            _isSubmitted
                                ? 'Status: Telah Dikumpulkan & Selesai'
                                : 'Status: Belum Dikumpulkan',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: _isSubmitted
                                  ? AppTheme.successGreen
                                  : AppTheme.accentGold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (hasAttachment) ...[
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.accentMuted,
                      foregroundColor: colors.accent,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: _isDownloading ? null : _downloadAttachment,
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('Unduh Lampiran Soal'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. Submission Status (Grade & Comments)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Submission Status',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Status',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: colors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _isSubmitted
                                ? 'Telah Dikumpulkan'
                                : 'Belum Dikumpulkan',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _isSubmitted
                                  ? AppTheme.successGreen
                                  : AppTheme.accentGold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Grade',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: colors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Not Graded',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Submission Comments',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '-',
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. Add Submission (Judul *, Konten *, Upload File Attachment, Submit)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isSubmitted ? 'Edit Submission' : 'Add Submission',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _titleController,
                  style: TextStyle(fontSize: 13, color: colors.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Judul *',
                    hintText: 'Masukkan judul jawaban tugas',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _answerController,
                  minLines: 5,
                  maxLines: 12,
                  style: TextStyle(fontSize: 13, color: colors.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Konten *',
                    hintText: 'Tuliskan jawaban atau catatan tugas...',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.accentMuted,
                    foregroundColor: colors.accent,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _isUploadingFile ? null : _pickAndUploadAttachment,
                  icon: _isUploadingFile
                      ? const ThePamsMiniLoader(
                          size: 16,
                          assetPath: ThePamsLottieAssets.upload,
                        )
                      : const Icon(Icons.cloud_upload_outlined, size: 18),
                  label: Text(
                    _isUploadingFile
                        ? 'Mengunggah lampiran...'
                        : 'Upload File Attachment',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (_uploadedFiles.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _uploadedFiles.map((f) {
                      return Chip(
                        label: Text(
                          f.name,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        deleteIcon: const Icon(Icons.close_rounded, size: 15),
                        onDeleted: () => setState(
                          () => _uploadedFiles.removeWhere((x) => x.id == f.id),
                        ),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.accent,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _isSubmitting ? null : _submitAssignment,
                    icon: _isSubmitting
                        ? const ThePamsMiniLoader(
                            size: 16,
                            assetPath: ThePamsLottieAssets.upload,
                          )
                        : const Icon(Icons.send_rounded, size: 17),
                    label: Text(
                      _isSubmitted ? 'Update Submission' : 'Submit',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
          ),
        ],
      ),
    );
  }
}