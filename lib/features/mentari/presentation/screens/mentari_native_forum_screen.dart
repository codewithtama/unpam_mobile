import 'dart:io';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/services/file_download_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';
import '../../../academic/presentation/providers/academic_portal_provider.dart';
import '../../../ai_assistant/domain/models/ai_message_model.dart';
import '../../../ai_assistant/presentation/providers/ai_provider.dart';
import '../../../ai_assistant/presentation/widgets/ai_model_config_sheet.dart';
import '../../data/code_screenshot_renderer.dart';
import '../../data/mentari_service.dart';
import '../../domain/models/mentari_interactive_models.dart';
import '../../domain/models/mentari_module_model.dart';
import '../providers/mentari_provider.dart';

part 'mentari_native_forum_ai_sheets.dart';
part 'mentari_native_forum_composer_sheets.dart';
part 'mentari_native_forum_widgets.dart';

class MentariNativeForumScreen extends StatefulWidget {
  /// Aturan Mentari: hanya komentar utama (`replyLevel < 2`) yang dapat ditanggapi;
  /// balasan atas komentar lain (`replyLevel >= 2`) tidak dapat dibalas lagi.
  static bool canReplyToPost(MentariForumPostModel post) => post.replyLevel < 2;

  final MentariModuleModel module;
  final String courseTitle;
  final String sectionTitle;
  final String? courseCode;
  final bool autoStartAiSolve;
  final String? initialTopicId;
  final String? highlightReplyId;

  const MentariNativeForumScreen({
    super.key,
    required this.module,
    required this.courseTitle,
    required this.sectionTitle,
    this.courseCode,
    this.autoStartAiSolve = false,
    this.initialTopicId,
    this.highlightReplyId,
  });

  /// Susun prompt khusus menjawab pertanyaan dosen secara murni tanpa menyertakan
  /// komentar mahasiswa lain agar jawaban AI tetap 100% fokus pada pertanyaan dosen.
  static String buildLecturerOnlyPrompt({
    required String topicTitle,
    required String courseTitle,
    required String lecturerQuestion,
    required String toneGuide,
    String? lecturerName,
    String? currentDraft,
    String? revisionInstruction,
  }) {
    final buf = StringBuffer()
      ..writeln('Topik: $topicTitle ($courseTitle)');
    if (lecturerName != null && lecturerName.trim().isNotEmpty) {
      buf.writeln('Dosen Pengampu: ${lecturerName.trim()}');
    }
    buf
      ..writeln('Pertanyaan / Instruksi Dosen:\n$lecturerQuestion')
      ..writeln('Gaya Bahasa: $toneGuide')
      ..writeln(
        'ATURAN FOKUS KETAT: Jawab HANYA pertanyaan atau instruksi dosen di atas secara langsung dan tepat. JANGAN membahas hal lain di luar pertanyaan dosen dan JANGAN menyinggung komentar mahasiswa lain.',
      )
      ..writeln(
        'Tulis secara alami seperti mahasiswa sungguhan dengan pembuka bervariasi (tidak perlu template kaku) dalam teks biasa tanpa tanda ** atau #.',
      );
    if (revisionInstruction != null &&
        revisionInstruction.trim().isNotEmpty &&
        currentDraft != null &&
        currentDraft.trim().isNotEmpty) {
      buf
        ..writeln('Draf Saat Ini:\n${currentDraft.trim()}')
        ..writeln('Instruksi Revisi: ${revisionInstruction.trim()}');
    }
    return buf.toString();
  }

  /// Tentukan apakah balasan forum dimiliki oleh mahasiswa yang sedang login
  /// agar tombol Edit (✏️) dan Hapus (🗑️) hanya tampil pada komentar milik sendiri.
  static bool isOwnForumPost({
    required MentariForumPostModel post,
    String? currentNim,
    String? currentName,
  }) {
    if (post.isLecturer) return false;
    final normCurrentNim = (currentNim ?? '').trim().toLowerCase();
    final normPostNim = post.authorNim.trim().toLowerCase();
    if (normCurrentNim.isNotEmpty &&
        normPostNim.isNotEmpty &&
        normCurrentNim == normPostNim) {
      return true;
    }
    final normCurrentName = (currentName ?? '').trim().toLowerCase();
    final normPostName = post.authorName.trim().toLowerCase();
    return normCurrentName.isNotEmpty &&
        normPostName.isNotEmpty &&
        normCurrentName == normPostName;
  }

  @override
  State<MentariNativeForumScreen> createState() =>
      _MentariNativeForumScreenState();
}

class _MentariNativeForumScreenState extends State<MentariNativeForumScreen> {
  void _updateState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  final TextEditingController _replyController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _highlightCardKey = GlobalKey();
  bool _showScrollToBottom = false;
  String? _activeHighlightReplyId;
  bool _didScrollToHighlight = false;
  int _minBuiltPostIndex = 999999;
  int _maxBuiltPostIndex = -1;
  MentariForumThreadBundle? _thread;
  List<MentariForumPostModel> _posts = [];
  List<String> _generatedQuestions = [];
  bool _isLoading = true;
  bool _isDraftingAi = false;
  bool _isGeneratingQuestions = false;
  String? _replyingPeerId;
  MentariForumPostModel? _replyTargetPost;
  bool _isSending = false;
  bool _isSwitchingTopic = false;
  String? _selectedTopicId;
  String? _errorMessage;
  String? _lastDraftAiName;
  String? _lastQuestionsAiName;
  final String _selectedTone = 'natural';
  final List<({String path, String name, int sizeBytes})> _selectedAttachments =
      [];

  /// Hasil cek kemiripan dengan teman sekelas (porting dari similarityCheck.js)
  ({
    int maxScore,
    String verdictLabel,
    Color verdictColor,
    String? mostSimilarAuthor,
  })? _similarityReport;

  static const Map<String, (String, String)> _tonePresets = {
    'natural': (
      'Natural Mahasiswa',
      'Gunakan gaya bahasa mahasiswa Indonesia yang santun, lugas, dan mengalir seperti ketikan asli di forum kelas — tidak kaku seperti esai/makalah dan bebas frasa klise AI.'
    ),
    'akademis': (
      'Akademis & Teori',
      'Gunakan pendekatan akademis berbasis kerangka teori, definisi konseptual, dan analisis sistematis.'
    ),
    'studikasus': (
      'Studi Kasus / Praktik',
      'Jelaskan konsep inti lalu sertakan contoh penerapan konkret atau studi kasus nyata di lapangan.'
    ),
    'ringkas': (
      'Padat & Inti',
      'Susun jawaban yang ringkas, padat, langsung menjawab inti pertanyaan dalam 1-2 paragraf efektif.'
    ),
  };

  static const Set<String> _idStopWords = {
    'yang', 'dan', 'di', 'ke', 'dari', 'ini', 'itu', 'dengan', 'untuk', 'pada',
    'adalah', 'sebagai', 'dalam', 'tidak', 'akan', 'atau', 'juga', 'dapat',
    'bisa', 'oleh', 'karena', 'agar', 'secara', 'lebih', 'seperti', 'hal',
    'tersebut', 'kami', 'kita', 'saya', 'anda', 'mereka', 'ada', 'sudah',
    'telah', 'belum', 'saat', 'ketika', 'jika', 'apabila', 'maka', 'namun',
    'tetapi', 'serta', 'maupun', 'antara', 'suatu', 'sebuah', 'para', 'setiap',
    'semua', 'banyak', 'beberapa', 'lain', 'lainnya', 'sama', 'masih', 'hanya',
    'sangat', 'paling', 'cukup', 'kurang', 'harus', 'perlu', 'ingin',
  };

  String get _resolvedTopicPrompt {
    final fromServer = _thread?.topicContent.trim() ?? '';
    if (fromServer.isNotEmpty) return fromServer;
    final raw = widget.module.description ?? '';
    final cleaned = MentariQuizQuestionModel.stripHtml(raw);
    if (cleaned.isNotEmpty) return cleaned;
    return 'Diskusikan konsep dan studi kasus utama pada ${widget.sectionTitle} mata kuliah ${widget.courseTitle}.';
  }

  @override
  void initState() {
    super.initState();
    _selectedTopicId = widget.initialTopicId;
    _activeHighlightReplyId = widget.highlightReplyId;
    _scrollController.addListener(_onScrollChanged);
    _loadForumThread();
  }

  void _scrollToHighlightedReply({bool force = false}) {
    if (!mounted || (_didScrollToHighlight && !force)) return;
    final targetId = _activeHighlightReplyId;
    if (targetId == null || targetId.isEmpty) return;

    final ordered = _buildOrderedPosts();
    final idx = ordered.indexWhere((e) => e.post.id == targetId);
    if (idx < 0) return;

    _didScrollToHighlight = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_scrollController.hasClients) return;
      var targetCtx = _highlightCardKey.currentContext;
      if (targetCtx == null) {
        final pos = _scrollController.position;
        final step = (pos.viewportDimension * 0.85).clamp(220.0, 1000.0);
        final initialMax = pos.maxScrollExtent;
        if (initialMax > 0 && ordered.isNotEmpty) {
          final ratio = (idx / ordered.length).clamp(0.0, 1.0);
          _minBuiltPostIndex = 999999;
          _maxBuiltPostIndex = -1;
          _scrollController.jumpTo((initialMax * ratio).clamp(0.0, initialMax));
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted || !_scrollController.hasClients) return;
          targetCtx = _highlightCardKey.currentContext;
        }

        for (var k = 0; k < 40 && targetCtx == null; k++) {
          final curPos = _scrollController.position;
          final curMax = curPos.maxScrollExtent;
          final curPixels = curPos.pixels;
          double nextOffset;
          if (_maxBuiltPostIndex >= 0 && idx > _maxBuiltPostIndex) {
            nextOffset = (curPixels + step).clamp(0.0, curMax);
          } else if (_minBuiltPostIndex < 999999 && idx < _minBuiltPostIndex) {
            nextOffset = (curPixels - step).clamp(0.0, curMax);
          } else if (curPixels < curMax) {
            nextOffset = (curPixels + step).clamp(0.0, curMax);
          } else {
            break;
          }
          if ((nextOffset - curPixels).abs() < 1.0) break;
          _minBuiltPostIndex = 999999;
          _maxBuiltPostIndex = -1;
          _scrollController.jumpTo(nextOffset);
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted || !_scrollController.hasClients) return;
          targetCtx = _highlightCardKey.currentContext;
        }
      }

      if (targetCtx != null && targetCtx.mounted) {
        await Scrollable.ensureVisible(
          targetCtx,
          alignment: 0.2,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final shouldShow = pos.maxScrollExtent > 0 && pos.pixels < pos.maxScrollExtent - 120;
    if (shouldShow != _showScrollToBottom && mounted) {
      setState(() => _showScrollToBottom = shouldShow);
    }
  }

  Future<void> _scrollToBottom() async {
    if (!_scrollController.hasClients) return;
    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScrollChanged)
      ..dispose();
    _replyController.dispose();
    super.dispose();
  }

  Future<void> _loadForumThread({String? topicIdOverride}) async {
    final targetTopicId = topicIdOverride ?? _selectedTopicId;
    final isSwitch = topicIdOverride != null && _thread != null;
    setState(() {
      if (isSwitch) {
        _isSwitchingTopic = true;
      } else {
        _isLoading = true;
      }
      _errorMessage = null;
    });
    try {
      final provider = context.read<MentariProvider>();
      final bundle = await provider.service.loadForumThread(
        widget.module,
        selectedTopicId: targetTopicId,
      );
      if (!mounted) return;
      setState(() {
        _thread = bundle;
        _selectedTopicId =
            bundle.topicId.isNotEmpty ? bundle.topicId : targetTopicId;
        _posts = bundle.replies;
        _isLoading = false;
        _isSwitchingTopic = false;
        if (isSwitch) {
          _replyTargetPost = null;
          _similarityReport = null;
          _generatedQuestions = [];
        }
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _onScrollChanged();
        _scrollToHighlightedReply();
      });
      if (widget.autoStartAiSolve && mounted) {
        await _autoReplyAndSubmitWithAi();
      }
    } on CloudflareChallengeException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isSwitchingTopic = false;
      });
      final cleared = await CloudflareClearanceModal.show(
        context,
        targetUrl: e.targetUrl,
        portalTitle: 'Mentari LMS',
      );
      if (cleared == true && mounted) {
        context.read<MentariProvider>().clearCloudflareFlag();
        await _loadForumThread(topicIdOverride: targetTopicId);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isSwitchingTopic = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _generateAiDraft({
    String? lecturerQuestionOverride,
    String? lecturerNameOverride,
    String? revisionInstruction,
    bool openPreviewAfter = true,
  }) async {
    if (_isDraftingAi) return;
    setState(() {
      _isDraftingAi = true;
      _similarityReport = null;
    });
    try {
      final aiProv = context.read<AiProvider>();
      final mentariService = context.read<MentariProvider>().service;
      final toneGuide = _tonePresets[_selectedTone]?.$2 ?? '';
      final targetQuestion = (lecturerQuestionOverride != null &&
              lecturerQuestionOverride.trim().isNotEmpty)
          ? lecturerQuestionOverride.trim()
          : _resolvedTopicPrompt;
      final targetLecturer =
          lecturerNameOverride ?? _thread?.lecturerName ?? 'Dosen Pengampu';

      Uint8List? topicImgBytes;
      String? topicImgMime;
      final attachments = _thread?.topicAttachmentUrls ?? const [];
      for (final att in attachments) {
        if (!MentariService.isProbableImageUrl(att)) continue;
        final fetched = await mentariService.fetchImageBytesForAi(att);
        if (fetched != null) {
          topicImgBytes = fetched.bytes;
          topicImgMime = fetched.mimeType;
          break;
        }
      }
      if (!mounted) return;

      final prompt = MentariNativeForumScreen.buildLecturerOnlyPrompt(
        topicTitle: _thread?.topicTitle ?? widget.sectionTitle,
        courseTitle: widget.courseTitle,
        lecturerName: targetLecturer,
        lecturerQuestion: targetQuestion,
        toneGuide: toneGuide,
        currentDraft: _replyController.text,
        revisionInstruction: revisionInstruction,
      );

      final draft = await aiProv.generateForumReply(
        topic: prompt,
        courseName: widget.courseTitle,
        imageBytes: topicImgBytes,
        mimeType: topicImgMime,
      );
      if (!mounted) return;
      final durText =
          AiMessage.formatResponseSeconds(aiProv.lastResponseDurationMs);
      setState(() {
        _replyController.text = draft.trim();
        _lastDraftAiName = durText != null
            ? '${aiProv.lastUsedAiLabel} • $durText'
            : aiProv.lastUsedAiLabel;
      });
      if (openPreviewAfter && !widget.autoStartAiSolve && mounted) {
        await _showAiDraftPreviewSheet(
          questionPreview: targetQuestion,
          targetLabel: 'Menjawab Pertanyaan $targetLecturer',
          onRegenerate: () => _generateAiDraft(
            lecturerQuestionOverride: lecturerQuestionOverride,
            lecturerNameOverride: lecturerNameOverride,
            openPreviewAfter: false,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ThePamsToast.error(context, 'Gagal membuat draf AI: $e');
    } finally {
      if (mounted) setState(() => _isDraftingAi = false);
    }
  }


  Future<void> _openAttachment(String url) async {
    final cleanUrl = url.trim();
    final uri = Uri.tryParse(cleanUrl);
    if (uri == null || !uri.hasScheme) return;

    if (cleanUrl.toLowerCase().contains('mentari.unpam.ac.id/api/file/')) {
      final storage = context.read<StorageService>();
      ThePamsToast.info(
        context,
        'Mengunduh lampiran dari Mentari...',
        assetPath: ThePamsLottieAssets.unduhPdf,
        duration: const Duration(seconds: 2),
      );
      final result = await FileDownloadService().downloadAndOpenFile(
        url: cleanUrl,
        bearerToken: storage.getMentariToken(),
        explicitCookies: storage.getMentariCookies(),
        userAgent: storage.getRuntimeUserAgent(),
        referer: 'https://mentari.unpam.ac.id/',
      );
      if (!mounted) return;
      if (!result.isSuccess) {
        ThePamsToast.error(
          context,
          result.errorMessage ?? 'Gagal membuka lampiran berkas Mentari.',
        );
      }
      return;
    }

    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ThePamsToast.error(context, 'Gagal membuka lampiran berkas.');
    }
  }

  /// Susun daftar balasan agar balasan level 2 (`reply_level >= 2`) tampil tepat di bawah induknya (`id_parent`).
  List<({MentariForumPostModel post, bool isNested})> _buildOrderedPosts() {
    final byId = <String, MentariForumPostModel>{
      for (final p in _posts) p.id: p,
    };
    final childrenByParent = <String, List<MentariForumPostModel>>{};
    final roots = <MentariForumPostModel>[];

    for (final p in _posts) {
      final hasParentInList =
          p.replyLevel >= 2 && p.parentId.isNotEmpty && byId.containsKey(p.parentId);
      if (hasParentInList) {
        childrenByParent.putIfAbsent(p.parentId, () => []).add(p);
      } else {
        roots.add(p);
      }
    }

    final ordered = <({MentariForumPostModel post, bool isNested})>[];
    for (final root in roots) {
      ordered.add((post: root, isNested: root.replyLevel >= 2));
      final children = childrenByParent[root.id];
      if (children != null) {
        for (final child in children) {
          ordered.add((post: child, isNested: true));
        }
      }
    }
    return ordered;
  }

  void _showTopicPickerSheet() {
    final thread = _thread;
    if (thread == null || !thread.hasMultipleTopics || _isSwitchingTopic) {
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surface,
      builder: (ctx) => ForumTopicPickerSheet(
        topics: thread.topics,
        activeTopicId: thread.topicId,
        onSelectTopic: (topicId) {
          Navigator.of(ctx).pop();
          if (topicId != thread.topicId) {
            _loadForumThread(topicIdOverride: topicId);
          }
        },
      ),
    );
  }

  Widget _buildAttachmentChips(List<String> urls, AppColorTokens colors) {
    final validUrls = urls.where((u) => u.startsWith('http')).toList();
    if (validUrls.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: validUrls.asMap().entries.map((entry) {
          final idx = entry.key + 1;
          final url = entry.value;
          return ActionChip(
            visualDensity: VisualDensity.compact,
            avatar: Icon(
              Icons.attach_file_rounded,
              size: 15,
              color: colors.accent,
            ),
            label: Text(
              validUrls.length == 1 ? 'Buka Lampiran' : 'Lampiran $idx',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
            onPressed: () => _openAttachment(url),
          );
        }).toList(),
      ),
    );
  }

  void _openAiModelSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surface,
      builder: (_) => const AiModelConfigSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final orderedPosts =
        (!_isLoading && _errorMessage == null && _posts.isNotEmpty)
            ? _buildOrderedPosts()
            : const <({MentariForumPostModel post, bool isNested})>[];
    return LiquidGlassScaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _thread?.topicTitle ?? widget.module.name,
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
                      context.watch<AiProvider>().activeModel.shortName,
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
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    ThePamsRefreshIndicator(
                      onRefresh: _loadForumThread,
                      child: CustomScrollView(
                        controller: _scrollController,
                        slivers: [
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                            sliver: SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                      // Kartu Topik Dosen (Liquid Glass, fokus tombol Jawab Dosen & Buat Pertanyaan)
                  LiquidGlassSurface(
                    borderRadius: 20,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Color.lerp(
                                  colors.surface,
                                  Colors.teal,
                                  0.12,
                                )!,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.forum_rounded,
                                color: Colors.teal,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          _thread?.lecturerName ??
                                              'Dosen Pengampu',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.bold,
                                            color: colors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Color.lerp(
                                            colors.surface,
                                            Colors.teal,
                                            0.14,
                                          )!,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'Dosen',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.teal,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    _thread?.topicCreatedAt != null
                                        ? DateFormat(
                                            'EEEE, dd MMMM yyyy - HH:mm',
                                            'id_ID',
                                          ).format(_thread!.topicCreatedAt!)
                                        : widget.sectionTitle,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _resolvedTopicPrompt,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: colors.textPrimary,
                            height: 1.5,
                          ),
                        ),
                        if (_thread != null &&
                            _thread!.topicAttachmentUrls.isNotEmpty)
                          _buildAttachmentChips(
                            _thread!.topicAttachmentUrls,
                            colors,
                          ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                backgroundColor: Colors.teal,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: _isDraftingAi
                                  ? null
                                  : () {
                                      setState(() => _replyTargetPost = null);
                                      _generateAiDraft();
                                    },
                              icon: _isDraftingAi
                                  ? const SizedBox(
                                      width: 13,
                                      height: 13,
                                      child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.aiThinking),
                                    )
                                  : const Icon(
                                      Icons.reply_rounded,
                                      size: 16,
                                    ),
                              label: Text(
                                _isDraftingAi
                                    ? 'Menyusun...'
                                    : 'Jawab Dosen',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                side: BorderSide(color: colors.border),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: _isGeneratingQuestions
                                  ? null
                                  : _generateLecturerQuestions,
                              icon: _isGeneratingQuestions
                                  ? const SizedBox(
                                      width: 13,
                                      height: 13,
                                      child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.aiThinking),
                                    )
                                  : const Icon(
                                      Icons.help_outline_rounded,
                                      size: 15,
                                    ),
                              label: Text(
                                _isGeneratingQuestions
                                    ? 'Membuat...'
                                    : 'Buat Pertanyaan',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_generatedQuestions.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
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
                                    Icon(
                                      Icons.question_answer_rounded,
                                      size: 15,
                                      color: context.appColors.accent,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        _lastQuestionsAiName != null
                                            ? 'Rekomendasi Pertanyaan • ✨ $_lastQuestionsAiName'
                                            : 'Rekomendasi Pertanyaan untuk Dosen',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: colors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.close, size: 16),
                                      onPressed: () {
                                        setState(
                                            () => _generatedQuestions = []);
                                      },
                                    ),
                                  ],
                                ),
                                ..._generatedQuestions.asMap().entries.map((e) {
                                  final idx = e.key + 1;
                                  final qText = e.value;
                                  return Container(
                                    margin: const EdgeInsets.only(top: 8),
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: colors.surface,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: colors.border),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '$idx. $qText',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: colors.textPrimary,
                                            height: 1.4,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            TextButton.icon(
                                              style: TextButton.styleFrom(
                                                visualDensity:
                                                    VisualDensity.compact,
                                              ),
                                              onPressed: () {
                                                Clipboard.setData(
                                                  ClipboardData(text: qText),
                                                );
                                                ThePamsToast.info(
                                                  context,
                                                  'Pertanyaan berhasil disalin!',
                                                );
                                              },
                                              icon: const Icon(
                                                Icons.copy_rounded,
                                                size: 14,
                                              ),
                                              label: const Text(
                                                'Salin',
                                                style: TextStyle(fontSize: 11.5),
                                              ),
                                            ),
                                            ElevatedButton.icon(
                                              style: ElevatedButton.styleFrom(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                backgroundColor:
                                                    context.appColors.accent,
                                                foregroundColor: Colors.white,
                                              ),
                                              onPressed: () {
                                                setState(() {
                                                  _replyController.text = qText;
                                                });
                                              },
                                              icon: const Icon(
                                                Icons.edit_note_rounded,
                                                size: 15,
                                              ),
                                              label: const Text(
                                                'Pakai di Kotak Balasan',
                                                style: TextStyle(fontSize: 11.5),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  Text(
                    'Tanggapan Diskusi (${_posts.length})',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),

                  if (_isLoading)
                    const ShimmerSkeletonList(
                      message: 'Memuat tanggapan forum diskusi...',
                      itemCount: 3,
                      showHeaderCard: false,
                      padding: EdgeInsets.symmetric(vertical: 8),
                    )
                  else if (_errorMessage != null)
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: colors.border),
                      ),
                      child: Column(
                        children: [
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.textMuted),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: _loadForumThread,
                            child: const Text('Muat Ulang'),
                          ),
                        ],
                      ),
                    ),
                  if (!_isLoading &&
                      _errorMessage == null &&
                      _posts.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: colors.border),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const ThePamsLottie(
                            assetPath: ThePamsLottieAssets.empty,
                            size: 164,
                            repeat: true,
                            fallbackIcon: Icons.forum_outlined,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Belum ada tanggapan pada topik ini. Jadilah yang pertama menanggapi!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                                ],
                              ),
                            ),
                          ),
                          if (_activeHighlightReplyId != null &&
                              orderedPosts.any(
                                (e) => e.post.id == _activeHighlightReplyId,
                              ))
                            SliverToBoxAdapter(
                              child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.accentMuted,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: Color.lerp(
                                        colors.surface,
                                        colors.accent,
                                        0.3,
                                      )!,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.mark_chat_unread_rounded,
                                        size: 16,
                                        color: colors.accent,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Menyorot balasan untuk Anda',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: colors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      TextButton(
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                        ),
                                        onPressed: () =>
                                            _scrollToHighlightedReply(
                                          force: true,
                                        ),
                                        child: const Text(
                                          'Fokus ke Balasan',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          if (orderedPosts.isNotEmpty)
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                              sliver: SliverList.builder(
                                itemCount: orderedPosts.length,
                                itemBuilder: (ctx, index) {
                                  if (index < _minBuiltPostIndex) {
                                    _minBuiltPostIndex = index;
                                  }
                                  if (index > _maxBuiltPostIndex) {
                                    _maxBuiltPostIndex = index;
                                  }
                                  final entry = orderedPosts[index];
                                  final post = entry.post;
                                  final isNested = entry.isNested;
                                  final isHighlightedTarget =
                                      _activeHighlightReplyId != null &&
                                          post.id == _activeHighlightReplyId;
                                  final isReplyingThisPeer =
                                      _replyingPeerId == post.id;
                                  final portalForPost =
                                      context.read<AcademicPortalProvider>();
                                  final isMine =
                                      MentariNativeForumScreen.isOwnForumPost(
                                    post: post,
                                    currentNim:
                                        portalForPost.biodata.data?.nim,
                                    currentName: portalForPost
                                        .biodata.data?.namaMahasiswa,
                                  );
                                  final cardTone = PastelCardTone.of(
                                    context,
                                    post.id.hashCode.abs(),
                                  );
                                  final card = Container(
                        key: isHighlightedTarget ? _highlightCardKey : null,
                        margin: isHighlightedTarget
                            ? EdgeInsets.zero
                            : EdgeInsets.only(
                                left: isNested ? 22 : 0,
                                bottom: 10,
                              ),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cardTone.background,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (isHighlightedTarget) ...[
                              Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.accentMuted,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.mark_chat_unread_rounded,
                                      size: 12,
                                      color: colors.accent,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Balasan untuk Anda',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: colors.accent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            Row(
                              children: [
                                Builder(
                                  builder: (ctx) {
                                    final myPhoto = isMine
                                        ? ctx
                                            .watch<AcademicPortalProvider>()
                                            .studentPhotoBytes
                                        : null;
                                    return CircleAvatar(
                                      radius: 16,
                                      backgroundColor: colors.accentMuted,
                                      backgroundImage: myPhoto != null
                                          ? MemoryImage(myPhoto)
                                          : null,
                                      child: myPhoto != null
                                          ? null
                                          : Text(
                                              post.authorName.isNotEmpty
                                                  ? post.authorName[0]
                                                      .toUpperCase()
                                                  : 'M',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: colors.accent,
                                              ),
                                            ),
                                    );
                                  },
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              post.authorName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.bold,
                                                color: colors.textPrimary,
                                              ),
                                            ),
                                          ),
                                          if (post.isLecturer) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 1.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Color.lerp(
                                                  colors.surface,
                                                  Colors.teal,
                                                  0.14,
                                                )!,
                                                borderRadius:
                                                    BorderRadius.circular(5),
                                              ),
                                              child: const Text(
                                                'Dosen',
                                                style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.teal,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      Text(
                                        DateFormat(
                                          'EEEE, dd MMMM yyyy - HH:mm',
                                          'id_ID',
                                        ).format(post.createdAt),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: colors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (!isNested &&
                                    MentariNativeForumScreen.canReplyToPost(post))
                                  TextButton.icon(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    foregroundColor: post.isLecturer
                                        ? Colors.teal
                                        : AppTheme.primaryLight,
                                  ),
                                  onPressed: (isReplyingThisPeer ||
                                          _isDraftingAi)
                                      ? null
                                      : () {
                                          if (post.isLecturer) {
                                            setState(() => _replyTargetPost = post);
                                            _generateAiDraft(
                                              lecturerQuestionOverride:
                                                  post.content,
                                              lecturerNameOverride:
                                                  post.authorName,
                                            );
                                          } else {
                                            _replyToPeerPost(post);
                                          }
                                        },
                                  icon: isReplyingThisPeer
                                      ? const SizedBox(
                                          width: 13,
                                          height: 13,
                                          child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.runRex),
                                        )
                                      : const Icon(
                                          Icons.reply_rounded,
                                          size: 16,
                                        ),
                                  label: Text(
                                    isReplyingThisPeer
                                        ? 'Menyusun...'
                                        : (post.isLecturer
                                            ? 'Jawab Dosen'
                                            : 'Tanggapi Pendapat'),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (isMine) ...[
                                  const SizedBox(width: 4),
                                  _ForumPostActionIcon(
                                    icon: Icons.edit_rounded,
                                    tooltip: 'Sunting Komentar',
                                    color: AppTheme.accentGold,
                                    onTap: () => _showEditPostSheet(post),
                                  ),
                                  const SizedBox(width: 6),
                                  _ForumPostActionIcon(
                                    icon: Icons.delete_outline_rounded,
                                    tooltip: 'Hapus Komentar',
                                    color: AppTheme.dangerRed,
                                    onTap: () => _confirmDeletePost(post),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              post.content,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: colors.textPrimary,
                                height: 1.45,
                              ),
                            ),
                            if (post.attachmentUrls.isNotEmpty)
                              _buildAttachmentChips(
                                post.attachmentUrls,
                                colors,
                              ),
                            Builder(
                              builder: (_) {
                                final allImages = <String>[
                                  ...post.inlineImageUrls,
                                  for (final u in post.attachmentUrls)
                                    if (u.startsWith('http') &&
                                        !post.inlineImageUrls.contains(u))
                                      u,
                                ];
                                if (allImages.isEmpty) {
                                  return const SizedBox.shrink();
                                }
                                final headers = _buildMentariImageHeaders();
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (var imgIdx = 0;
                                        imgIdx < allImages.length;
                                        imgIdx++)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: GestureDetector(
                                          onTap: () => _openImageGallery(
                                            allImages,
                                            imgIdx,
                                          ),
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            child: Image.network(
                                              allImages[imgIdx],
                                              headers: headers,
                                              cacheWidth: 960,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  const SizedBox.shrink(),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      );
                                  if (!isHighlightedTarget) return card;
                                  return Container(
                                    margin: EdgeInsets.only(
                                      left: isNested ? 22 : 0,
                                      bottom: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(19),
                                      border: Border.all(
                                        color: colors.accent,
                                        width: 2,
                                      ),
                                      color: colors.accentMuted,
                                    ),
                                    child: card,
                                  );
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_showScrollToBottom)
              Positioned(
                right: 16,
                bottom: 16,
                child: Tooltip(
                  message: 'Ke paling bawah',
                  child: Material(
                    color: colors.accent,
                    elevation: 0,
                    shape: const CircleBorder(),
                    child: InkWell(
                      onTap: _scrollToBottom,
                      customBorder: const CircleBorder(),
                      child: const SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(
                          Icons.keyboard_double_arrow_down_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),

          // Bar pemilih topik tetap terlihat di bagian bawah (dekat jempol) saat forum punya >1 topik
          if (_thread != null && _thread!.hasMultipleTopics)
            ForumTopicSwitcherBar(
              topics: _thread!.topics,
              activeTopicId: _thread!.topicId,
              isSwitching: _isSwitchingTopic,
              onTap: _showTopicPickerSheet,
            ),

          // Sticky bottom comment composer + Quick Revision Chips + Cek Kemiripan
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_replyTargetPost != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colors.accentMuted,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Color.lerp(
                            colors.surface,
                            colors.accent,
                            0.35,
                          )!,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.subdirectory_arrow_right_rounded,
                            size: 16,
                            color: colors.accent,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _replyTargetPost!.isLecturer
                                  ? 'Menjawab ${_replyTargetPost!.authorName}'
                                  : 'Menanggapi pendapat ${_replyTargetPost!.authorName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () =>
                                setState(() => _replyTargetPost = null),
                            child: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_similarityReport != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Color.lerp(
                          colors.surface,
                          _similarityReport!.verdictColor,
                          0.12,
                        )!,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Color.lerp(
                            colors.surface,
                            _similarityReport!.verdictColor,
                            0.4,
                          )!,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            size: 15,
                            color: _similarityReport!.verdictColor,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _similarityReport!.mostSimilarAuthor != null
                                  ? '${_similarityReport!.verdictLabel} (vs ${_similarityReport!.mostSimilarAuthor})'
                                  : _similarityReport!.verdictLabel,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _similarityReport!.verdictColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_replyController.text.trim().isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (_lastDraftAiName != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.warningMuted,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: Color.lerp(
                                      colors.surface,
                                      AppTheme.accentGold,
                                      0.45,
                                    )!,
                                  ),
                                ),
                                child: Text(
                                  '✨ $_lastDraftAiName',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFB45309),
                                  ),
                                ),
                              ),
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              avatar: Icon(
                                Icons.open_in_full_rounded,
                                size: 14,
                                color: colors.accent,
                              ),
                              label: Text(
                                'Perbesar Preview',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: colors.textPrimary,
                                ),
                              ),
                              onPressed: () => _showAiDraftPreviewSheet(),
                            ),
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              avatar: const Icon(
                                Icons.fact_check_outlined,
                                size: 14,
                                color: Colors.teal,
                              ),
                              label: Text(
                                'Cek Kemiripan',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: colors.textPrimary,
                                ),
                              ),
                              onPressed: _runSimilarityCheck,
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_selectedAttachments.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: _selectedAttachments.map((att) {
                            final ext = p
                                .extension(att.name)
                                .toLowerCase()
                                .replaceFirst('.', '');
                            final isImg = _isImageFileName(att.name);
                            if (isImg) {
                              return Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  GestureDetector(
                                    onTap: () => _openLocalImagePreview(
                                      att.path,
                                      att.name,
                                    ),
                                    child: Container(
                                      width: 96,
                                      height: 64,
                                      decoration: BoxDecoration(
                                        color: colors.surfaceAlt,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: Color.lerp(
                                            colors.surfaceAlt,
                                            colors.accent,
                                            0.45,
                                          )!,
                                        ),
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(9),
                                        child: Image.file(
                                          File(att.path),
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => Center(
                                            child: Icon(
                                              Icons.image_rounded,
                                              color: colors.accent,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (!_isSending)
                                    Positioned(
                                      top: -6,
                                      right: -6,
                                      child: GestureDetector(
                                        onTap: () => setState(
                                          () => _selectedAttachments
                                              .removeWhere(
                                            (a) => a.path == att.path,
                                          ),
                                        ),
                                        child: Container(
                                          width: 20,
                                          height: 20,
                                          decoration: BoxDecoration(
                                            color: AppTheme.dangerRed,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: colors.surface,
                                              width: 1.5,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.close_rounded,
                                            size: 12,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            }
                            return InputChip(
                              visualDensity: VisualDensity.compact,
                              avatar: Icon(
                                ext == 'pdf'
                                    ? Icons.picture_as_pdf_rounded
                                    : Icons.insert_drive_file_rounded,
                                size: 15,
                                color: ext == 'pdf'
                                    ? AppTheme.dangerRed
                                    : colors.accent,
                              ),
                              label: Text(
                                '${att.name} (${MentariService.formatFileSize(att.sizeBytes)})',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: colors.textPrimary,
                                ),
                              ),
                              onDeleted: _isSending
                                  ? null
                                  : () => setState(
                                        () => _selectedAttachments.removeWhere(
                                          (a) => a.path == att.path,
                                        ),
                                      ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: 'Lampirkan File / Gambar',
                        visualDensity: VisualDensity.compact,
                        onPressed:
                            _isSending ? null : _showAttachmentPickerSheet,
                        icon: Badge(
                          isLabelVisible: _selectedAttachments.isNotEmpty,
                          label: Text('${_selectedAttachments.length}'),
                          child: Icon(
                            Icons.attach_file_rounded,
                            color: _selectedAttachments.isNotEmpty
                                ? colors.accent
                                : colors.textMuted,
                            size: 21,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Ubah Kode jadi Gambar',
                        visualDensity: VisualDensity.compact,
                        onPressed: _isSending ? null : _showCodeToImageSheet,
                        icon: Icon(
                          Icons.code_rounded,
                          color: colors.accent,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Expanded(
                        child: TextField(
                          controller: _replyController,
                          onChanged: (_) => setState(() {}),
                          maxLines: 8,
                          minLines: 2,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: 13.5,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Tulis atau sunting tanggapan diskusi...',
                            hintStyle: TextStyle(
                              color: colors.textMuted,
                              fontSize: 13.5,
                            ),
                            filled: true,
                            fillColor: colors.surfaceAlt,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: AppTheme.primaryLight,
                        child: IconButton(
                          onPressed: _isSending ? null : _sendReply,
                          icon: _isSending
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: ThePamsMiniLoader(size: 36, assetPath: ThePamsLottieAssets.submit),
                                )
                              : const Icon(
                                  Icons.send_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
            ],
          ),
          if (_isDraftingAi ||
              _isGeneratingQuestions ||
              _replyingPeerId != null)
            ThePamsAiThinkingOverlay(
              title: _isGeneratingQuestions
                  ? '${context.watch<AiProvider>().activeModel.shortName} sedang membuat pertanyaan...'
                  : '${context.watch<AiProvider>().activeModel.shortName} sedang menyusun jawaban diskusi...',
              subtitle: 'Menyesuaikan gaya bahasa & topik pertemuan Anda.',
            ),
        ],
      ),
    );
  }
}

