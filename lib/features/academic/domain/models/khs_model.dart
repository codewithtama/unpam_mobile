import 'package:flutter/foundation.dart';
import 'academic_grades_model.dart';

String? _cleanOptionalScore(dynamic raw) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  if (s.isEmpty || s == '-') return null;
  return s;
}

String _cleanGrade(dynamic raw) {
  final s = raw?.toString().trim() ?? '';
  return s.isEmpty ? '-' : s;
}

double _letterGradeWeight(String grade) {
  switch (grade.toUpperCase().trim()) {
    case 'A':
      return 4.0;
    case 'A-':
      return 3.67;
    case 'B+':
      return 3.33;
    case 'B':
      return 3.0;
    case 'B-':
      return 2.67;
    case 'C+':
      return 2.33;
    case 'C':
      return 2.0;
    case 'D':
      return 1.0;
    default:
      return 0.0;
  }
}

@immutable
class KhsCourseItem {
  final String idMtk;
  final String namaMataKuliah;
  final String sks;
  final String kelas;
  final String grade;
  final String mutu;
  final String? ambilMutu;
  final String? nilaiAbsen;
  final String? nilaiTugas;
  final String? nilaiUts;
  final String? nilaiUas;
  final String? nilaiQuiz;
  final String? aktifitasPartisipatif;
  final String? hasilProyek;

  const KhsCourseItem({
    required this.idMtk,
    required this.namaMataKuliah,
    required this.sks,
    required this.kelas,
    required this.grade,
    required this.mutu,
    this.ambilMutu,
    this.nilaiAbsen,
    this.nilaiTugas,
    this.nilaiUts,
    this.nilaiUas,
    this.nilaiQuiz,
    this.aktifitasPartisipatif,
    this.hasilProyek,
  });

  int get sksCount => int.tryParse(sks.trim()) ?? 0;

  bool get hasGrade {
    final g = grade.trim();
    return g.isNotEmpty && g != '-';
  }

  double get mutuValue => double.tryParse(mutu.trim().replaceAll(',', '.')) ?? 0.0;

  double get effectiveMutuValue {
    if (mutuValue > 0) return mutuValue;
    final ambil = double.tryParse((ambilMutu ?? '').trim().replaceAll(',', '.'));
    if (ambil != null && ambil > 0 && sksCount > 0) {
      return ambil * sksCount;
    }
    if (hasGrade && sksCount > 0) {
      return _letterGradeWeight(grade) * sksCount;
    }
    return 0.0;
  }

  String get displayMutu {
    if (!hasGrade && effectiveMutuValue <= 0) return '-';
    if (mutuValue > 0) return mutu.trim();
    if (effectiveMutuValue > 0) return effectiveMutuValue.toStringAsFixed(2);
    return '-';
  }

  bool get hasComponentScores =>
      nilaiAbsen != null ||
      nilaiTugas != null ||
      nilaiQuiz != null ||
      nilaiUts != null ||
      nilaiUas != null ||
      aktifitasPartisipatif != null ||
      hasilProyek != null;

  bool get isPassed {
    final g = grade.trim().toUpperCase();
    return g.isNotEmpty && g != '-' && g != 'E' && g != 'D' && g != 'T';
  }

  factory KhsCourseItem.fromJson(Map<String, dynamic> json) {
    final rawMutu = json['imutu']?.toString().trim() ?? '';
    return KhsCourseItem(
      idMtk: json['idmtk']?.toString().trim() ?? '',
      namaMataKuliah: (json['snama'] as String?)?.trim() ?? '',
      sks: json['isks']?.toString().trim() ?? '0',
      kelas: (json['kelas'] ?? json['id_kelas'])?.toString().trim() ?? '',
      grade: _cleanGrade(json['fgrade']),
      mutu: rawMutu.isEmpty ? '0' : rawMutu,
      ambilMutu: _cleanOptionalScore(json['ambil_mutu']),
      nilaiAbsen: _cleanOptionalScore(json['absen']),
      nilaiTugas: _cleanOptionalScore(json['tugas']),
      nilaiUts: _cleanOptionalScore(json['uts']),
      nilaiUas: _cleanOptionalScore(json['uas']),
      nilaiQuiz: _cleanOptionalScore(json['quiz']),
      aktifitasPartisipatif: _cleanOptionalScore(json['aktifitas_partisipatif']),
      hasilProyek: _cleanOptionalScore(json['hasil_proyek']),
    );
  }

  factory KhsCourseItem.fromTranscriptCourse(CourseGradeItem item) {
    final normalizedGrade = _cleanGrade(item.fgrade);
    final mutuText = item.totalGradePoint > 0
        ? item.totalGradePoint.toStringAsFixed(2)
        : '0';
    return KhsCourseItem(
      idMtk: item.idmtk,
      namaMataKuliah: item.snama,
      sks: item.isks,
      kelas: item.idKelas,
      grade: normalizedGrade,
      mutu: mutuText,
      ambilMutu: _cleanOptionalScore(item.ambilMutu),
    );
  }

  Map<String, dynamic> toJson() => {
        'idmtk': idMtk,
        'snama': namaMataKuliah,
        'isks': sks,
        'kelas': kelas,
        'fgrade': grade,
        'imutu': mutu,
        'ambil_mutu': ambilMutu,
        'absen': nilaiAbsen,
        'tugas': nilaiTugas,
        'uts': nilaiUts,
        'uas': nilaiUas,
        'quiz': nilaiQuiz,
        'aktifitas_partisipatif': aktifitasPartisipatif,
        'hasil_proyek': hasilProyek,
      };
}

@immutable
class KhsMutu {
  final String totalSksLulus;
  final String totalMutuLulus;
  final String totalSksAmbil;
  final String totalMutuAmbil;

  const KhsMutu({
    required this.totalSksLulus,
    required this.totalMutuLulus,
    required this.totalSksAmbil,
    required this.totalMutuAmbil,
  });

  int get sksAmbil => int.tryParse(totalSksAmbil.trim()) ?? 0;
  int get sksLulus => int.tryParse(totalSksLulus.trim()) ?? 0;
  double get mutuAmbilValue =>
      double.tryParse(totalMutuAmbil.trim().replaceAll(',', '.')) ?? 0.0;

  factory KhsMutu.fromJson(Map<String, dynamic> json) {
    return KhsMutu(
      totalSksLulus: json['itotalskslulus']?.toString() ?? '0',
      totalMutuLulus: json['itotalmutululus']?.toString() ?? '0',
      totalSksAmbil: json['itotalsksambil']?.toString() ?? '0',
      totalMutuAmbil: json['itotalmutuambil']?.toString() ?? '0',
    );
  }

  Map<String, dynamic> toJson() => {
        'itotalskslulus': totalSksLulus,
        'itotalmutululus': totalMutuLulus,
        'itotalsksambil': totalSksAmbil,
        'itotalmutuambil': totalMutuAmbil,
      };
}

@immutable
class KhsSemester {
  final String idSemesterRegistrasi;
  final String namaSemesterRegistrasi;

  const KhsSemester({
    required this.idSemesterRegistrasi,
    required this.namaSemesterRegistrasi,
  });

  factory KhsSemester.fromJson(Map<String, dynamic> json) {
    return KhsSemester(
      idSemesterRegistrasi: json['id_semester_registrasi']?.toString() ?? '',
      namaSemesterRegistrasi: json['nama_semester_registrasi']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id_semester_registrasi': idSemesterRegistrasi,
        'nama_semester_registrasi': namaSemesterRegistrasi,
      };
}

@immutable
class KhsResponse {
  final double? ips;
  final KhsSemester? semester;
  final KhsMutu? mutu;
  final List<KhsCourseItem> courses;
  final bool isFromTranscriptFallback;

  const KhsResponse({
    this.ips,
    this.semester,
    this.mutu,
    required this.courses,
    this.isFromTranscriptFallback = false,
  });

  int get totalSks => courses.fold<int>(0, (sum, c) => sum + c.sksCount);

  bool get hasPublishedGrades => courses.any((c) => c.hasGrade);

  double? get effectiveIps {
    if (!hasPublishedGrades) return null;
    if (ips != null && ips! > 0) return ips;
    int sksSum = 0;
    double mutuSum = 0;
    for (final c in courses) {
      if (!c.hasGrade || c.sksCount <= 0) continue;
      sksSum += c.sksCount;
      mutuSum += c.effectiveMutuValue;
    }
    if (sksSum == 0) return null;
    return mutuSum / sksSum;
  }

  String get displayTotalMutu {
    if (!hasPublishedGrades) return '—';
    final serverMutu = mutu?.mutuAmbilValue ?? 0;
    if (serverMutu > 0) return serverMutu.toStringAsFixed(2);
    final computed = courses.fold<double>(
      0.0,
      (sum, c) => sum + c.effectiveMutuValue,
    );
    return computed > 0 ? computed.toStringAsFixed(2) : '—';
  }

  factory KhsResponse.fromJson(Map<String, dynamic> json) {
    final List<KhsCourseItem> parsedCourses = [];
    if (json['khs'] is List) {
      for (final item in json['khs'] as List) {
        if (item is Map<String, dynamic>) {
          parsedCourses.add(KhsCourseItem.fromJson(item));
        } else if (item is Map) {
          parsedCourses.add(
            KhsCourseItem.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    double? parsedIps;
    if (json['ips'] != null) {
      if (json['ips'] is num) {
        parsedIps = (json['ips'] as num).toDouble();
      } else {
        parsedIps = double.tryParse(json['ips'].toString());
      }
    }

    return KhsResponse(
      ips: parsedIps,
      semester: json['semester'] is Map
          ? KhsSemester.fromJson(
              Map<String, dynamic>.from(json['semester'] as Map),
            )
          : null,
      mutu: json['mutu'] is Map
          ? KhsMutu.fromJson(Map<String, dynamic>.from(json['mutu'] as Map))
          : null,
      courses: List.unmodifiable(parsedCourses),
      isFromTranscriptFallback: json['_from_transcript_fallback'] == true,
    );
  }

  /// Rekonstruksi KHS semester tertentu dari data `/api/rangkuman-nilai`
  /// apabila server My UNPAM belum mendukung query `?semester=` pada `/api/khs`.
  static KhsResponse? fromTranscriptSemester({
    required AcademicGradesResponse grades,
    required String semesterId,
    String? semesterName,
  }) {
    final matched = grades.rangkuman
        .where((c) => c.fmasa.trim() == semesterId.trim())
        .toList();
    if (matched.isEmpty) return null;

    final khsCourses = matched
        .map(KhsCourseItem.fromTranscriptCourse)
        .toList(growable: false);

    int sksAmbil = 0;
    int sksLulus = 0;
    double mutuAmbil = 0.0;
    double mutuLulus = 0.0;
    for (final c in khsCourses) {
      sksAmbil += c.sksCount;
      if (c.hasGrade) {
        mutuAmbil += c.effectiveMutuValue;
        if (c.isPassed) {
          sksLulus += c.sksCount;
          mutuLulus += c.effectiveMutuValue;
        }
      }
    }

    final hasGrades = khsCourses.any((c) => c.hasGrade);
    final computedIps = (hasGrades && sksAmbil > 0) ? (mutuAmbil / sksAmbil) : 0.0;

    return KhsResponse(
      ips: computedIps,
      semester: KhsSemester(
        idSemesterRegistrasi: semesterId,
        namaSemesterRegistrasi: (semesterName != null && semesterName.trim().isNotEmpty)
            ? semesterName.trim()
            : formatSemesterCode(semesterId),
      ),
      mutu: KhsMutu(
        totalSksLulus: sksLulus.toString(),
        totalMutuLulus: mutuLulus.toStringAsFixed(2),
        totalSksAmbil: sksAmbil.toString(),
        totalMutuAmbil: mutuAmbil.toStringAsFixed(2),
      ),
      courses: List.unmodifiable(khsCourses),
      isFromTranscriptFallback: true,
    );
  }

  static String formatSemesterCode(String code) {
    final trimmed = code.trim();
    if (trimmed.length == 5) {
      final year = int.tryParse(trimmed.substring(0, 4));
      final term = trimmed.substring(4);
      if (year != null) {
        final nextYear = year + 1;
        if (term == '1') return 'GANJIL $year/$nextYear';
        if (term == '2') return 'GENAP $year/$nextYear';
        if (term == '6') return 'GENAP $year/$nextYear SP';
      }
    }
    return 'Semester $trimmed';
  }

  Map<String, dynamic> toJson() => {
        'ips': ips,
        'semester': semester?.toJson(),
        'mutu': mutu?.toJson(),
        'khs': courses.map((c) => c.toJson()).toList(),
        if (isFromTranscriptFallback) '_from_transcript_fallback': true,
      };
}
