import 'package:flutter/material.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../theme/app_theme.dart';

enum MentariModuleType {
  resource,
  forum,
  quiz,
  questionnaire,
  assign,
  attendance,
  url,
  page,
  other,
}

class MentariModuleModel {
  final int id;
  final String rawId;
  final String name;
  final MentariModuleType type;
  final String kodeTemplate;
  final String url;
  final String? description;
  final String? fileUrl;
  final String? fileName;
  final int? fileSize;
  final bool isCompleted;
  final bool haveAction;
  final int quizDurationMinutes;
  final bool onePagePerQuestion;
  final DateTime? dueDate;
  final String? warningAlert;

  const MentariModuleModel({
    required this.id,
    this.rawId = '',
    required this.name,
    required this.type,
    this.kodeTemplate = '',
    this.url = '',
    this.description,
    this.fileUrl,
    this.fileName,
    this.fileSize,
    this.isCompleted = false,
    this.haveAction = true,
    this.quizDurationMinutes = 60,
    this.onePagePerQuestion = true,
    this.dueDate,
    this.warningAlert,
  });

  static MentariModuleType parseModuleType(String raw) {
    final lower = raw.toLowerCase().trim();
    return switch (lower) {
      'resource' ||
      'file' ||
      'folder' ||
      'rps' ||
      'buku_isbn' ||
      'power_point' ||
      'artikel_riset' ||
      'materi_lainnya' =>
        MentariModuleType.resource,
      'forum' || 'discussion' || 'forum_diskusi' => MentariModuleType.forum,
      'quiz' || 'pre_test' || 'post_test' => MentariModuleType.quiz,
      'quesioner' ||
      'kuesioner' ||
      'questionnaire' ||
      'survei' =>
        MentariModuleType.questionnaire,
      'assign' ||
      'assignment' ||
      'assigment' ||
      'penugasan_terstruktur' ||
      'uas' ||
      'uts' ||
      'ujian' ||
      'soal_uas' ||
      'soal_uts' ||
      'tugas_uas' ||
      'tugas_uts' ||
      'penugasan_uas' ||
      'penugasan_uts' ||
      'ujian_akhir_semester' ||
      'ujian_tengah_semester' =>
        MentariModuleType.assign,
      'quiz_uas' || 'quiz_uts' => MentariModuleType.quiz,
      'attendance' || 'presensi' => MentariModuleType.attendance,
      'url' || 'link' || 'link_vcon' || 'video_ajar' => MentariModuleType.url,
      'page' || 'book' || 'label' => MentariModuleType.page,
      _ => lower.contains('quiz') || lower.contains('kuis')
          ? MentariModuleType.quiz
          : (lower.contains('assign') ||
                  lower.contains('assigment') ||
                  lower.contains('penugasan') ||
                  lower.contains('tugas') ||
                  RegExp(r'\b(uas|uts|ujian)\b').hasMatch(lower)
              ? MentariModuleType.assign
              : MentariModuleType.other),
    };
  }

  IconData get icon => switch (type) {
        MentariModuleType.resource => Icons.description_rounded,
        MentariModuleType.forum => Icons.forum_rounded,
        MentariModuleType.quiz => Icons.quiz_rounded,
        MentariModuleType.questionnaire => Icons.fact_check_rounded,
        MentariModuleType.assign => Icons.assignment_rounded,
        MentariModuleType.attendance => Icons.how_to_reg_rounded,
        MentariModuleType.url => Icons.link_rounded,
        MentariModuleType.page => Icons.menu_book_rounded,
        MentariModuleType.other => Icons.extension_rounded,
      };

  Color get color => switch (type) {
        MentariModuleType.resource => AppTheme.primaryBlue,
        MentariModuleType.forum => Colors.teal,
        MentariModuleType.quiz => AppTheme.accentGold,
        MentariModuleType.questionnaire => AppTheme.successGreen,
        MentariModuleType.assign => AppTheme.accentGold,
        MentariModuleType.attendance => AppTheme.successGreen,
        MentariModuleType.url => AppTheme.primaryBlue,
        MentariModuleType.page => AppTheme.primaryLight,
        MentariModuleType.other => Colors.grey.shade600,
      };

  String get typeLabel => switch (type) {
        MentariModuleType.resource => 'Materi / Berkas',
        MentariModuleType.forum => 'Forum Diskusi',
        MentariModuleType.quiz => 'Kuis Pertemuan',
        MentariModuleType.questionnaire => 'Kuesioner Pertemuan',
        MentariModuleType.assign => 'Tugas Kuliah',
        MentariModuleType.attendance => 'Presensi Mandiri',
        MentariModuleType.url => 'Tautan Luar',
        MentariModuleType.page => 'Modul Bacaan',
        MentariModuleType.other => 'Aktivitas',
      };

  bool get isPdf =>
      (fileName != null && fileName!.toLowerCase().endsWith('.pdf')) ||
      (fileUrl != null && fileUrl!.toLowerCase().contains('.pdf')) ||
      name.toLowerCase().contains('.pdf');

  bool get isDownloadable =>
      type == MentariModuleType.resource &&
      ((fileUrl != null && fileUrl!.isNotEmpty) || url.isNotEmpty);

  /// Bernilai true jika server Mentari mengirim `warningAlert` yang menandakan
  /// aktivitas belum dibuka dosen atau masih terkunci prasyarat.
  bool get isLockedByWarning {
    final w = warningAlert?.trim().toLowerCase() ?? '';
    if (w.isEmpty) return false;
    return w.contains('belum tersedia') ||
        w.contains('terlebih dahulu') ||
        w.contains('belum dibuka') ||
        w.contains('terkunci');
  }

  String get formattedFileSize {
    if (fileSize == null || fileSize! <= 0) return '';
    final kb = fileSize! / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(1)} MB';
  }

  static String? resolveSakuraUrl(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == 'null') return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      return '${ApiConstants.mentariBaseUrl}$trimmed';
    }
    return '${ApiConstants.sakuraFileBaseUrl}/$trimmed';
  }

  factory MentariModuleModel.fromJson(Map<String, dynamic> json) {
    String? fUrl;
    String? fName;
    int? fSize;

    if (json['contents'] is List && (json['contents'] as List).isNotEmpty) {
      final first = (json['contents'] as List).first;
      if (first is Map<String, dynamic>) {
        fUrl = first['fileurl']?.toString();
        fName = first['filename']?.toString();
        final rawSize = first['filesize'];
        if (rawSize is num) fSize = rawSize.toInt();
      }
    }

    DateTime? due;
    final rawDue = json['dates'];
    if (rawDue is List) {
      for (final d in rawDue) {
        if (d is Map && d['label']?.toString().toLowerCase().contains('due') == true) {
          final ts = d['timestamp'];
          if (ts is num) {
            due = DateTime.fromMillisecondsSinceEpoch(ts.toInt() * 1000);
          }
        }
      }
    }
    if (due == null && json['dueDate'] != null) {
      due = DateTime.tryParse(json['dueDate'].toString());
    }

    final rawTemplate = json['kode_template']?.toString().trim() ?? '';
    final rawType = (rawTemplate.isNotEmpty
            ? rawTemplate
            : (json['tipe'] ?? json['modname'] ?? json['type'] ?? 'other'))
        .toString();
    var parsedType = parseModuleType(rawType);
    final rawLink = (json['link'] ?? json['url'] ?? '').toString().trim();
    final url = (rawLink.isNotEmpty &&
            !rawLink.startsWith('http') &&
            !rawLink.startsWith('/'))
        ? (resolveSakuraUrl(rawLink) ?? rawLink)
        : rawLink;
    final name = (json['judul'] ?? json['name'] ?? 'Aktivitas Perkuliahan').toString();
    final rawIdStr = (json['rawId'] ?? json['id'] ?? '').toString();

    int parsedId = int.tryParse(rawIdStr) ?? 0;
    if (parsedId == 0 && rawIdStr.isNotEmpty) {
      parsedId = rawIdStr.hashCode.abs();
    }

    final isCompleted = json['completion'] == true ||
        json['completion'] == 1 ||
        json['isCompleted'] == true ||
        json['completiondata']?['state'] == 1;

    int duration = 60;
    bool onePage = true;
    final settingQuiz = json['setting_quiz'];
    if (settingQuiz is Map) {
      if (settingQuiz.isNotEmpty && parsedType == MentariModuleType.assign) {
        parsedType = MentariModuleType.quiz;
      }
      duration = (settingQuiz['duration'] as num?)?.toInt() ?? 60;
      onePage = settingQuiz['one_page_per_question'] != false;
    } else if (json['quizDurationMinutes'] is num) {
      duration = (json['quizDurationMinutes'] as num).toInt();
    }

    final resolvedFileUrl = resolveSakuraUrl(json['file']?.toString()) ??
        resolveSakuraUrl(json['fileUrl']?.toString()) ??
        resolveSakuraUrl(fUrl) ??
        resolveSakuraUrl(json['fileurl']?.toString()) ??
        (parsedType == MentariModuleType.resource ? resolveSakuraUrl(url) : null);

    return MentariModuleModel(
      id: parsedId,
      rawId: rawIdStr,
      name: name,
      type: parsedType,
      kodeTemplate: (rawTemplate.isNotEmpty ? rawTemplate : rawType),
      url: url,
      description: (json['konten'] ?? json['description'])?.toString(),
      fileUrl: resolvedFileUrl,
      fileName: fName ?? json['filename']?.toString() ?? json['fileName']?.toString(),
      fileSize: fSize ?? (json['fileSize'] as num?)?.toInt(),
      isCompleted: isCompleted,
      haveAction: json['haveAction'] != false,
      quizDurationMinutes: duration,
      onePagePerQuestion: onePage,
      dueDate: due,
      warningAlert: json['warningAlert']?.toString(),
    );
  }

  MentariModuleModel copyWith({
    bool? isCompleted,
    String? fileUrl,
  }) {
    return MentariModuleModel(
      id: id,
      rawId: rawId,
      name: name,
      type: type,
      kodeTemplate: kodeTemplate,
      url: url,
      description: description,
      fileUrl: fileUrl ?? this.fileUrl,
      fileName: fileName,
      fileSize: fileSize,
      isCompleted: isCompleted ?? this.isCompleted,
      haveAction: haveAction,
      quizDurationMinutes: quizDurationMinutes,
      onePagePerQuestion: onePagePerQuestion,
      dueDate: dueDate,
      warningAlert: warningAlert,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'rawId': rawId,
        'name': name,
        'type': type.name,
        'kode_template': kodeTemplate,
        'url': url,
        'description': description,
        'fileUrl': fileUrl,
        'fileName': fileName,
        'fileSize': fileSize,
        'isCompleted': isCompleted,
        'haveAction': haveAction,
        'quizDurationMinutes': quizDurationMinutes,
        'onePagePerQuestion': onePagePerQuestion,
        'dueDate': dueDate?.toIso8601String(),
        if (warningAlert != null) 'warningAlert': warningAlert,
      };
}
