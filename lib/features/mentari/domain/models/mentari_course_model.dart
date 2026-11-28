import 'package:flutter/material.dart';
import '../../../../theme/app_theme.dart';
import 'mentari_section_model.dart';

class MentariCourseModel {
  final int id;
  final String fullName;
  final String shortName;
  final String idNumber;
  final String? courseImage;
  final int? progress;
  final String? courseCategory;
  final bool isFavorite;
  final List<MentariSectionModel> sections;
  final String? courseCode;
  final String? rawUuid;
  final String? kodeMataKuliah;
  final String? namaMataKuliah;
  final String? idKelas;
  final String? namaHari;
  final String? namaDosen;
  final int? sks;
  final String? idSemesterRegistrasi;

  const MentariCourseModel({
    required this.id,
    required this.fullName,
    required this.shortName,
    this.idNumber = '',
    this.courseImage,
    this.progress,
    this.courseCategory,
    this.isFavorite = false,
    this.sections = const [],
    this.courseCode,
    this.rawUuid,
    this.kodeMataKuliah,
    this.namaMataKuliah,
    this.idKelas,
    this.namaHari,
    this.namaDosen,
    this.sks,
    this.idSemesterRegistrasi,
  });

  String get cleanTitle {
    if (namaMataKuliah != null && namaMataKuliah!.trim().isNotEmpty) {
      return namaMataKuliah!.trim();
    }
    var title = fullName.trim();
    // Bersihkan prefix kode/nomor kelas seperti "[3] " atau "[04TPLP001] " atau "04TPLP001 - "
    title = title.replaceAll(RegExp(r'^\[[^\]]+\]\s*'), '');
    title = title.replaceAll(RegExp(r'^[A-Z0-9]{5,12}\s*[-–]\s*', caseSensitive: false), '');
    // Bersihkan suffix kelas seperti " # 04SIFE001 (Sabtu) [E-1]" jika ada
    final hashIdx = title.indexOf('#');
    if (hashIdx > 0) {
      final beforeHash = title.substring(0, hashIdx).trim();
      if (beforeHash.isNotEmpty) {
        return beforeHash;
      }
    }
    return title.isNotEmpty ? title : fullName;
  }

  String get cleanCode {
    if (idKelas != null && idKelas!.trim().isNotEmpty) {
      return idKelas!.trim();
    }
    if (idNumber.isNotEmpty) {
      final unpamClassMatch = RegExp(r'\b([0-9]{2}[A-Za-z]{3,5}[0-9]{3})\b').firstMatch(idNumber);
      if (unpamClassMatch != null) return unpamClassMatch.group(1)!;
    }
    // Coba ekstrak pola kode kelas UNPAM seperti 04SIFE001 atau 04TPLP001 dari fullName
    final unpamClassMatch = RegExp(r'\b([0-9]{2}[A-Za-z]{3,5}[0-9]{3})\b').firstMatch(fullName);
    if (unpamClassMatch != null) return unpamClassMatch.group(1)!;
    // Coba ekstrak pola umum [KODE] atau KODE
    final match = RegExp(r'\[?([A-Z0-9]{5,12})\]?', caseSensitive: false).firstMatch(fullName);
    if (match != null) return match.group(1) ?? (idNumber.isNotEmpty ? idNumber : shortName);
    return idNumber.isNotEmpty ? idNumber : (courseCode ?? shortName);
  }

  /// Apakah mata kuliah ini adalah kursus non-perkuliahan seperti PKKMB (disaring di taskSnapshot.js)
  bool get isPkkmbCourse {
    final code = (courseCode ?? idNumber).toUpperCase();
    final title = fullName.toUpperCase();
    return code.contains('PKKMB') || title.contains('PKKMB');
  }

  /// Ekstrak nama hari dari `namaHari` atau tanda kurung pada `coursename` seperti `(Sabtu)` (persis token.js)
  String get detectedDayName {
    const validDays = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    if (namaHari != null && namaHari!.trim().isNotEmpty) {
      for (final d in validDays) {
        if (namaHari!.toLowerCase().contains(d.toLowerCase())) return d;
      }
      return namaHari!.trim();
    }
    final matches = RegExp(r'\(([^)]+)\)').allMatches(fullName);
    for (final m in matches) {
      final inside = (m.group(1) ?? '').trim();
      for (final d in validDays) {
        if (inside.toLowerCase() == d.toLowerCase() ||
            inside.toLowerCase().contains(d.toLowerCase())) {
          return d;
        }
      }
    }
    return 'Sabtu';
  }

  int get calculatedProgress {
    if (progress != null) return progress!;
    if (sections.isEmpty) return 0;
    final allModules = sections.expand((s) => s.modules).toList();
    if (allModules.isEmpty) return 0;
    final published = allModules.where((m) => m.rawId.isNotEmpty).toList();
    final target = published.isNotEmpty ? published : allModules;
    final doneCount = target.where((m) => m.isCompleted).length;
    return ((doneCount / target.length) * 100).round().clamp(0, 100);
  }

  String get initials {
    final words = cleanTitle
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .toList();
    if (words.isEmpty) return 'MK';
    if (words.length == 1) return words[0].substring(0, words[0].length >= 2 ? 2 : 1).toUpperCase();
    return (words[0][0] + words[1][0]).toUpperCase();
  }

  Color get accentColor {
    final colors = [
      AppTheme.primaryBlue,
      Colors.teal.shade700,
      AppTheme.primaryBlue,
      AppTheme.accentGold,
      Colors.deepPurple.shade700,
      AppTheme.primaryLight,
    ];
    final seed = id != 0 ? id.abs() : (courseCode?.hashCode.abs() ?? 1);
    return colors[seed % colors.length];
  }

  MentariCourseModel copyWith({
    List<MentariSectionModel>? sections,
    int? progress,
    String? courseCode,
    String? rawUuid,
    String? kodeMataKuliah,
    String? namaMataKuliah,
    String? idKelas,
    String? namaHari,
    String? namaDosen,
    int? sks,
    String? idSemesterRegistrasi,
  }) {
    return MentariCourseModel(
      id: id,
      fullName: fullName,
      shortName: shortName,
      idNumber: idNumber,
      courseImage: courseImage,
      progress: progress ?? this.progress,
      courseCategory: courseCategory,
      isFavorite: isFavorite,
      sections: sections ?? this.sections,
      courseCode: courseCode ?? this.courseCode,
      rawUuid: rawUuid ?? this.rawUuid,
      kodeMataKuliah: kodeMataKuliah ?? this.kodeMataKuliah,
      namaMataKuliah: namaMataKuliah ?? this.namaMataKuliah,
      idKelas: idKelas ?? this.idKelas,
      namaHari: namaHari ?? this.namaHari,
      namaDosen: namaDosen ?? this.namaDosen,
      sks: sks ?? this.sks,
      idSemesterRegistrasi: idSemesterRegistrasi ?? this.idSemesterRegistrasi,
    );
  }

  factory MentariCourseModel.fromJson(Map<String, dynamic> json) {
    int? p;
    final rawProgress = json['progress'];
    if (rawProgress is num) {
      p = rawProgress.toInt();
    } else if (rawProgress is String) {
      p = int.tryParse(rawProgress);
    }

    final rawSections = (json['sections'] ?? json['data']) as List<dynamic>? ?? [];
    final sections = rawSections
        .whereType<Map<String, dynamic>>()
        .map((s) => MentariSectionModel.fromJson(s))
        .toList();

    final code = (json['kode_course'] ?? json['course_code'] ?? json['idnumber'] ?? '').toString();
    final rawIdStr = json['id']?.toString() ?? '';
    int parsedId = int.tryParse(rawIdStr) ?? 0;
    if (parsedId == 0 && code.isNotEmpty) {
      parsedId = code.hashCode.abs();
    } else if (parsedId == 0 && rawIdStr.isNotEmpty) {
      parsedId = rawIdStr.hashCode.abs();
    }

    final rawUuid = (json['rawUuid'] ??
            ((rawIdStr.isNotEmpty && int.tryParse(rawIdStr) == null) ? rawIdStr : null))
        ?.toString();

    final fullName = (json['coursename'] ?? json['course_name'] ?? json['fullname'] ?? json['name'] ?? 'Mata Kuliah').toString();
    final shortName = (json['shortname'] ?? (code.isNotEmpty ? code : '')).toString();

    final rawSks = json['sks'];
    final parsedSks = rawSks is num ? rawSks.toInt() : int.tryParse(rawSks?.toString() ?? '');

    String? optStr(dynamic v) {
      final s = v?.toString().trim();
      return (s != null && s.isNotEmpty && s != 'null') ? s : null;
    }

    return MentariCourseModel(
      id: parsedId,
      fullName: fullName,
      shortName: shortName,
      idNumber: (json['idnumber'] ?? code).toString(),
      courseImage: (json['courseimage'] ?? json['image'] ?? json['cover_image'])?.toString(),
      progress: p,
      courseCategory: (json['coursecategory'] ?? json['categoryname'] ?? json['content_type'])?.toString(),
      isFavorite: json['isfavourite'] == true,
      sections: sections,
      courseCode: code.isNotEmpty ? code : null,
      rawUuid: rawUuid,
      kodeMataKuliah: optStr(json['id_mata_kuliah']),
      namaMataKuliah: optStr(json['nama_mata_kuliah']),
      idKelas: optStr(json['id_kelas']),
      namaHari: optStr(json['nama_hari']),
      namaDosen: optStr(json['nama_dosen']),
      sks: parsedSks,
      idSemesterRegistrasi: optStr(json['id_semester_registrasi']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'fullname': fullName,
        'shortname': shortName,
        'idnumber': idNumber,
        'courseimage': courseImage,
        'progress': progress,
        'coursecategory': courseCategory,
        'isfavourite': isFavorite,
        if (courseCode != null) 'kode_course': courseCode,
        if (rawUuid != null) 'rawUuid': rawUuid,
        if (kodeMataKuliah != null) 'id_mata_kuliah': kodeMataKuliah,
        if (namaMataKuliah != null) 'nama_mata_kuliah': namaMataKuliah,
        if (idKelas != null) 'id_kelas': idKelas,
        if (namaHari != null) 'nama_hari': namaHari,
        if (namaDosen != null) 'nama_dosen': namaDosen,
        if (sks != null) 'sks': sks,
        if (idSemesterRegistrasi != null) 'id_semester_registrasi': idSemesterRegistrasi,
        'sections': sections.map((s) => s.toJson()).toList(),
      };
}
