enum AiProviderType {
  gemini,
  groq,
  deepseek,
  claude,
  qwen,
  openai,
  openrouter,
  freeCloud,
}

class AiModelOption {
  final String id;
  final String name;
  final String shortName;
  final String description;
  final AiProviderType provider;
  final bool supportsVision;
  final String defaultModelId;
  final String apiKeyDocsUrl;

  const AiModelOption({
    required this.id,
    required this.name,
    required this.shortName,
    required this.description,
    required this.provider,
    required this.supportsVision,
    required this.defaultModelId,
    required this.apiKeyDocsUrl,
  });

  static const List<AiModelOption> availableModels = [
    AiModelOption(
      id: 'free_cloud',
      name: 'The PAMs Cloud AI',
      shortName: 'Cloud AI',
      description: 'Bebas kuota, tanpa API key. Cepat untuk tanya jawab umum & tugas perkuliahan.',
      provider: AiProviderType.freeCloud,
      supportsVision: false,
      defaultModelId: 'openai-fast',
      apiKeyDocsUrl: '',
    ),
    AiModelOption(
      id: 'gemini',
      name: 'Google Gemini',
      shortName: 'Gemini',
      description: 'Otomatis memilih model Gemini terbaru yang aktif di kunci Anda, mendukung baca gambar soal.',
      provider: AiProviderType.gemini,
      supportsVision: true,
      defaultModelId: 'gemini-3-flash-preview',
      apiKeyDocsUrl: 'https://aistudio.google.com/app/apikey',
    ),
    AiModelOption(
      id: 'groq',
      name: 'GroqCloud',
      shortName: 'Groq',
      description: 'Respons super cepat dengan perpindahan model otomatis bila salah satu sedang penuh.',
      provider: AiProviderType.groq,
      supportsVision: false,
      defaultModelId: 'llama-3.3-70b-versatile',
      apiKeyDocsUrl: 'https://console.groq.com/keys',
    ),
    AiModelOption(
      id: 'openrouter',
      name: 'OpenRouter',
      shortName: 'OpenRouter',
      description: 'Satu kunci untuk banyak pilihan AI pintar, otomatis memakai jalur gratis bila saldo kosong.',
      provider: AiProviderType.openrouter,
      supportsVision: true,
      defaultModelId: 'deepseek/deepseek-chat',
      apiKeyDocsUrl: 'https://openrouter.ai/keys',
    ),
    AiModelOption(
      id: 'deepseek',
      name: 'DeepSeek',
      shortName: 'DeepSeek',
      description: 'Kuat untuk analisis mendalam, soal hitungan, logika, dan pemrograman.',
      provider: AiProviderType.deepseek,
      supportsVision: false,
      defaultModelId: 'deepseek-chat',
      apiKeyDocsUrl: 'https://platform.deepseek.com/api_keys',
    ),
    AiModelOption(
      id: 'claude',
      name: 'Anthropic Claude',
      shortName: 'Claude',
      description: 'Penalaran bertahap yang teliti untuk soal kompleks, diskusi panjang, dan gambar soal.',
      provider: AiProviderType.claude,
      supportsVision: true,
      defaultModelId: 'claude-sonnet-4-5',
      apiKeyDocsUrl: 'https://console.anthropic.com/settings/keys',
    ),
    AiModelOption(
      id: 'qwen',
      name: 'Alibaba Qwen',
      shortName: 'Qwen',
      description: 'Model multibahasa yang akurat untuk soal teori, diskusi, dan rangkuman materi.',
      provider: AiProviderType.qwen,
      supportsVision: false,
      defaultModelId: 'qwen-max',
      apiKeyDocsUrl: 'https://dashscope.console.aliyun.com/',
    ),
    AiModelOption(
      id: 'openai',
      name: 'OpenAI ChatGPT',
      shortName: 'ChatGPT',
      description: 'Model serbaguna untuk kuis, diskusi, tugas, dan baca gambar soal.',
      provider: AiProviderType.openai,
      supportsVision: true,
      defaultModelId: 'gpt-4o-mini',
      apiKeyDocsUrl: 'https://platform.openai.com/api-keys',
    ),
  ];

  static AiModelOption getById(String id) {
    return availableModels.firstWhere(
      (m) => m.id == id,
      orElse: () => availableModels.first, // Fallback to free_cloud
    );
  }
}
