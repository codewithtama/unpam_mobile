import 'dart:typed_data';

enum AiMessageType { text, quiz, summary, discussionDraft }

class QuizItem {
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;
  int? userSelectedIndex;

  QuizItem({
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanation,
    this.userSelectedIndex,
  });

  bool get isAnswered => userSelectedIndex != null;
  bool get isCorrect => userSelectedIndex == correctIndex;

  factory QuizItem.fromJson(Map<String, dynamic> json) {
    final opts = (json['options'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];
    return QuizItem(
      question: json['question']?.toString() ?? '',
      options: opts,
      correctIndex: json['correctIndex'] is int ? json['correctIndex'] as int : 0,
      explanation: json['explanation']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'question': question,
      'options': options,
      'correctIndex': correctIndex,
      'explanation': explanation,
    };
  }
}

class AiMessage {
  final String id;
  final String content;
  final bool isUser;
  final DateTime timestamp;
  final AiMessageType type;
  final List<QuizItem>? quizItems;
  final String? relatedCourseName;
  final Uint8List? imageBytes;
  final int? responseDurationMs;
  final String? providerLabel;

  AiMessage({
    required this.id,
    required this.content,
    required this.isUser,
    required this.timestamp,
    this.type = AiMessageType.text,
    this.quizItems,
    this.relatedCourseName,
    this.imageBytes,
    this.responseDurationMs,
    this.providerLabel,
  });

  AiMessage copyWith({
    int? responseDurationMs,
    String? providerLabel,
  }) {
    return AiMessage(
      id: id,
      content: content,
      isUser: isUser,
      timestamp: timestamp,
      type: type,
      quizItems: quizItems,
      relatedCourseName: relatedCourseName,
      imageBytes: imageBytes,
      responseDurationMs: responseDurationMs ?? this.responseDurationMs,
      providerLabel: providerLabel ?? this.providerLabel,
    );
  }

  /// Format durasi respons AI ke satuan detik (mis. `0.4 dtk`, `1.2 dtk`).
  static String? formatResponseSeconds(int? durationMs) {
    if (durationMs == null || durationMs < 0) return null;
    final seconds = durationMs / 1000.0;
    final formatted = durationMs < 100
        ? seconds.toStringAsFixed(2)
        : seconds.toStringAsFixed(1);
    return '$formatted dtk';
  }
}
