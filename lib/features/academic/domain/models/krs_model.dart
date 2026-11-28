import 'package:flutter/foundation.dart';
import 'academic_grades_model.dart';
import 'khs_model.dart';

@immutable
class KrsCourseItem {
  final String idMataKuliah;
  final String namaMataKuliah;
  final String sksMataKuliah;
  final String idKelas;
  final String? idProdi;
  final String? idKurikulum;
  final String? namaKurikulum;
  final String? idJenisMataKuliah;
  final String? namaDosenPengampu;

  const KrsCourseItem({
    required this.idMataKuliah,
    required this.namaMataKuliah,
    required this.sksMataKuliah,
    required this.idKelas,
    this.idProdi,
    this.idKurikulum,
    this.namaKurikulum,
    this.idJenisMataKuliah,
    this.namaDosenPengampu,
  });

  int get sks => int.tryParse(sksMataKuliah.trim()) ?? 0;

  factory KrsCourseItem.fromJson(Map<String, dynamic> json) {
    String? dosen;
    if (json['mata_kuliah'] is Map) {
      final mk = Map<String, dynamic>.from(json['mata_kuliah'] as Map);
      dosen = mk['nama_dosen_pengampu']?.toString().trim();
      if ((dosen == null || dosen.isEmpty) && mk['dosen_pengampu'] is Map) {
        dosen = (mk['dosen_pengampu'] as Map)['nama_dosen']?.toString().trim();
      }
    }
    if (dosen == null || dosen.isEmpty) {
      dosen = json['nama_dosen_pengampu']?.toString().trim();
    }
    if (dosen != null && dosen.isEmpty) {
      dosen = null;
    }

    return KrsCourseItem(
      idMataKuliah: json['id_mata_kuliah']?.toString().trim() ?? '',
      namaMataKuliah: (json['nama_mata_kuliah'] as String?)?.trim() ?? '',
      sksMataKuliah: json['sks_mata_kuliah']?.toString().trim() ?? '0',
      idKelas: json['id_kelas']?.toString().trim() ?? '',
      idProdi: json['id_prodi']?.toString().trim(),
      idKurikulum: json['id_kurikulum']?.toString().trim(),
      namaKurikulum: (json['nama_kurikulum'] as String?)?.trim(),
      idJenisMataKuliah: json['id_jenis_mata_kuliah']?.toString().trim(),
      namaDosenPengampu: dosen,
    );
  }

  factory KrsCourseItem.fromTranscriptCourse(CourseGradeItem item) {
    return KrsCourseItem(
      idMataKuliah: item.idmtk.trim(),
      namaMataKuliah: item.snama.trim(),
      sksMataKuliah: item.isks.trim(),
      idKelas: item.idKelas.trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id_mata_kuliah': idMataKuliah,
        'nama_mata_kuliah': namaMataKuliah,
        'sks_mata_kuliah': sksMataKuliah,
        'id_kelas': idKelas,
        'id_prodi': idProdi,
        'id_kurikulum': idKurikulum,
        'nama_kurikulum': namaKurikulum,
        'id_jenis_mata_kuliah': idJenisMataKuliah,
        'nama_dosen_pengampu': namaDosenPengampu,
      };
}

@immutable
class KrsMutu {
  final String totalSksLulus;
  final String totalMutuLulus;
  final String totalSksAmbil;
  final String totalMutuAmbil;

  const KrsMutu({
    required this.totalSksLulus,
    required this.totalMutuLulus,
    required this.totalSksAmbil,
    required this.totalMutuAmbil,
  });

  int get sksAmbil => int.tryParse(totalSksAmbil.trim()) ?? 0;
  int get sksLulus => int.tryParse(totalSksLulus.trim()) ?? 0;

  factory KrsMutu.fromJson(Map<String, dynamic> json) {
    return KrsMutu(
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
class KrsSemester {
  final String idSemesterRegistrasi;
  final String namaSemesterRegistrasi;

  const KrsSemester({
    required this.idSemesterRegistrasi,
    required this.namaSemesterRegistrasi,
  });

  factory KrsSemester.fromJson(Map<String, dynamic> json) {
    return KrsSemester(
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
class KrsResponse {
  final KrsSemester? semester;
  final KrsMutu? mutu;
  final List<KrsCourseItem> courses;
  final bool isFromTranscriptFallback;

  const KrsResponse({
    this.semester,
    this.mutu,
    required this.courses,
    this.isFromTranscriptFallback = false,
  });

  int get totalSks => courses.fold<int>(0, (sum, c) => sum + c.sks);

  String get primaryClass {
    final counts = <String, int>{};
    for (final c in courses) {
      final k = c.idKelas.trim();
      if (k.isEmpty) continue;
      counts[k] = (counts[k] ?? 0) + 1;
    }
    if (counts.isEmpty) return '-';
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.first.key;
  }

  factory KrsResponse.fromJson(Map<String, dynamic> json) {
    final List<KrsCourseItem> parsedCourses = [];
    if (json['mahasiswa'] is Map && (json['mahasiswa'] as Map)['krs'] is List) {
      final list = (json['mahasiswa'] as Map)['krs'] as List;
      for (final item in list) {
        if (item is Map) {
          parsedCourses.add(
            KrsCourseItem.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    } else if (json['krs'] is List) {
      final list = json['krs'] as List;
      for (final item in list) {
        if (item is Map) {
          parsedCourses.add(
            KrsCourseItem.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    return KrsResponse(
      semester: json['semester'] is Map
          ? KrsSemester.fromJson(
              Map<String, dynamic>.from(json['semester'] as Map),
            )
          : null,
      mutu: json['mutu'] is Map
          ? KrsMutu.fromJson(Map<String, dynamic>.from(json['mutu'] as Map))
          : null,
      courses: List.unmodifiable(parsedCourses),
      isFromTranscriptFallback: json['_from_transcript_fallback'] == true,
    );
  }

  static KrsResponse? fromTranscriptSemester({
    required AcademicGradesResponse grades,
    required String semesterId,
    String? semesterName,
  }) {
    final matched = grades.rangkuman
        .where((c) => c.fmasa.trim() == semesterId.trim())
        .toList();
    if (matched.isEmpty) return null;

    final krsCourses = matched
        .map(KrsCourseItem.fromTranscriptCourse)
        .toList(growable: false);
    final totalSks = krsCourses.fold<int>(0, (sum, c) => sum + c.sks);

    return KrsResponse(
      semester: KrsSemester(
        idSemesterRegistrasi: semesterId,
        namaSemesterRegistrasi:
            (semesterName != null && semesterName.trim().isNotEmpty)
                ? semesterName.trim()
                : KhsResponse.formatSemesterCode(semesterId),
      ),
      mutu: KrsMutu(
        totalSksLulus: totalSks.toString(),
        totalMutuLulus: '0.00',
        totalSksAmbil: totalSks.toString(),
        totalMutuAmbil: '0.00',
      ),
      courses: List.unmodifiable(krsCourses),
      isFromTranscriptFallback: true,
    );
  }

  Map<String, dynamic> toJson() => {
        'semester': semester?.toJson(),
        'mutu': mutu?.toJson(),
        'krs': courses.map((c) => c.toJson()).toList(),
        if (isFromTranscriptFallback) '_from_transcript_fallback': true,
      };
}
