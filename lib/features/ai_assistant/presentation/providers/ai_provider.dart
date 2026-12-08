import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../../core/services/storage_service.dart';
import '../../data/ai_service.dart';
import '../../domain/models/ai_message_model.dart';
import '../../domain/models/paraphrase_model.dart';
import '../../domain/models/ai_model_config.dart';

class AiProvider extends ChangeNotifier {
  final AiService _aiService;
  final StorageService _storage;

  final List<AiMessage> _messages = [];
  bool _isLoading = false;
  String? _errorMessage;
  String? _selectedCourseName;

  AiProvider(this._aiService, this._storage) {
    _initWelcomeMessage();
  }

  List<AiMessage> get messages => List.unmodifiable(_messages);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get selectedCourseName => _selectedCourseName;

  AiModelOption get activeModel =>
      AiModelOption.getById(_storage.getActiveAiModelId());

  String get lastUsedAiLabel => _aiService.lastUsedAiLabel;

  int? get lastResponseDurationMs => _aiService.lastResponseDurationMs;

  bool get autoFailoverEnabled => _storage.isAiAutoFailoverEnabled();

  Future<void> setAutoFailoverEnabled(bool enabled) async {
    await _storage.setAiAutoFailoverEnabled(enabled);
    notifyListeners();
  }

  bool get roundRobinAllEnabled => _storage.isAiRoundRobinAllEnabled();

  Future<void> setRoundRobinAllEnabled(bool enabled) async {
    await _storage.setAiRoundRobinAllEnabled(enabled);
    notifyListeners();
  }

  int get installedProviderCount => AiModelOption.availableModels
      .where(
        (m) =>
            m.provider != AiProviderType.freeCloud &&
            _storage.hasProviderApiKey(m.provider),
      )
      .length;

  List<AiModelOption> get availableModels => AiModelOption.availableModels;

  bool get hasKeyForActiveModel {
    if (activeModel.provider == AiProviderType.freeCloud) return true;
    return _storage.hasProviderApiKey(activeModel.provider);
  }

  bool get hasCustomApiKey =>
      _storage.getGeminiApiKey() != null &&
      _storage.getGeminiApiKey()!.isNotEmpty;

  /// Bernilai `true` jika pengguna sudah menyimpan minimal 1 API key kustom
  /// pada salah satu provider AI (Gemini, Groq, OpenRouter, NVIDIA NIM).
  bool get hasAnyCustomApiKey => AiModelOption.availableModels.any(
        (m) =>
            m.provider != AiProviderType.freeCloud &&
            _storage.hasProviderApiKey(m.provider),
      );

  void _initWelcomeMessage() {
    _messages.add(
      AiMessage(
        id: 'welcome_msg',
        content:
            'Halo! Saya The PAMs AI. Tanyakan materi kuliah, tugas, atau soal apa saja.',
        isUser: false,
        timestamp: DateTime.now(),
        type: AiMessageType.text,
      ),
    );
  }

  Future<void> setActiveModel(String modelId) async {
    await _storage.saveActiveAiModelId(modelId);
    notifyListeners();
  }

  bool hasKeyForModel(AiModelOption option) {
    if (option.provider == AiProviderType.freeCloud) return true;
    return _storage.hasProviderApiKey(option.provider);
  }

  String getApiKeyForProvider(AiProviderType provider) {
    return _storage.getProviderApiKey(provider) ?? '';
  }

  Future<bool> validateAndSaveProviderApiKey(
    AiProviderType provider,
    String key,
  ) async {
    final clean = key.trim();
    if (clean.isEmpty) {
      await removeProviderApiKey(provider);
      return true;
    }

    final isValid = await _aiService.validateApiKey(provider, clean);
    if (isValid) {
      await _storage.saveProviderApiKey(provider, clean);
      notifyListeners();
    }
    return isValid;
  }

  Future<({bool ok, String message, String? sampleReply})>
      testProviderKeyDetailed(AiModelOption option, String key) async {
    final res = await _aiService.testProviderConnectionDetailed(option, key);
    return (ok: res.ok, message: res.message, sampleReply: res.sampleReply);
  }

  Future<({bool ok, String message, String? sampleReply})>
      validateAndSaveProviderApiKeyDetailed(
    AiModelOption option,
    String key,
  ) async {
    final clean = key.trim();
    if (clean.isEmpty) {
      await removeProviderApiKey(option.provider);
      return (
        ok: true,
        message: 'Kunci ${option.shortName} dihapus.',
        sampleReply: null,
      );
    }

    final res = await _aiService.testProviderConnectionDetailed(option, clean);
    if (res.ok) {
      await _storage.saveProviderApiKey(option.provider, clean);
      notifyListeners();
      return (ok: true, message: res.message, sampleReply: res.sampleReply);
    }
    if (res.canSaveAnyway) {
      await _storage.saveProviderApiKey(option.provider, clean);
      notifyListeners();
      return (
        ok: true,
        message: 'Kunci ${option.shortName} disimpan (Catatan: ${res.message})',
        sampleReply: null,
      );
    }
    return (ok: false, message: res.message, sampleReply: null);
  }

  Future<void> removeProviderApiKey(AiProviderType provider) async {
    await _storage.saveProviderApiKey(provider, '');
    notifyListeners();
  }

  // --- Kompatibilitas Gemini Lama ---
  Future<void> updateGeminiApiKey(String key) async {
    await _storage.saveGeminiApiKey(key);
    notifyListeners();
  }

  Future<bool> validateAndSaveApiKey(String key) async {
    return validateAndSaveProviderApiKey(AiProviderType.gemini, key);
  }

  Future<void> removeGeminiApiKey() async {
    await removeProviderApiKey(AiProviderType.gemini);
  }

  String getGeminiApiKey() {
    return _storage.getGeminiApiKey() ?? '';
  }

  void setSelectedCourse(String? course) {
    _selectedCourseName = course;
    notifyListeners();
  }

  Future<void> sendMessage(
    String text, {
    List<String>? availableCourses,
    Uint8List? imageBytes,
    String? mimeType,
  }) async {
    final query = text.trim();
    if (query.isEmpty && (imageBytes == null || imageBytes.isEmpty)) return;

    final userMsg = AiMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      content: query.isEmpty
          ? 'Tolong baca dan jawab pertanyaan pada screenshot gambar ini.'
          : query,
      isUser: true,
      timestamp: DateTime.now(),
      relatedCourseName: _selectedCourseName,
      imageBytes: imageBytes,
    );
    _messages.add(userMsg);
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final assistantMsg = await _aiService.askAssistant(
        prompt: query.isEmpty
            ? 'Analisis soal pada gambar di atas dan berikan jawaban yang benar serta alasannya.'
            : query,
        courseName: _selectedCourseName,
        availableCourses: availableCourses,
        imageBytes: imageBytes,
        mimeType: mimeType,
      );
      _messages.add(assistantMsg);
    } catch (e) {
      _errorMessage = 'Gagal memproses permintaan: $e';
      _messages.add(
        AiMessage(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content:
              'Maaf, terjadi kendala saat menghubungi asisten AI ($e). Silakan coba lagi.',
          isUser: false,
          timestamp: DateTime.now(),
        ),
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void answerQuizOption({
    required String messageId,
    required int questionIndex,
    required int selectedIndex,
  }) {
    final msgIndex = _messages.indexWhere((m) => m.id == messageId);
    if (msgIndex == -1) return;

    final msg = _messages[msgIndex];
    if (msg.quizItems == null || questionIndex >= msg.quizItems!.length) return;

    msg.quizItems![questionIndex].userSelectedIndex = selectedIndex;
    notifyListeners();
  }

  Future<String> extractPdfTextWithAi({
    required Uint8List pdfBytes,
    required String instruction,
    String? courseName,
  }) async {
    return await _aiService.extractPdfTextWithAi(
      pdfBytes: pdfBytes,
      instruction: instruction,
      courseName: courseName ?? _selectedCourseName,
    );
  }

  Future<String> generateStructuredAssignment({
    required String systemPrompt,
    required String userPrompt,
  }) async {
    return await _aiService.generateStructuredAssignment(
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
    );
  }

  Future<String> generateForumReply({
    required String topic,
    String? courseName,
    Uint8List? imageBytes,
    String? mimeType,
  }) async {
    return await _aiService.generateForumReply(
      topic: topic,
      courseName: courseName ?? _selectedCourseName,
      imageBytes: imageBytes,
      mimeType: mimeType,
    );
  }

  Future<List<String>> generateForumQuestions({
    required String topic,
    String? courseName,
  }) async {
    return await _aiService.generateForumQuestions(
      topic: topic,
      courseName: courseName ?? _selectedCourseName,
    );
  }

  Future<String> generatePeerReply({
    required String mainTopic,
    required String peerName,
    required String peerContent,
    required String toneInstruction,
    String? courseName,
  }) async {
    return await _aiService.generatePeerReply(
      mainTopic: mainTopic,
      peerName: peerName,
      peerContent: peerContent,
      toneInstruction: toneInstruction,
      courseName: courseName ?? _selectedCourseName,
    );
  }

  List<String> get lastAiErrors => _aiService.lastProviderErrors;

  Future<List<Map<String, dynamic>>> solveQuizQuestions({
    required List<Map<String, dynamic>> questions,
    String? courseName,
    String? sectionTitle,
    bool bypassCache = false,
  }) async {
    return await _aiService.solveQuizQuestions(
      questions: questions,
      courseName: courseName ?? _selectedCourseName,
      sectionTitle: sectionTitle,
      bypassCache: bypassCache,
    );
  }

  Future<Map<String, dynamic>> analyzeQuestionnaire({
    required List<Map<String, dynamic>> questions,
    String? courseName,
    bool includeFeedbackDraft = true,
  }) async {
    return await _aiService.analyzeQuestionnaire(
      questions: questions,
      courseName: courseName ?? _selectedCourseName,
      includeFeedbackDraft: includeFeedbackDraft,
    );
  }

  Future<ParaphraseResult> paraphraseText({
    required String text,
    required ParaphraseMode mode,
    bool includeCitationAdvice = false,
    String? courseName,
  }) async {
    return await _aiService.paraphraseAcademicText(
      text: text,
      mode: mode,
      includeCitationAdvice: includeCitationAdvice,
      courseName: courseName ?? _selectedCourseName,
    );
  }

  Future<String> askQuickCodeHelp({
    required String prompt,
    required String languageLabel,
  }) async {
    final systemPrompt =
        'Anda adalah asisten pemrograman senior untuk mahasiswa Ilmu Komputer & Sistem Informasi Universitas Pamulang. '
        'Jawab ringkas, jelas, dan akurat dalam Bahasa Indonesia. '
        'Setiap kali Anda membuat atau memperbaiki kode $languageLabel, WAJIB sertakan kode lengkap yang langsung bisa dijalankan '
        'di dalam SATU blok kode Markdown ```...``` tanpa menghilangkan bagian penting.';
    return await _aiService.askRawLlm(
      systemPrompt: systemPrompt,
      userPrompt: prompt,
      temperature: 0.2,
      maxOutputTokens: 2400,
      thinkingBudget: 0,
    );
  }

  void clearChat() {
    _messages.clear();
    _initWelcomeMessage();
    notifyListeners();
  }
}
