import 'student_biodata_model.dart';

class AcademicGradesResponse {
  final String ipk;
  final StudentBiodata? mahasiswa;
  final List<CourseGradeItem> rangkuman;
  final GradeSummary? mutu;
  final AcademicSemesterInfo? semester;

  AcademicGradesResponse({
    required this.ipk,
    this.mahasiswa,
    required this.rangkuman,
    this.mutu,
    this.semester,
  });

  double get ipkValue => double.tryParse(ipk) ?? 0.0;

  Map<int, List<CourseGradeItem>> get groupedBySemester {
    final Map<int, List<CourseGradeItem>> groups = {};
    for (final item in rangkuman) {
      final sem = item.semesterNumber;
      groups.putIfAbsent(sem, () => []).add(item);
    }
    final sortedKeys = groups.keys.toList()..sort();
    final Map<int, List<CourseGradeItem>> sorted = {};
    for (final key in sortedKeys) {
      sorted[key] = groups[key]!;
    }
    return sorted;
  }

  int get totalSksAcrossAll {
    return rangkuman.fold<int>(0, (sum, item) => sum + item.sks);
  }

  double calculateSemesterGpa(int semesterNum) {
    final courses = groupedBySemester[semesterNum];
    if (courses == null || courses.isEmpty) return 0.0;
    int totalSks = 0;
    double totalPoints = 0.0;
    for (final c in courses) {
      totalSks += c.sks;
      totalPoints += c.totalGradePoint;
    }
    if (totalSks == 0) return 0.0;
    return totalPoints / totalSks;
  }

  int calculateSemesterSks(int semesterNum) {
    final courses = groupedBySemester[semesterNum];
    if (courses == null) return 0;
    return courses.fold<int>(0, (sum, item) => sum + item.sks);
  }

  factory AcademicGradesResponse.fromJson(Map<String, dynamic> rawJson) {
    final json = (rawJson['rangkuman'] == null && rawJson['data'] is Map)
        ? Map<String, dynamic>.from(rawJson['data'] as Map)
        : rawJson;

    final rawList = json['rangkuman'] ?? json['nilai'] ?? json['data'];
    return AcademicGradesResponse(
      ipk: json['ipk']?.toString() ?? '0.00',
      mahasiswa: json['mahasiswa'] is Map
          ? StudentBiodata.fromJson(
              Map<String, dynamic>.from(json['mahasiswa'] as Map),
            )
          : null,
      rangkuman: rawList is List
          ? rawList
              .whereType<Map>()
              .map((e) => CourseGradeItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : [],
      mutu: json['mutu'] is Map
          ? GradeSummary.fromJson(Map<String, dynamic>.from(json['mutu'] as Map))
          : null,
      semester: json['semester'] is Map
          ? AcademicSemesterInfo.fromJson(
              Map<String, dynamic>.from(json['semester'] as Map),
            )
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'ipk': ipk,
        'mahasiswa': mahasiswa?.toJson(),
        'rangkuman': rangkuman.map((e) => e.toJson()).toList(),
        'mutu': mutu?.toJson(),
        'semester': semester?.toJson(),
      };
}

class CourseGradeItem {
  final String nim;
  final String isemester;
  final String idmtk;
  final String idKelas;
  final String snama;
  final String isks;
  final String fmasa;
  final String fgrade;
  final String ambilMutu;
  final String imutu;
  final String? kelompokMtk;
  final int? kuesioner;

  CourseGradeItem({
    required this.nim,
    required this.isemester,
    required this.idmtk,
    required this.idKelas,
    required this.snama,
    required this.isks,
    required this.fmasa,
    required this.fgrade,
    required this.ambilMutu,
    required this.imutu,
    this.kelompokMtk,
    this.kuesioner,
  });

  static double _letterGradeWeight(String grade) {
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

  int get sks => int.tryParse(isks.trim()) ?? 0;

  double get gradePoint {
    final parsed = double.tryParse(ambilMutu.trim().replaceAll(',', '.'));
    if (parsed != null && parsed > 0) return parsed;
    return _letterGradeWeight(fgrade);
  }

  /// Total mutu mata kuliah (`imutu`). Jika server mengosongkan `imutu` (seperti
  /// pada beberapa semester di `/api/rangkuman-nilai`), hitung otomatis `ambil_mutu × sks`.
  double get totalGradePoint {
    final parsed = double.tryParse(imutu.trim().replaceAll(',', '.'));
    if (parsed != null && parsed > 0) return parsed;
    if (gradePoint > 0 && sks > 0) return gradePoint * sks;
    return 0.0;
  }

  int get semesterNumber {
    final direct = int.tryParse(isemester.trim());
    if (direct != null) return direct;
    final match = RegExp(r'\d+').firstMatch(isemester);
    return match != null ? (int.tryParse(match.group(0)!) ?? 0) : 0;
  }

  bool get isPassed {
    final g = fgrade.toUpperCase().trim();
    return g.isNotEmpty && g != 'E' && g != 'D' && g != 'TL';
  }

  factory CourseGradeItem.fromJson(Map<String, dynamic> json) {
    return CourseGradeItem(
      nim: json['nim']?.toString() ?? '',
      isemester: json['isemester']?.toString() ?? '1',
      idmtk: json['idmtk']?.toString() ?? '',
      idKelas: json['id_kelas']?.toString() ?? '',
      snama: json['snama']?.toString() ?? '',
      isks: json['isks']?.toString() ?? '0',
      fmasa: json['fmasa']?.toString() ?? '',
      fgrade: json['fgrade']?.toString() ?? '-',
      ambilMutu: json['ambil_mutu']?.toString() ?? '0.00',
      imutu: json['imutu']?.toString() ?? '0.00',
      kelompokMtk: json['kelompok_mtk']?.toString(),
      kuesioner: json['kuesioner'] is int
          ? json['kuesioner'] as int
          : int.tryParse(json['kuesioner']?.toString() ?? ''),
    );
  }

  Map<String, dynamic> toJson() => {
        'nim': nim,
        'isemester': isemester,
        'idmtk': idmtk,
        'id_kelas': idKelas,
        'snama': snama,
        'isks': isks,
        'fmasa': fmasa,
        'fgrade': fgrade,
        'ambil_mutu': ambilMutu,
        'imutu': imutu,
        'kelompok_mtk': kelompokMtk,
        'kuesioner': kuesioner,
      };
}

class GradeSummary {
  final String itotalskslulus;
  final String itotalmutululus;
  final String itotalsksambil;
  final String itotalmutuambil;

  GradeSummary({
    required this.itotalskslulus,
    required this.itotalmutululus,
    required this.itotalsksambil,
    required this.itotalmutuambil,
  });

  int get totalSksPassed => int.tryParse(itotalskslulus) ?? 0;
  int get totalSksTaken => int.tryParse(itotalsksambil) ?? 0;
  double get totalMutuPassed => double.tryParse(itotalmutululus) ?? 0.0;
  double get totalMutuTaken => double.tryParse(itotalmutuambil) ?? 0.0;

  factory GradeSummary.fromJson(Map<String, dynamic> json) {
    return GradeSummary(
      itotalskslulus: json['itotalskslulus']?.toString() ?? '0',
      itotalmutululus: json['itotalmutululus']?.toString() ?? '0.00',
      itotalsksambil: json['itotalsksambil']?.toString() ?? '0',
      itotalmutuambil: json['itotalmutuambil']?.toString() ?? '0.00',
    );
  }

  Map<String, dynamic> toJson() => {
        'itotalskslulus': itotalskslulus,
        'itotalmutululus': itotalmutululus,
        'itotalsksambil': itotalsksambil,
        'itotalmutuambil': itotalmutuambil,
      };
}

class AcademicSemesterInfo {
  final String idSemesterRegistrasi;
  final String namaSemesterRegistrasi;

  AcademicSemesterInfo({
    required this.idSemesterRegistrasi,
    required this.namaSemesterRegistrasi,
  });

  factory AcademicSemesterInfo.fromJson(Map<String, dynamic> json) {
    return AcademicSemesterInfo(
      idSemesterRegistrasi: json['id_semester_registrasi']?.toString() ?? '',
      namaSemesterRegistrasi: json['nama_semester_registrasi']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id_semester_registrasi': idSemesterRegistrasi,
        'nama_semester_registrasi': namaSemesterRegistrasi,
      };
}
