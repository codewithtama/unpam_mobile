import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../../../core/services/storage_service.dart';
import '../domain/models/ai_message_model.dart';
import '../domain/models/paraphrase_model.dart';
import '../domain/models/ai_model_config.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';
class AiService {
  static const int quizBatchSize = 3;
  static const int crossCheckThreshold = 85;
  static const int defaultChatMaxOutputTokens = 4096;
  static const int quizBatchMaxOutputTokens = 6144;
  static const Duration slotCooldownDuration = Duration(seconds: 65);

  final StorageService _storage;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 90),
      sendTimeout: const Duration(seconds: 20),
    ),
  );

  final Map<String, AiMessage> _cache = {};
  static final Map<String, DateTime> _slotCooldowns = {};
  static final Map<String, ({List<String> models, DateTime fetchedAt})>
      _discoveredModelsBySlot = {};
  final List<String> _lastProviderErrors = [];
  int _roundRobinOffset = 0;
  int _providerRoundRobinOffset = 0;
  String? _lastUsedAiLabel;
  int? _lastResponseDurationMs;

  List<String> get lastProviderErrors => List.unmodifiable(_lastProviderErrors);

  int? get lastResponseDurationMs => _lastResponseDurationMs;

  String get lastUsedAiLabel {
    final recorded = _lastUsedAiLabel?.trim() ?? '';
    if (recorded.isNotEmpty) return recorded;
    return AiModelOption.getById(_storage.getActiveAiModelId()).shortName;
  }

  void _recordUsedAi(String label) {
    final clean = label.trim();
    if (clean.isNotEmpty) {
      _lastUsedAiLabel = clean;
    }
  }

  static String? _extractServerErrorMessage(dynamic data) {
    if (data is Map) {
      final errObj = data['error'];
      if (errObj is Map && errObj['message'] != null) {
        return errObj['message'].toString().trim();
      }
      if (errObj is String && errObj.trim().isNotEmpty) {
        return errObj.trim();
      }
      if (data['message'] != null) {
        return data['message'].toString().trim();
      }
      if (data['detail'] != null) {
        return data['detail'].toString().trim();
      }
    } else if (data is String && data.trim().isNotEmpty) {
      return data.trim();
    }
    return null;
  }

  static String friendlyProviderErrorForTest(String providerLabel, Object err) =>
      _friendlyProviderError(providerLabel, err);

  static String _friendlyProviderError(String providerLabel, Object err) {
    if (err is DioException) {
      final code = err.response?.statusCode;
      final serverMsg = _extractServerErrorMessage(err.response?.data);
      final shortServerMsg = serverMsg != null && serverMsg.length > 140
          ? '${serverMsg.substring(0, 140)}...'
          : serverMsg;
      if (code == 429) {
        return '$providerLabel: kuota sedang penuh (HTTP 429).';
      }
      if (code == 401 || code == 403) {
        return '$providerLabel: kunci AI ditolak atau tidak punya akses (HTTP $code).';
      }
      if (code == 402) {
        return '$providerLabel: saldo/kredit habis (HTTP 402).';
      }
      if (code == 404) {
        return '$providerLabel: endpoint atau model tidak ditemukan (HTTP 404).';
      }
      if (code != null) {
        return shortServerMsg != null && shortServerMsg.isNotEmpty
            ? '$providerLabel (HTTP $code): $shortServerMsg'
            : '$providerLabel: error server (HTTP $code).';
      }
      if (err.type == DioExceptionType.connectionTimeout ||
          err.type == DioExceptionType.receiveTimeout ||
          err.type == DioExceptionType.sendTimeout ||
          err.type == DioExceptionType.connectionError) {
        final detail = err.message?.trim();
        return detail != null && detail.isNotEmpty
            ? '$providerLabel: koneksi gagal/timeout ($detail).'
            : '$providerLabel: koneksi internet lambat atau server tidak terjangkau.';
      }
      if (shortServerMsg != null && shortServerMsg.isNotEmpty) {
        return '$providerLabel: $shortServerMsg';
      }
    }
    return '$providerLabel: gagal dihubungi ($err).';
  }

  static String _slotKey(AiProviderType provider, String apiKey) {
    final trimmed = apiKey.trim();
    final suffix = trimmed.length > 8
        ? trimmed.substring(trimmed.length - 8)
        : trimmed;
    return '${provider.name}:$suffix';
  }

  /// Tandai API key tertentu masuk cooldown 65 detik (persis `aiRegistry.js`)
  static void markSlotCooldown(
    AiProviderType provider,
    String apiKey, {
    Duration duration = slotCooldownDuration,
  }) {
    _slotCooldowns[_slotKey(provider, apiKey)] = DateTime.now().add(duration);
  }

  /// Periksa apakah slot API key sedang dalam masa cooldown rate-limit
  static bool isSlotInCooldown(AiProviderType provider, String apiKey) {
    final key = _slotKey(provider, apiKey);
    final until = _slotCooldowns[key];
    if (until == null) return false;
    if (DateTime.now().isAfter(until)) {
      _slotCooldowns.remove(key);
      return false;
    }
    return true;
  }

  static void clearSlotCooldowns() => _slotCooldowns.clear();

  List<String> _rotatedKeyPool(List<String> pool) {
    if (pool.length <= 1) return pool;
    final start = _roundRobinOffset % pool.length;
    _roundRobinOffset = (_roundRobinOffset + 1) % 100000;
    return [...pool.sublist(start), ...pool.sublist(0, start)];
  }

  AiService(this._storage) {
    _dio.options = BaseOptions(
      connectTimeout: const Duration(seconds: 25),
      receiveTimeout: const Duration(seconds: 90),
      headers: {'Content-Type': 'application/json'},
    );
  }

  /// Memvalidasi keaslian API Key untuk setiap provider LLM (mendukung multi-key per baris seperti aiRegistry.js)
  Future<bool> validateApiKey(AiProviderType provider, String key) async {
    final pool = StorageService.parseKeyPool(key);
    if (pool.isEmpty) return false;
    final cleanKey = pool.first;

    try {
      final detectedProvider = _detectProviderFromKeyPrefix(cleanKey, provider);
      switch (detectedProvider) {
        case AiProviderType.gemini:
          const url =
              'https://generativelanguage.googleapis.com/v1beta/models';
          final res = await _dio.get<Map<String, dynamic>>(
            url,
            options: Options(
              headers: {'x-goog-api-key': cleanKey},
              sendTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          return res.statusCode == 200;

        case AiProviderType.groq:
          final res = await _dio.get<Map<String, dynamic>>(
            'https://api.groq.com/openai/v1/models',
            options: Options(
              headers: {'Authorization': 'Bearer $cleanKey'},
              sendTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          return res.statusCode == 200;

        case AiProviderType.deepseek:
          final res = await _dio.get<Map<String, dynamic>>(
            'https://api.deepseek.com/models',
            options: Options(
              headers: {'Authorization': 'Bearer $cleanKey'},
              sendTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          return res.statusCode == 200;

        case AiProviderType.claude:
          try {
            final res = await _dio.get<Map<String, dynamic>>(
              'https://api.anthropic.com/v1/models',
              options: Options(
                headers: {
                  'x-api-key': cleanKey,
                  'anthropic-version': '2023-06-01',
                },
                sendTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 15),
              ),
            );
            if (res.statusCode == 200) return true;
          } catch (err) {
            AppLogger.warn('AiService', err);
          }

          for (final testModel in [
            'claude-sonnet-5-5',
            'claude-haiku-5-5',
            'claude-3-5-haiku-20241022',
            'claude-3-haiku-20240307',
          ]) {
            try {
              final resMsg = await _dio.post<Map<String, dynamic>>(
                'https://api.anthropic.com/v1/messages',
                data: {
                  'model': testModel,
                  'max_tokens': 10,
                  'messages': [
                    {'role': 'user', 'content': 'hi'}
                  ],
                },
                options: Options(
                  headers: {
                    'x-api-key': cleanKey,
                    'anthropic-version': '2023-06-01',
                    'content-type': 'application/json',
                  },
                  sendTimeout: const Duration(seconds: 10),
                  receiveTimeout: const Duration(seconds: 15),
                ),
              );
              if (resMsg.statusCode == 200) return true;
            } catch (err) {
              AppLogger.warn('AiService', err);
            }
          }
          return false;

        case AiProviderType.openai:
          final res = await _dio.get<Map<String, dynamic>>(
            'https://api.openai.com/v1/models',
            options: Options(
              headers: {'Authorization': 'Bearer $cleanKey'},
              sendTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          return res.statusCode == 200;

        case AiProviderType.qwen:
          try {
            final res = await _dio.get<Map<String, dynamic>>(
              'https://dashscope-intl.aliyuncs.com/compatible-mode/v1/models',
              options: Options(
                headers: {'Authorization': 'Bearer $cleanKey'},
                sendTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 15),
              ),
            );
            if (res.statusCode == 200) return true;
          } catch (err) {
            AppLogger.warn('AiService', err);
          }

          final resMainland = await _dio.get<Map<String, dynamic>>(
            'https://dashscope.aliyuncs.com/compatible-mode/v1/models',
            options: Options(
              headers: {'Authorization': 'Bearer $cleanKey'},
              sendTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          return resMainland.statusCode == 200;

        case AiProviderType.openrouter:
          final res = await _dio.get<Map<String, dynamic>>(
            'https://openrouter.ai/api/v1/auth/key',
            options: Options(
              headers: {'Authorization': 'Bearer $cleanKey'},
              sendTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          return res.statusCode == 200;

        case AiProviderType.bazaarlink:
          final res = await _dio.get<Map<String, dynamic>>(
            'https://api.bazaarlink.ai/v1/models',
            options: Options(
              headers: {'Authorization': 'Bearer $cleanKey'},
              sendTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          return res.statusCode == 200;

        case AiProviderType.kimi:
          final res = await _dio.get<Map<String, dynamic>>(
            'https://api.moonshot.ai/v1/models',
            options: Options(
              headers: {'Authorization': 'Bearer $cleanKey'},
              sendTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          return res.statusCode == 200;

        case AiProviderType.freeCloud:
          return true;

        case AiProviderType.cloudflare:
          final cf = _parseCloudflareCredentials(cleanKey);
          if (cf == null) return false;
          final res = await _dio.get<Map<String, dynamic>>(
            'https://api.cloudflare.com/client/v4/accounts/${cf.accountId}/ai/models/search?per_page=1',
            options: Options(
              headers: {'Authorization': 'Bearer ${cf.token}'},
              sendTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          return res.statusCode == 200;

        default:
          final spec = _openAiCompatSpecs[provider];
          if (spec == null) return false;
          final res = await _dio.get<Map<String, dynamic>>(
            '${spec.baseUrl}/models',
            options: Options(
              headers: {'Authorization': 'Bearer $cleanKey'},
              sendTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );
          return res.statusCode == 200;
      }
    } catch (_) {
      return false;
    }
  }

  /// Menguji API key secara nyata dengan mengirim prompt singkat dan mengembalikan
  /// pesan diagnostik detail (kode HTTP, saldo, model, atau balasan tes).
  Future<({bool ok, String message, String? sampleReply, bool canSaveAnyway})>
      testProviderConnectionDetailed(
    AiModelOption option,
    String rawKey,
  ) async {
    final pool = StorageService.parseKeyPool(rawKey);
    if (pool.isEmpty) {
      return (
        ok: false,
        message: 'Kunci API masih kosong.',
        sampleReply: null,
        canSaveAnyway: false,
      );
    }
    final cleanKey = pool.first;
    try {
      final reply = await _executeModelCall(
        option: option,
        apiKey: cleanKey,
        prompt: 'Balas hanya dengan kata: OK',
        systemPromptOverride: 'Jawab singkat maksimal 3 kata.',
        temperature: 0.1,
        maxOutputTokens: 120,
        thinkingBudget: 0,
      );
      final trimmed = reply.trim();
      if (trimmed.isNotEmpty) {
        return (
          ok: true,
          message: 'Berhasil! ${option.shortName} merespons normal ("$trimmed").',
          sampleReply: trimmed,
          canSaveAnyway: true,
        );
      }
      final modelsOk = await validateApiKey(option.provider, cleanKey);
      if (modelsOk) {
        return (
          ok: true,
          message:
              'Kunci ${option.shortName} terverifikasi aktif (daftar model dapat diakses).',
          sampleReply: null,
          canSaveAnyway: true,
        );
      }
      return (
        ok: false,
        message: '${option.shortName} merespons kosong tanpa teks.',
        sampleReply: null,
        canSaveAnyway: true,
      );
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 401 || code == 403) {
        return (
          ok: false,
          message:
              '${option.shortName} menolak kunci (HTTP $code). Periksa API key atau izin akun.',
          sampleReply: null,
          canSaveAnyway: false,
        );
      }
      // Jika chat model default gagal selain 401/403, coba cek GET /models
      if (await validateApiKey(option.provider, cleanKey)) {
        return (
          ok: true,
          message:
              'Kunci ${option.shortName} valid & aktif (endpoint model OK; tes chat sempat HTTP ${code ?? "-"}).',
          sampleReply: null,
          canSaveAnyway: true,
        );
      }
      if (code == 402) {
        return (
          ok: false,
          message: '${option.shortName}: saldo/kredit habis (HTTP 402).',
          sampleReply: null,
          canSaveAnyway: true,
        );
      }
      if (code == 404) {
        return (
          ok: false,
          message:
              '${option.shortName}: endpoint atau model tidak ditemukan (HTTP 404).',
          sampleReply: null,
          canSaveAnyway: true,
        );
      }
      if (code == 429) {
        return (
          ok: false,
          message:
              '${option.shortName}: kuota sedang penuh (HTTP 429). Coba lagi sebentar.',
          sampleReply: null,
          canSaveAnyway: true,
        );
      }
      return (
        ok: false,
        message: _friendlyProviderError(option.shortName, e),
        sampleReply: null,
        canSaveAnyway: true,
      );
    } catch (e) {
      if (await validateApiKey(option.provider, cleanKey)) {
        return (
          ok: true,
          message: 'Kunci ${option.shortName} terverifikasi aktif.',
          sampleReply: null,
          canSaveAnyway: true,
        );
      }
      return (
        ok: false,
        message: '${option.shortName} gagal dihubungi: $e',
        sampleReply: null,
        canSaveAnyway: true,
      );
    }
  }

  /// Backward compatibility untuk validasi Gemini API Key
  Future<bool> validateGeminiApiKey(String key) async {
    return validateApiKey(AiProviderType.gemini, key);
  }

  /// Memproses prompt mahasiswa menggunakan model AI aktif yang dipilih
  Future<AiMessage> askAssistant({
    required String prompt,
    String? courseName,
    List<String>? availableCourses,
    Uint8List? imageBytes,
    String? mimeType,
  }) async {
    final cleanPrompt = prompt.trim();
    final hasImage = imageBytes != null && imageBytes.isNotEmpty;
    final activeModelId = _storage.getActiveAiModelId();
    final activeOption = AiModelOption.getById(activeModelId);
    final cacheKey = '${activeModelId}_${courseName ?? "all"}_${cleanPrompt.toLowerCase()}';

    // 1. Cek Cache jika teks saja (hemat waktu & kuota token)
    if (!hasImage && _cache.containsKey(cacheKey)) {
      final cached = _cache[cacheKey]!;
      _lastResponseDurationMs = 0;
      return AiMessage(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        content: cached.content,
        isUser: false,
        timestamp: DateTime.now(),
        type: cached.type,
        quizItems: cached.quizItems,
        relatedCourseName: cached.relatedCourseName,
        responseDurationMs: 0,
        providerLabel: cached.providerLabel ?? lastUsedAiLabel,
      );
    }

    final sw = Stopwatch()..start();
    final rawMessage = await _askAssistantNetwork(
      cleanPrompt: cleanPrompt,
      hasImage: hasImage,
      activeOption: activeOption,
      cacheKey: cacheKey,
      courseName: courseName,
      availableCourses: availableCourses,
      imageBytes: imageBytes,
      mimeType: mimeType,
    );
    sw.stop();
    final elapsedMs = sw.elapsedMilliseconds;
    _lastResponseDurationMs = elapsedMs;
    return rawMessage.copyWith(
      responseDurationMs: elapsedMs,
      providerLabel: rawMessage.providerLabel ?? lastUsedAiLabel,
    );
  }

  /// Mengembalikan daftar provider AI ber-API-key yang terpasang dengan urutan
  /// rotasi Round-Robin agar seluruh AI terpasang mendapat giliran yang adil.
  List<AiModelOption> getRotatedInstalledOptions({
    Set<AiProviderType> excludeProviders = const {},
    bool requireVision = false,
  }) {
    final installed = AiModelOption.availableModels.where((option) {
      if (option.provider == AiProviderType.freeCloud) return false;
      if (excludeProviders.contains(option.provider)) return false;
      if (requireVision && !option.supportsVision) return false;
      return _storage.getProviderKeyPool(option.provider).isNotEmpty;
    }).toList();

    if (installed.isEmpty) return const [];
    final start = _providerRoundRobinOffset % installed.length;
    _providerRoundRobinOffset = (_providerRoundRobinOffset + 1) % 100000;
    return [
      ...installed.sublist(start),
      ...installed.sublist(0, start),
    ];
  }

  Future<AiMessage> _askAssistantNetwork({
    required String cleanPrompt,
    required bool hasImage,
    required AiModelOption activeOption,
    required String cacheKey,
    String? courseName,
    List<String>? availableCourses,
    Uint8List? imageBytes,
    String? mimeType,
  }) async {
    final strictMode = !_storage.isAiAutoFailoverEnabled();
    final roundRobinAll = _storage.isAiRoundRobinAllEnabled();

    // Jika pengguna memilih Cloud AI gratis secara eksplisit, langsung ke Cloud AI
    if (activeOption.provider == AiProviderType.freeCloud) {
      if (hasImage) {
        final geminiKey = _storage.getGeminiApiKey();
        if (geminiKey != null && geminiKey.isNotEmpty) {
          final msg = await _askGemini(
            apiKey: geminiKey,
            prompt: cleanPrompt,
            courseName: courseName,
            imageBytes: imageBytes,
            mimeType: mimeType,
          );
          _recordUsedAi('Gemini');
          return msg;
        }
        return AiMessage(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content:
              '[Screenshot Gambar Diterima]\n\n'
              'Untuk membaca dan menganalisis soal kuis langsung dari screenshot gambar menggunakan Vision OCR, silakan masukkan API Key Gemini atau Claude Anda di menu pengaturan model (ikon kunci / model di kanan atas).\n\n'
              'Catatan: Untuk pertanyaan berupa teks atau soal yang diekstrak langsung dari web portal LMS, Anda dapat langsung bertanya tanpa memerlukan API Key!',
          isUser: false,
          timestamp: DateTime.now(),
          relatedCourseName: courseName,
        );
      }

      final result = await _askFreeCloudAi(
        prompt: cleanPrompt,
        courseName: courseName,
        allowInstalledKeyFallback: false,
      );
      _recordUsedAi('Cloud AI');
      _cache[cacheKey] = result;
      return result;
    }

    // Susun urutan kandidat provider:
    // - Mode Round-Robin Semua AI: semua provider terpasang berputar adil di setiap request.
    // - Mode AI Utama: activeOption di posisi #1, lalu failover memutar semua provider terpasang lain.
    final candidates = <AiModelOption>[];
    if (roundRobinAll) {
      candidates.addAll(
        getRotatedInstalledOptions(requireVision: hasImage),
      );
      if (candidates.isEmpty && !hasImage) {
        candidates.addAll(getRotatedInstalledOptions());
      }
    }

    if (candidates.isEmpty) {
      if (_storage.getProviderKeyPool(activeOption.provider).isNotEmpty) {
        candidates.add(activeOption);
      }
      if (!strictMode) {
        candidates.addAll(
          getRotatedInstalledOptions(
            excludeProviders: {activeOption.provider},
            requireVision: hasImage,
          ),
        );
      }
    }

    // Jika input berupa gambar dan tidak ada provider Vision di kandidat, pinjam Gemini Vision bila ada
    if (hasImage && candidates.every((opt) => !opt.supportsVision)) {
      final geminiKey = _storage.getGeminiApiKey();
      if (geminiKey != null && geminiKey.isNotEmpty && !strictMode) {
        final msg = await _askGemini(
          apiKey: geminiKey,
          prompt: cleanPrompt,
          courseName: courseName,
          imageBytes: imageBytes,
          mimeType: mimeType,
        );
        _recordUsedAi('Gemini');
        return msg;
      }
      if (candidates.isNotEmpty && !candidates.first.supportsVision) {
        return AiMessage(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content:
              'Model ${candidates.first.name} berfokus pada penalaran teks murni dan belum mendukung input gambar screenshot secara langsung.\n\n'
              '💡 Saran: Untuk menganalisis screenshot soal kuis dengan Vision OCR, pilih atau pasang model yang mendukung gambar (seperti Google Gemini, OpenRouter, NVIDIA NIM, atau Claude).',
          isUser: false,
          timestamp: DateTime.now(),
          relatedCourseName: courseName,
        );
      }
    }

    String? rateLimitNotice;
    DioException? lastDioErr;
    Object? lastErr;
    AiModelOption? failedPrimary;

    for (final option in candidates) {
      if (hasImage && !option.supportsVision) continue;
      final pool = _rotatedKeyPool(_storage.getProviderKeyPool(option.provider));
      for (final candidateKey in pool) {
        if (isSlotInCooldown(option.provider, candidateKey)) continue;
        try {
          final resultText = await _executeModelCall(
            option: option,
            apiKey: candidateKey,
            prompt: cleanPrompt,
            courseName: courseName,
            imageBytes: imageBytes,
            mimeType: mimeType,
          );
          final content = rateLimitNotice != null && option.provider != activeOption.provider
              ? '$rateLimitNotice${resultText.trim()}'
              : resultText;
          final msg = _parseQuizAndBuildMessage(
            content,
            courseName,
            allowQuizCards: isQuizGenerationRequest(cleanPrompt),
          ).copyWith(providerLabel: option.shortName);
          if (!hasImage) _cache[cacheKey] = msg;
          return msg;
        } on DioException catch (e) {
          lastDioErr = e;
          failedPrimary ??= option;
          final code = e.response?.statusCode;
          if (code == 429) {
            markSlotCooldown(option.provider, candidateKey);
            rateLimitNotice ??=
                '[Info] Batas kuota ${option.shortName} (Rate Limit 429) tercapai, otomatis dialihkan ke AI lain.\n\n';
          }
          if (strictMode && !roundRobinAll && option.provider == activeOption.provider) {
            if (code == 401 || code == 403) {
              return AiMessage(
                id: DateTime.now().millisecondsSinceEpoch.toString(),
                content:
                    '[Error] API Key ${option.shortName} Ditolak ($code)\n\n'
                    'Kunci API yang tersimpan tidak valid atau saldo akun habis. Silakan periksa kunci API Anda melalui tombol pengaturan model.',
                isUser: false,
                timestamp: DateTime.now(),
                relatedCourseName: courseName,
              );
            }
            return AiMessage(
              id: DateTime.now().millisecondsSinceEpoch.toString(),
              content:
                  '[Error ${option.shortName}] ${_friendlyProviderError(option.shortName, e)}'
                  '${code != null ? " (HTTP $code)" : ""}\n\n'
                  'Mode "Kunci ke AI Terpilih" aktif sehingga tidak dialihkan ke AI lain.',
              isUser: false,
              timestamp: DateTime.now(),
              relatedCourseName: courseName,
            );
          }
          AppLogger.warn('AiService', '${option.shortName} error ($code): $e');
        } catch (e) {
          lastErr = e;
          failedPrimary ??= option;
          if (strictMode && !roundRobinAll && option.provider == activeOption.provider) {
            return AiMessage(
              id: DateTime.now().millisecondsSinceEpoch.toString(),
              content:
                  '[Error ${option.shortName}] $e\n\n'
                  'Mode "Kunci ke AI Terpilih" aktif sehingga tidak dialihkan ke AI lain.',
              isUser: false,
              timestamp: DateTime.now(),
              relatedCourseName: courseName,
            );
          }
          AppLogger.warn('AiService', '${option.shortName} error: $e');
        }
      }
      if (strictMode && !roundRobinAll) break;
    }

    if (hasImage) {
      final errDetail = lastDioErr != null
          ? _friendlyProviderError(failedPrimary?.shortName ?? 'Vision', lastDioErr)
          : (lastErr?.toString() ?? 'Semua provider Vision sedang sibuk atau belum terpasang.');
      return AiMessage(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        content: 'Terjadi kendala saat menganalisis gambar: $errDetail',
        isUser: false,
        timestamp: DateTime.now(),
        relatedCourseName: courseName,
      );
    }

    final result = await _askFreeCloudAi(
      prompt: cleanPrompt,
      courseName: courseName,
      rateLimitNotice: rateLimitNotice,
      allowInstalledKeyFallback: false,
    );
    _recordUsedAi('Cloud AI');
    _cache[cacheKey] = result;
    return result;
  }

  /// Eksekutor panggilan API ke masing-masing provider LLM
  Future<String> _executeModelCall({
    required AiModelOption option,
    required String apiKey,
    required String prompt,
    String? systemPromptOverride,
    String? courseName,
    Uint8List? imageBytes,
    String? mimeType,
    double temperature = 0.4,
    int maxOutputTokens = defaultChatMaxOutputTokens,
    bool jsonMode = false,
    int thinkingBudget = 256,
  }) async {
    final result = await _executeModelCallInternal(
      option: option,
      apiKey: apiKey,
      prompt: prompt,
      systemPromptOverride: systemPromptOverride,
      courseName: courseName,
      imageBytes: imageBytes,
      mimeType: mimeType,
      temperature: temperature,
      maxOutputTokens: maxOutputTokens,
      jsonMode: jsonMode,
      thinkingBudget: thinkingBudget,
    );
    _recordUsedAi(option.shortName);
    return result;
  }

  Future<String> _executeModelCallInternal({
    required AiModelOption option,
    required String apiKey,
    required String prompt,
    String? systemPromptOverride,
    String? courseName,
    Uint8List? imageBytes,
    String? mimeType,
    double temperature = 0.4,
    int maxOutputTokens = defaultChatMaxOutputTokens,
    bool jsonMode = false,
    int thinkingBudget = 256,
  }) async {
    final quizHint = isQuizGenerationRequest(prompt)
        ? 'Sertakan 2-3 soal pilihan ganda di akhir dengan format JSON khusus dalam tag ```json_quiz [{"question": "...", "options": ["A. ...", "B. ...", "C. ...", "D. ..."], "correctIndex": 0, "explanation": "..."}] ```. '
        : 'JANGAN membuat latihan soal pilihan ganda atau blok ```json_quiz``` kecuali diminta secara eksplisit. ';
    final systemPrompt = systemPromptOverride ??
        'Anda adalah UNPAM AI, asisten akademik cerdas untuk mahasiswa Universitas Pamulang. '
            'Jawab pertanyaan atau tugas mahasiswa secara tepat, mendalam, akurat, to-the-point, dan edukatif dalam Bahasa Indonesia yang profesional dan ramah. '
            'Jika pertanyaan adalah soal kuis pilihan ganda, sebutkan opsi jawaban yang benar secara tegas di awal, kemudian berikan pembahasan rasional dan konsep dasarnya. '
            'Jika pertanyaan adalah tugas pemrograman, berikan kode solusi yang bersih, modular, aman, dan siap dijalankan beserta penjelasannya. '
            '$quizHint'
            'Konteks Mata Kuliah: ${courseName ?? "Umum / Universitas Pamulang"}.';

    switch (option.provider) {
      case AiProviderType.gemini:
        final geminiMsg = await _askGemini(
          apiKey: apiKey,
          prompt: prompt,
          systemPromptOverride: systemPromptOverride,
          courseName: courseName,
          imageBytes: imageBytes,
          mimeType: mimeType,
          temperature: temperature,
          maxOutputTokens: maxOutputTokens,
          jsonMode: jsonMode,
          thinkingBudget: thinkingBudget,
        );
        return geminiMsg.content;

      case AiProviderType.groq:
        final groqModels = await _resolveModelsForProvider(
          AiProviderType.groq,
          apiKey,
        );
        DioException? lastGroqErr;
        for (final m in groqModels) {
          try {
            return await _callOpenAiCompatible(
              url: 'https://api.groq.com/openai/v1/chat/completions',
              apiKey: apiKey,
              model: m,
              systemPrompt: systemPrompt,
              userPrompt: prompt,
              temperature: temperature,
              maxOutputTokens: maxOutputTokens,
              jsonMode: jsonMode,
            );
          } on DioException catch (e) {
            lastGroqErr = e;
            final code = e.response?.statusCode;
            if (code == 401 || code == 403) rethrow;
            // Di Groq, limit 429 berlaku per model — lanjut coba model aktif lain
            continue;
          }
        }
        if (lastGroqErr != null) throw lastGroqErr;
        throw Exception('GroqCloud tidak memberikan respons');

      case AiProviderType.deepseek:
        final modelsToTry = await _resolveModelsForProvider(
          AiProviderType.deepseek,
          apiKey,
        );
        DioException? lastDeepseekErr;
        for (final m in modelsToTry) {
          try {
            return await _callOpenAiCompatible(
              url: 'https://api.deepseek.com/chat/completions',
              apiKey: apiKey,
              model: m,
              systemPrompt: systemPrompt,
              userPrompt: prompt,
              temperature: temperature,
              maxOutputTokens: maxOutputTokens,
              jsonMode: jsonMode,
            );
          } on DioException catch (e) {
            lastDeepseekErr = e;
            final code = e.response?.statusCode;
            if (code == 401 || code == 403) rethrow;
            continue;
          }
        }
        if (lastDeepseekErr != null) throw lastDeepseekErr;
        throw Exception('DeepSeek tidak memberikan respons');

      case AiProviderType.claude:
        final claudeModels = await _resolveModelsForProvider(
          AiProviderType.claude,
          apiKey,
        );
        DioException? lastClaudeErr;
        for (final m in claudeModels) {
          try {
            return await _callClaude(
              apiKey: apiKey,
              model: m,
              systemPrompt: systemPrompt,
              userPrompt: prompt,
              imageBytes: imageBytes,
              mimeType: mimeType,
              temperature: temperature,
              maxOutputTokens: maxOutputTokens,
              jsonMode: jsonMode,
            );
          } on DioException catch (e) {
            lastClaudeErr = e;
            final code = e.response?.statusCode;
            if (code == 401 || code == 403) rethrow;
            continue;
          }
        }
        if (lastClaudeErr != null) throw lastClaudeErr;
        throw Exception('Anthropic Claude tidak memberikan respons');

      case AiProviderType.qwen:
        final endpoints = [
          'https://dashscope-intl.aliyuncs.com/compatible-mode/v1/chat/completions',
          'https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions',
        ];
        DioException? lastQwenErr;
        for (final url in endpoints) {
          final qwenModelsToTry = await _resolveModelsForProvider(
            AiProviderType.qwen,
            apiKey,
            qwenEndpoint: url,
          );
          for (final m in qwenModelsToTry) {
            try {
              return await _callOpenAiCompatible(
                url: url,
                apiKey: apiKey,
                model: m,
                systemPrompt: systemPrompt,
                userPrompt: prompt,
                temperature: temperature,
                maxOutputTokens: maxOutputTokens,
                jsonMode: jsonMode,
              );
            } on DioException catch (e) {
              lastQwenErr = e;
              final code = e.response?.statusCode;
              if (code == 401 || code == 403) {
                // Mungkin region akun berbeda (intl vs mainland), coba endpoint berikutnya
                break;
              }
              continue;
            }
          }
        }
        if (lastQwenErr != null) throw lastQwenErr;
        throw Exception('Qwen tidak memberikan respons');

      case AiProviderType.openai:
        final openaiModelsToTry = await _resolveModelsForProvider(
          AiProviderType.openai,
          apiKey,
        );
        DioException? lastOpenAiErr;
        for (final m in openaiModelsToTry) {
          try {
            return await _callOpenAiWithVision(
              url: 'https://api.openai.com/v1/chat/completions',
              apiKey: apiKey,
              model: m,
              systemPrompt: systemPrompt,
              userPrompt: prompt,
              imageBytes: imageBytes,
              mimeType: mimeType,
              temperature: temperature,
              maxOutputTokens: maxOutputTokens,
              jsonMode: jsonMode,
            );
          } on DioException catch (e) {
            lastOpenAiErr = e;
            final code = e.response?.statusCode;
            if (code == 401 || code == 403) rethrow;
            continue;
          }
        }
        if (lastOpenAiErr != null) throw lastOpenAiErr;
        throw Exception('OpenAI tidak memberikan respons');

      case AiProviderType.openrouter:
        final openrouterModelsToTry = await _resolveModelsForProvider(
          AiProviderType.openrouter,
          apiKey,
        );
        DioException? lastOpenRouterErr;
        var onlyFreeAfter402 = false;
        for (final m in openrouterModelsToTry) {
          if (onlyFreeAfter402 && !m.endsWith(':free')) continue;
          try {
            return await _callOpenAiWithVision(
              url: 'https://openrouter.ai/api/v1/chat/completions',
              apiKey: apiKey,
              model: m,
              systemPrompt: systemPrompt,
              userPrompt: prompt,
              imageBytes: imageBytes,
              mimeType: mimeType,
              temperature: temperature,
              maxOutputTokens: maxOutputTokens,
              jsonMode: jsonMode,
              extraHeaders: {
                'HTTP-Referer': 'https://mentari.unpam.ac.id',
                'X-Title': 'The PAMs',
              },
            );
          } on DioException catch (e) {
            lastOpenRouterErr = e;
            final code = e.response?.statusCode;
            if (code == 401 || code == 403) rethrow;
            if (code == 402) {
              // Saldo OpenRouter kosong — otomatis lompat ke daftar model gratis (:free)
              onlyFreeAfter402 = true;
            }
            // Pada OpenRouter, limit 429 berlaku per model — lanjut coba model lain
            continue;
          }
        }
        if (lastOpenRouterErr != null) throw lastOpenRouterErr;
        throw Exception('OpenRouter tidak memberikan respons');

      case AiProviderType.bazaarlink:
        final bazaarModelsToTry = await _resolveModelsForProvider(
          AiProviderType.bazaarlink,
          apiKey,
        );
        DioException? lastBazaarErr;
        var onlyBazaarFreeAfter402 = false;
        for (final m in bazaarModelsToTry) {
          final isFree = m.endsWith('-free') || m.endsWith(':free');
          if (onlyBazaarFreeAfter402 && !isFree) continue;
          try {
            return await _callOpenAiWithVision(
              url: 'https://api.bazaarlink.ai/v1/chat/completions',
              apiKey: apiKey,
              model: m,
              systemPrompt: systemPrompt,
              userPrompt: prompt,
              imageBytes: imageBytes,
              mimeType: mimeType,
              temperature: temperature,
              maxOutputTokens: maxOutputTokens,
              jsonMode: jsonMode,
            );
          } on DioException catch (e) {
            lastBazaarErr = e;
            final code = e.response?.statusCode;
            if (code == 401 || code == 403) rethrow;
            if (code == 402) {
              onlyBazaarFreeAfter402 = true;
            }
            continue;
          }
        }
        if (lastBazaarErr != null) throw lastBazaarErr;
        throw Exception('BazaarLink tidak memberikan respons');

      case AiProviderType.kimi:
        final kimiModelsToTry = await _resolveModelsForProvider(
          AiProviderType.kimi,
          apiKey,
        );
        DioException? lastKimiErr;
        for (final m in kimiModelsToTry) {
          try {
            return await _callOpenAiCompatible(
              url: 'https://api.moonshot.ai/v1/chat/completions',
              apiKey: apiKey,
              model: m,
              systemPrompt: systemPrompt,
              userPrompt: prompt,
              temperature: temperature,
              maxOutputTokens: maxOutputTokens,
              jsonMode: jsonMode,
            );
          } on DioException catch (e) {
            lastKimiErr = e;
            final code = e.response?.statusCode;
            if (code == 401 || code == 403) rethrow;
            continue;
          }
        }
        if (lastKimiErr != null) throw lastKimiErr;
        throw Exception('Kimi tidak memberikan respons');

      case AiProviderType.freeCloud:
        final cloudMsg = await _askFreeCloudAi(
          prompt: prompt,
          courseName: courseName,
        );
        return cloudMsg.content;

      case AiProviderType.cloudflare:
        final cf = _parseCloudflareCredentials(apiKey);
        if (cf == null) {
          throw Exception(
            'Format kunci Cloudflare harus ACCOUNT_ID|API_TOKEN.',
          );
        }
        final cfUrl =
            'https://api.cloudflare.com/client/v4/accounts/${cf.accountId}/ai/v1/chat/completions';
        final cfModels = await _resolveModelsForProvider(
          AiProviderType.cloudflare,
          apiKey,
        );
        DioException? lastCfErr;
        for (final m in cfModels) {
          try {
            return await _callOpenAiCompatible(
              url: cfUrl,
              apiKey: cf.token,
              model: m,
              systemPrompt: systemPrompt,
              userPrompt: prompt,
              temperature: temperature,
              maxOutputTokens: maxOutputTokens,
              jsonMode: jsonMode,
            );
          } on DioException catch (e) {
            lastCfErr = e;
            final code = e.response?.statusCode;
            if (code == 401 || code == 403) rethrow;
            continue;
          }
        }
        if (lastCfErr != null) throw lastCfErr;
        throw Exception('Cloudflare Workers AI tidak memberikan respons');

      default:
        final compatProvider = option.provider;
        final spec = _openAiCompatSpecs[compatProvider];
        if (spec == null) {
          throw Exception('Provider AI ${compatProvider.name} belum dikonfigurasi');
        }
        final compatModels = await _resolveModelsForProvider(compatProvider, apiKey);
        DioException? lastCompatErr;
        var onlyFreeAfter402 = false;
        for (final m in compatModels) {
          final isFree = m.endsWith(':free') || m.endsWith('-free');
          if (spec.freeOnlyOn402 && onlyFreeAfter402 && !isFree) continue;
          try {
            if (spec.supportsVision) {
              return await _callOpenAiWithVision(
                url: '${spec.baseUrl}/chat/completions',
                apiKey: apiKey,
                model: m,
                systemPrompt: systemPrompt,
                userPrompt: prompt,
                imageBytes: imageBytes,
                mimeType: mimeType,
                temperature: temperature,
                maxOutputTokens: maxOutputTokens,
                jsonMode: jsonMode,
              );
            }
            return await _callOpenAiCompatible(
              url: '${spec.baseUrl}/chat/completions',
              apiKey: apiKey,
              model: m,
              systemPrompt: systemPrompt,
              userPrompt: prompt,
              temperature: temperature,
              maxOutputTokens: maxOutputTokens,
              jsonMode: jsonMode,
            );
          } on DioException catch (e) {
            lastCompatErr = e;
            final code = e.response?.statusCode;
            if (code == 401 || code == 403) rethrow;
            if (code == 402 && spec.freeOnlyOn402) {
              onlyFreeAfter402 = true;
            }
            continue;
          }
        }
        if (lastCompatErr != null) throw lastCompatErr;
        throw Exception('${compatProvider.name} tidak memberikan respons');
    }
  }

  // --- Implementasi Protokol Provider Khusus ---

  AiProviderType _detectProviderFromKeyPrefix(
    String key,
    AiProviderType fallback,
  ) {
    final k = key.trim();
    if (k.startsWith('gsk_')) return AiProviderType.groq;
    if (k.startsWith('sk-or-')) return AiProviderType.openrouter;
    if (k.startsWith('AIza')) return AiProviderType.gemini;
    if (k.startsWith('sk-ant-')) return AiProviderType.claude;
    return fallback;
  }

  static const List<String> _geminiCandidateModels = [
    'gemini-3-flash-preview',
    'gemini-3.5-flash',
    'gemini-3.6-flash',
    'gemini-3.5-flash-lite',
    'gemini-3.8-flash',
    'gemini-3.1-pro-preview',
  ];

  static const List<String> _groqCandidateModels = [
    'llama-3.3-70b-versatile',
    'qwen/qwen3-32b',
    'openai/gpt-oss-120b',
    'llama-3.1-8b-instant',
  ];

  static const List<String> _claudeCandidateModels = [
    'claude-sonnet-4-5',
    'claude-haiku-4-5',
    'claude-sonnet-4-20250514',
    'claude-sonnet-5-5',
    'claude-haiku-5-5',
    'claude-3-7-sonnet-20250219',
    'claude-3-5-sonnet-20241022',
    'claude-3-5-haiku-20241022',
  ];

  static const List<String> _deepseekCandidateModels = [
    'deepseek-chat',
    'deepseek-reasoner',
    'deepseek-v4-flash',
    'deepseek-v4-pro',
  ];

  static const List<String> _qwenCandidateModels = [
    'qwen-max',
    'qwen-plus',
    'qwen-turbo',
    'qwen3.8-max',
    'qwen3.7-max',
  ];

  static const List<String> _openaiCandidateModels = [
    'gpt-4o-mini',
    'gpt-4o',
    'gpt-5-mini',
    'gpt-5',
    'gpt-4.5-turbo',
    'o3-mini',
    'o1-mini',
  ];

  static const List<String> _openrouterCandidateModels = [
    'deepseek/deepseek-chat',
    'meta-llama/llama-3.3-70b-instruct:free',
    'deepseek/deepseek-r1:free',
    'mistralai/mistral-7b-instruct:free',
    'qwen/qwen-2.5-72b-instruct',
    'openai/gpt-4o-mini',
  ];

  static const List<String> _bazaarlinkCandidateModels = [
    'deepseek/deepseek-flash-free',
    'openai/gpt-4o-mini',
    'deepseek/deepseek-chat',
    'google/gemini-2.0-flash-001',
  ];

  static const List<String> _kimiCandidateModels = [
    'kimi-k2',
    'kimi-k2-turbo-preview',
    'kimi-k3',
    'kimi-latest',
  ];

  static ({String accountId, String token})? _parseCloudflareCredentials(
    String raw,
  ) {
    final clean = raw.trim();
    final sep = clean.contains('|') ? '|' : (clean.contains(':') ? ':' : null);
    if (sep == null) return null;
    final idx = clean.indexOf(sep);
    final accountId = clean.substring(0, idx).trim();
    final token = clean.substring(idx + 1).trim();
    if (accountId.isEmpty || token.isEmpty) return null;
    return (accountId: accountId, token: token);
  }

  static const Map<AiProviderType, ({String baseUrl, List<String> defaultModels, bool supportsVision, bool freeOnlyOn402})>
      _openAiCompatSpecs = {
    AiProviderType.mistral: (
      baseUrl: 'https://api.mistral.ai/v1',
      defaultModels: ['mistral-large-3', 'ministral-3-14b', 'ministral-3-8b', 'ministral-3-3b'],
      supportsVision: true,
      freeOnlyOn402: false,
    ),
    AiProviderType.xai: (
      baseUrl: 'https://api.x.ai/v1',
      defaultModels: ['grok-2', 'grok-2-mini'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.cohere: (
      baseUrl: 'https://api.cohere.com/compatibility/v1',
      defaultModels: ['command-a-03-2025', 'command-a-reasoning-08-2025', 'c4ai-aya-expanse-32b', 'command-a-vision-07-2025'],
      supportsVision: true,
      freeOnlyOn402: false,
    ),
    AiProviderType.nvidiaNim: (
      baseUrl: 'https://integrate.api.nvidia.com/v1',
      defaultModels: ['deepseek-ai-deepseek-v4-1-flash', 'moonshotai-kimi-k3-1-pro', 'minimaxai-minimax-m3-1-flash', 'nemotron-3-5-super-vl-120b-a12b'],
      supportsVision: true,
      freeOnlyOn402: false,
    ),
    AiProviderType.ollamaCloud: (
      baseUrl: 'https://ollama.com/v1',
      defaultModels: ['deepseek-v4-pro', 'minimax-m3'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.zhipu: (
      baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
      defaultModels: ['glm-4.7-flash', 'glm-4.5-flash', 'glm-4-5-air', 'glm-4.6v-flash'],
      supportsVision: true,
      freeOnlyOn402: false,
    ),
    AiProviderType.siliconflow: (
      baseUrl: 'https://api.siliconflow.cn/v1',
      defaultModels: ['XingChenAGI/Xing4.0-29B', 'tencent/Hunyuan-MT-7B'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.modelscope: (
      baseUrl: 'https://api-inference.modelscope.cn/v1',
      defaultModels: ['Qwen/Qwen3.5-27B', 'Qwen/Qwen3.5-35B-A3B', 'glm-5-1', 'minimax-m3'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.ovhcloud: (
      baseUrl: 'https://oai.endpoints.kepler.ai.cloud.ovh.net/v1',
      defaultModels: ['Qwen3.8-27B', 'Qwen3.6-27B', 'Qwen3.5-397B-A17B', 'Qwen3.5-9B'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.kiloCode: (
      baseUrl: 'https://api.kilo.ai/api/gateway',
      defaultModels: ['nvidia/nemotron-3-ultra-550b-a55b:free', 'nvidia/nemotron-3.5-lightning:free', 'nvidia/nemotron-3.5-super-vl:free', 'reflection-beam-free'],
      supportsVision: true,
      freeOnlyOn402: true,
    ),
    AiProviderType.llm7: (
      baseUrl: 'https://api.llm7.io/v1',
      defaultModels: ['deepseek-v4-pro', 'glm-5-3-flash', 'glm-5-2', 'minimax-m3'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.aionLabs: (
      baseUrl: 'https://api.aionlabs.ai/v1',
      defaultModels: ['aion-labs/aion-3.0', 'aion-labs/aion-3.0-mini', 'aion-labs/aion-2.0', 'aion-labs/aion-rp-llama-3.1-8b'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.axforge: (
      baseUrl: 'https://api.axforge.ai/v1',
      defaultModels: ['glm-5.3-flash', 'qwen3.8-flash-next', 'mimo-v2.6-flash', 'qwen3.8-27b'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.chutes: (
      baseUrl: 'https://llm.chutes.ai/v1',
      defaultModels: ['deepseek-r1', 'llama-3-1-70b'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.glhf: (
      baseUrl: 'https://glhf.chat/api/openai/v1',
      defaultModels: ['llama-3-1-70b', 'mixtral-8x7b'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.gonkaBroker: (
      baseUrl: 'https://proxy.gonkabroker.com/v1',
      defaultModels: ['deepseek-ai/DeepSeek-V4-Flash-0731', 'zai-org/GLM-5.3-Flash', 'MiniMaxAI/MiniMax-M2.7'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.opencodeZen: (
      baseUrl: 'https://opencode.ai/zen/v1',
      defaultModels: ['deepseek-v4-flash', 'deepseek-v4-1-flash', 'deepseek-v4-pro', 'glm-5-2'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.runcrate: (
      baseUrl: 'https://api.runcrate.ai/v1',
      defaultModels: ['deepseek-ai/DeepSeek-V4.1-Flash', 'Qwen/Qwen3.8-Flash', 'zai-org/GLM-5.3-Flash', 'zai-org/GLM-5.3'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.agnes: (
      baseUrl: 'https://api.agnes-ai.com/v1',
      defaultModels: ['agnes-3-0-flash', 'agnes-2-5-flash'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
    AiProviderType.cline: (
      baseUrl: 'https://api.cline.bot/v1',
      defaultModels: ['cline-free-nemotron-3-5-super-vl', 'nemotron-3-5-lightning'],
      supportsVision: true,
      freeOnlyOn402: true,
    ),
    AiProviderType.perch: (
      baseUrl: 'https://api.perch.ai/v1',
      defaultModels: ['deepseek-v4-1-flash-1017', 'glm-5-3-flash', 'crouton-alpha'],
      supportsVision: false,
      freeOnlyOn402: false,
    ),
  };

  static const List<String> _cloudflareCandidateModels = [
    '@cf/google/gemma-4-26b-a4b-it',
    '@cf/meta/llama-4-scout-17b-16e-instruct',
    '@cf/zai-org/glm-4.7-flash',
    '@cf/mistralai/mistral-small-3.1-24b-instruct',
  ];

  String _extractGeminiAnswerText(Map<String, dynamic>? data) {
    if (data == null) return '';
    final candidates = data['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) return '';
    final first = candidates.first;
    if (first is! Map) return '';
    final content = first['content'];
    if (content is! Map) return '';
    final parts = content['parts'] as List<dynamic>?;
    if (parts == null || parts.isEmpty) return '';

    final nonThoughtTexts = <String>[];
    final allTexts = <String>[];
    for (final p in parts) {
      if (p is Map && p['text'] != null) {
        final t = p['text'].toString().trim();
        if (t.isNotEmpty) {
          allTexts.add(t);
          if (p['thought'] != true) {
            nonThoughtTexts.add(t);
          }
        }
      }
    }
    if (nonThoughtTexts.isNotEmpty) {
      return nonThoughtTexts.join('\n').trim();
    }
    return allTexts.join('\n').trim();
  }

  static List<String> _staticCandidatesFor(AiProviderType provider) {
    switch (provider) {
      case AiProviderType.gemini:
        return _geminiCandidateModels;
      case AiProviderType.groq:
        return _groqCandidateModels;
      case AiProviderType.deepseek:
        return _deepseekCandidateModels;
      case AiProviderType.claude:
        return _claudeCandidateModels;
      case AiProviderType.qwen:
        return _qwenCandidateModels;
      case AiProviderType.openai:
        return _openaiCandidateModels;
      case AiProviderType.openrouter:
        return _openrouterCandidateModels;
      case AiProviderType.bazaarlink:
        return _bazaarlinkCandidateModels;
      case AiProviderType.kimi:
        return _kimiCandidateModels;
      case AiProviderType.cloudflare:
        return _cloudflareCandidateModels;
      case AiProviderType.freeCloud:
        return const ['openai'];
      default:
        return _openAiCompatSpecs[provider]?.defaultModels ?? const [];
    }
  }

  /// Menyaring model non-teks (audio/gambar/embedding/guard) lalu mengurutkan model chat
  /// terkuat di posisi teratas untuk setiap provider AI.
  static List<String> rankDiscoveredModels(
    AiProviderType provider,
    List<String> rawIds,
  ) {
    bool isNonChat(String l) =>
        l.contains('embed') ||
        l.contains('rerank') ||
        l.contains('whisper') ||
        l.contains('tts') ||
        l.contains('audio') ||
        l.contains('speech') ||
        l.contains('imagen') ||
        l.contains('dall-e') ||
        l.contains('image-gen') ||
        l.contains('veo') ||
        l.contains('moderation') ||
        l.contains('guard') ||
        l.contains('transcribe') ||
        l.contains('realtime') ||
        l.contains('robotics') ||
        l.contains('computer-use') ||
        l.contains('aqa');

    final filtered = <String>[];
    for (final raw in rawIds) {
      final id = raw.startsWith('models/')
          ? raw.substring('models/'.length).trim()
          : raw.trim();
      if (id.isEmpty) continue;
      final l = id.toLowerCase();
      if (isNonChat(l)) continue;

      switch (provider) {
        case AiProviderType.gemini:
          if (!l.startsWith('gemini-')) continue;
          break;
        case AiProviderType.groq:
          if (l.contains('distil-whisper') || l.contains('playai')) continue;
          break;
        case AiProviderType.deepseek:
          if (!l.contains('deepseek')) continue;
          break;
        case AiProviderType.claude:
          if (!l.startsWith('claude-')) continue;
          break;
        case AiProviderType.qwen:
          if (!l.contains('qwen')) continue;
          break;
        case AiProviderType.openai:
          if (!(l.startsWith('gpt-5') ||
              l.startsWith('gpt-4') ||
              l.startsWith('o4') ||
              l.startsWith('o3') ||
              l.startsWith('o1'))) {
            continue;
          }
          if (l.contains('search') || l.contains('instruct')) continue;
          break;
        case AiProviderType.openrouter:
        case AiProviderType.bazaarlink:
          if (!l.contains('/')) continue;
          break;
        case AiProviderType.kimi:
          if (!(l.contains('kimi') || l.contains('moonshot'))) continue;
          break;
        case AiProviderType.freeCloud:
          break;
        default:
          break;
      }
      if (!filtered.contains(id)) filtered.add(id);
    }

    int scoreModel(String id) {
      final l = id.toLowerCase();
      switch (provider) {
        case AiProviderType.gemini:
          var s = 0;
          if (l.startsWith('gemini-4')) s += 400;
          if (l.startsWith('gemini-3')) s += 300;
          if (l.startsWith('gemini-2.5')) s += 200;
          if (l.contains('flash') && !l.contains('lite')) s += 60;
          if (l.contains('pro')) s += 50;
          if (l.contains('lite')) s += 30;
          if (l.contains('preview') || l.contains('exp')) s -= 5;
          return s;
        case AiProviderType.groq:
          var s = 0;
          if (l.contains('llama-4')) s += 320;
          if (l.contains('llama-3.3-70b')) s += 300;
          if (l.contains('gpt-oss-120b')) s += 290;
          if (l.contains('qwen3-32b')) s += 270;
          if (l.contains('70b') || l.contains('120b')) s += 50;
          if (l.contains('8b')) s += 100;
          return s;
        case AiProviderType.deepseek:
          if (l == 'deepseek-chat') return 300;
          if (l == 'deepseek-reasoner') return 260;
          if (l.contains('v4')) return 280;
          return 100;
        case AiProviderType.claude:
          var s = 0;
          if (l.contains('5-5') || l.contains('5.5')) s += 350;
          if (l.contains('4-5') || l.contains('4.5')) s += 300;
          if (l.contains('sonnet-4')) s += 280;
          if (l.contains('3-7')) s += 220;
          if (l.contains('sonnet')) s += 60;
          if (l.contains('opus')) s += 55;
          if (l.contains('haiku')) s += 35;
          return s;
        case AiProviderType.qwen:
          var s = 0;
          if (l.contains('qwen3')) s += 300;
          if (l.contains('max')) s += 260;
          if (l.contains('plus')) s += 230;
          if (l.contains('turbo')) s += 180;
          return s;
        case AiProviderType.openai:
          var s = 0;
          if (l == 'gpt-5' || l == 'gpt-5-mini') s += 320;
          if (l.startsWith('gpt-4.1')) s += 280;
          if (l == 'gpt-4o') s += 260;
          if (l == 'gpt-4o-mini') s += 250;
          if (l.startsWith('o4-mini') || l.startsWith('o3-mini')) s += 210;
          if (l.contains('mini')) s += 10;
          return s;
        case AiProviderType.openrouter:
          var s = 0;
          if (l.contains('deepseek/deepseek-chat')) s += 300;
          if (l.contains('qwen/') && l.contains('72b')) s += 270;
          if (l.contains('openai/gpt-4o-mini')) s += 260;
          if (l.contains('google/gemini') && l.contains('flash')) s += 255;
          if (l.endsWith(':free')) {
            s += 240;
            if (l.contains('llama-3.3-70b') ||
                l.contains('deepseek-r1') ||
                l.contains('qwen3') ||
                l.contains('gemini')) {
              s += 40;
            }
          }
          return s;
        case AiProviderType.bazaarlink:
          var s = 0;
          if (l.contains('deepseek/deepseek-flash-free')) s += 310;
          if (l.endsWith('-free') || l.endsWith(':free')) s += 260;
          if (l.contains('deepseek/deepseek-chat')) s += 280;
          if (l.contains('openai/gpt-4o-mini')) s += 250;
          if (l.contains('google/gemini')) s += 240;
          return s;
        case AiProviderType.kimi:
          var s = 0;
          if (l.contains('kimi-k3')) s += 340;
          if (l.contains('kimi-k2')) s += 300;
          if (l.contains('kimi-latest')) s += 260;
          if (l.contains('turbo')) s += 20;
          if (l.contains('moonshot')) s += 120;
          return s;
        case AiProviderType.freeCloud:
          return 100;
        default:
          var s = 100;
          if (l.endsWith(':free') || l.endsWith('-free')) s += 260;
          if (l.contains('deepseek-v4') || l.contains('v4.1') || l.contains('v4-1')) s += 240;
          if (l.contains('kimi-k3') || l.contains('glm-5') || l.contains('qwen3.8')) s += 230;
          if (l.contains('nemotron-3') || l.contains('large-3') || l.contains('command-a')) s += 220;
          if (l.contains('gemma-4') || l.contains('llama-4') || l.contains('glm-4.7')) s += 210;
          if (l.contains('flash') || l.contains('pro')) s += 20;
          return s;
      }
    }

    filtered.sort((a, b) => scoreModel(b).compareTo(scoreModel(a)));

    if (provider == AiProviderType.openrouter) {
      // Pastikan selalu ada campuran model kuat & model :free untuk cadangan saldo kosong
      final paid = filtered.where((m) => !m.endsWith(':free')).take(4).toList();
      final free = filtered.where((m) => m.endsWith(':free')).take(5).toList();
      return [...paid, ...free];
    }

    return filtered.take(8).toList();
  }

  /// Deteksi model aktif otomatis untuk SEMUA provider AI (Gemini, Groq, DeepSeek,
  /// Claude, Qwen, OpenAI, OpenRouter) dengan cache 10 menit per kunci.
  Future<List<String>> _resolveModelsForProvider(
    AiProviderType provider,
    String apiKey, {
    String? qwenEndpoint,
  }) async {
    final slotSuffix =
        qwenEndpoint != null && qwenEndpoint.contains('intl') ? ':intl' : '';
    final slot = '${_slotKey(provider, apiKey)}$slotSuffix';
    final cached = _discoveredModelsBySlot[slot];
    if (cached != null &&
        DateTime.now().difference(cached.fetchedAt) <
            const Duration(minutes: 10)) {
      return cached.models;
    }

    final rawIds = <String>[];
    try {
      Response<Map<String, dynamic>>? res;
      switch (provider) {
        case AiProviderType.gemini:
          res = await _dio.get<Map<String, dynamic>>(
            'https://generativelanguage.googleapis.com/v1beta/models',
            options: Options(
              headers: {'x-goog-api-key': apiKey},
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 10),
            ),
          );
          final list = res.data?['models'];
          if (list is List) {
            for (final item in list) {
              if (item is! Map) continue;
              final methods = item['supportedGenerationMethods'];
              if (methods is! List || !methods.contains('generateContent')) {
                continue;
              }
              final name = (item['name'] ?? '').toString().trim();
              if (name.isNotEmpty) rawIds.add(name);
            }
          }
          break;

        case AiProviderType.groq:
          res = await _dio.get<Map<String, dynamic>>(
            'https://api.groq.com/openai/v1/models',
            options: Options(
              headers: {'Authorization': 'Bearer $apiKey'},
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 10),
            ),
          );
          break;

        case AiProviderType.deepseek:
          res = await _dio.get<Map<String, dynamic>>(
            'https://api.deepseek.com/models',
            options: Options(
              headers: {'Authorization': 'Bearer $apiKey'},
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 10),
            ),
          );
          break;

        case AiProviderType.claude:
          res = await _dio.get<Map<String, dynamic>>(
            'https://api.anthropic.com/v1/models',
            options: Options(
              headers: {
                'x-api-key': apiKey,
                'anthropic-version': '2023-06-01',
              },
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 10),
            ),
          );
          break;

        case AiProviderType.qwen:
          final modelsUrl = (qwenEndpoint ??
                  'https://dashscope-intl.aliyuncs.com/compatible-mode/v1/chat/completions')
              .replaceFirst('/chat/completions', '/models');
          res = await _dio.get<Map<String, dynamic>>(
            modelsUrl,
            options: Options(
              headers: {'Authorization': 'Bearer $apiKey'},
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 10),
            ),
          );
          break;

        case AiProviderType.openai:
          res = await _dio.get<Map<String, dynamic>>(
            'https://api.openai.com/v1/models',
            options: Options(
              headers: {'Authorization': 'Bearer $apiKey'},
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 10),
            ),
          );
          break;

        case AiProviderType.openrouter:
          res = await _dio.get<Map<String, dynamic>>(
            'https://openrouter.ai/api/v1/models',
            options: Options(
              headers: {'Authorization': 'Bearer $apiKey'},
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 10),
            ),
          );
          break;

        case AiProviderType.bazaarlink:
          res = await _dio.get<Map<String, dynamic>>(
            'https://api.bazaarlink.ai/v1/models',
            options: Options(
              headers: {'Authorization': 'Bearer $apiKey'},
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 10),
            ),
          );
          break;

        case AiProviderType.kimi:
          res = await _dio.get<Map<String, dynamic>>(
            'https://api.moonshot.ai/v1/models',
            options: Options(
              headers: {'Authorization': 'Bearer $apiKey'},
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 10),
            ),
          );
          break;

        case AiProviderType.freeCloud:
          break;
        case AiProviderType.cloudflare:
          break;
        default:
          final spec = _openAiCompatSpecs[provider];
          if (spec != null) {
            res = await _dio.get<Map<String, dynamic>>(
              '${spec.baseUrl}/models',
              options: Options(
                headers: {'Authorization': 'Bearer $apiKey'},
                sendTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 10),
              ),
            );
          }
          break;
      }

      if (provider != AiProviderType.gemini && res?.data?['data'] is List) {
        for (final item in res!.data!['data'] as List) {
          if (item is Map && item['id'] != null) {
            rawIds.add(item['id'].toString());
          }
        }
      }
    } catch (err) {
      AppLogger.warn('AiService', err);
    }

    final ranked = rankDiscoveredModels(provider, rawIds);
    final fallbacks = _staticCandidatesFor(provider);
    final merged = <String>[
      ...ranked,
      ...fallbacks.where((m) => !ranked.contains(m)),
    ].take(10).toList();

    _discoveredModelsBySlot[slot] = (
      models: merged,
      fetchedAt: DateTime.now(),
    );
    return merged;
  }

  /// Engine Google Gemini (Multimodal Vision OCR & Fast Text — diselaraskan dengan gemini.js & aiRegistry.js)
  Future<AiMessage> _askGemini({
    required String apiKey,
    required String prompt,
    String? systemPromptOverride,
    String? courseName,
    Uint8List? imageBytes,
    String? mimeType,
    double temperature = 0.4,
    int maxOutputTokens = defaultChatMaxOutputTokens,
    bool jsonMode = false,
    int thinkingBudget = 256,
  }) async {
    final quizHint = isQuizGenerationRequest(prompt)
        ? 'Sertakan 2-3 soal pilihan ganda di akhir dengan format JSON khusus dalam tag ```json_quiz [{"question": "...", "options": ["A. ...", "B. ...", "C. ...", "D. ..."], "correctIndex": 0, "explanation": "..."}] ```. '
        : 'JANGAN membuat latihan soal pilihan ganda atau blok ```json_quiz``` kecuali diminta secara eksplisit. ';
    final systemPrompt = systemPromptOverride ??
        'Anda adalah UNPAM AI, asisten akademik cerdas untuk mahasiswa Universitas Pamulang. '
            'Jawab pertanyaan atau tugas mahasiswa secara tepat, mendalam, akurat, to-the-point, dan edukatif dalam Bahasa Indonesia yang profesional dan ramah. '
            'Jika pertanyaan adalah soal kuis pilihan ganda, sebutkan opsi jawaban yang benar secara tegas di awal, kemudian berikan pembahasan rasional dan konsep dasarnya. '
            'Jika pertanyaan adalah tugas pemrograman, berikan kode solusi yang bersih, modular, aman, dan siap dijalankan beserta penjelasannya. '
            '$quizHint'
            'Konteks Mata Kuliah: ${courseName ?? "Umum / Universitas Pamulang"}.';

    final List<Map<String, dynamic>> parts = [];
    if (imageBytes != null && imageBytes.isNotEmpty) {
      parts.add({
        'inlineData': {
          'mimeType': mimeType ?? 'image/jpeg',
          'data': base64Encode(imageBytes),
        }
      });
    }

    parts.add({
      'text': systemPromptOverride != null
          ? prompt
          : '${imageBytes != null ? "Perintah OCR Vision: Bacalah teks soal, pilihan opsi, atau instruksi pada gambar screenshot ini secara teliti. Berikan jawaban yang tepat dan analisis pembahasannya.\n\n" : ""}'
              'Pertanyaan / Teks Mahasiswa:\n$prompt'
    });

    final keyPool = StorageService.parseKeyPool(apiKey);
    final keysToTry = keyPool.isNotEmpty ? keyPool : [apiKey.trim()];

    DioException? lastDioError;

    for (final candidateKey in keysToTry) {
      if (candidateKey.isEmpty) continue;
      if (isSlotInCooldown(AiProviderType.gemini, candidateKey)) continue;
      final modelsForKey = await _resolveModelsForProvider(
        AiProviderType.gemini,
        candidateKey,
      );
      for (final model in modelsForKey) {
        final safeModel = Uri.encodeComponent(model.trim());
        final url =
            'https://generativelanguage.googleapis.com/v1beta/models/$safeModel:generateContent';

        final isGeminiThinkingModel = model.startsWith('gemini-3') ||
            model.startsWith('gemini-4') ||
            model.startsWith('gemini-2.5');
        // Pada Gemini 3/4, jika thinkingConfig TIDAK dikirim, model otomatis memakai
        // dynamic thinking yang memakan jatah maxOutputTokens sehingga teks jawaban terpotong.
        // Karena itu, kirim thinkingConfig secara eksplisit (termasuk thinkingBudget: 0
        // untuk mematikan thinking pada tugas forum) dan tambahkan buffer token saat retry.
        final effectiveMaxTokens = isGeminiThinkingModel && thinkingBudget > 0
            ? maxOutputTokens + thinkingBudget
            : maxOutputTokens;
        final baseGenConfig = <String, dynamic>{
          'temperature': jsonMode ? 0.1 : temperature,
          'maxOutputTokens': effectiveMaxTokens,
          if (jsonMode) 'responseMimeType': 'application/json',
        };
        final bodyWithThinking = {
          'systemInstruction': {
            'parts': [
              {'text': systemPrompt}
            ]
          },
          'contents': [
            {'parts': parts}
          ],
          'generationConfig': {
            ...baseGenConfig,
            if (isGeminiThinkingModel)
              'thinkingConfig': {
                'thinkingBudget': thinkingBudget,
              },
          }
        };
        final bodyPlain = {
          'systemInstruction': {
            'parts': [
              {'text': systemPrompt}
            ]
          },
          'contents': [
            {'parts': parts}
          ],
          'generationConfig': {
            ...baseGenConfig,
            // Jika model menolak thinkingBudget: 0, beri ruang ekstra 2048 token
            // agar dynamic thinking tidak memotong teks jawaban.
            if (isGeminiThinkingModel)
              'maxOutputTokens': effectiveMaxTokens + 2048,
          },
        };

        try {
          final response = await _dio.post<Map<String, dynamic>>(
            url,
            data: isGeminiThinkingModel ? bodyWithThinking : bodyPlain,
            options: Options(
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': candidateKey,
              },
            ),
          );

          final text = _extractGeminiAnswerText(response.data);
          if (text.isNotEmpty) {
            return _parseQuizAndBuildMessage(
              text,
              courseName,
              allowQuizCards: isQuizGenerationRequest(prompt),
            );
          }
        } on DioException catch (e) {
          lastDioError = e;
          final code = e.response?.statusCode;
          // Jika HTTP 400 karena thinkingConfig tidak didukung model ini, ulangi tanpa thinkingConfig
          if (code == 400 && isGeminiThinkingModel) {
            try {
              final retryRes = await _dio.post<Map<String, dynamic>>(
                url,
                data: bodyPlain,
                options: Options(
                  headers: {
                    'Content-Type': 'application/json',
                    'x-goog-api-key': candidateKey,
                  },
                ),
              );
              final retryText = _extractGeminiAnswerText(retryRes.data);
              if (retryText.isNotEmpty) {
                return _parseQuizAndBuildMessage(
                  retryText,
                  courseName,
                  allowQuizCards: isQuizGenerationRequest(prompt),
                );
              }
            } on DioException catch (e2) {
              lastDioError = e2;
            }
          }
          if (code == 429) {
            markSlotCooldown(AiProviderType.gemini, candidateKey);
            break;
          }
          if (code == 401 || code == 403) {
            break; // Key ini tidak valid, lanjut ke key berikutnya di pool
          }
          continue; // Lanjut ke model kandidat berikutnya
        }
      }
    }

    if (lastDioError != null) throw lastDioError;
    throw Exception('Tidak ada model Gemini yang merespons.');
  }

  /// Protokol Anthropic Claude (Messages API) dengan deteksi model aktif & fallback cerdas
  Future<String> _callClaude({
    required String apiKey,
    required String model,
    required String systemPrompt,
    required String userPrompt,
    Uint8List? imageBytes,
    String? mimeType,
    double temperature = 0.4,
    int maxOutputTokens = defaultChatMaxOutputTokens,
    bool jsonMode = false,
  }) async {
    final List<Map<String, dynamic>> contentParts = [];
    if (imageBytes != null && imageBytes.isNotEmpty) {
      contentParts.add({
        'type': 'image',
        'source': {
          'type': 'base64',
          'media_type': mimeType ?? 'image/jpeg',
          'data': base64Encode(imageBytes),
        }
      });
    }

    contentParts.add({
      'type': 'text',
      'text': userPrompt,
    });

    final modelsToTry = await _resolveModelsForProvider(
      AiProviderType.claude,
      apiKey,
    );

    DioException? lastDioError;
    for (final candidate in modelsToTry) {
      try {
        final response = await _dio.post<Map<String, dynamic>>(
          'https://api.anthropic.com/v1/messages',
          data: {
            'model': candidate,
            'max_tokens': maxOutputTokens,
            'temperature': jsonMode ? 0.0 : temperature,
            'system': systemPrompt,
            'messages': [
              {'role': 'user', 'content': contentParts}
            ],
          },
          options: Options(
            headers: {
              'x-api-key': apiKey,
              'anthropic-version': '2023-06-01',
              'content-type': 'application/json',
            },
            sendTimeout: const Duration(seconds: 30),
            receiveTimeout: const Duration(seconds: 60),
          ),
        );

        final content = response.data?['content'] as List<dynamic>?;
        if (content != null && content.isNotEmpty) {
          final textBlocks = content
              .whereType<Map<dynamic, dynamic>>()
              .where((b) => b['type'] == 'text' && b['text'] != null)
              .map((b) => b['text'].toString())
              .join('\n')
              .trim();
          final fallbackText = content.first['text']?.toString() ?? '';
          final text = stripReasoningTags(
            textBlocks.isNotEmpty ? textBlocks : fallbackText,
          );
          if (text.isNotEmpty) return text;
        }
      } on DioException catch (e) {
        lastDioError = e;
        final code = e.response?.statusCode;
        if (code == 401 || code == 403) {
          rethrow;
        }
        continue;
      }
    }

    if (lastDioError != null) throw lastDioError;
    throw Exception('Respons kosong dari Claude');
  }

  /// Menghapus blok penalaran internal `<think>...</think>` dari model reasoning
  /// (DeepSeek R1, Qwen3, Groq Qwen3/R1, OpenRouter R1) agar tidak bocor ke jawaban
  /// forum atau merusak parsing JSON kuis.
  static String stripReasoningTags(String raw) {
    if (raw.isEmpty) return raw;
    var cleaned = raw.replaceAll(
      RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false),
      '',
    );
    // Jika blok <think> terpotong tanpa penutup </think>, ambil teks setelahnya bila ada,
    // atau bersihkan tag pembuka agar tidak bocor mentah.
    if (cleaned.toLowerCase().contains('<think>')) {
      cleaned = cleaned.replaceAll(RegExp(r'</?think>', caseSensitive: false), '');
    }
    return cleaned.trim();
  }

  /// Protokol OpenAI-Compatible Standard (DeepSeek, Qwen, Groq, dll)
  /// Dengan auto-retry tanpa `response_format` saat HTTP 400 (model reasoning / open-source
  /// tertentu menolak `response_format: json_object`) serta pembersihan tag `<think>`.
  Future<String> _callOpenAiCompatible({
    required String url,
    required String apiKey,
    required String model,
    required String systemPrompt,
    required String userPrompt,
    Map<String, String>? extraHeaders,
    double temperature = 0.4,
    int maxOutputTokens = defaultChatMaxOutputTokens,
    bool jsonMode = false,
  }) async {
    final headers = <String, String>{
      'Authorization': 'Bearer $apiKey',
      'Content-Type': 'application/json',
      ...?extraHeaders,
    };

    final isReasoningModel = model.contains('reasoner') ||
        model.contains('r1') ||
        model.startsWith('o1') ||
        model.startsWith('o3');

    Future<Response<Map<String, dynamic>>> sendReq({
      required bool useJsonFormat,
    }) {
      return _dio.post<Map<String, dynamic>>(
        url,
        data: {
          'model': model,
          'messages': [
            {'role': 'system', 'content': systemPrompt},
            {'role': 'user', 'content': userPrompt},
          ],
          if (!isReasoningModel) 'temperature': jsonMode ? 0.0 : temperature,
          'max_tokens': isReasoningModel ? maxOutputTokens + 1500 : maxOutputTokens,
          if (useJsonFormat && !isReasoningModel)
            'response_format': {'type': 'json_object'},
        },
        options: Options(
          headers: headers,
          sendTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 60),
        ),
      );
    }

    Response<Map<String, dynamic>> response;
    try {
      response = await sendReq(useJsonFormat: jsonMode);
    } on DioException catch (e) {
      if (e.response?.statusCode == 400 && jsonMode && !isReasoningModel) {
        response = await sendReq(useJsonFormat: false);
      } else {
        rethrow;
      }
    }

    final choices = response.data?['choices'] as List<dynamic>?;
    if (choices != null && choices.isNotEmpty) {
      final msg = choices.first['message'];
      final content = stripReasoningTags(msg?['content']?.toString() ?? '');
      if (content.isNotEmpty) return content;
      final reasoning = stripReasoningTags(msg?['reasoning_content']?.toString() ?? '');
      if (reasoning.isNotEmpty) return reasoning;
    }
    throw Exception('Respons kosong dari server $model');
  }

  /// Protokol OpenAI Vision Multimodal (GPT-4o, GPT-5, & OpenRouter)
  /// Dengan auto-retry tanpa `response_format` bila model tidak mendukung json_object
  /// dan penanganan parameter `max_completion_tokens` untuk seri reasoning/GPT-5.
  Future<String> _callOpenAiWithVision({
    required String url,
    required String apiKey,
    required String model,
    required String systemPrompt,
    required String userPrompt,
    Uint8List? imageBytes,
    String? mimeType,
    Map<String, String>? extraHeaders,
    double temperature = 0.4,
    int maxOutputTokens = defaultChatMaxOutputTokens,
    bool jsonMode = false,
  }) async {
    final List<Map<String, dynamic>> userContent = [];
    if (imageBytes != null && imageBytes.isNotEmpty) {
      final b64 = base64Encode(imageBytes);
      final media = mimeType ?? 'image/jpeg';
      userContent.add({
        'type': 'image_url',
        'image_url': {'url': 'data:$media;base64,$b64'}
      });
    }

    userContent.add({
      'type': 'text',
      'text': userPrompt,
    });

    final isReasoningModel = model.contains('reasoner') ||
        model.contains('-r1') ||
        model.startsWith('o1') ||
        model.startsWith('o3');
    final useMaxCompletionTokens = url.contains('api.openai.com') &&
        (model.startsWith('o1') || model.startsWith('o3') || model.startsWith('gpt-5'));

    Future<Response<Map<String, dynamic>>> sendReq({
      required bool useJsonFormat,
    }) {
      final effectiveTokens =
          isReasoningModel ? maxOutputTokens + 1500 : maxOutputTokens;
      return _dio.post<Map<String, dynamic>>(
        url,
        data: {
          'model': model,
          'messages': [
            {'role': 'system', 'content': systemPrompt},
            {'role': 'user', 'content': userContent},
          ],
          if (!isReasoningModel) 'temperature': jsonMode ? 0.0 : temperature,
          if (useMaxCompletionTokens)
            'max_completion_tokens': effectiveTokens
          else
            'max_tokens': effectiveTokens,
          if (useJsonFormat && !isReasoningModel)
            'response_format': {'type': 'json_object'},
        },
        options: Options(
          headers: {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
            ...?extraHeaders,
          },
          sendTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 60),
        ),
      );
    }

    Response<Map<String, dynamic>> response;
    try {
      response = await sendReq(useJsonFormat: jsonMode);
    } on DioException catch (e) {
      if (e.response?.statusCode == 400 && jsonMode && !isReasoningModel) {
        response = await sendReq(useJsonFormat: false);
      } else {
        rethrow;
      }
    }

    final choices = response.data?['choices'] as List<dynamic>?;
    if (choices != null && choices.isNotEmpty) {
      final msg = choices.first['message'];
      final text = stripReasoningTags(msg?['content']?.toString() ?? '');
      if (text.isNotEmpty) return text;
      final reasoning = stripReasoningTags(msg?['reasoning_content']?.toString() ?? '');
      if (reasoning.isNotEmpty) return reasoning;
    }
    throw Exception('Respons kosong dari model $model');
  }

  String _extractPollinationsText(dynamic data) {
    if (data == null) return '';
    if (data is Map) {
      final choices = data['choices'];
      if (choices is List && choices.isNotEmpty) {
        final first = choices.first;
        if (first is Map && first['message'] is Map) {
          final content = first['message']['content']?.toString() ?? '';
          if (content.trim().isNotEmpty) return content.trim();
        }
      }
      if (data['content'] != null) return data['content'].toString().trim();
      if (data['text'] != null) return data['text'].toString().trim();
    }
    final str = data.toString().trim();
    if (str.startsWith('{') && str.endsWith('}')) {
      try {
        final decoded = jsonDecode(str);
        if (decoded is Map) return _extractPollinationsText(decoded);
      } catch (err) {
        AppLogger.warn('AiService', err);
      }
    }
    return str;
  }

  /// Fallback lokal cerdas anti-gagal bila seluruh jaringan Cloud AI sedang penuh/terputus
  String _buildSmartAcademicFallback({
    required String prompt,
    String? courseName,
  }) {
    final cleanCourse = (courseName != null && courseName.trim().isNotEmpty)
        ? courseName.trim()
        : 'Perkuliahan Universitas Pamulang';
    final lower = prompt.toLowerCase();

    if (lower.contains('buatkan 4 pertanyaan') ||
        lower.contains('pertanyaan diskusi') ||
        lower.contains('FORMAT OUTPUT (WAJIB JSON'.toLowerCase())) {
      return jsonEncode([
        'Izin bertanya Bapak/Ibu Dosen, bagaimana penerapan konsep utama materi $cleanCourse ini apabila dihadapkan pada kendala keterbatasan sumber daya di lapangan?',
        'Izin bertanya Bapak/Ibu Dosen, indikator apa yang paling menentukan keberhasilan implementasi metode pada materi ini dalam studi kasus nyata?',
        'Izin bertanya Bapak/Ibu Dosen, bagaimana strategi terbaik untuk meminimalkan risiko kesalahan saat menerapkan prinsip pada topik pertemuan ini?',
        'Izin bertanya Bapak/Ibu Dosen, apakah pendekatan pada materi ini dapat dikombinasikan dengan metode modern lainnya agar hasilnya lebih optimal?',
      ]);
    }

    if (lower.contains('pendapat teman sekelas') ||
        lower.contains('izin menanggapi pendapat dari rekan')) {
      final nameMatch = RegExp(
        r'(?:Pendapat Teman Sekelas\s*\(|Izin menanggapi pendapat dari rekan\s+)([^)\n,"\x27]+)',
        caseSensitive: false,
      ).firstMatch(prompt);
      final peerName = nameMatch?.group(1)?.trim() ?? 'Rekan Mahasiswa';
      return 'Poin yang disampaikan $peerName mengenai $cleanCourse sangat menarik, terutama pada keterkaitan antara konsep dasar dan penerapannya. '
          'Selain hal tersebut, praktik di lapangan juga perlu memperhatikan aspek efisiensi, evaluasi berkala, serta kesiapan sistem pendukung agar tujuan utama dapat tercapai secara konsisten. '
          'Dengan menggabungkan pemahaman teoretis dan evaluasi praktis, hasil penerapannya akan jauh lebih optimal.';
    }

    if (lower.contains('forum') ||
        lower.contains('diskusi') ||
        lower.contains('izin menjawab')) {
      return 'Berdasarkan pengetahuan saya, materi pada mata kuliah $cleanCourse, khususnya konsep utama pada topik diskusi ini, berperan penting sebagai landasan dalam menganalisis permasalahan secara sistematis dan terukur.\n\n'
          'Dalam penerapannya di lapangan, prinsip ini membantu kita menyusun langkah kerja yang lebih efisien, meminimalkan risiko kesalahan, serta memastikan setiap keputusan didasarkan pada data dan standar prosedur yang tepat. '
          'Sebagai contoh nyata, ketika organisasi menerapkan kerangka kerja ini secara konsisten disertai evaluasi berkala, kualitas hasil kerja dan efektivitas operasional dapat meningkat secara signifikan. '
          'Demikian tanggapan dari saya, mohon arahan dan masukannya. Terima kasih.';
    }

    if (lower.contains('parafrase') || lower.contains('teks asli mahasiswa')) {
      final rawMatch =
          RegExp(r'"""\s*([\s\S]*?)\s*"""').firstMatch(prompt)?.group(1)?.trim();
      if (rawMatch != null && rawMatch.isNotEmpty) {
        return 'Berdasarkan kajian pada $cleanCourse, $rawMatch Hal tersebut menunjukkan bahwa penerapan konsep yang terstruktur dan sistematis sangat menentukan efektivitas pencapaian tujuan di lapangan.';
      }
    }

    return 'Berdasarkan konsep utama pada mata kuliah $cleanCourse, pokok bahasan ini menekankan pentingnya pemahaman kerangka dasar secara sistematis sebelum diterapkan pada penyelesaian masalah di lapangan.\n\n'
        'Langkah analisis yang disarankan meliputi:\n'
        '1. Mengidentifikasi kebutuhan dan ruang lingkup permasalahan secara terukur.\n'
        '2. Menerapkan metode atau standar prosedur yang sesuai dengan karakteristik kasus.\n'
        '3. Melakukan pengujian serta evaluasi berkala agar solusi berjalan efektif dan efisien.';
  }

  /// Engine Real Cloud LLM Bebas API Key (+ Opsional Auto-Failover ke key tersimpan)
  Future<AiMessage> _askFreeCloudAi({
    required String prompt,
    String? courseName,
    String? rateLimitNotice,
    bool allowInstalledKeyFallback = false,
  }) async {
    final systemPrompt =
        'Anda adalah UNPAM AI, asisten akademik cerdas untuk mahasiswa Universitas Pamulang. '
        'Jawab pertanyaan atau tugas mahasiswa secara tepat, to-the-point, akurat, dan edukatif dalam Bahasa Indonesia. '
        'Jika pertanyaan adalah soal kuis pilihan ganda, sebutkan opsi jawaban yang benar beserta penjelasan lengkapnya. '
        'Jika pertanyaan berupa tugas pemrograman, sertakan contoh kode yang benar dan penjelasannya. '
        'Konteks mata kuliah saat ini: ${courseName ?? "Umum Universitas Pamulang"}.';

    // 1. Jika diizinkan, rotasikan ke seluruh provider ber-API-key yang terpasang
    if (allowInstalledKeyFallback) {
      for (final option in getRotatedInstalledOptions()) {
        final pool = _rotatedKeyPool(_storage.getProviderKeyPool(option.provider));
        for (final candidateKey in pool) {
          if (isSlotInCooldown(option.provider, candidateKey)) continue;
          try {
            final answer = await _executeModelCall(
              option: option,
              apiKey: candidateKey,
              prompt: prompt,
              courseName: courseName,
            );
            if (answer.trim().isNotEmpty) {
              final content = rateLimitNotice != null
                  ? '$rateLimitNotice${answer.trim()}'
                  : answer.trim();
              return _parseQuizAndBuildMessage(
                content,
                courseName,
                allowQuizCards: isQuizGenerationRequest(prompt),
              );
            }
          } catch (err) {
            AppLogger.warn('AiService', err);
          }
        }
      }
    }

    // 2. Coba multi-endpoint gratis tanpa API key (Pollinations + LLM7)
    final freeEndpoints = <({String url, String model})>[
      (url: 'https://text.pollinations.ai/openai', model: 'openai'),
      (url: 'https://api.llm7.io/v1/chat/completions', model: 'gpt-4o-mini'),
      (url: 'https://api.llm7.io/v1/chat/completions', model: 'deepseek-chat'),
      (url: 'https://text.pollinations.ai/', model: 'openai'),
    ];
    for (final target in freeEndpoints) {
      try {
        final response = await _dio.post<dynamic>(
          target.url,
          data: {
            'messages': [
              {'role': 'system', 'content': systemPrompt},
              {'role': 'user', 'content': prompt}
            ],
            'model': target.model,
            'temperature': 0.35,
          },
          options: Options(
            sendTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 25),
          ),
        );

        final rawData = _extractPollinationsText(response.data);
        if (rawData.isNotEmpty) {
          final content =
              rateLimitNotice != null ? '$rateLimitNotice$rawData' : rawData;
          return _parseQuizAndBuildMessage(
            content,
            courseName,
            allowQuizCards: isQuizGenerationRequest(prompt),
          );
        }
      } catch (err) {
        AppLogger.warn('AiService', err);
      }
    }

    try {
      final query = '$systemPrompt\n\nPertanyaan: $prompt';
      final getUrl =
          'https://text.pollinations.ai/${Uri.encodeComponent(query.substring(0, query.length.clamp(0, 1400)))}';
      final res = await _dio.get<dynamic>(
        getUrl,
        options: Options(receiveTimeout: const Duration(seconds: 20)),
      );
      final rawData = _extractPollinationsText(res.data);
      if (rawData.isNotEmpty) {
        final content =
            rateLimitNotice != null ? '$rateLimitNotice$rawData' : rawData;
        return _parseQuizAndBuildMessage(
          content,
          courseName,
          allowQuizCards: isQuizGenerationRequest(prompt),
        );
      }
    } catch (err) {
      AppLogger.warn('AiService', err);
    }

    // 3. Anti-gagal fallback lokal cerdas agar mahasiswa tidak pernah melihat pesan error
    final fallbackText = _buildSmartAcademicFallback(
      prompt: prompt,
      courseName: courseName,
    );
    return _parseQuizAndBuildMessage(
      fallbackText,
      courseName,
      allowQuizCards: isQuizGenerationRequest(prompt),
    );
  }

  /// Deteksi apakah pengguna memang meminta dibuatkan latihan soal / kuis.
  static bool isQuizGenerationRequest(String prompt) {
    final lower = prompt.toLowerCase();
    const triggers = [
      'latihan soal',
      'buatkan kuis',
      'buat kuis',
      'buatkan soal',
      'buat soal',
      'soal latihan',
      'contoh soal',
      'generate quiz',
      'kuis latihan',
    ];
    return triggers.any(lower.contains);
  }

  AiMessage parseQuizAndBuildMessageForTest(
    String text,
    String? courseName, {
    bool allowQuizCards = false,
  }) =>
      _parseQuizAndBuildMessage(
        text,
        courseName,
        allowQuizCards: allowQuizCards,
      );

  AiMessage _parseQuizAndBuildMessage(
    String text,
    String? courseName, {
    bool allowQuizCards = false,
  }) {
    List<QuizItem>? quizItems;
    final quizRegex = RegExp(r'```json_quiz\s*([\s\S]*?)\s*```');
    String cleanContent = text;

    if (!allowQuizCards) {
      cleanContent = text.replaceAll(quizRegex, '').trim();
    } else {
      final match = quizRegex.firstMatch(text);
      if (match != null) {
        try {
          final jsonStr = match.group(1);
          if (jsonStr != null) {
            final List<dynamic> decoded = jsonDecode(jsonStr);
            quizItems = decoded
                .map((e) => QuizItem.fromJson(e as Map<String, dynamic>))
                .toList();
            cleanContent = text.replaceFirst(match.group(0)!, '').trim();
          }
        } catch (err) {
          AppLogger.warn('AiService', err);
        }
      }
    }

    return AiMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      content: cleanContent,
      isUser: false,
      timestamp: DateTime.now(),
      type: quizItems != null ? AiMessageType.quiz : AiMessageType.text,
      quizItems: quizItems,
      relatedCourseName: courseName,
    );
  }

  /// Menghubungi LLM aktif dengan cooldown 65s, rotasi round-robin lintas semua AI terpasang, & penghematan token per tugas
  Future<({String text, AiProviderType provider, String label})?>
      _askRawLlmWithMeta({
    required String systemPrompt,
    required String userPrompt,
    Uint8List? imageBytes,
    String? mimeType,
    double temperature = 0.35,
    int maxOutputTokens = defaultChatMaxOutputTokens,
    bool jsonMode = false,
    int thinkingBudget = 0,
    Set<AiProviderType> excludeProviders = const {},
    bool allowCloudFallback = true,
  }) async {
    final hasImage = imageBytes != null && imageBytes.isNotEmpty;
    final activeModelId = _storage.getActiveAiModelId();
    final activeOption = AiModelOption.getById(activeModelId);
    final roundRobinAll = _storage.isAiRoundRobinAllEnabled();
    if (excludeProviders.isEmpty) {
      _lastProviderErrors.clear();
    }

    // Jika mode Round-Robin Semua AI Terpasang aktif (dan bukan mode free_cloud murni),
    // putar seluruh provider terpasang secara adil di setiap permintaan.
    if (roundRobinAll && activeOption.provider != AiProviderType.freeCloud) {
      final rotatedOptions = getRotatedInstalledOptions(
        excludeProviders: excludeProviders,
        requireVision: hasImage,
      );
      for (final option in rotatedOptions) {
        final pool = _rotatedKeyPool(_storage.getProviderKeyPool(option.provider));
        for (final key in pool) {
          if (isSlotInCooldown(option.provider, key)) {
            _lastProviderErrors.add(
              '${option.shortName}: sedang menunggu jeda kuota.',
            );
            continue;
          }
          try {
            final res = await _executeModelCall(
              option: option,
              apiKey: key,
              prompt: userPrompt,
              systemPromptOverride: systemPrompt,
              imageBytes: imageBytes,
              mimeType: mimeType,
              temperature: temperature,
              maxOutputTokens: maxOutputTokens,
              jsonMode: jsonMode,
              thinkingBudget: thinkingBudget,
            );
            if (res.trim().isNotEmpty) {
              return (
                text: res.trim(),
                provider: option.provider,
                label: option.shortName,
              );
            }
          } on DioException catch (e) {
            if (e.response?.statusCode == 429) {
              markSlotCooldown(option.provider, key);
            }
            _lastProviderErrors.add(
              _friendlyProviderError(option.shortName, e),
            );
          } catch (e) {
            _lastProviderErrors.add(
              _friendlyProviderError(option.shortName, e),
            );
          }
        }
      }
    } else {
      // 1. Coba provider aktif terlebih dahulu beserta seluruh key di pool-nya
      if (activeOption.provider != AiProviderType.freeCloud &&
          !excludeProviders.contains(activeOption.provider) &&
          (!hasImage || activeOption.supportsVision)) {
        final activePool =
            _rotatedKeyPool(_storage.getProviderKeyPool(activeOption.provider));
        if (activePool.isEmpty) {
          _lastProviderErrors.add(
            '${activeOption.shortName}: kunci AI belum diisi di pengaturan model.',
          );
        }
        for (final key in activePool) {
          if (isSlotInCooldown(activeOption.provider, key)) {
            _lastProviderErrors.add(
              '${activeOption.shortName}: sedang menunggu jeda kuota.',
            );
            continue;
          }
          try {
            final res = await _executeModelCall(
              option: activeOption,
              apiKey: key,
              prompt: userPrompt,
              systemPromptOverride: systemPrompt,
              imageBytes: imageBytes,
              mimeType: mimeType,
              temperature: temperature,
              maxOutputTokens: maxOutputTokens,
              jsonMode: jsonMode,
              thinkingBudget: thinkingBudget,
            );
            if (res.trim().isNotEmpty) {
              return (
                text: res.trim(),
                provider: activeOption.provider,
                label: activeOption.shortName,
              );
            }
          } on DioException catch (e) {
            if (e.response?.statusCode == 429) {
              markSlotCooldown(activeOption.provider, key);
            }
            _lastProviderErrors.add(
              _friendlyProviderError(activeOption.shortName, e),
            );
          } catch (e) {
            _lastProviderErrors.add(
              _friendlyProviderError(activeOption.shortName, e),
            );
          }
        }
      }

      if (!_storage.isAiAutoFailoverEnabled() &&
          activeOption.provider != AiProviderType.freeCloud &&
          (!hasImage || activeOption.supportsVision)) {
        return null;
      }

      // 2. Auto-failover memutar ke semua provider lain yang memiliki API key tersimpan (bukan urutan statis)
      if (activeOption.provider != AiProviderType.freeCloud || hasImage) {
        final failoverOptions = getRotatedInstalledOptions(
          excludeProviders: {
            if (activeOption.provider != AiProviderType.freeCloud)
              activeOption.provider,
            ...excludeProviders,
          },
          requireVision: hasImage,
        );
        for (final option in failoverOptions) {
          final pool = _rotatedKeyPool(_storage.getProviderKeyPool(option.provider));
          for (final key in pool) {
            if (isSlotInCooldown(option.provider, key)) continue;
            try {
              final res = await _executeModelCall(
                option: option,
                apiKey: key,
                prompt: userPrompt,
                systemPromptOverride: systemPrompt,
                imageBytes: imageBytes,
                mimeType: mimeType,
                temperature: temperature,
                maxOutputTokens: maxOutputTokens,
                jsonMode: jsonMode,
                thinkingBudget: thinkingBudget,
              );
              if (res.trim().isNotEmpty) {
                return (
                  text: res.trim(),
                  provider: option.provider,
                  label: option.shortName,
                );
              }
            } on DioException catch (e) {
              if (e.response?.statusCode == 429) {
                markSlotCooldown(option.provider, key);
              }
              _lastProviderErrors.add(_friendlyProviderError(option.shortName, e));
            } catch (e) {
              _lastProviderErrors.add(_friendlyProviderError(option.shortName, e));
            }
          }
        }
      }
    }

    if (!allowCloudFallback || hasImage) return null;

    // 3. Fallback ke Cloud AI (Pollinations OpenAI-compatible)
    for (final endpoint in [
      'https://text.pollinations.ai/openai',
      'https://text.pollinations.ai/',
    ]) {
      try {
        final response = await _dio.post<dynamic>(
          endpoint,
          data: {
            'messages': [
              {'role': 'system', 'content': systemPrompt},
              {'role': 'user', 'content': userPrompt}
            ],
            'model': 'openai',
            'temperature': jsonMode ? 0.0 : temperature,
            'max_tokens': maxOutputTokens,
            'jsonMode': jsonMode,
          },
          options: Options(
            sendTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 25),
          ),
        );
        final rawData = _extractPollinationsText(response.data);
        if (rawData.isNotEmpty) {
          return (
            text: rawData,
            provider: AiProviderType.freeCloud,
            label: 'Cloud AI',
          );
        }
      } catch (err) {
        AppLogger.warn('AiService', err);
      }
    }

    try {
      final query = '$systemPrompt\n\n$userPrompt';
      final getUrl =
          'https://text.pollinations.ai/${Uri.encodeComponent(query.substring(0, query.length.clamp(0, 1400)))}';
      final res = await _dio.get<dynamic>(
        getUrl,
        options: Options(receiveTimeout: const Duration(seconds: 20)),
      );
      final rawData = _extractPollinationsText(res.data);
      if (rawData.isNotEmpty) {
        return (
          text: rawData,
          provider: AiProviderType.freeCloud,
          label: 'Cloud AI',
        );
      }
    } catch (err) {
      AppLogger.warn('AiService', err);
    }

    return null;
  }

  /// Menghubungi LLM aktif untuk menghasilkan string mentah (Diskusi, Kuis, Parafrase) dengan auto-failover
  Future<String> askRawLlm({
    required String systemPrompt,
    required String userPrompt,
    Uint8List? imageBytes,
    String? mimeType,
    double temperature = 0.35,
    int maxOutputTokens = defaultChatMaxOutputTokens,
    bool jsonMode = false,
    int thinkingBudget = 0,
  }) async {
    final sw = Stopwatch()..start();
    final res = await _askRawLlmWithMeta(
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      imageBytes: imageBytes,
      mimeType: mimeType,
      temperature: temperature,
      maxOutputTokens: maxOutputTokens,
      jsonMode: jsonMode,
      thinkingBudget: thinkingBudget,
    );
    sw.stop();
    _lastResponseDurationMs = sw.elapsedMilliseconds;
    if (res != null && res.text.isNotEmpty) return res.text;

    // Fallback lokal cerdas anti-gagal
    return _buildSmartAcademicFallback(prompt: userPrompt);
  }

  /// Membersihkan simbol markdown seperti ** atau # serta frasa pembuka klise AI agar teks forum rapi dan natural di CKEditor Mentari.
  static String cleanPlainForumText(String raw) {
    return stripReasoningTags(raw)
        .replaceAll('```', '')
        .replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*'), (m) => m.group(1) ?? '')
        .replaceAllMapped(RegExp(r'__([^_]+)__'), (m) => m.group(1) ?? '')
        .replaceAllMapped(
          RegExp(r'(?<!\*)\*([^*\n]+)\*(?!\*)'),
          (m) => m.group(1) ?? '',
        )
        .replaceAll(RegExp(r'^\s*#{1,6}\s+', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*[-•]\s+', multiLine: true), '')
        .replaceAll(
          RegExp(
            r'^(?:Tentu|Baik|Berikut(?:\s+adalah)?|Ini(?:\s+adalah)?)[^.\n]{0,80}:\s*\n+',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  /// Mendeteksi apakah teks jawaban forum terpotong di tengah kalimat (mis. akibat batas token).
  static bool isLikelyTruncated(String text) {
    final trimmed = text.trim();
    if (trimmed.length < 40) return false;
    final lastChar = trimmed[trimmed.length - 1];
    if (lastChar == '.' ||
        lastChar == '!' ||
        lastChar == '?' ||
        lastChar == '"' ||
        lastChar == ')' ||
        lastChar == '”') {
      return false;
    }
    return true;
  }

  /// Melanjutkan jawaban forum yang terpotong secara mulus hingga kalimat penutup tuntas.
  Future<String> _completeIfTruncated({
    required String systemPrompt,
    required String partialText,
    required int maxOutputTokens,
  }) async {
    if (!isLikelyTruncated(partialText)) return partialText;
    final tail = partialText.length > 360
        ? partialText.substring(partialText.length - 360)
        : partialText;
    final contRes = await _askRawLlmWithMeta(
      systemPrompt: systemPrompt,
      userPrompt:
          'Teks jawaban diskusi berikut terpotong sebelum selesai:\n"""\n$tail\n"""\n\n'
          'Lanjutkan TEPAT dari kata terakhir di atas hingga paragraf selesai dan ditutup dengan kesimpulan serta ucapan terima kasih yang sopan. '
          'Jangan mengulang bagian yang sudah ditulis, gunakan teks biasa tanpa simbol ** atau #:',
      temperature: 0.3,
      maxOutputTokens: maxOutputTokens,
      thinkingBudget: 0,
    );
    if (contRes == null || contRes.text.trim().isEmpty) return partialText;
    final contClean = cleanPlainForumText(contRes.text);
    if (contClean.isEmpty) return partialText;
    final needsSpace = !partialText.endsWith(' ') &&
        !partialText.endsWith('\n') &&
        !contClean.startsWith(',') &&
        !contClean.startsWith('.') &&
        !contClean.startsWith(';') &&
        !contClean.startsWith(':');
    return '$partialText${needsSpace ? ' ' : ''}$contClean'.trim();
  }

  /// Membantu menyusun tanggapan diskusi perkuliahan yang mengalir alami dan bernalar akademis (persis discus.js)
  /// Ekstrak teks/intisari dari file PDF (soal tugas atau modul) via Gemini Multimodal.
  Future<String> extractPdfTextWithAi({
    required Uint8List pdfBytes,
    required String instruction,
    String? courseName,
  }) async {
    final geminiKey = _storage.getGeminiApiKey()?.trim() ?? '';
    if (geminiKey.isEmpty) {
      throw StateError(
        'API Key Gemini belum diatur. Pasang kunci Gemini di menu AI agar PDF soal/modul bisa dibaca otomatis.',
      );
    }
    final msg = await _askGemini(
      apiKey: geminiKey,
      prompt: instruction,
      systemPromptOverride:
          'Anda adalah asisten ekstraksi dokumen akademik UNPAM. Baca file PDF terlampir secara teliti dan ikuti instruksi secara akurat dalam Bahasa Indonesia tanpa mengarang isi yang tidak ada di dokumen.',
      courseName: courseName,
      imageBytes: pdfBytes,
      mimeType: 'application/pdf',
      temperature: 0.2,
      maxOutputTokens: 4096,
      thinkingBudget: 0,
    );
    return msg.content.trim();
  }

  /// Menyusun jawaban tugas terstruktur dengan menjaga heading `## JUDUL BAGIAN` untuk ekspor .docx.
  Future<String> generateStructuredAssignment({
    required String systemPrompt,
    required String userPrompt,
  }) async {
    final raw = await askRawLlm(
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      temperature: 0.35,
      maxOutputTokens: defaultChatMaxOutputTokens,
      thinkingBudget: 0,
    );
    return stripReasoningTags(raw).trim();
  }

  Future<String> generateForumReply({
    required String topic,
    String? courseName,
    Uint8List? imageBytes,
    String? mimeType,
  }) async {
    const systemPrompt =
        'Anda adalah mahasiswa Universitas Pamulang yang sedang mengetik jawaban di Forum Diskusi Mentari seperti manusia sungguhan. '
        'Tulis tanggapan yang sopan, nyambung, lugas, dan mengalir seperti ketikan mahasiswa asli (bukan bahasa makalah kaku atau AI).\n'
        'ATURAN WAJIB:\n'
        '1. FOKUS 100% HANYA menjawab pertanyaan atau instruksi dosen yang diberikan. Jangan melebar ke topik lain dan jangan menyinggung komentar mahasiswa lain kecuali memang diminta menanggapi teman.\n'
        '2. Variasikan pembuka secara alami sesuai konteks: boleh langsung masuk ke inti jawaban, atau awali ringan seperti "Menurut saya...", "Kalau dilihat dari...", atau "Izin ikut berpendapat Pak/Bu, ...". JANGAN selalu memakai kalimat template seperti "Berdasarkan pengetahuan saya,".\n'
        '3. Gunakan bahasa Indonesia yang luwes dan mudah dibaca, dengan ritme kalimat campuran pendek dan sedang. Sesuaikan panjang jawaban dengan bobot pertanyaan: cukup 1-2 paragraf ringkas (maksimal 3 paragraf jika pertanyaannya kompleks), dan pisahkan setiap paragraf dengan satu baris kosong.\n'
        '4. DILARANG KERAS memakai ciri khas tulisan AI: tanda pisah panjang (—), struktur kaku "Pertama... Kedua... Kesimpulannya...", atau kata/frasa klise seperti "sangat krusial", "fundamental", "komprehensif", "holistik", "esensial", "signifikan", "sinergi", "di era digital saat ini", "pada hakikatnya", "tidak dapat dipungkiri", "secara keseluruhan dapat disimpulkan", "tentu, berikut adalah", atau "mari kita bahas".\n'
        '5. JANGAN pakai format Markdown (tanpa **, #, backtick, atau daftar bullet) dan tanpa emoji.\n'
        '6. Akhiri secara natural dan tuntas begitu argumen selesai; tidak perlu memaksakan kalimat "Kesimpulannya..." atau ucapan "Terima kasih" formal di setiap jawaban.';

    final hasImage = imageBytes != null && imageBytes.isNotEmpty;
    final userPrompt =
        'Mata Kuliah: ${courseName ?? "Perkuliahan UNPAM"}\n\n'
        'Topik / Konteks Diskusi:\n"""\n$topic\n"""\n\n'
        '${hasImage ? "CATATAN GAMBAR LAMPIRAN: Dosen juga menyertakan gambar soal/materi terlampir. Baca teks, tabel, diagram, atau kode pada gambar tersebut dengan teliti dan jawab langsung pertanyaan di dalamnya.\n\n" : ""}'
        'Tulis jawaban forum diskusi yang alami, sopan, dan langsung menjawab inti pertanyaan dalam teks biasa tanpa Markdown:';

    final sw = Stopwatch()..start();
    final raw = await askRawLlm(
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      imageBytes: imageBytes,
      mimeType: mimeType,
      temperature: 0.72,
      maxOutputTokens: defaultChatMaxOutputTokens,
      thinkingBudget: 0,
    );
    final cleaned = cleanPlainForumText(raw);
    final completed = await _completeIfTruncated(
      systemPrompt: systemPrompt,
      partialText: cleaned,
      maxOutputTokens: 2048,
    );
    sw.stop();
    _lastResponseDurationMs = sw.elapsedMilliseconds;
    return completed;
  }

  /// Membuat 4 pertanyaan diskusi berbobot untuk ditanyakan mahasiswa kepada dosen (porting dari discus.js)
  Future<List<String>> generateForumQuestions({
    required String topic,
    String? courseName,
  }) async {
    const systemPrompt =
        'Anda adalah mahasiswa Universitas Pamulang yang aktif di forum diskusi kelas. '
        'Berdasarkan topik materi dari dosen, buatkan 4 pertanyaan diskusi yang wajar, sopan, dan terasa seperti ditanyakan mahasiswa yang benar-benar ingin tahu (bukan bahasa buku teks yang berbelit).';

    final userPrompt =
        'Mata Kuliah: ${courseName ?? "Perkuliahan UNPAM"}\n'
        'Topik / Materi Dosen:\n"""\n$topic\n"""\n\n'
        'KRITERIA PERTANYAAN:\n'
        '1. Buat 4 variasi pertanyaan berbeda (pemahaman konsep, contoh nyata di lapangan, perbandingan/penerapan, dan kendala praktik).\n'
        '2. Gunakan bahasa mahasiswa Indonesia yang santun, ringkas, dan natural dengan pembuka bervariasi (mis. "Izin bertanya Pak/Bu, ...", "Terkait materi ini, saya masih agak penasaran soal...", "Mohon penjelasannya Pak/Bu, ..."). Hindari kata klise seperti "krusial", "holistik", atau em-dash (—).\n'
        '3. Jangan gunakan format markdown (** atau #).\n\n'
        'FORMAT OUTPUT (WAJIB JSON ARRAY STRING MURNI TANPA TEKS LAIN):\n'
        '["Pertanyaan 1...", "Pertanyaan 2...", "Pertanyaan 3...", "Pertanyaan 4..."]';

    final raw = await askRawLlm(
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      temperature: 0.7,
    );

    final start = raw.indexOf('[');
    final end = raw.lastIndexOf(']');
    if (start != -1 && end > start) {
      try {
        final decoded = jsonDecode(raw.substring(start, end + 1));
        if (decoded is List) {
          final list = decoded
              .map((e) => cleanPlainForumText(e.toString()))
              .where((s) => s.isNotEmpty)
              .toList();
          if (list.isNotEmpty) return list;
        }
      } catch (err) {
        AppLogger.warn('AiService', err);
      }
    }

    final cleanCourse = courseName ?? 'materi pertemuan ini';
    return [
      'Izin bertanya Bapak/Ibu Dosen, bagaimana penerapan konsep utama pada $cleanCourse apabila dihadapkan pada keterbatasan sumber daya di lapangan?',
      'Izin bertanya Bapak/Ibu Dosen, indikator apa yang paling menentukan keberhasilan implementasi metode pada topik diskusi ini dalam studi kasus nyata?',
      'Izin bertanya Bapak/Ibu Dosen, bagaimana langkah terbaik untuk mengantisipasi kendala teknis saat menerapkan prinsip pada materi ini?',
      'Izin bertanya Bapak/Ibu Dosen, apakah pendekatan pada materi ini dapat dikombinasikan dengan metode lain agar hasilnya lebih efektif?',
    ];
  }

  /// Membuat tanggapan diskusi terhadap komentar teman sekelas (porting dari discus.js)
  Future<String> generatePeerReply({
    required String mainTopic,
    required String peerName,
    required String peerContent,
    required String toneInstruction,
    String? courseName,
  }) async {
    const systemPrompt =
        'Anda adalah mahasiswa Universitas Pamulang yang sedang membalas komentar teman sekelas di forum Mentari. '
        'Tulis balasan yang akrab namun tetap sopan, nyambung, tidak menggurui, dan terasa seperti ketikan manusia asli (bukan AI).';

    final firstName = peerName.trim().split(RegExp(r'\s+')).first;
    final userPrompt =
        'Mata Kuliah: ${courseName ?? "Perkuliahan UNPAM"}\n'
        'Topik Utama Dosen:\n"""\n$mainTopic\n"""\n\n'
        'Pendapat Teman Sekelas ($peerName):\n"""\n$peerContent\n"""\n\n'
        'Instruksi Gaya Bahasa: $toneInstruction\n'
        '- Tanggapi satu poin spesifik dari pendapat $firstName secara langsung dan natural (mis. "Setuju dengan poin $firstName soal...", "Menambahkan sedikit dari penjelasan $firstName tadi...", atau langsung nyambung ke argumennya).\n'
        '- DILARANG memakai pembuka template/kaku seperti "Izin menanggapi pendapat dari rekan...", "Saya sangat setuju dengan penjelasan yang telah diberikan", atau penutup formal seperti "Demikian tanggapan saya, terima kasih".\n'
        '- Tambahkan satu sudut pandang baru, contoh singkat, atau penguatan yang relevan dengan topik dosen tanpa terdengar seperti makalah.\n'
        '- DILARANG memakai tanda pisah panjang (—), format Markdown (**, #, backtick), emoji, atau kosakata klise AI (krusial, fundamental, komprehensif, holistik, signifikan, sinergi).\n'
        '- Cukup 1-2 paragraf pendek (sekitar 3-6 kalimat total).';

    final sw = Stopwatch()..start();
    final raw = await askRawLlm(
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      temperature: 0.75,
      maxOutputTokens: defaultChatMaxOutputTokens,
      thinkingBudget: 0,
    );
    final cleaned = cleanPlainForumText(raw);
    final completed = await _completeIfTruncated(
      systemPrompt: systemPrompt,
      partialText: cleaned,
      maxOutputTokens: 2048,
    );
    sw.stop();
    _lastResponseDurationMs = sw.elapsedMilliseconds;
    return completed;
  }

  /// Ekstrak daftar teks opsi jawaban baik dari List<String> maupun List<Map>
  List<String> _extractOptionStrings(dynamic rawOptions) {
    if (rawOptions is! List) return const [];
    final result = <String>[];
    for (final item in rawOptions) {
      if (item is String) {
        result.add(item);
      } else if (item is Map) {
        result.add(
          (item['optionText'] ?? item['text'] ?? item['jawaban'] ?? '')
              .toString(),
        );
      } else if (item != null) {
        result.add(item.toString());
      }
    }
    return result;
  }

  /// Menghapus awalan huruf ganda seperti "A. ", "b) ", "C: " dari teks opsi jawaban.
  static String stripOptionPrefix(String raw) {
    return raw
        .trim()
        .replaceFirst(RegExp(r'^[A-Ea-e][\.\)\:\-]\s*'), '')
        .trim();
  }

  static int? _matchOptionByText(String candidateText, List<String> cleanOptions) {
    final normCand = stripOptionPrefix(candidateText).toLowerCase();
    if (normCand.length < 2 || cleanOptions.isEmpty) return null;

    // 1. Exact match
    for (var i = 0; i < cleanOptions.length; i++) {
      if (cleanOptions[i].toLowerCase() == normCand) return i;
    }

    // 2. Strong substring containment (minimal 6 karakter agar tidak salah cocok)
    if (normCand.length >= 6) {
      int? subIdx;
      var subCount = 0;
      for (var i = 0; i < cleanOptions.length; i++) {
        final optLow = cleanOptions[i].toLowerCase();
        if (optLow.contains(normCand) || normCand.contains(optLow)) {
          subIdx = i;
          subCount++;
        }
      }
      if (subCount == 1 && subIdx != null) return subIdx;
    }

    // 3. Token Jaccard similarity >= 0.65
    Set<String> tokens(String s) => s
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 2)
        .toSet();
    final candTokens = tokens(normCand);
    if (candTokens.isEmpty) return null;

    int? bestIdx;
    double bestSim = 0;
    for (var i = 0; i < cleanOptions.length; i++) {
      final optTokens = tokens(cleanOptions[i]);
      if (optTokens.isEmpty) continue;
      final inter = candTokens.intersection(optTokens).length;
      final union = candTokens.union(optTokens).length;
      final sim = union == 0 ? 0.0 : inter / union;
      if (sim > bestSim) {
        bestSim = sim;
        bestIdx = i;
      }
    }
    return bestSim >= 0.65 ? bestIdx : null;
  }

  static int? _extractLetterOptionIndex(String rawLetter, int optCount) {
    final lower = rawLetter.trim().toLowerCase();
    if (lower.isEmpty) return null;
    final patterns = [
      RegExp(r'^[\(\[\s]*([a-e])(?:[\.\)\]\s:]|$)'),
      RegExp(r'\b(?:opsi|pilihan|jawaban(?:\s+yang\s+benar)?(?:\s+adalah)?)\s*[:\-]?\s*[\(\[]?([a-e])[\)\]\.]?\b'),
    ];
    for (final re in patterns) {
      final m = re.firstMatch(lower);
      if (m != null) {
        final idx = m.group(1)!.codeUnitAt(0) - 97;
        if (optCount <= 0 || (idx >= 0 && idx < optCount)) {
          return idx;
        }
      }
    }
    return null;
  }

  /// Parse respons batch JSON format ekstensi The PAMs (`quiz.js`):
  /// `{"items":[{"id_urut":1,"jenis_soal":"...","analisis":"...","jawaban":"a","jawaban_teks":"...","keyakinan":92}]}`
  /// sekaligus tahan terhadap format variasi huruf, teks jawaban, dan JSON terpotong.
  static Map<int, ({int optionIndex, int confidence, String reason, String? essayAnswer})>
      parseThePamsBatchResponse(
    String rawText,
    List<Map<String, dynamic>> batchItems,
  ) {
    final result =
        <int, ({int optionIndex, int confidence, String reason, String? essayAnswer})>{};
    if (rawText.trim().isEmpty) return result;

    final cleaned = stripReasoningTags(rawText)
        .trim()
        .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
        .replaceFirst(RegExp(r'\s*```$'), '')
        .trim();

    dynamic decoded;
    try {
      decoded = jsonDecode(cleaned);
    } catch (_) {
      final objStart = cleaned.indexOf('{');
      final objEnd = cleaned.lastIndexOf('}');
      final arrStart = cleaned.indexOf('[');
      final arrEnd = cleaned.lastIndexOf(']');
      String? slice;
      if (objStart != -1 && objEnd > objStart && (arrStart == -1 || objStart < arrStart)) {
        slice = cleaned.substring(objStart, objEnd + 1);
      } else if (arrStart != -1 && arrEnd > arrStart) {
        slice = cleaned.substring(arrStart, arrEnd + 1);
      }
      if (slice != null) {
        try {
          decoded = jsonDecode(slice);
        } catch (err) {
          AppLogger.warn('AiService', err);
        }
      }
    }

    List<dynamic> items = const [];
    if (decoded is Map && decoded['items'] is List) {
      items = decoded['items'] as List;
    } else if (decoded is List) {
      items = decoded;
    } else {
      // Recovery bila JSON array terpotong di tengah: ekstrak objek {...} yang sudah utuh.
      final recovered = <Map<String, dynamic>>[];
      for (final m in RegExp(r'\{[^{}]*"(?:jawaban|bestOptionIndex|correctOptionIndex)"[^{}]*\}')
          .allMatches(cleaned)) {
        try {
          final obj = jsonDecode(m.group(0)!);
          if (obj is Map<String, dynamic>) recovered.add(obj);
        } catch (err) {
          AppLogger.warn('AiService', err);
        }
      }
      items = recovered;
    }
    if (items.isEmpty) return result;

    for (var i = 0; i < items.length; i++) {
      final entry = items[i];
      if (entry is! Map) continue;
      final idUrut = (entry['id_urut'] as num?)?.toInt() ??
          (entry['index'] as num?)?.toInt();
      int seqIdx = -1;
      if (idUrut != null && idUrut >= 1 && idUrut <= batchItems.length) {
        seqIdx = idUrut - 1;
      } else if (idUrut != null) {
        // Cocokkan dengan nomor soal asli (q['index']) bila model mengembalikan nomor soal asli
        for (var k = 0; k < batchItems.length; k++) {
          final orig = (batchItems[k]['index'] as num?)?.toInt();
          if (orig == idUrut) {
            seqIdx = k;
            break;
          }
        }
      }
      if (seqIdx == -1 && i < batchItems.length) {
        seqIdx = i;
      }
      if (seqIdx < 0 || seqIdx >= batchItems.length) continue;

      final rawOpts = batchItems[seqIdx]['options'];
      final cleanOpts = <String>[];
      if (rawOpts is List) {
        for (final item in rawOpts) {
          if (item is String) {
            cleanOpts.add(stripOptionPrefix(item));
          } else if (item is Map) {
            cleanOpts.add(
              stripOptionPrefix(
                (item['optionText'] ?? item['text'] ?? item['jawaban'] ?? '')
                    .toString(),
              ),
            );
          } else if (item != null) {
            cleanOpts.add(stripOptionPrefix(item.toString()));
          }
        }
      }
      final optCount = cleanOpts.length;

      final rawLetter =
          (entry['jawaban'] ?? entry['letter'] ?? '').toString().trim();
      final rawAnswerText =
          (entry['jawaban_teks'] ?? entry['correctOptionText'] ?? '')
              .toString()
              .trim();

      int? letterIdx = _extractLetterOptionIndex(rawLetter, optCount);
      int? textIdx;
      if (rawAnswerText.isNotEmpty) {
        textIdx = _matchOptionByText(rawAnswerText, cleanOpts);
      }
      if (textIdx == null && rawLetter.length > 2) {
        textIdx = _matchOptionByText(rawLetter, cleanOpts);
      }

      int? optIdx;
      if (letterIdx != null && textIdx != null) {
        // Jika huruf & teks jawaban tidak konsisten (mis. AI salah hitung huruf opsi),
        // utamakan kecocokan teks opsi yang eksplisit dipilih AI.
        optIdx = (letterIdx == textIdx) ? letterIdx : textIdx;
      } else if (letterIdx != null) {
        optIdx = letterIdx;
      } else if (textIdx != null) {
        optIdx = textIdx;
      } else {
        final rawNum = entry['bestOptionIndex'] ??
            entry['correctOptionIndex'] ??
            entry['recommendedOptionIndex'];
        if (rawNum is num) {
          optIdx = rawNum.toInt();
        }
      }

      final essay = entry['essayAnswer']?.toString();
      // Jangan diam-diam default ke 0 (Opsi A) jika tidak ada pilihan valid sama sekali
      if (optIdx == null && optCount > 0 && (essay == null || essay.trim().isEmpty)) {
        continue;
      }
      final safeOptIdx = optCount > 0
          ? (optIdx ?? 0).clamp(0, optCount - 1)
          : (optIdx ?? 0);

      final confidence = ((entry['keyakinan'] ?? entry['confidence']) as num?)
              ?.toInt()
              .clamp(1, 100) ??
          88;
      final rawReason = (entry['analisis'] ??
              entry['reason'] ??
              entry['explanation'] ??
              'Jawaban paling tepat sesuai konsep materi.')
          .toString()
          .trim();
      final reason = rawReason;

      result[seqIdx] = (
        optionIndex: safeOptIdx,
        confidence: confidence,
        reason: reason,
        essayAnswer: essay,
      );
    }
    return result;
  }

  /// Pipeline penyelesaian kuis berakurasi tinggi:
  /// 1. Cache-First 0-Token (soal identik dari cache berkeyakinan tinggi)
  /// 2. Smart Chunked Batching (3 soal / request, thinkingBudget 1024, JSON mode + cross-check teks opsi)
  /// 3. Auto-Retry per soal bila ada item terlewat di batch (hindari jatuh ke heuristik lokal)
  /// 4. Selective Dual-AI Cross-Check untuk soal dengan keyakinan < 85%
  /// 5. Auto-persist hanya jawaban AI berkeyakinan tinggi (>= 90%, bukan freeCloud/lokal)
  Future<List<Map<String, dynamic>>> solveQuizQuestions({
    required List<Map<String, dynamic>> questions,
    String? courseName,
    String? sectionTitle,
    bool bypassCache = false,
  }) async {
    if (questions.isEmpty) return const [];

    final resultsByPos = <int, Map<String, dynamic>>{};
    final uncachedIndices = <int>[];

    // TAHAP 1: Gunakan memori jawaban benar sebelumnya (kecuali saat pengguna minta analisis ulang)
    for (var i = 0; i < questions.length; i++) {
      final q = questions[i];
      final reqIndex = q['index'] ?? (i + 1);
      final qText =
          (q['question'] ?? q['questionText'] ?? q['soal'] ?? '').toString();
      final opts = _extractOptionStrings(q['options']);
      final cachedAns = bypassCache ? null : _storage.getCachedQuizAnswer(qText);

      if (cachedAns != null && cachedAns.isNotEmpty && opts.isNotEmpty) {
        final normCached = stripOptionPrefix(cachedAns).toLowerCase();
        int? matchedOptIdx;
        for (var o = 0; o < opts.length; o++) {
          final cleanOpt = stripOptionPrefix(opts[o]).toLowerCase();
          if (cleanOpt == normCached || opts[o].trim().toLowerCase() == normCached) {
            matchedOptIdx = o;
            break;
          }
        }
        if (matchedOptIdx != null) {
          resultsByPos[i] = {
            if (q['id'] != null) 'id': q['id'],
            'index': reqIndex,
            'bestOptionIndex': matchedOptIdx,
            'correctOptionIndex': matchedOptIdx,
            'correctOptionText': opts[matchedOptIdx],
            'confidence': 99,
            'isFallback': false,
            'sourceLabel': 'Dari kuis sebelumnya',
            'reason': 'Menggunakan jawaban yang sudah tersimpan dari kuis sebelumnya.',
          };
          continue;
        }
      }
      uncachedIndices.add(i);
    }

    // TAHAP 2: Smart Chunked Batching (3 soal per 1 request API — akurasi tinggi & anti-terpotong)
    const batchSystemPrompt =
        'Anda adalah Profesor dan Dosen Penguji Ahli di Universitas Pamulang (UNPAM).\n'
        'Tugas Anda menjawab soal ujian pilihan ganda dengan akurasi setinggi mungkin.\n'
        'PROSEDUR WAJIB UNTUK SETIAP SOAL:\n'
        '1. Baca pertanyaan dengan sangat teliti. Periksa kata negasi ("KECUALI", "BUKAN", "TIDAK TERMASUK", "TIDAK BENAR", "YANG SALAH"). Jika ada negasi, cari satu-satunya opsi yang salah/menyimpang.\n'
        '2. Untuk soal hitungan, logika, subnetting, basis data, akuntansi, atau kode program: kerjakan perhitungan langkah demi langkah di field "analisis" SEBELUM menentukan huruf "jawaban".\n'
        '3. Bandingkan setiap opsi satu per satu lalu pilih yang paling akurat secara keilmuan. Tulis KEDUANYA: huruf kecil opsi di "jawaban" (a/b/c/d/e) DAN kutipan teks opsi terpilih di "jawaban_teks".\n'
        '4. Kembalikan JSON MURNI berbentuk objek tanpa teks lain di luar JSON:\n'
        '{"items":[{"id_urut":1,"jenis_soal":"positif|jebakan_negatif|hitungan_kode","analisis":"penalaran singkat & akurat","jawaban":"a","jawaban_teks":"isi teks opsi yang dipilih","keyakinan":92}]}\n'
        '5. Nilai "keyakinan" harus jujur (50-98). Jika soal esai tanpa opsi, isi "essayAnswer". Jangan gunakan emoji.';

    String buildBatchUserPrompt(List<int> chunkPositions) {
      final buf = StringBuffer()
        ..writeln('Mata Kuliah: ${courseName ?? "Perkuliahan UNPAM"}');
      if (sectionTitle != null && sectionTitle.trim().isNotEmpty) {
        buf.writeln('Topik Pertemuan: ${sectionTitle.trim()}');
      }
      buf.writeln('');
      for (var cIdx = 0; cIdx < chunkPositions.length; cIdx++) {
        final q = questions[chunkPositions[cIdx]];
        final qText =
            (q['question'] ?? q['questionText'] ?? q['soal'] ?? '').toString();
        final opts = _extractOptionStrings(q['options']);
        final letters = List.generate(
          opts.length,
          (oIdx) => String.fromCharCode(97 + oIdx),
        );
        buf.writeln(
          '--- SOAL #${cIdx + 1} (id_urut: ${cIdx + 1}, pilihan sah: [${letters.join(", ")}]) ---',
        );
        buf.writeln(qText);
        if (opts.isNotEmpty) {
          buf.writeln('Pilihan:');
          for (var oIdx = 0; oIdx < opts.length; oIdx++) {
            final cleanOptText = stripOptionPrefix(opts[oIdx]);
            buf.writeln('${letters[oIdx]}. $cleanOptText');
          }
        }
        buf.writeln('');
      }
      buf.writeln(
        'Selesaikan seluruh ${chunkPositions.length} soal di atas dalam JSON murni {"items":[...]}.',
      );
      return buf.toString();
    }

    Future<void> processChunk(
      List<int> chunkPositions, {
      Uint8List? imageBytes,
      String? mimeType,
    }) async {
      final chunkItems = chunkPositions.map((p) => questions[p]).toList();
      final userPrompt = buildBatchUserPrompt(chunkPositions);

      final primaryRes = await _askRawLlmWithMeta(
        systemPrompt: batchSystemPrompt,
        userPrompt: userPrompt,
        imageBytes: imageBytes,
        mimeType: mimeType,
        temperature: 0.0,
        maxOutputTokens: quizBatchMaxOutputTokens,
        jsonMode: true,
        thinkingBudget: 1024,
      );

      final parsedMap = primaryRes != null
          ? Map<int, ({int optionIndex, int confidence, String reason, String? essayAnswer})>.from(
              parseThePamsBatchResponse(primaryRes.text, chunkItems),
            )
          : <int, ({int optionIndex, int confidence, String reason, String? essayAnswer})>{};

      // TAHAP 2B: Jika ada soal dalam batch yang gagal ter-parse, retry 1-per-1 ke LLM
      if (primaryRes != null && parsedMap.length < chunkPositions.length) {
        for (var cIdx = 0; cIdx < chunkPositions.length; cIdx++) {
          if (parsedMap.containsKey(cIdx)) continue;
          final singlePos = [chunkPositions[cIdx]];
          final singleRes = await _askRawLlmWithMeta(
            systemPrompt: batchSystemPrompt,
            userPrompt: buildBatchUserPrompt(singlePos),
            imageBytes: imageBytes,
            mimeType: mimeType,
            temperature: 0.0,
            maxOutputTokens: 2048,
            jsonMode: true,
            thinkingBudget: 1024,
          );
          if (singleRes != null && singleRes.text.isNotEmpty) {
            final singleParsed = parseThePamsBatchResponse(
              singleRes.text,
              [questions[chunkPositions[cIdx]]],
            );
            if (singleParsed.containsKey(0)) {
              parsedMap[cIdx] = singleParsed[0]!;
            }
          }
        }
      }

      // TAHAP 3: Verifikasi ulang untuk soal yang tingkat keyakinannya < 85%
      final lowConfPositions = <int>[];
      if (primaryRes != null &&
          primaryRes.provider != AiProviderType.freeCloud) {
        for (var cIdx = 0; cIdx < chunkPositions.length; cIdx++) {
          final item = parsedMap[cIdx];
          if (item != null && item.confidence < crossCheckThreshold) {
            lowConfPositions.add(chunkPositions[cIdx]);
          }
        }
      }

      Map<int, ({int optionIndex, int confidence, String reason, String? essayAnswer})>
          crossCheckMap = const {};
      String secondProviderLabel = 'AI ke-2';
      if (lowConfPositions.isNotEmpty && primaryRes != null) {
        final secondItems = lowConfPositions.map((p) => questions[p]).toList();
        var secondRes = await _askRawLlmWithMeta(
          systemPrompt: batchSystemPrompt,
          userPrompt: buildBatchUserPrompt(lowConfPositions),
          imageBytes: imageBytes,
          mimeType: mimeType,
          temperature: 0.0,
          maxOutputTokens: defaultChatMaxOutputTokens,
          jsonMode: true,
          thinkingBudget: 1024,
          excludeProviders: {primaryRes.provider},
          allowCloudFallback: false,
        );
        // Jika pengguna hanya punya 1 kunci AI, lakukan pemeriksaan ulang mandiri pada AI yang sama
        secondRes ??= await _askRawLlmWithMeta(
          systemPrompt:
              '$batchSystemPrompt\nPERHATIAN KHUSUS: Periksa ulang soal-soal berikut dengan ekstra hati-hati terhadap jebakan kata dan hitungan.',
          userPrompt: buildBatchUserPrompt(lowConfPositions),
          imageBytes: imageBytes,
          mimeType: mimeType,
          temperature: 0.0,
          maxOutputTokens: defaultChatMaxOutputTokens,
          jsonMode: true,
          thinkingBudget: 1536,
          allowCloudFallback: false,
        );
        if (secondRes != null && secondRes.text.isNotEmpty) {
          secondProviderLabel = secondRes.label;
          crossCheckMap = parseThePamsBatchResponse(secondRes.text, secondItems);
        }
      }

      for (var cIdx = 0; cIdx < chunkPositions.length; cIdx++) {
        final pos = chunkPositions[cIdx];
        final q = questions[pos];
        final reqIndex = q['index'] ?? (pos + 1);
        final opts = _extractOptionStrings(q['options']);
        final primaryItem = parsedMap[cIdx];

        if (primaryItem != null) {
          var finalIdx = primaryItem.optionIndex;
          var finalConf = primaryItem.confidence;
          var finalReason = primaryItem.reason;
          var sourceLabel = primaryRes?.label ?? 'AI';

          // Gabungkan hasil pemeriksaan ulang bila ada
          final lowSeq = lowConfPositions.indexOf(pos);
          if (lowSeq != -1 && crossCheckMap.containsKey(lowSeq)) {
            final secondItem = crossCheckMap[lowSeq]!;
            if (secondItem.optionIndex == primaryItem.optionIndex) {
              finalConf = [primaryItem.confidence, secondItem.confidence, 95]
                  .reduce((a, b) => a > b ? a : b);
              if (secondProviderLabel != sourceLabel) {
                sourceLabel = '$sourceLabel & $secondProviderLabel';
              }
            } else if (secondItem.confidence > primaryItem.confidence) {
              finalIdx = secondItem.optionIndex;
              finalConf = secondItem.confidence;
              finalReason = secondItem.reason;
              sourceLabel = secondProviderLabel;
            }
          }

          if (opts.isNotEmpty) {
            finalIdx = finalIdx.clamp(0, opts.length - 1);
          }

          resultsByPos[pos] = {
            if (q['id'] != null) 'id': q['id'],
            'index': reqIndex,
            'bestOptionIndex': finalIdx,
            'correctOptionIndex': finalIdx,
            'correctOptionText': opts.isNotEmpty ? opts[finalIdx] : '',
            'confidence': finalConf,
            'isFallback': false,
            'sourceLabel': sourceLabel,
            'reason': finalReason,
            if (primaryItem.essayAnswer != null)
              'essayAnswer': primaryItem.essayAnswer!,
          };
        } else {
          // JANGAN memilih opsi secara acak ketika AI gagal merespons!
          final errSummary = _lastProviderErrors.isNotEmpty
              ? _lastProviderErrors.first
              : (imageBytes != null
                  ? 'Vision AI belum berhasil membaca gambar soal ini. Pasang API key provider Vision (Gemini, OpenRouter, NVIDIA NIM, Mistral, atau Claude).'
                  : 'Layanan AI sedang tidak dapat dihubungi. Periksa koneksi internet atau pengaturan pilihan AI Anda.');
          resultsByPos[pos] = {
            if (q['id'] != null) 'id': q['id'],
            'index': reqIndex,
            'bestOptionIndex': -1,
            'correctOptionIndex': -1,
            'correctOptionText': '',
            'confidence': 0,
            'isFallback': true,
            'sourceLabel': 'AI belum merespons',
            'errorDetail': errSummary,
            'reason': 'AI belum dapat menjawab soal ini. $errSummary',
          };
        }
      }
    }

    final visionIndices = <int>[];
    final textOnlyIndices = <int>[];
    for (final pos in uncachedIndices) {
      final rawBytes = questions[pos]['imageBytes'];
      if (rawBytes is Uint8List && rawBytes.isNotEmpty) {
        visionIndices.add(pos);
      } else {
        textOnlyIndices.add(pos);
      }
    }

    for (final pos in visionIndices) {
      final q = questions[pos];
      await processChunk(
        [pos],
        imageBytes: q['imageBytes'] as Uint8List?,
        mimeType: (q['mimeType'] ?? 'image/jpeg').toString(),
      );
    }

    for (var start = 0; start < textOnlyIndices.length; start += quizBatchSize) {
      final end = (start + quizBatchSize).clamp(0, textOnlyIndices.length);
      await processChunk(textOnlyIndices.sublist(start, end));
    }

    return List.generate(questions.length, (i) => resultsByPos[i]!);
  }

  /// Menganalisis butir kuesioner dosen / evaluasi perkuliahan Mentari (kompatibel dengan MentariNativeQuestionnaireScreen & QuickSurvey.js)
  Future<Map<String, dynamic>> analyzeQuestionnaire({
    required List<Map<String, dynamic>> questions,
    String? courseName,
    bool includeFeedbackDraft = true,
  }) async {
    const defaultFeedback =
        'Penyampaian materi dan modul pembelajaran di Mentari LMS sangat lengkap, jelas, dan terstruktur dengan baik. Terima kasih kepada Bapak/Ibu dosen atas dedikasi serta bimbingannya selama perkuliahan.';

    // Bangun rekomendasi evaluasi positif ("Ya" / nilai tertinggi) secara instan & deterministik
    final List<Map<String, dynamic>> positiveAnswers = [];
    for (var idx = 0; idx < questions.length; idx++) {
      final q = questions[idx];
      final reqIndex = q['index'] ?? (idx + 1);
      final opts = _extractOptionStrings(q['options']);
      int bestIdx = 0;
      for (int i = 0; i < opts.length; i++) {
        final optText = opts[i].toLowerCase();
        if (optText == 'ya' ||
            optText.startsWith('ya ') ||
            optText.contains('sangat baik') ||
            optText.contains('sangat setuju') ||
            optText.contains('selalu')) {
          bestIdx = i;
          break;
        }
      }
      positiveAnswers.add({
        'index': reqIndex,
        'recommendedOptionIndex': bestIdx,
        'bestOptionIndex': bestIdx,
        'reason': 'Evaluasi positif pelaksanaan perkuliahan.',
      });
    }

    if (!includeFeedbackDraft) {
      return {
        'answers': positiveAnswers,
        'feedbackDraft': defaultFeedback,
        'feedbackSuggestion': defaultFeedback,
      };
    }

    try {
      final raw = await askRawLlm(
        systemPrompt:
            'Anda adalah mahasiswa Universitas Pamulang yang menuliskan pesan kesan dan saran evaluasi perkuliahan untuk dosen secara santun, apresiatif, dan konstruktif dalam 2 kalimat Bahasa Indonesia yang baik tanpa emoji.',
        userPrompt:
            'Buatkan 2 kalimat catatan saran dan ucapan terima kasih yang sopan untuk evaluasi kuesioner mata kuliah ${courseName ?? "Perkuliahan UNPAM"}:',
      );
      final cleanFeedback = cleanPlainForumText(raw);
      final finalFeedback =
          cleanFeedback.isNotEmpty ? cleanFeedback : defaultFeedback;
      return {
        'answers': positiveAnswers,
        'feedbackDraft': finalFeedback,
        'feedbackSuggestion': finalFeedback,
      };
    } catch (_) {
      return {
        'answers': positiveAnswers,
        'feedbackDraft': defaultFeedback,
        'feedbackSuggestion': defaultFeedback,
      };
    }
  }

  /// Melakukan parafrase cerdas terhadap draf tugas/teks mahasiswa
  Future<ParaphraseResult> paraphraseAcademicText({
    required String text,
    required ParaphraseMode mode,
    bool includeCitationAdvice = false,
    String? courseName,
  }) async {
    String modeInstruction;
    switch (mode) {
      case ParaphraseMode.academic:
        modeInstruction =
            'Gaya Akademis & Baku: Gunakan kosakata baku Bahasa Indonesia (PUEBI/KBBI), struktur kalimat formal ragam ilmiah, transisi logis antarparagraf, dan terminologi yang tepat untuk karya ilmiah/makalah.';
        break;
      case ParaphraseMode.humanizer:
        modeInstruction =
            'Gaya Lugas & Alami (Humanizer Orisinal): Rombak total struktur kalimat agar mengalir santun, luwes, dan bernalar seperti pemikiran asli mahasiswa Indonesia. Variasikan panjang kalimat. HINDARI struktur kaku atau frasa pengantar khas bot AI agar tidak terdeteksi plagiat / AI detector.';
        break;
      case ParaphraseMode.concise:
        modeInstruction =
            'Gaya Ringkas & Padat: Pangkas kalimat bertele-tele dan redudansi kata. Sampaikan gagasan utama dalam kalimat yang padat, tajam, dan langsung ke inti permasalahan tanpa menghilangkan substansi.';
        break;
      case ParaphraseMode.expansive:
        modeInstruction =
            'Gaya Ekspansif & Analitis: Elaborasi ide dasar menjadi pemaparan naratif yang mendalam, lengkapi dengan penalaran sebab-akibat atau contoh aplikasi nyata di lapangan/industri yang relevan.';
        break;
    }

    final systemPrompt =
        'Anda adalah pakar penulisan akademik dan editor bahasa profesional untuk civitas akademika Universitas Pamulang.\n'
        'Tugas Anda: Melakukan parafrase berkualitas tinggi terhadap teks mahasiswa berdasarkan mode yang diminta.\n\n'
        'Aturan Khusus:\n'
        '1. $modeInstruction\n'
        '2. Jangan tambahkan kata pembuka/penutup seperti "Berikut adalah hasil parafrasenya:" atau "Semoga membantu".\n'
        '3. ${includeCitationAdvice ? 'Di akhir teks, tambahkan baris pemisah "---SITASI---" lalu sertakan 1-2 contoh format sitasi referensi yang relevan dalam format APA 7th Edition.' : 'Jangan sertakan format sitasi kecuali diminta.'}\n'
        '4. JANGAN gunakan emoji apa pun.';

    final userPrompt =
        'Konteks Mata Kuliah: ${courseName ?? "Umum / Universitas Pamulang"}\n\n'
        'Teks Asli Mahasiswa:\n"""\n$text\n"""\n\n'
        'Hasil Parafrase:';

    final sw = Stopwatch()..start();
    final res = await _askRawLlmWithMeta(
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      temperature: 0.4,
      maxOutputTokens: defaultChatMaxOutputTokens,
      thinkingBudget: 0,
    );
    sw.stop();
    _lastResponseDurationMs = sw.elapsedMilliseconds;

    if (res == null || res.text.trim().isEmpty) {
      final detail = _lastProviderErrors.isNotEmpty
          ? _lastProviderErrors.last
          : 'Semua provider AI sedang tidak merespons. Periksa koneksi atau pengaturan kunci AI Anda.';
      throw Exception(detail);
    }

    String paraphrased = stripReasoningTags(res.text).trim();
    if (paraphrased.isEmpty) {
      throw Exception(
        'Respons parafrase dari ${res.label} kosong. Silakan coba lagi atau ganti model AI.',
      );
    }
    String? citationAdvice;

    if (includeCitationAdvice && paraphrased.contains('---SITASI---')) {
      final parts = paraphrased.split('---SITASI---');
      paraphrased = parts[0].trim();
      if (parts.length > 1) {
        citationAdvice = parts[1].trim();
      }
    }

    final origWords = ParaphraseResult.countWords(text);
    final resWords = ParaphraseResult.countWords(paraphrased);

    return ParaphraseResult(
      originalText: text,
      paraphrasedText: paraphrased,
      mode: mode,
      originalWordCount: origWords,
      resultWordCount: resWords,
      citationAdvice: citationAdvice,
      responseDurationMs: sw.elapsedMilliseconds,
      providerLabel: res.label,
    );
  }
}
