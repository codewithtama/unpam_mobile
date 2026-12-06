import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import '../../../../core/services/file_download_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../theme/app_theme.dart';
import '../../../academic/presentation/providers/academic_portal_provider.dart';
import '../../../ai_assistant/presentation/providers/ai_provider.dart';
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

  String _formatStyle = 'makalah';
  bool _isGeneratingAi = false;
  bool _isReadingPdf = false;
  bool _isGeneratingDocx = false;
  bool _isUploadingFile = false;
  bool _isSubmitting = false;
  bool _isSubmitted = false;
  String? _generatedDocxPath;
  String? _extractedModuleDigest;
  String? _extractedTaskText;
  final List<({String id, String name})> _uploadedFiles = [];

  String get _cleanInstructions {
    final raw = widget.module.description ?? '';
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
      _hydrateStudentMetadata();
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

  Future<void> _readPdfContext({bool silentIfNone = false}) async {
    if (_isReadingPdf) return;
    final taskPdfUrl = (widget.module.fileUrl ?? '').trim();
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
          '2. Jangan menyertakan halaman cover atau biodata mahasiswa di dalam isi teks (karena cover .docx dibuat otomatis secara terpisah).\n'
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

      ThePamsToast.success(context, 'The PAMs AI berhasil menyusun jawaban tugas lengkap! Anda dapat mengekspor ke .docx atau langsung mengirimkannya.');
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
    await _submitAssignment();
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

  Future<void> _submitAssignment() async {
    final answer = _answerController.text.trim();
    final link = _linkController.text.trim();
    if (answer.isEmpty && link.isEmpty && _uploadedFiles.isEmpty) {
      ThePamsToast.info(
        context,
        'Klik "Susun Jawaban AI", isi jawaban, atau lampirkan file terlebih dahulu.',
      );
      return;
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

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final hasAttachment =
        (widget.module.fileUrl != null && widget.module.fileUrl!.isNotEmpty) ||
            widget.module.url.isNotEmpty;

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
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Kartu Instruksi & 1-Click AI Solver
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.accentGold.withValues(alpha: 0.15),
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
                const SizedBox(height: 14),
                Text(
                  'Instruksi / Soal Tugas Mandiri (Dapat Diedit):',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colors.textMuted,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _promptController,
                  minLines: 2,
                  maxLines: 5,
                  style: TextStyle(fontSize: 13, color: colors.textPrimary),
                  decoration: const InputDecoration(
                    hintText:
                        'Instruksi soal dari Mentari atau ketik soal tugas dari dosen...',
                  ),
                ),
                if (hasAttachment) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      final target = widget.module.fileUrl ?? widget.module.url;
                      FileDownloadService().downloadAndOpenFile(
                        url: target,
                        customFileName:
                            widget.module.fileName ?? '${widget.module.name}.pdf',
                      );
                    },
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('Unduh Lampiran Soal PDF'),
                  ),
                ],
                if ((widget.module.fileUrl ?? '').isNotEmpty ||
                    (widget.modulePdfUrl ?? '').isNotEmpty) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _isReadingPdf ? null : () => _readPdfContext(),
                    icon: _isReadingPdf
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: ThePamsMiniLoader(
                              size: 28,
                              assetPath: ThePamsLottieAssets.aiThinking,
                            ),
                          )
                        : const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: Text(
                      _isReadingPdf
                          ? 'Membaca Soal & Modul PDF...'
                          : (_extractedTaskText != null ||
                                  _extractedModuleDigest != null)
                              ? 'PDF Soal & Modul Siap (Baca Ulang)'
                              : 'Baca Soal & Modul PDF Otomatis',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Format Penyusunan AI:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colors.textMuted,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    ('makalah', 'Makalah Akademis'),
                    ('soal', 'Jawaban Soal Bernomor'),
                    ('studikasus', 'Analisis Studi Kasus'),
                  ].map((item) {
                    final selected = _formatStyle == item.$1;
                    return ChoiceChip(
                      label: Text(
                        item.$2,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : colors.textPrimary,
                        ),
                      ),
                      selected: selected,
                      selectedColor: AppTheme.primaryLight,
                      onSelected: (_) =>
                          setState(() => _formatStyle = item.$1),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.appColors.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        onPressed:
                            _isGeneratingAi ? null : _generateAnswerWithAi,
                        icon: _isGeneratingAi
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.aiThinking),
                              )
                            : const Icon(
                                Icons.auto_awesome_rounded,
                                size: 16,
                                color: AppTheme.accentGold,
                              ),
                        label: Text(
                          _isGeneratingAi ? 'Menyusun...' : 'Susun Jawaban AI',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.successGreen,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        onPressed: (_isGeneratingAi || _isSubmitting)
                            ? null
                            : _autoSolveAndSubmitWithAi,
                        icon: const Icon(Icons.bolt_rounded, size: 17),
                        label: const Text(
                          '1-Klik AI & Submit',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Identitas Cover .docx UNPAM
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 18,
                      color: colors.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Identitas Halaman Cover Word (.docx) UNPAM',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _nameController,
                        style:
                            TextStyle(fontSize: 12.5, color: colors.textPrimary),
                        decoration: const InputDecoration(
                          labelText: 'Nama Mahasiswa',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _nimController,
                        style:
                            TextStyle(fontSize: 12.5, color: colors.textPrimary),
                        decoration: const InputDecoration(
                          labelText: 'NIM',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _classController,
                        style:
                            TextStyle(fontSize: 12.5, color: colors.textPrimary),
                        decoration: const InputDecoration(
                          labelText: 'Kode Kelas',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _prodiController,
                        style:
                            TextStyle(fontSize: 12.5, color: colors.textPrimary),
                        decoration: const InputDecoration(
                          labelText: 'Program Studi',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isGeneratingDocx ? null : _exportAndOpenDocx,
                    icon: _isGeneratingDocx
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.unduhPdf),
                          )
                        : const Icon(Icons.download_rounded, size: 18),
                    label: Text(
                      _generatedDocxPath != null
                          ? 'Buka Ulang File Word (.docx) + Cover UNPAM'
                          : 'Buat & Unduh File Word (.docx) + Cover UNPAM',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Form Pengumpulan Jawaban Native
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Lembar Pengumpulan & Pembahasan Tugas',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _titleController,
                  style: TextStyle(fontSize: 13, color: colors.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Judul Jawaban Tugas',
                    hintText: 'Berikut adalah hasil jawaban',
                    prefixIcon: Icon(Icons.title_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isUploadingFile
                            ? null
                            : _pickAndUploadAttachment,
                        icon: _isUploadingFile
                            ? const ThePamsMiniLoader(
                                size: 16,
                                assetPath: ThePamsLottieAssets.upload,
                              )
                            : const Icon(Icons.attach_file_rounded, size: 18),
                        label: Text(
                          _isUploadingFile
                              ? 'Mengunggah lampiran...'
                              : 'Lampirkan File (PDF/DOCX/Gambar)',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ),
                  ],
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
                const SizedBox(height: 10),
                TextField(
                  controller: _linkController,
                  style: TextStyle(fontSize: 13, color: colors.textPrimary),
                  decoration: const InputDecoration(
                    labelText:
                        'Tautan Berkas / Google Drive / GitHub (Opsional)',
                    hintText: 'https://drive.google.com/...',
                    prefixIcon: Icon(Icons.link_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _answerController,
                  minLines: 6,
                  maxLines: 14,
                  style: TextStyle(fontSize: 13, color: colors.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Hasil Pembahasan / Jawaban Tugas',
                    hintText:
                        'Klik "Susun Jawaban AI" di atas atau tuliskan jawaban tugas Anda...',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.successGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: _isSubmitting ? null : _submitAssignment,
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.submit),
                          )
                        : const Icon(Icons.cloud_upload_rounded, size: 18),
                    label: Text(
                      _isSubmitted
                          ? 'Perbarui Pengumpulan Tugas'
                          : 'Kirim Penugasan ke Mentari Sekarang',
                      style: const TextStyle(fontWeight: FontWeight.w800),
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
}
