import 'mentari_module_model.dart';

class MentariSectionModel {
  final int id;
  final String kodeSection;
  final String name;
  final String? topicTitle;
  final int sectionNumber;
  final String summary;
  final List<MentariModuleModel> modules;
  final bool visible;

  const MentariSectionModel({
    required this.id,
    this.kodeSection = '',
    required this.name,
    this.topicTitle,
    required this.sectionNumber,
    required this.summary,
    required this.modules,
    this.visible = true,
  });

  bool get isExamSection {
    final code = kodeSection.toUpperCase();
    if (code == 'UTS' ||
        code == 'UAS' ||
        RegExp(r'\b(UTS|UAS|UJIAN)\b').hasMatch(code) ||
        code.startsWith('UTS_') ||
        code.startsWith('UAS_')) {
      return true;
    }
    final lowerName = name.toLowerCase();
    return RegExp(r'\b(uts|uas)\b').hasMatch(lowerName) ||
        lowerName.contains('ujian tengah') ||
        lowerName.contains('ujian akhir');
  }

  bool get isPertemuan =>
      name.toLowerCase().contains('pertemuan') ||
      name.toLowerCase().contains('minggu') ||
      name.toLowerCase().contains('sesi') ||
      isExamSection ||
      sectionNumber > 0;

  int get completedModulesCount =>
      modules.where((m) => m.isCompleted).length;

  double get completionProgress =>
      modules.isEmpty ? 0.0 : completedModulesCount / modules.length;

  bool get isElearningCompleted {
    if (isExamSection) {
      final interactive = modules
          .where((m) =>
              m.rawId.isNotEmpty &&
              (m.type == MentariModuleType.assign ||
                  m.type == MentariModuleType.quiz ||
                  m.type == MentariModuleType.forum))
          .toList();
      return interactive.isNotEmpty && interactive.every((m) => m.isCompleted);
    }
    if (sectionNumber <= 0) return false;
    final hasKuesionerDone = modules.any(
      (m) => m.kodeTemplate.toUpperCase() == 'KUESIONER' && m.isCompleted,
    );
    if (hasKuesionerDone) return true;
    final interactive = modules
        .where((m) =>
            m.rawId.isNotEmpty &&
            (m.type == MentariModuleType.quiz ||
                m.type == MentariModuleType.forum ||
                m.kodeTemplate.toUpperCase() == 'KUESIONER'))
        .toList();
    return interactive.length >= 3 && interactive.every((m) => m.isCompleted);
  }

  factory MentariSectionModel.fromJson(Map<String, dynamic> json) {
    final rawModules = (json['modules'] ?? json['sub_section']) as List<dynamic>? ?? [];
    final modules = rawModules
        .whereType<Map<String, dynamic>>()
        .map((m) => MentariModuleModel.fromJson(m))
        .toList();

    final rawName = (json['nama_section'] ?? json['name'] ?? '').toString().trim();
    final rawTopic = (json['nama_pertemuan'] ?? json['topicTitle'] ?? '').toString().trim();
    final kodeSection = (json['kode_section'] ?? '').toString().trim().toUpperCase();

    var sNum = 0;
    if (kodeSection == 'GENERAL') {
      sNum = 0;
    } else {
      final kMatch = RegExp(r'PERTEMUAN_(\d+)', caseSensitive: false).firstMatch(kodeSection);
      if (kMatch != null) {
        sNum = int.tryParse(kMatch.group(1) ?? '0') ?? 0;
      } else if (rawName.isNotEmpty) {
        final match = RegExp(r'(?:pertemuan|sesi|minggu)\s*(\d+)', caseSensitive: false)
            .firstMatch(rawName);
        if (match != null) {
          sNum = int.tryParse(match.group(1) ?? '0') ?? 0;
        }
      }
      if (sNum == 0) {
        sNum = int.tryParse(
              json['sectionNumber']?.toString() ??
                  json['section']?.toString() ??
                  json['sort']?.toString() ??
                  '0',
            ) ??
            0;
      }
    }

    int parsedId = int.tryParse(json['id']?.toString() ?? '0') ?? 0;
    if (parsedId == 0) {
      if (sNum > 0) {
        parsedId = sNum;
      } else if (kodeSection.isNotEmpty) {
        parsedId = kodeSection.hashCode.abs();
      }
    }

    final displayName = rawName.isNotEmpty
        ? rawName
        : (sNum > 0 ? 'Pertemuan $sNum' : 'General');

    return MentariSectionModel(
      id: parsedId,
      kodeSection: kodeSection,
      name: displayName,
      topicTitle: rawTopic.isNotEmpty && rawTopic != displayName ? rawTopic : null,
      sectionNumber: sNum,
      summary: (json['summary'] ?? json['konten'] ?? '').toString().trim(),
      modules: modules,
      visible: json['visible'] == null || json['visible'] == 1 || json['visible'] == true,
    );
  }

  MentariSectionModel copyWith({
    List<MentariModuleModel>? modules,
    String? topicTitle,
    String? kodeSection,
  }) {
    return MentariSectionModel(
      id: id,
      kodeSection: kodeSection ?? this.kodeSection,
      name: name,
      topicTitle: topicTitle ?? this.topicTitle,
      sectionNumber: sectionNumber,
      summary: summary,
      modules: modules ?? this.modules,
      visible: visible,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        if (kodeSection.isNotEmpty) 'kode_section': kodeSection,
        'name': name,
        if (topicTitle != null) 'topicTitle': topicTitle,
        'sectionNumber': sectionNumber,
        'summary': summary,
        'visible': visible,
        'modules': modules.map((m) => m.toJson()).toList(),
      };
}
