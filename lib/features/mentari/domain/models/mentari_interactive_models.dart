import 'mentari_module_model.dart';

class MentariParticipantModel {
  final String nim;
  final String namaMahasiswa;
  final String alamatEmail;
  final String noHpMahasiswa;

  const MentariParticipantModel({
    required this.nim,
    required this.namaMahasiswa,
    this.alamatEmail = '-',
    this.noHpMahasiswa = '-',
  });

  String get initials {
    final parts = namaMahasiswa
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'M';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  factory MentariParticipantModel.fromJson(Map<String, dynamic> json) {
    return MentariParticipantModel(
      nim: (json['nim'] ?? '').toString().trim(),
      namaMahasiswa: (json['nama_mahasiswa'] ?? json['nama'] ?? 'Mahasiswa')
          .toString()
          .trim(),
      alamatEmail:
          (json['alamat_email'] ?? json['email'] ?? '-').toString().trim(),
      noHpMahasiswa:
          (json['no_hp_mahasiswa'] ?? json['no_hp'] ?? '-').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'nim': nim,
        'nama_mahasiswa': namaMahasiswa,
        'alamat_email': alamatEmail,
        'no_hp_mahasiswa': noHpMahasiswa,
      };
}

class MentariQuizOptionModel {
  final String id;
  final String label;
  final String text;
  final int sort;

  const MentariQuizOptionModel({
    required this.id,
    required this.label,
    required this.text,
    this.sort = 0,
  });

  factory MentariQuizOptionModel.fromJson(
    Map<String, dynamic> json, {
    int index = 0,
  }) {
    const labels = ['A', 'B', 'C', 'D', 'E', 'F'];
    final sortVal = (json['sort'] as num?)?.toInt() ?? (index + 1);
    final labelIdx = (sortVal > 0 ? sortVal - 1 : index);
    final defaultLabel =
        labelIdx < labels.length ? labels[labelIdx] : '${index + 1}';
    final rawText =
        (json['jawaban'] ?? json['teks'] ?? json['text'] ?? json['konten'] ?? '')
            .toString();
    return MentariQuizOptionModel(
      id: (json['id'] ?? json['kode'] ?? defaultLabel).toString(),
      label: (json['label'] ?? json['kode'] ?? defaultLabel).toString(),
      text: MentariQuizQuestionModel.stripHtml(rawText),
      sort: sortVal,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'text': text,
        'sort': sort,
      };
}

class MentariQuizQuestionModel {
  final String id;
  final int number;
  final String questionText;
  final String questionType;
  final List<MentariQuizOptionModel> options;
  final String? selectedOptionId;
  final String? aiRecommendedOptionId;
  final String? aiExplanation;
  final String? aiSourceLabel;
  final int? aiConfidence;
  final List<String> imageUrls;

  const MentariQuizQuestionModel({
    required this.id,
    required this.number,
    required this.questionText,
    this.questionType = 'MULTIPLE_CHOICE',
    required this.options,
    this.selectedOptionId,
    this.aiRecommendedOptionId,
    this.aiExplanation,
    this.aiSourceLabel,
    this.aiConfidence,
    this.imageUrls = const [],
  });

  MentariQuizQuestionModel copyWith({
    String? selectedOptionId,
    String? aiRecommendedOptionId,
    String? aiExplanation,
    String? aiSourceLabel,
    int? aiConfidence,
    List<String>? imageUrls,
  }) {
    return MentariQuizQuestionModel(
      id: id,
      number: number,
      questionText: questionText,
      questionType: questionType,
      options: options,
      selectedOptionId: selectedOptionId ?? this.selectedOptionId,
      aiRecommendedOptionId:
          aiRecommendedOptionId ?? this.aiRecommendedOptionId,
      aiExplanation: aiExplanation ?? this.aiExplanation,
      aiSourceLabel: aiSourceLabel ?? this.aiSourceLabel,
      aiConfidence: aiConfidence ?? this.aiConfidence,
      imageUrls: imageUrls ?? this.imageUrls,
    );
  }

  static List<String> extractImageUrls(String rawHtml) {
    final urls = <String>[];
    final seen = <String>{};
    final imgRe = RegExp(
      r'''<img\b[^>]*\bsrc\s*=\s*(?:"([^"]+)"|'([^']+)'|([^\s>]+))''',
      caseSensitive: false,
    );
    for (final m in imgRe.allMatches(rawHtml)) {
      final raw = (m.group(1) ?? m.group(2) ?? m.group(3) ?? '').trim();
      if (raw.isEmpty) continue;
      final resolved = raw.startsWith('http://') || raw.startsWith('https://')
          ? raw
          : raw.startsWith('/')
              ? 'https://mentari.unpam.ac.id$raw'
              : 'https://mentari.unpam.ac.id/$raw';
      if (seen.add(resolved)) {
        urls.add(resolved);
      }
    }
    return urls;
  }

  static String stripHtml(String raw) {
    return raw
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</li\s*>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ')
        .replaceAllMapped(
          RegExp(r'<sup[^>]*>(.*?)</sup>', caseSensitive: false, dotAll: true),
          (m) => '^${m.group(1)?.trim() ?? ''}',
        )
        .replaceAllMapped(
          RegExp(r'<sub[^>]*>(.*?)</sub>', caseSensitive: false, dotAll: true),
          (m) => '_${m.group(1)?.trim() ?? ''}',
        )
        .replaceAll(
          RegExp(r'<img\b[^>]*>', caseSensitive: false),
          ' [Gambar pada soal] ',
        )
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#39;', "'")
        .replaceAll('&#x27;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&le;', '≤')
        .replaceAll('&ge;', '≥')
        .replaceAll('&ne;', '≠')
        .replaceAll('&times;', '×')
        .replaceAll('&divide;', '÷')
        .replaceAll('&plusmn;', '±')
        .replaceAll('&ndash;', '–')
        .replaceAll('&mdash;', '—')
        .replaceAll('&ldquo;', '"')
        .replaceAll('&rdquo;', '"')
        .replaceAll('&lsquo;', "'")
        .replaceAll('&rsquo;', "'")
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  factory MentariQuizQuestionModel.fromJson(
    Map<String, dynamic> json, {
    int index = 0,
  }) {
    final rawQ = (json['deskripsi'] ??
            json['pertanyaan'] ??
            json['soal'] ??
            json['question'] ??
            json['konten'] ??
            json['text'] ??
            'Pertanyaan ${index + 1}')
        .toString();

    final rawOpts = json['list_jawaban'] ??
        json['pilihan'] ??
        json['jawaban_list'] ??
        json['options'] ??
        json['answers'] ??
        const [];

    final parsedOptions = <MentariQuizOptionModel>[];
    if (rawOpts is List) {
      for (var i = 0; i < rawOpts.length; i++) {
        final item = rawOpts[i];
        if (item is Map<String, dynamic>) {
          parsedOptions.add(MentariQuizOptionModel.fromJson(item, index: i));
        } else if (item != null) {
          const labels = ['A', 'B', 'C', 'D', 'E'];
          final lbl = i < labels.length ? labels[i] : '${i + 1}';
          parsedOptions.add(MentariQuizOptionModel(
            id: lbl,
            label: lbl,
            text: stripHtml(item.toString()),
            sort: i + 1,
          ));
        }
      }
      parsedOptions.sort((a, b) => a.sort.compareTo(b.sort));
    }

    final selectedId = (json['id_jawaban'] ?? json['selected_option_id'])
        ?.toString();

    return MentariQuizQuestionModel(
      id: (json['id'] ?? 'q_${index + 1}').toString(),
      number: (json['sort'] as num?)?.toInt() ??
          (json['page'] as num?)?.toInt() ??
          (json['nomor'] as num?)?.toInt() ??
          (index + 1),
      questionText: stripHtml(rawQ),
      questionType: (json['jenis_soal'] ?? 'MULTIPLE_CHOICE').toString(),
      options: parsedOptions,
      selectedOptionId:
          (selectedId != null && selectedId.isNotEmpty) ? selectedId : null,
      imageUrls: extractImageUrls(rawQ),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'sort': number,
        'deskripsi': questionText,
        'jenis_soal': questionType,
        'list_jawaban': options.map((o) => o.toJson()).toList(),
        if (selectedOptionId != null) 'id_jawaban': selectedOptionId,
      };
}

class MentariQuizSessionBundle {
  final List<MentariQuizQuestionModel> questions;
  final int timeLeftSeconds;
  final int durationMinutes;
  final double? existingGrade;
  final bool isAlreadyFinished;
  final String? blockMessage;

  const MentariQuizSessionBundle({
    this.questions = const [],
    this.timeLeftSeconds = 0,
    this.durationMinutes = 5,
    this.existingGrade,
    this.isAlreadyFinished = false,
    this.blockMessage,
  });
}

/// Model peserta kuis individual dari `GET /api/quiz/peserta/{subSectionId}`.
class MentariQuizStudentAttempt {
  final String nim;
  final String namaMahasiswa;
  final double? grade;
  final int? durationSeconds;
  final DateTime? startAt;
  final DateTime? endAt;
  final bool isCompleted;

  const MentariQuizStudentAttempt({
    required this.nim,
    required this.namaMahasiswa,
    this.grade,
    this.durationSeconds,
    this.startAt,
    this.endAt,
    required this.isCompleted,
  });

  String get initials {
    final parts = namaMahasiswa
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'M';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  String get formattedGrade {
    final g = grade;
    if (g == null) return '-';
    if (g == g.roundToDouble()) return '${g.round()}';
    return g.toStringAsFixed(1);
  }

  String get formattedDuration {
    final sec = durationSeconds;
    if (sec == null || sec < 0) return '-';
    final mins = sec ~/ 60;
    final rem = sec % 60;
    return '$mins mnt $rem dtk';
  }

  factory MentariQuizStudentAttempt.fromJson(Map<String, dynamic> json) {
    final quiz = json['quiz'];
    double? grade;
    int? durationSeconds;
    DateTime? startAt;
    DateTime? endAt;
    var completed = false;

    if (quiz is Map) {
      grade = (quiz['grade'] as num?)?.toDouble() ??
          double.tryParse('${quiz['grade'] ?? ''}');
      final rawSec = quiz['end_in_second'] ?? quiz['duration_in_second'];
      if (rawSec is num) {
        durationSeconds = rawSec.toInt();
      } else if (rawSec != null) {
        durationSeconds = int.tryParse(rawSec.toString());
      }
      final rawStart = quiz['start_at']?.toString();
      final rawEnd = quiz['end_at']?.toString();
      startAt = rawStart != null ? DateTime.tryParse(rawStart)?.toLocal() : null;
      endAt = rawEnd != null ? DateTime.tryParse(rawEnd)?.toLocal() : null;
      if (durationSeconds == null && startAt != null && endAt != null) {
        final diff = endAt.difference(startAt).inSeconds;
        if (diff >= 0) durationSeconds = diff;
      }
      completed = endAt != null || grade != null;
    }

    return MentariQuizStudentAttempt(
      nim: (json['nim'] ?? '').toString().trim(),
      namaMahasiswa: (json['nama_mahasiswa'] ?? json['nama'] ?? 'Mahasiswa')
          .toString()
          .trim(),
      grade: grade,
      durationSeconds: durationSeconds,
      startAt: startAt,
      endAt: endAt,
      isCompleted: completed,
    );
  }
}

/// Model Rekapitulasi Kuis (Pretest/Posttest) dari `GET /api/quiz/peserta/{subSectionId}`.
class MentariQuizRecapModel {
  final String kodeCourse;
  final String kodeSection;
  final String judul;
  final double? myGrade;
  final int? myDurationSeconds;
  final bool myCompleted;
  final List<MentariQuizStudentAttempt> students;

  const MentariQuizRecapModel({
    required this.kodeCourse,
    required this.kodeSection,
    required this.judul,
    this.myGrade,
    this.myDurationSeconds,
    this.myCompleted = false,
    this.students = const [],
  });

  List<MentariQuizStudentAttempt> get completedStudents {
    final list = students.where((s) => s.isCompleted).toList()
      ..sort((a, b) {
        final gCmp = (b.grade ?? -1).compareTo(a.grade ?? -1);
        if (gCmp != 0) return gCmp;
        final dCmp = (a.durationSeconds ?? 999999)
            .compareTo(b.durationSeconds ?? 999999);
        if (dCmp != 0) return dCmp;
        return a.namaMahasiswa.compareTo(b.namaMahasiswa);
      });
    return list;
  }

  List<MentariQuizStudentAttempt> get pendingStudents {
    final list = students.where((s) => !s.isCompleted).toList()
      ..sort((a, b) => a.namaMahasiswa.compareTo(b.namaMahasiswa));
    return list;
  }

  int get completionPercent => students.isEmpty
      ? 0
      : ((completedStudents.length / students.length) * 100).round().clamp(0, 100);

  String get formattedSectionLabel {
    final raw = kodeSection.trim();
    if (raw.isEmpty) return '';
    return raw
        .replaceAll('_', ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  factory MentariQuizRecapModel.fromJson(
    Map<String, dynamic> json, {
    String fallbackTitle = 'Kuis',
    String fallbackSection = '',
  }) {
    final myQuiz = json['quiz'];
    double? myGrade;
    int? myDuration;
    var myDone = false;
    if (myQuiz is Map) {
      myGrade = (myQuiz['grade'] as num?)?.toDouble() ??
          double.tryParse('${myQuiz['grade'] ?? ''}');
      final rawSec = myQuiz['end_in_second'];
      if (rawSec is num) {
        myDuration = rawSec.toInt();
      } else if (rawSec != null) {
        myDuration = int.tryParse(rawSec.toString());
      }
      final rawEnd = myQuiz['end_at']?.toString();
      myDone = (rawEnd != null && rawEnd.isNotEmpty) || myGrade != null;
    }

    final rawList = json['data'] is List ? json['data'] as List : const [];
    final parsedStudents = rawList
        .whereType<Map>()
        .map(
          (e) => MentariQuizStudentAttempt.fromJson(
            Map<String, dynamic>.from(e),
          ),
        )
        .toList();

    final judul = (json['judul'] ?? fallbackTitle).toString().trim();
    final kodeSection =
        (json['kode_section'] ?? fallbackSection).toString().trim();

    return MentariQuizRecapModel(
      kodeCourse: (json['kode_course'] ?? '').toString().trim(),
      kodeSection: kodeSection,
      judul: judul.isNotEmpty ? judul : fallbackTitle,
      myGrade: myGrade,
      myDurationSeconds: myDuration,
      myCompleted: myDone,
      students: parsedStudents,
    );
  }
}

class MentariForumPostModel {
  final String id;
  final String authorName;
  final String authorNim;
  final String content;
  final DateTime createdAt;
  final bool isLecturer;
  final String parentId;
  final String topicId;
  final String subSectionId;
  final String postType;
  final int replyLevel;
  final List<String> attachmentUrls;
  final List<String> inlineImageUrls;

  const MentariForumPostModel({
    required this.id,
    required this.authorName,
    required this.authorNim,
    required this.content,
    required this.createdAt,
    this.isLecturer = false,
    this.parentId = '',
    this.topicId = '',
    this.subSectionId = '',
    this.postType = 'REPLY',
    this.replyLevel = 1,
    this.attachmentUrls = const [],
    this.inlineImageUrls = const [],
  });

  factory MentariForumPostModel.fromJson(Map<String, dynamic> json) {
    final rawDate =
        (json['createdAt'] ?? json['created_at'] ?? json['tanggal'] ?? '')
            .toString();
    final dt = DateTime.tryParse(rawDate)?.toLocal() ?? DateTime.now();
    final rawContent = (json['konten'] ??
            json['pesan'] ??
            json['content'] ??
            json['message'] ??
            '')
        .toString();

    final mhs = json['mahasiswa'] is Map ? json['mahasiswa'] as Map : const {};
    final dosen = json['dosen'] is Map ? json['dosen'] as Map : const {};
    final userObj = json['user'] is Map ? json['user'] as Map : const {};

    final isDosen = json['is_dosen'] == true ||
        json['id_dosen'] != null ||
        dosen.isNotEmpty ||
        json['role']?.toString().toLowerCase() == 'dosen';

    final authorName = (dosen['nama_gelar'] ??
            dosen['nama_dosen'] ??
            mhs['nama_mahasiswa'] ??
            json['nama_user'] ??
            json['nama_mahasiswa'] ??
            json['author'] ??
            (isDosen ? 'Dosen Pengampu' : 'Mahasiswa UNPAM'))
        .toString()
        .trim();

    final authorNim = (json['nim'] ??
            mhs['nim'] ??
            mhs['username'] ??
            userObj['nim'] ??
            userObj['username'] ??
            json['username'] ??
            json['created_by'] ??
            json['user_id'] ??
            json['author_id'] ??
            json['creator_id'] ??
            '')
        .toString()
        .trim();

    final parentId = (json['id_parent'] ??
            json['parent_id'] ??
            json['reply_to_id'] ??
            json['id_topic'] ??
            '')
        .toString()
        .trim();
    final topicId =
        (json['_topicId'] ?? json['id_topic'] ?? json['id_topics'] ?? parentId)
            .toString()
            .trim();
    final subSectionId =
        (json['id_trx_course_sub_section'] ?? '').toString().trim();
    final postType = (json['post_type'] ?? 'REPLY').toString().trim();
    final replyLevel = (json['reply_level'] as num?)?.toInt() ?? 1;

    final files = <String>[];
    if (json['files'] is List) {
      for (final f in json['files'] as List) {
        if (f is String && f.trim().isNotEmpty) {
          final resolved = MentariModuleModel.resolveSakuraUrl(f) ?? f.trim();
          files.add(resolved);
        } else if (f is Map) {
          final rawUrl = (f['url'] ?? f['file'] ?? f['path'] ?? '').toString();
          final resolved = MentariModuleModel.resolveSakuraUrl(rawUrl);
          if (resolved != null && resolved.isNotEmpty) files.add(resolved);
        }
      }
    }

    // Ekstrak tautan berkas yang diunggah via POST /api/file (<a href="/api/file/{uuid}">)
    // di dalam HTML konten (sesuai uploadfile.har.json entry [2]).
    final apiFileMatches = RegExp(
      r'''href=["']((?:https?://mentari\.unpam\.ac\.id)?/api/file/[^"'\s>]+)["']''',
      caseSensitive: false,
    ).allMatches(rawContent);
    for (final m in apiFileMatches) {
      final rawHref = (m.group(1) ?? '').trim();
      if (rawHref.isEmpty) continue;
      final fullUrl = rawHref.startsWith('http')
          ? rawHref
          : 'https://mentari.unpam.ac.id$rawHref';
      if (!files.contains(fullUrl)) {
        files.add(fullUrl);
      }
    }

    // Ekstrak gambar inline (<img src="...">) dari HTML konten forum
    final inlineImages = <String>[];
    final imgSrcMatches = RegExp(
      r'''<img\b[^>]*\bsrc=["']([^"'\s>]+)["']''',
      caseSensitive: false,
    ).allMatches(rawContent);
    for (final m in imgSrcMatches) {
      final rawSrc = (m.group(1) ?? '').trim();
      if (rawSrc.isEmpty) continue;
      final fullUrl =
          rawSrc.startsWith('http://') || rawSrc.startsWith('https://')
              ? rawSrc
              : rawSrc.startsWith('/')
                  ? 'https://mentari.unpam.ac.id$rawSrc'
                  : 'https://mentari.unpam.ac.id/$rawSrc';
      if (!inlineImages.contains(fullUrl)) {
        inlineImages.add(fullUrl);
      }
    }

    return MentariForumPostModel(
      id: (json['id'] ?? DateTime.now().millisecondsSinceEpoch).toString(),
      authorName: authorName,
      authorNim: authorNim,
      content: MentariQuizQuestionModel.stripHtml(rawContent),
      createdAt: dt,
      isLecturer: isDosen,
      parentId: parentId,
      topicId: topicId,
      subSectionId: subSectionId,
      postType: postType,
      replyLevel: replyLevel,
      attachmentUrls: files,
      inlineImageUrls: inlineImages,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'nama_user': authorName,
        'nim': authorNim,
        'konten': content,
        'createdAt': createdAt.toIso8601String(),
        'is_dosen': isLecturer,
        'id_parent': parentId,
        'id_topic': topicId,
        'id_trx_course_sub_section': subSectionId,
        'post_type': postType,
        'reply_level': replyLevel,
        'files': attachmentUrls,
      };
}

/// Model Notifikasi Balasan Forum Diskusi (porting dari `fetchAllNotifications` di token.js)
class MentariForumReplyNotificationModel {
  final String id;
  final int courseId;
  final String courseCode;
  final String courseName;
  final String subSectionId;
  final String sectionTitle;
  final String topicId;
  final String topicTitle;
  final String authorName;
  final String roleLabel; // 'Dosen' atau 'Mahasiswa'
  final String contentPreview;
  final DateTime createdAt;

  const MentariForumReplyNotificationModel({
    required this.id,
    required this.courseId,
    required this.courseCode,
    required this.courseName,
    required this.subSectionId,
    required this.sectionTitle,
    required this.topicId,
    required this.topicTitle,
    required this.authorName,
    required this.roleLabel,
    required this.contentPreview,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'courseId': courseId,
        'courseCode': courseCode,
        'courseName': courseName,
        'subSectionId': subSectionId,
        'sectionTitle': sectionTitle,
        'topicId': topicId,
        'topicTitle': topicTitle,
        'authorName': authorName,
        'roleLabel': roleLabel,
        'contentPreview': contentPreview,
        'createdAt': createdAt.toIso8601String(),
      };

  factory MentariForumReplyNotificationModel.fromJson(
    Map<String, dynamic> json,
  ) {
    return MentariForumReplyNotificationModel(
      id: (json['id'] ?? '').toString(),
      courseId: (json['courseId'] as num?)?.toInt() ?? 0,
      courseCode: (json['courseCode'] ?? '').toString(),
      courseName: (json['courseName'] ?? '').toString(),
      subSectionId: (json['subSectionId'] ?? '').toString(),
      sectionTitle: (json['sectionTitle'] ?? '').toString(),
      topicId: (json['topicId'] ?? '').toString(),
      topicTitle: (json['topicTitle'] ?? '').toString(),
      authorName: (json['authorName'] ?? '').toString(),
      roleLabel: (json['roleLabel'] ?? 'Mahasiswa').toString(),
      contentPreview: (json['contentPreview'] ?? '').toString(),
      createdAt: DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Model Pengumuman The PAMs (porting dari `notice.js`)
class ThePamsNoticeModel {
  final String id;
  final String title;
  final String message;
  final String type; // info, warning, danger, success
  final DateTime createdAt;

  const ThePamsNoticeModel({
    required this.id,
    required this.title,
    required this.message,
    this.type = 'info',
    required this.createdAt,
  });

  factory ThePamsNoticeModel.fromJson(Map<String, dynamic> json) {
    final rawDate = (json['created_at'] ?? json['createdAt'] ?? '').toString();
    return ThePamsNoticeModel(
      id: (json['id'] ?? DateTime.now().millisecondsSinceEpoch).toString(),
      title: (json['title'] ?? 'Pengumuman').toString().trim(),
      message: (json['message'] ?? '').toString().trim(),
      type: (json['type'] ?? 'info').toString().trim().toLowerCase(),
      createdAt: DateTime.tryParse(rawDate)?.toLocal() ?? DateTime.now(),
    );
  }
}

class MentariForumTopicSummary {
  final String id;
  final String title;
  final String contentPreview;
  final DateTime? createdAt;
  final int? replyCount;

  const MentariForumTopicSummary({
    required this.id,
    required this.title,
    this.contentPreview = '',
    this.createdAt,
    this.replyCount,
  });

  factory MentariForumTopicSummary.fromJson(
    Map<String, dynamic> json, {
    int index = 0,
  }) {
    final rawTitle = (json['judul'] ?? json['title'] ?? '').toString().trim();
    final rawContent = MentariQuizQuestionModel.stripHtml(
      (json['konten'] ?? json['content'] ?? '').toString(),
    ).trim();
    final rawCount =
        json['reply_count'] ?? json['total_reply'] ?? json['jumlah_balasan'];
    return MentariForumTopicSummary(
      id: (json['id'] ?? '').toString().trim(),
      title: rawTitle.isNotEmpty ? rawTitle : 'Topik ${index + 1}',
      contentPreview: rawContent,
      createdAt:
          DateTime.tryParse((json['createdAt'] ?? json['created_at'] ?? '').toString())
              ?.toLocal(),
      replyCount: rawCount is int
          ? rawCount
          : int.tryParse(rawCount?.toString() ?? ''),
    );
  }
}

class MentariForumThreadBundle {
  final String topicId;
  final String topicTitle;
  final String topicContent;
  final String lecturerName;
  final DateTime? topicCreatedAt;
  final List<String> topicAttachmentUrls;
  final List<MentariForumPostModel> replies;
  final List<MentariForumTopicSummary> topics;

  const MentariForumThreadBundle({
    required this.topicId,
    required this.topicTitle,
    required this.topicContent,
    this.lecturerName = 'Dosen Pengampu',
    this.topicCreatedAt,
    this.topicAttachmentUrls = const [],
    this.replies = const [],
    this.topics = const [],
  });

  bool get hasMultipleTopics => topics.length > 1;
}

class MentariQuestionnaireItemModel {
  final String id;
  final int number;
  final String statement;
  final String selectedValue;
  final bool isAnswered;

  const MentariQuestionnaireItemModel({
    required this.id,
    required this.number,
    required this.statement,
    this.selectedValue = '1',
    this.isAnswered = false,
  });

  MentariQuestionnaireItemModel copyWith({
    String? selectedValue,
    bool? isAnswered,
  }) {
    return MentariQuestionnaireItemModel(
      id: id,
      number: number,
      statement: statement,
      selectedValue: selectedValue ?? this.selectedValue,
      isAnswered: isAnswered ?? this.isAnswered,
    );
  }

  factory MentariQuestionnaireItemModel.fromJson(
    Map<String, dynamic> json, {
    int index = 0,
  }) {
    final rawText = (json['kuesioner'] ??
            json['pertanyaan'] ??
            json['pernyataan'] ??
            json['deskripsi'] ??
            json['soal'] ??
            json['konten'] ??
            json['judul'] ??
            'Pernyataan Evaluasi ${index + 1}')
        .toString();
    final rawAnswer = json['jawaban'] ?? json['nilai'] ?? json['value'];
    final answered = rawAnswer != null && rawAnswer.toString().trim().isNotEmpty;
    final rawVal = answered ? rawAnswer.toString().trim() : '1';
    return MentariQuestionnaireItemModel(
      id: (json['id'] ?? json['id_kuesioner'] ?? 'k_${index + 1}').toString(),
      number: (json['sort'] as num?)?.toInt() ??
          (json['nomor'] as num?)?.toInt() ??
          (index + 1),
      statement: MentariQuizQuestionModel.stripHtml(rawText),
      selectedValue: rawVal,
      isAnswered: answered,
    );
  }
}

class MentariQuestionnaireBundle {
  final List<MentariQuestionnaireItemModel> items;
  final bool isCompleted;
  final String feedbackNote;

  const MentariQuestionnaireBundle({
    this.items = const [],
    this.isCompleted = false,
    this.feedbackNote = '',
  });
}

/// Detail tugas/ujian (`GET /api/assignment/{uuid}`) termasuk soal, lampiran, dan status pengumpulan.
class MentariAssignmentDetailModel {
  final String? submissionId;
  final String? title;
  final String? contentHtml;
  final String? link;
  final List<({String id, String name})> submittedFiles;
  final String? questionHtml;
  final String? questionFileUrl;
  final bool isSubmitted;
  final num? score;

  const MentariAssignmentDetailModel({
    this.submissionId,
    this.title,
    this.contentHtml,
    this.link,
    this.submittedFiles = const [],
    this.questionHtml,
    this.questionFileUrl,
    this.isSubmitted = false,
    this.score,
  });

  factory MentariAssignmentDetailModel.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> root = json;
    if (root['data'] is Map<String, dynamic>) {
      root = root['data'] as Map<String, dynamic>;
    }
    final subMap = (root['submission'] ??
            root['assigment'] ??
            root['assignment'] ??
            root['jawaban']) is Map<String, dynamic>
        ? (root['submission'] ??
            root['assigment'] ??
            root['assignment'] ??
            root['jawaban']) as Map<String, dynamic>
        : root;

    final rawSubId = (subMap['id'] ??
            subMap['id_trx_assigment'] ??
            subMap['id_trx_assignment'] ??
            subMap['submission_id'])
        ?.toString()
        .trim();
    final submissionId =
        (rawSubId != null && rawSubId.isNotEmpty && rawSubId != 'null')
            ? rawSubId
            : null;

    final files = <({String id, String name})>[];
    final rawFiles = subMap['files'] ?? root['files'];
    if (rawFiles is List) {
      for (var i = 0; i < rawFiles.length; i++) {
        final item = rawFiles[i];
        if (item is String && item.trim().isNotEmpty) {
          final id = item.trim();
          final name = id.split('/').last;
          files.add((id: id, name: name.isNotEmpty ? name : 'Lampiran ${i + 1}'));
        } else if (item is Map) {
          final id = (item['id'] ?? item['path'] ?? item['url'] ?? item['file'] ?? '')
              .toString()
              .trim();
          final name = (item['name'] ??
                  item['file_name'] ??
                  item['filename'] ??
                  (id.isNotEmpty ? id.split('/').last : 'Lampiran ${i + 1}'))
              .toString()
              .trim();
          if (id.isNotEmpty) {
            files.add((id: id, name: name));
          }
        }
      }
    }

    final rawTitle = (subMap['judul'] ?? subMap['title'])?.toString().trim();
    final rawContent =
        (subMap['konten'] ?? subMap['content'] ?? subMap['jawaban'])
            ?.toString()
            .trim();
    final rawLink = (subMap['link'] ?? subMap['url'])?.toString().trim();
    final rawQuestionHtml =
        (root['konten'] ?? root['deskripsi'] ?? root['description'] ?? root['soal'])
            ?.toString()
            .trim();
    final rawQuestionFile =
        (root['file'] ?? root['file_url'] ?? root['fileUrl'] ?? root['lampiran'])
            ?.toString()
            .trim();
    final rawScore = subMap['nilai'] ?? subMap['score'] ?? root['nilai'];
    final score = rawScore is num ? rawScore : num.tryParse(rawScore?.toString() ?? '');
    final isSubmitted = submissionId != null ||
        subMap['is_submitted'] == true ||
        root['is_submitted'] == true ||
        (rawContent != null && rawContent.isNotEmpty && subMap != root) ||
        files.isNotEmpty;

    return MentariAssignmentDetailModel(
      submissionId: submissionId,
      title: (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : null,
      contentHtml:
          (rawContent != null && rawContent.isNotEmpty) ? rawContent : null,
      link: (rawLink != null && rawLink.isNotEmpty) ? rawLink : null,
      submittedFiles: files,
      questionHtml: (rawQuestionHtml != null && rawQuestionHtml.isNotEmpty)
          ? rawQuestionHtml
          : null,
      questionFileUrl: (rawQuestionFile != null &&
              rawQuestionFile.isNotEmpty &&
              rawQuestionFile != 'null')
          ? rawQuestionFile
          : null,
      isSubmitted: isSubmitted,
      score: score,
    );
  }
}
