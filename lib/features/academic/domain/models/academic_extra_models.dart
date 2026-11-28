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

class ThesisAdvisorOption {
  final String lecturerId;
  final String nidn;
  final String name;

  const ThesisAdvisorOption({
    required this.lecturerId,
    required this.nidn,
    required this.name,
  });

  factory ThesisAdvisorOption.fromJson(Map<String, dynamic> json) {
    return ThesisAdvisorOption(
      lecturerId: (json['id_dosen'] ?? '').toString().trim(),
      nidn: (json['nidn'] ?? '').toString().trim(),
      name: (json['nama_dosen'] ?? '').toString().trim(),
    );
  }
}

class ThesisTypeOption {
  final String id;
  final String name;
  final String degreeLevel;

  const ThesisTypeOption({
    required this.id,
    required this.name,
    required this.degreeLevel,
  });

  factory ThesisTypeOption.fromJson(Map<String, dynamic> json) {
    return ThesisTypeOption(
      id: (json['id_jenis_tugas_akhir'] ?? '').toString().trim(),
      name: (json['nama'] ?? '').toString().trim(),
      degreeLevel: (json['jenjang_pendidikan'] ?? '').toString().trim(),
    );
  }
}

class ResearchMemberItem {
  final String lecturerId;
  final String nidn;
  final String name;
  final String role;

  const ResearchMemberItem({
    required this.lecturerId,
    required this.nidn,
    required this.name,
    required this.role,
  });

  bool get isLeader => role.toLowerCase() == 'ketua';

  factory ResearchMemberItem.fromJson(Map<String, dynamic> json) {
    return ResearchMemberItem(
      lecturerId: (json['id_dosen'] ?? '').toString().trim(),
      nidn: (json['nidn'] ?? '').toString().trim(),
      name: (json['nama_dosen'] ?? '').toString().trim(),
      role: (json['usertype'] ?? 'anggota').toString().trim(),
    );
  }
}

class ResearchRecommendationItem {
  final int proposalId;
  final String schemeName;
  final String title;
  final String createdAt;
  final List<ResearchMemberItem> members;

  const ResearchRecommendationItem({
    required this.proposalId,
    required this.schemeName,
    required this.title,
    required this.createdAt,
    required this.members,
  });

  factory ResearchRecommendationItem.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['all_anggota'] is List
        ? json['all_anggota'] as List
        : const [];
    return ResearchRecommendationItem(
      proposalId: (json['usulan_id'] as num?)?.toInt() ?? 0,
      schemeName: (json['skema_name'] ?? 'Penelitian Dosen').toString().trim(),
      title: (json['judul'] ?? '').toString().trim(),
      createdAt: (json['createdAt'] ?? '').toString().trim(),
      members: rawMembers
          .whereType<Map>()
          .map(
            (e) => ResearchMemberItem.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList(),
    );
  }
}

class ResearchRecommendationPage {
  final int currentPage;
  final int lastPage;
  final List<ResearchRecommendationItem> items;

  const ResearchRecommendationPage({
    required this.currentPage,
    required this.lastPage,
    required this.items,
  });

  bool get hasMore => currentPage < lastPage;

  factory ResearchRecommendationPage.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'] is List ? json['data'] as List : const [];
    return ResearchRecommendationPage(
      currentPage: (json['current_page'] as num?)?.toInt() ?? 1,
      lastPage: (json['last_page'] as num?)?.toInt() ?? 1,
      items: rawData
          .whereType<Map>()
          .map(
            (e) => ResearchRecommendationItem.fromJson(
              Map<String, dynamic>.from(e),
            ),
          )
          .toList(),
    );
  }
}

class AdvisorChangeRecord {
  final String id;
  final String oldAdvisor;
  final String newAdvisor;
  final String status;
  final String reason;
  final String createdAt;

  const AdvisorChangeRecord({
    required this.id,
    required this.oldAdvisor,
    required this.newAdvisor,
    required this.status,
    required this.reason,
    required this.createdAt,
  });

  factory AdvisorChangeRecord.fromJson(Map<String, dynamic> json) {
    return AdvisorChangeRecord(
      id: (json['id'] ?? '').toString().trim(),
      oldAdvisor: (json['pembimbing_lama'] ?? json['dosen_lama'] ?? '-')
          .toString()
          .trim(),
      newAdvisor: (json['pembimbing_baru'] ?? json['dosen_baru'] ?? '-')
          .toString()
          .trim(),
      status: (json['status'] ?? 'Diproses').toString().trim(),
      reason: (json['alasan'] ?? json['keterangan'] ?? '').toString().trim(),
      createdAt: (json['created_at'] ?? json['createdAt'] ?? '')
          .toString()
          .trim(),
    );
  }
}

class ThesisExplorationBundle {
  final List<ThesisTypeOption> thesisTypes;
  final List<ThesisAdvisorOption> advisors;
  final ResearchRecommendationPage? researchPage;
  final List<AdvisorChangeRecord> advisorChanges;
  final bool hasChangePermission;

  const ThesisExplorationBundle({
    this.thesisTypes = const [],
    this.advisors = const [],
    this.researchPage,
    this.advisorChanges = const [],
    this.hasChangePermission = false,
  });
}

/// Model resmi `GET /api/biodata/mahasiswa/akademik` (riwayat IPK/IPS per semester & ajuan cuti).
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
