/// Model untuk 9 endpoint resmi `MY UNPAM.har.json` yang melengkapi
/// Profil (Progres Masa Studi, Berkas PMB, Status Telegram),
/// Eksplorasi Tugas Akhir (Rekomendasi Penelitian, Direktori Pembimbing, Jalur UAPS,
/// Izin & Riwayat Perubahan Pembimbing), serta Semester Aktif Presensi.
class StudyProgressStatus {
  final int currentSemester;
  final String degreeLevel;
  final int maxSemester;

  const StudyProgressStatus({
    required this.currentSemester,
    required this.degreeLevel,
    required this.maxSemester,
  });

  int get remainingSemesters =>
      (maxSemester - currentSemester).clamp(0, maxSemester);

  double get progressRatio => maxSemester <= 0
      ? 0.0
      : (currentSemester / maxSemester).clamp(0.0, 1.0);

  factory StudyProgressStatus.fromJson(Map<String, dynamic> json) {
    return StudyProgressStatus(
      currentSemester:
          (json['posisi_semester'] as num?)?.toInt() ??
          int.tryParse('${json['posisi_semester'] ?? ''}') ??
          0,
      degreeLevel: (json['jenjang_pendidikan'] ?? 'S1').toString().trim(),
      maxSemester:
          (json['maksimal_semester'] as num?)?.toInt() ??
          int.tryParse('${json['maksimal_semester'] ?? ''}') ??
          14,
    );
  }
}

class PmbDocumentStatus {
  final String message;

  const PmbDocumentStatus({required this.message});

  bool get isComplete {
    final lower = message.toLowerCase();
    return lower.contains('sesuai') ||
        lower.contains('lengkap') ||
        lower.contains('valid') ||
        lower.contains('ok');
  }

  factory PmbDocumentStatus.fromJson(Map<String, dynamic> json) {
    return PmbDocumentStatus(
      message: (json['message'] ?? json['status'] ?? 'Belum ada informasi')
          .toString()
          .trim(),
    );
  }
}

class TelegramConnectionStatus {
  final int code;
  final String message;

  const TelegramConnectionStatus({
    required this.code,
    required this.message,
  });

  bool get isConnected =>
      code == 0 ||
      message.toLowerCase().contains('ok') ||
      message.toLowerCase().contains('terhubung');

  factory TelegramConnectionStatus.fromJson(Map<String, dynamic> json) {
    return TelegramConnectionStatus(
      code:
          (json['kode'] as num?)?.toInt() ??
          int.tryParse('${json['kode'] ?? ''}') ??
          -1,
      message: (json['message'] ?? 'Status tidak diketahui').toString().trim(),
    );
  }
}

class ProfileAccountStatusBundle {
  final StudyProgressStatus? studyProgress;
  final PmbDocumentStatus? pmbDocument;
  final TelegramConnectionStatus? telegramStatus;

  const ProfileAccountStatusBundle({
    this.studyProgress,
    this.pmbDocument,
    this.telegramStatus,
  });

  bool get hasAny =>
      studyProgress != null || pmbDocument != null || telegramStatus != null;
}

class AttendanceActiveSemester {
  final String semesterId;
  final String semesterName;

  const AttendanceActiveSemester({
    required this.semesterId,
    required this.semesterName,
  });

  factory AttendanceActiveSemester.fromJson(Map<String, dynamic> json) {
    return AttendanceActiveSemester(
      semesterId: (json['id_semester_registrasi'] ?? '').toString().trim(),
      semesterName: (json['nama_semester_registrasi'] ?? '').toString().trim(),
    );
  }
}

class AcademicSemesterRecord {
  final String semesterNumber;
  final String semesterId;
  final String semesterName;
  final String statusName;
  final String? sksTaken;
  final String? sksPassed;
  final String? ipk;
  final String? ips;

  const AcademicSemesterRecord({
    required this.semesterNumber,
    required this.semesterId,
    required this.semesterName,
    required this.statusName,
    this.sksTaken,
    this.sksPassed,
    this.ipk,
    this.ips,
  });
}

class AcademicHistoryBundle {
  final List<AcademicSemesterRecord> semesters;
  final int leaveRequestCount;

  const AcademicHistoryBundle({
    this.semesters = const [],
    this.leaveRequestCount = 0,
  });

  bool get hasAny => semesters.isNotEmpty;

  factory AcademicHistoryBundle.fromJson(Map<String, dynamic> json) {
    final ipkMap = json['ipk'] is Map
        ? Map<String, dynamic>.from(json['ipk'] as Map)
        : const <String, dynamic>{};
    final ipsMap = json['ips'] is Map
        ? Map<String, dynamic>.from(json['ips'] as Map)
        : const <String, dynamic>{};

    final ipsBySem = <String, String>{};
    final rawIpsList = ipsMap['semester'] is List ? ipsMap['semester'] as List : const [];
    for (final item in rawIpsList) {
      if (item is! Map) continue;
      final semKey = (item['id_semester_registrasi'] ?? item['semester'] ?? '').toString().trim();
      final ipsVal = (item['ips'] ?? '').toString().trim();
      if (semKey.isNotEmpty && ipsVal.isNotEmpty && ipsVal != 'null') {
        ipsBySem[semKey] = ipsVal;
      }
    }

    final rawIpkList = ipkMap['semester'] is List ? ipkMap['semester'] as List : const [];
    final records = <AcademicSemesterRecord>[];
    for (final item in rawIpkList) {
      if (item is! Map) continue;
      final m = Map<String, dynamic>.from(item);
      final semId = (m['id_semester_registrasi'] ?? '').toString().trim();
      final semNum = (m['semester'] ?? '').toString().trim();
      final statusObj = m['status_mahasiswa'] is Map
          ? Map<String, dynamic>.from(m['status_mahasiswa'] as Map)
          : const <String, dynamic>{};
      final detailObj = m['semester_detail'] is Map
          ? Map<String, dynamic>.from(m['semester_detail'] as Map)
          : const <String, dynamic>{};

      String? cleanOpt(dynamic v) {
        if (v == null) return null;
        final s = v.toString().trim();
        return (s.isEmpty || s == 'null') ? null : s;
      }

      records.add(
        AcademicSemesterRecord(
          semesterNumber: semNum,
          semesterId: semId,
          semesterName:
              (detailObj['nama_semester_registrasi'] ?? semId).toString().trim(),
          statusName:
              (statusObj['nama_status_mahasiswa'] ?? 'AKTIF').toString().trim(),
          sksTaken: cleanOpt(m['sks_k_ambil']),
          sksPassed: cleanOpt(m['sks_k_lulus']),
          ipk: cleanOpt(m['ipk']),
          ips: ipsBySem[semId] ?? ipsBySem[semNum],
        ),
      );
    }

    final rawCuti = ipkMap['ajuan_cuti'] is List ? ipkMap['ajuan_cuti'] as List : const [];
    return AcademicHistoryBundle(
      semesters: records,
      leaveRequestCount: rawCuti.length,
    );
  }
}

/// Model resmi `GET /api/portal/aplikasi` (daftar aplikasi portal terotorisasi akun mahasiswa).
class AuthorizedPortalApp {
  final String appId;
  final String name;
  final String appCode;

  const AuthorizedPortalApp({
    required this.appId,
    required this.name,
    required this.appCode,
  });

  factory AuthorizedPortalApp.fromJson(Map<String, dynamic> json) {
    return AuthorizedPortalApp(
      appId: (json['id_aplikasi'] ?? '').toString().trim(),
      name: (json['nama_aplikasi'] ?? '').toString().trim(),
      appCode: (json['app_code'] ?? json['nama_aplikasi'] ?? '').toString().trim(),
    );
  }
}
