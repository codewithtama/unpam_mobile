import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/academic/data/my_unpam_session.dart';
import 'package:unpam_mobile/features/academic/presentation/widgets/student_id_card_sheet.dart';
import 'package:unpam_mobile/features/academic/data/academic_portal_service.dart';
import 'package:unpam_mobile/features/academic/domain/models/absence_permit_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/academic_document_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/academic_extra_models.dart';
import 'package:unpam_mobile/features/academic/domain/models/academic_grades_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/attendance_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/course_project_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/khs_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/krs_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/lecture_schedule_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/satu_unpam_app_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/seminar_certificate_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/student_biodata_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/thesis_model.dart';

void main() {
  group('StudentBiodata Model Tests', () {
    const rawJson = '''
    {
      "nim": "241011000001",
      "nama_mahasiswa": "BUDI SANTOSO",
      "alamat_mahasiswa": "JL. CONTOH NO. 1",
      "tempat_lahir_mahasiswa": "TANGERANG",
      "tanggal_lahir_mahasiswa": "2005-01-01",
      "no_identitas": "3600000000000001",
      "no_hp_mahasiswa": "081200000000",
      "alamat_email": "mahasiswa@example.com",
      "tanggal_diterima": "2024-10-21",
      "ipk_semester_berjalan": "3.77",
      "sks_semester_berjalan": "60",
      "semester": "04",
      "id_kelas": "04SIFE001",
      "pekerjaan": "KARYAWAN SWASTA",
      "asal_sekolah": "SMK CONTOH TANGERANG",
      "shift": {
        "id_shift": "E",
        "nama_shift": "REGULER C"
      },
      "status_mahasiswa": {
        "id_status_mahasiswa": "A",
        "nama_status_mahasiswa": "AKTIF"
      },
      "program_studi": {
        "id_prodi": "57201",
        "nama_prodi": "SISTEM INFORMASI S1",
        "fakultas": {
          "id_fakultas": "09",
          "nama_fakultas": "ILMU KOMPUTER"
        }
      }
    }
    ''';

    test('Parses StudentBiodata accurately', () {
      final map = jsonDecode(rawJson) as Map<String, dynamic>;
      final biodata = StudentBiodata.fromJson(map);

      expect(biodata.nim, '241011000001');
      expect(biodata.namaMahasiswa, 'BUDI SANTOSO');
      expect(biodata.isActive, isTrue);
      expect(biodata.ipkValue, 3.77);
      expect(biodata.sksValue, 60);
      expect(biodata.semester, '04');
      expect(biodata.shift?.namaShift, 'REGULER C');
      expect(biodata.programStudi?.namaProdi, 'SISTEM INFORMASI S1');
      expect(biodata.programStudi?.fakultas?.namaFakultas, 'ILMU KOMPUTER');
      expect(biodata.pekerjaan, 'KARYAWAN SWASTA');
      expect(biodata.asalSekolah, 'SMK CONTOH TANGERANG');
      expect(biodata.formattedBirthPlaceAndDate, contains('TANGERANG'));
      expect(biodata.formattedBirthPlaceAndDate, contains('2005'));
    });
  });

  group('AcademicGrades Model Tests', () {
    const rawJson = '''
    {
      "ipk": "3.77",
      "rangkuman": [
        {
          "nim": "241011000001",
          "isemester": "1",
          "idmtk": "22ILK0013",
          "id_kelas": "01SIFE004",
          "snama": "ALGORITMA DAN PEMROGRAMAN I",
          "isks": "3",
          "fmasa": "20242",
          "fgrade": "A-",
          "ambil_mutu": "3.67",
          "imutu": "11.01"
        },
        {
          "nim": "241011000001",
          "isemester": "1",
          "idmtk": "22ILK0022",
          "id_kelas": "01SIFE004",
          "snama": "PENGANTAR TEKNOLOGI INFORMASI",
          "isks": "2",
          "fmasa": "20242",
          "fgrade": "A",
          "ambil_mutu": "4.00",
          "imutu": "8.00"
        },
        {
          "nim": "241011000001",
          "isemester": "2",
          "idmtk": "22SIF0053",
          "id_kelas": "02SIFE001",
          "snama": "ALGORITMA DAN STRUKTUR DATA",
          "isks": "3",
          "fmasa": "20251",
          "fgrade": "A-",
          "ambil_mutu": "3.67",
          "imutu": "11.01"
        }
      ],
      "mutu": {
        "itotalskslulus": "60",
        "itotalmutululus": "226.07",
        "itotalsksambil": "80",
        "itotalmutuambil": "226.07"
      }
    }
    ''';

    test('Parses AcademicGradesResponse and groups by semester accurately', () {
      final map = jsonDecode(rawJson) as Map<String, dynamic>;
      final resp = AcademicGradesResponse.fromJson(map);

      expect(resp.ipk, '3.77');
      expect(resp.ipkValue, 3.77);
      expect(resp.rangkuman.length, 3);
      expect(resp.mutu?.totalSksPassed, 60);
      expect(resp.mutu?.totalSksTaken, 80);

      final grouped = resp.groupedBySemester;
      expect(grouped.containsKey(1), isTrue);
      expect(grouped.containsKey(2), isTrue);
      expect(grouped[1]?.length, 2);
      expect(grouped[2]?.length, 1);

      // Semester 1: (11.01 + 8.00) / (3 + 2) = 19.01 / 5 = 3.802
      final ips1 = resp.calculateSemesterGpa(1);
      expect(ips1, closeTo(3.80, 0.01));
      expect(resp.calculateSemesterSks(1), 5);
      expect(resp.calculateSemesterSks(2), 3);
      expect(resp.totalSksAcrossAll, 8);
    });

    test('CourseGradeItem calculates passed status and mutus accurately', () {
      final item = CourseGradeItem(
        nim: '241011000001',
        isemester: '1',
        idmtk: '22ILK0013',
        idKelas: '01SIFE004',
        snama: 'ALGORITMA',
        isks: '3',
        fmasa: '20242',
        fgrade: 'A-',
        ambilMutu: '3.67',
        imutu: '11.01',
      );

      expect(item.sks, 3);
      expect(item.gradePoint, 3.67);
      expect(item.totalGradePoint, 11.01);
      expect(item.isPassed, isTrue);
    });
  });

  group('LectureSchedule Model Tests', () {
    const rawJson = '''
    {
      "jadwal": [
        {
          "id_semester_registrasi": "20261",
          "id_mata_kuliah": "22SIF0173",
          "nama_mata_kuliah": "JARINGAN KOMPUTER",
          "id_kelas": "04SIFE001",
          "id_ruang": "V.906",
          "ruang": "V-V.906",
          "nama_lokasi_kampus": "VIKTOR",
          "id_periode": "1",
          "id_jenis_perkuliahan": "TM",
          "keterangan_jenis_perkuliahan": "Perkuliahan Luring (Tatap Muka)",
          "waktu_kuliah": {
            "ket_jam": "07.40 - 09.20",
            "hari": {
              "id_hari_waktu_kuliah": "6",
              "nama_hari": "Sabtu"
            }
          },
          "dosen": {
            "id_dosen": "02985",
            "nama_dosen": "GUSMAYENI",
            "nama_gelar_dosen": "GUSMAYENI, S.Kom., M.Kom."
          }
        },
        {
          "id_semester_registrasi": "20261",
          "id_mata_kuliah": "22SIF0213",
          "nama_mata_kuliah": "REKAYASA PERANGKAT LUNAK",
          "id_kelas": "04SIFE001",
          "id_ruang": "V.906",
          "ruang": "V-V.906",
          "nama_lokasi_kampus": "VIKTOR",
          "id_periode": "2",
          "id_jenis_perkuliahan": "OL",
          "keterangan_jenis_perkuliahan": "Perkuliahan Daring (Online)",
          "waktu_kuliah": {
            "ket_jam": "07.40 - 09.20",
            "hari": {
              "id_hari_waktu_kuliah": "6",
              "nama_hari": "Sabtu"
            }
          },
          "dosen": {
            "id_dosen": "02980",
            "nama_dosen": "ANANDA",
            "nama_gelar_dosen": "ANANDA, S.Kom., M.Kom."
          }
        }
      ]
    }
    ''';

    test('Parses LectureScheduleResponse and distinguishes modes & periods', () {
      final map = jsonDecode(rawJson) as Map<String, dynamic>;
      final resp = LectureScheduleResponse.fromJson(map);

      expect(resp.jadwal.length, 2);
      expect(resp.jadwal[0].isOnline, isFalse);
      expect(resp.jadwal[0].isOffline, isTrue);
      expect(resp.jadwal[0].lecturerDisplayName, 'GUSMAYENI, S.Kom., M.Kom.');
      expect(resp.jadwal[0].locationRoom, 'VIKTOR • V-V.906');
      expect(resp.jadwal[0].dayName, 'Sabtu');

      expect(resp.jadwal[1].isOnline, isTrue);
      expect(resp.jadwal[1].isOffline, isFalse);

      final p1 = resp.filterByPeriod('1');
      expect(p1.length, 1);
      expect(p1.first.namaMataKuliah, 'JARINGAN KOMPUTER');

      final p2 = resp.filterByPeriod('2');
      expect(p2.length, 1);
      expect(p2.first.namaMataKuliah, 'REKAYASA PERANGKAT LUNAK');
    });
  });

  group('SeminarCertificate Model Tests', () {
    const rawJson = '''
    [
      {
        "nama_event": "BERGERAK BERSAMA MEMPERKUAT PUSAT PENGEMBANGAN PERADABAN",
        "nomor_barcode": "205e4c06-9583-4cc1-aacb-0e051e0023d5",
        "tanggal_kegiatan": "2025-03-03T00:00:00.000Z",
        "jenis_event": "PKKMB",
        "approved_sertifikat": true
      }
    ]
    ''';

    test('Parses SeminarCertificateItem correctly', () {
      final list = jsonDecode(rawJson) as List<dynamic>;
      final cert = SeminarCertificateItem.fromJson(list[0] as Map<String, dynamic>);

      expect(cert.namaEvent, contains('BERGERAK BERSAMA'));
      expect(cert.nomorBarcode, '205e4c06-9583-4cc1-aacb-0e051e0023d5');
      expect(cert.isVerified, isTrue);
      expect(cert.shortBarcode, '205E4C06');
      expect(cert.formattedDate, contains('2025'));
    });
  });

  group('Attendance Model Tests', () {
    test('Calculates attendance summary metrics correctly', () {
      final meetings = [
        AttendanceMeetingItem(
          idSemesterRegistrasi: '20261',
          idMataKuliah: '22SIF0173',
          idKelas: '04SIFE001',
          presensiStatus: 'hadir',
          dateStatus: 'lessthan',
        ),
        AttendanceMeetingItem(
          idSemesterRegistrasi: '20261',
          idMataKuliah: '22SIF0173',
          idKelas: '04SIFE001',
          presensiStatus: 'hadir',
          dateStatus: 'lessthan',
        ),
        AttendanceMeetingItem(
          idSemesterRegistrasi: '20261',
          idMataKuliah: '22SIF0173',
          idKelas: '04SIFE001',
          presensiStatus: 'absen',
          dateStatus: 'lessthan',
        ),
        AttendanceMeetingItem(
          idSemesterRegistrasi: '20261',
          idMataKuliah: '22SIF0173',
          idKelas: '04SIFE001',
          presensiStatus: null,
          dateStatus: 'greaterthan',
        ),
      ];

      final summary = AttendanceSummary(meetings);
      expect(summary.total, 4);
      expect(summary.attended, 2);
      expect(summary.absent, 1);
      expect(summary.upcoming, 1);
      expect(summary.recorded, 3);
      // percentage = 2 / 3 * 100 = 66.666%
      expect(summary.percentage, closeTo(66.67, 0.05));
    });

    test('Recognizes flexible presensiStatus values (H, 1, Alpha, Selesai)', () {
      final h = AttendanceMeetingItem(
        idSemesterRegistrasi: '20261',
        idMataKuliah: '22SIF0173',
        idKelas: '04SIFE001',
        presensiStatus: ' H ',
        dateStatus: 'lessthan',
      );
      final one = AttendanceMeetingItem(
        idSemesterRegistrasi: '20261',
        idMataKuliah: '22SIF0173',
        idKelas: '04SIFE001',
        presensiStatus: '1',
        dateStatus: 'lessthan',
      );
      final alpha = AttendanceMeetingItem(
        idSemesterRegistrasi: '20261',
        idMataKuliah: '22SIF0173',
        idKelas: '04SIFE001',
        presensiStatus: 'Alpha',
        dateStatus: 'lessthan',
      );
      expect(h.isAttended, isTrue);
      expect(one.isAttended, isTrue);
      expect(alpha.isAbsent, isTrue);
    });
  });

  group('KRS Model Tests', () {
    const rawJson = '''
    {
      "semester": {
        "id_semester_registrasi": "20261",
        "nama_semester_registrasi": "Ganjil 2026/2027"
      },
      "mutu": {
        "itotalsksambil": "20",
        "itotalskslulus": "80",
        "itotalmutuambil": "75.5",
        "itotalmutululus": "302.0"
      },
      "mahasiswa": {
        "krs": [
          {
            "id_mata_kuliah": "22SIF0013",
            "nama_mata_kuliah": "REKAYASA PERANGKAT LUNAK",
            "sks_mata_kuliah": "3",
            "id_kelas": "04SIFE001",
            "nama_kurikulum": "KURIKULUM 2022",
            "mata_kuliah": {
              "nama_dosen_pengampu": "DR. AHMAD FAUZI, M.KOM"
            }
          },
          {
            "id_mata_kuliah": "22SIF0022",
            "nama_mata_kuliah": "BASIS DATA LANJUT",
            "sks_mata_kuliah": "3",
            "id_kelas": "04SIFE001",
            "nama_kurikulum": "KURIKULUM 2022"
          }
        ]
      }
    }
    ''';

    test('Parses KrsResponse accurately', () {
      final map = jsonDecode(rawJson) as Map<String, dynamic>;
      final krs = KrsResponse.fromJson(map);

      expect(krs.semester?.namaSemesterRegistrasi, 'Ganjil 2026/2027');
      expect(krs.mutu?.sksLulus, 80);
      expect(krs.courses.length, 2);
      expect(krs.totalSks, 6);
      expect(krs.courses[0].namaMataKuliah, 'REKAYASA PERANGKAT LUNAK');
      expect(krs.courses[0].namaDosenPengampu, 'DR. AHMAD FAUZI, M.KOM');
      expect(krs.courses[0].idKelas, '04SIFE001');
      expect(krs.primaryClass, '04SIFE001');
    });

    test('Synthesizes previous-semester KRS from transcript fallback', () {
      final grades = AcademicGradesResponse.fromJson({
        'ipk': '3.63',
        'rangkuman': [
          {
            'nim': '241011750041',
            'isemester': '1',
            'idmtk': '22ILK0013',
            'id_kelas': '01SIFE002',
            'snama': 'ALGORITMA DAN PEMROGRAMAN I',
            'isks': '3',
            'fmasa': '20242',
            'fgrade': 'A-',
            'ambil_mutu': '3.67',
            'imutu': '11.01',
          },
        ],
      });

      final krs = KrsResponse.fromTranscriptSemester(
        grades: grades,
        semesterId: '20242',
      );

      expect(krs, isNotNull);
      expect(krs!.isFromTranscriptFallback, isTrue);
      expect(krs.totalSks, 3);
      expect(krs.primaryClass, '01SIFE002');
      expect(krs.semester?.namaSemesterRegistrasi, 'GENAP 2024/2025');
    });
  });

  group('KHS Model Tests', () {
    const rawJson = '''
    {
      "ips": 3.85,
      "semester": {
        "id_semester_registrasi": "20252",
        "nama_semester_registrasi": "Genap 2025/2026"
      },
      "mutu": {
        "itotalsksambil": "18",
        "itotalskslulus": "18",
        "itotalmutuambil": "69.3",
        "itotalmutululus": "69.3"
      },
      "khs": [
        {
          "idmtk": "22SIF0073",
          "snama": "PEMROGRAMAN MOBILE",
          "isks": "3",
          "kelas": "04SIFE001",
          "fgrade": "A",
          "imutu": "12.0",
          "absen": "100",
          "tugas": "90",
          "quiz": "85",
          "uts": "92",
          "uas": "95"
        },
        {
          "idmtk": "22SIF0083",
          "snama": "JARINGAN KOMPUTER",
          "isks": "3",
          "kelas": "04SIFE001",
          "fgrade": "B+",
          "imutu": "9.9",
          "absen": "85",
          "tugas": "80",
          "quiz": "75",
          "uts": "78",
          "uas": "82"
        }
      ]
    }
    ''';

    test('Parses KhsResponse and score components accurately', () {
      final map = jsonDecode(rawJson) as Map<String, dynamic>;
      final khs = KhsResponse.fromJson(map);

      expect(khs.ips, 3.85);
      expect(khs.courses.length, 2);
      expect(khs.totalSks, 6);
      final c1 = khs.courses[0];
      expect(c1.namaMataKuliah, 'PEMROGRAMAN MOBILE');
      expect(c1.grade, 'A');
      expect(c1.isPassed, isTrue);
      expect(c1.nilaiAbsen, '100');
      expect(c1.nilaiUts, '92');
      expect(c1.nilaiUas, '95');
    });

    test('Normalizes unpublished active-semester KHS (MY UNPAM HAR payload)', () {
      const unpublishedRaw = '''
      {
        "ips": 0,
        "semester": {
          "id_semester_registrasi": "20261",
          "nama_semester_registrasi": "GANJIL 2026/2027"
        },
        "mutu": {
          "itotalskslulus": "20",
          "itotalmutululus": "0.00",
          "itotalsksambil": "20",
          "itotalmutuambil": "0.00"
        },
        "khs": [
          {
            "idmtk": "22SIF0242",
            "snama": "MOBILE PROGRAMMING",
            "isks": "2",
            "kelas": "04SIFE001",
            "fgrade": "",
            "ambil_mutu": null,
            "imutu": "",
            "absen": "",
            "tugas": "",
            "uts": "",
            "uas": "",
            "quiz": "-",
            "aktifitas_partisipatif": "-",
            "hasil_proyek": "-"
          }
        ]
      }
      ''';

      final khs = KhsResponse.fromJson(
        jsonDecode(unpublishedRaw) as Map<String, dynamic>,
      );

      expect(khs.hasPublishedGrades, isFalse);
      expect(khs.effectiveIps, isNull);
      expect(khs.displayTotalMutu, '—');
      expect(khs.courses.length, 1);
      final course = khs.courses.first;
      expect(course.hasGrade, isFalse);
      expect(course.grade, '-');
      expect(course.displayMutu, '-');
      expect(course.hasComponentScores, isFalse);
      expect(course.nilaiAbsen, isNull);
      expect(course.nilaiQuiz, isNull);
    });

    test('Synthesizes previous-semester KHS from transcript fallback', () {
      final grades = AcademicGradesResponse.fromJson({
        'ipk': '3.77',
        'rangkuman': [
          {
            'nim': '241011000001',
            'isemester': '1',
            'idmtk': '22ILK0013',
            'id_kelas': '01SIFE004',
            'snama': 'ALGORITMA DAN PEMROGRAMAN I',
            'isks': '3',
            'fmasa': '20242',
            'fgrade': 'A-',
            'ambil_mutu': '3.67',
            'imutu': '11.01',
          },
          {
            'nim': '241011000001',
            'isemester': '1',
            'idmtk': '22ILK0022',
            'id_kelas': '01SIFE004',
            'snama': 'PENGANTAR TEKNOLOGI INFORMASI',
            'isks': '2',
            'fmasa': '20242',
            'fgrade': 'A',
            'ambil_mutu': '4.00',
            'imutu': '8.00',
          },
        ],
      });

      final khs = KhsResponse.fromTranscriptSemester(
        grades: grades,
        semesterId: '20242',
      );

      expect(khs, isNotNull);
      expect(khs!.isFromTranscriptFallback, isTrue);
      expect(khs.hasPublishedGrades, isTrue);
      expect(khs.semester?.namaSemesterRegistrasi, 'GENAP 2024/2025');
      expect(khs.totalSks, 5);
      expect(khs.effectiveIps, closeTo(3.802, 0.001));
      expect(khs.displayTotalMutu, '19.01');
    });
  });

  group('AcademicDocument Model Tests', () {
    const rawDocs = '''
    [
      {
        "id_dokumen": "DOC001",
        "nama_dokumen": "Panduan Skripsi 2026",
        "url": "https://my.unpam.ac.id/files/panduan_skripsi.pdf",
        "id_dokumen_kategori": "CAT01",
        "type_url": "pdf"
      }
    ]
    ''';

    const rawCats = '''
    [
      {
        "id_dokumen_kategori": "CAT01",
        "nama_dokumen_kategori": "Buku Pedoman"
      }
    ]
    ''';

    test('Parses AcademicDocumentItem and Category correctly', () {
      final docList = jsonDecode(rawDocs) as List;
      final doc = AcademicDocumentItem.fromJson(docList[0] as Map<String, dynamic>);
      expect(doc.idDokumen, 'DOC001');
      expect(doc.namaDokumen, 'Panduan Skripsi 2026');
      expect(doc.isPdf, isTrue);
      expect(doc.fileExtension, 'pdf');

      final catList = jsonDecode(rawCats) as List;
      final cat = AcademicDocumentCategory.fromJson(catList[0] as Map<String, dynamic>);
      expect(cat.idKategori, 'CAT01');
      expect(cat.namaKategori, 'Buku Pedoman');
    });

    test('Classifies MY UNPAM HAR type_url=1 letters, Drive links, and spaced PDFs accurately', () {
      final authLetter = AcademicDocumentItem.fromJson(const {
        'id_dokumen': '13',
        'nama_dokumen': 'Surat Permohonan Ijin Mengikuti Ujian',
        'url': 'https://my.unpam.ac.id/api/surat/permohonan_ijin_ujian',
        'id_dokumen_kategori': '2',
        'type_url': '1',
      });
      expect(authLetter.requiresAuth, isTrue);
      expect(authLetter.isPdf, isTrue);
      expect(authLetter.displayBadge, 'SURAT PDF');

      final driveDoc = AcademicDocumentItem.fromJson(const {
        'id_dokumen': '5',
        'nama_dokumen': 'Panduan Pembayaran Unpam - Bank BTN',
        'url': 'https://drive.google.com/file/d/0BzKJVjweSF12/view?usp=sharing',
        'id_dokumen_kategori': '5',
        'type_url': '0',
      });
      expect(driveDoc.requiresAuth, isFalse);
      expect(driveDoc.isGoogleDrive, isTrue);
      expect(driveDoc.displayBadge, 'GOOGLE DRIVE');

      final spacedPdf = AcademicDocumentItem.fromJson(const {
        'id_dokumen': '18',
        'nama_dokumen': 'Panduan Thesis Magister Manajemen',
        'url': 'https://my.unpam.ac.id/dokumen/panduan/BUKUPEDOMAN TESIS MM UNPAM 2025.pdf',
        'id_dokumen_kategori': '6',
        'type_url': '0',
      });
      expect(spacedPdf.isPdf, isTrue);
      expect(spacedPdf.displayBadge, 'PDF');
      expect(spacedPdf.normalizedUrl, contains('%20'));
    });
  });

  group('Thesis Model Tests', () {
    const rawJson = '''
    {
      "is_proposal": false,
      "nama_mahasiswa": "BUDI SANTOSO",
      "data_tugas_akhir": {
        "judul": "RANCANG BANGUN APLIKASI MOBILE UNPAM",
        "status": "Bimbingan Aktif",
        "semester": "08"
      }
    }
    ''';

    test('Parses ThesisResponse and active thesis status correctly', () {
      final map = jsonDecode(rawJson) as Map<String, dynamic>;
      final thesis = ThesisResponse.fromJson(map);

      expect(thesis.hasActiveThesis, isTrue);
      expect(thesis.detail?.judul, 'RANCANG BANGUN APLIKASI MOBILE UNPAM');
      expect(thesis.detail?.status, 'Bimbingan Aktif');
    });
  });

  group('CourseProject and AbsencePermit Tests', () {
    const rawProjects = '''
    {
      "current_page": 1,
      "data": [
        {
          "id": "PRJ01",
          "nama_mata_kuliah": "PROYEK SISTEM INFORMASI",
          "pertemuan_ke": "12",
          "sks": "3",
          "nama_dosen_pengampu": "DR. BUDI, M.KOM",
          "disetujui_dosen_pengampu": "1",
          "nilai": "90",
          "pengajuan_expired": false
        }
      ]
    }
    ''';

    const rawPermits = '''
    {
      "current_page": 1,
      "data": [
        {
          "id": "IZIN01",
          "nama_mata_kuliah": "ALGORITMA",
          "pertemuan_ke": "3",
          "jenis_izin": "Sakit",
          "alasan": "Demam berdarah",
          "status": "Disetujui",
          "created_at": "2026-10-25"
        }
      ]
    }
    ''';

    test('Parses CourseProjectResponse and AbsencePermitResponse accurately', () {
      final prjMap = jsonDecode(rawProjects) as Map<String, dynamic>;
      final projects = CourseProjectResponse.fromJson(prjMap);
      expect(projects.projects.length, 1);
      expect(projects.projects[0].namaMataKuliah, 'PROYEK SISTEM INFORMASI');
      expect(projects.projects[0].isApproved, isTrue);
      expect(projects.projects[0].nilai, '90');

      final permitMap = jsonDecode(rawPermits) as Map<String, dynamic>;
      final permits = AbsencePermitResponse.fromJson(permitMap);
      expect(permits.permits.length, 1);
      expect(permits.permits[0].isApproved, isTrue);
      expect(permits.permits[0].alasan, 'Demam berdarah');
    });

    test('CourseProjectResponse and AbsencePermitResponse handle empty and null data safely', () {
      final emptyPrj = CourseProjectResponse.fromJson(null);
      expect(emptyPrj.projects, isEmpty);

      final emptyListPrj = CourseProjectResponse.fromJson(const []);
      expect(emptyListPrj.projects, isEmpty);

      final emptyPermits = AbsencePermitResponse.fromJson(const {});
      expect(emptyPermits.permits, isEmpty);

      final emptyListPermits = AbsencePermitResponse.fromJson(const []);
      expect(emptyListPermits.permits, isEmpty);
    });
  });

  group('Satu UNPAM Apps Model Tests', () {
    test('Parses official /api/apps payload from SSO.har.json and filters accurately', () {
      final lsp = SatuUnpamAppItem.fromJson(const {
        'id': 'b06c2855-f1fc-4e85-a56f-43cdc1376ea8',
        'code': 'mylsp',
        'name': 'MY LSP',
        'fullname': 'SISTEM SERTIFIKASI UNPAM',
        'description': 'SISTEM SERTIFIKASI UNPAM',
        'domain': 'mylsp.unpam.ac.id',
        'link': 'https://mylsp.unpam.ac.id/api/loginsso',
        'tags': ['sakura', 'kurikulum', 'kkni'],
        'sort': 9,
        'status': true,
        'sandbox': false,
      });

      expect(lsp.domain, 'mylsp.unpam.ac.id');
      expect(lsp.link, 'https://mylsp.unpam.ac.id/api/loginsso');
      expect(lsp.assetLogoPath, 'assets/logos/mylsp.png');
      expect(lsp.matchesCategory('Kurikulum'), isTrue);
      expect(lsp.matchesCategory('Kerjasama'), isFalse);
      expect(lsp.matchesQuery('sertifikasi'), isTrue);
      expect(SatuUnpamAppItem.defaultApps.length, 9);
      expect(
        SatuUnpamAppItem.defaultApps.every((a) => a.assetLogoPath != null),
        isTrue,
      );
    });

    test('Validates JPEG/PNG magic bytes for /api/biodata/mahasiswa/foto', () {
      final jpegBytes = [0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0];
      final pngBytes = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0];
      final htmlBytes = '<html>401 Unauthorized</html>'.codeUnits;

      expect(AcademicPortalService.isValidImageBytes(jpegBytes), isTrue);
      expect(AcademicPortalService.isValidImageBytes(pngBytes), isTrue);
      expect(AcademicPortalService.isValidImageBytes(htmlBytes), isFalse);
    });

    test('MyUnpamSession.getBytes refreshes session on 401 and returns JPEG bytes', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.resetAll();
      await storage.saveMyUnpamToken('old-token-value');

      final jpeg = <int>[0xFF, 0xD8, 0xFF, 0xE0, 0, 16, 0x4A, 0x46, 0x49, 0x46, 0, 1];
      var callCount = 0;
      String? lastAuthHeader;
      final dio = Dio(BaseOptions(baseUrl: 'https://my.unpam.ac.id'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            callCount++;
            lastAuthHeader = options.headers['Authorization']?.toString();
            if (callCount == 1) {
              handler.resolve(
                Response<List<int>>(
                  requestOptions: options,
                  statusCode: 401,
                  data: const [],
                ),
              );
            } else {
              handler.resolve(
                Response<List<int>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: jpeg,
                ),
              );
            }
          },
        ),
      );

      final session = MyUnpamSession(storage, dio: dio);
      session.refresher = () async {
        await storage.saveMyUnpamToken('fresh-jwt-token');
        return RefreshOutcome.refreshed;
      };

      final bytes = await session.getBytes('/api/biodata/mahasiswa/foto');
      expect(callCount, 2);
      expect(lastAuthHeader, 'Bearer fresh-jwt-token');
      expect(bytes, isNotNull);
      expect(AcademicPortalService.isValidImageBytes(bytes!), isTrue);
    });

    test('MyUnpamSession.getBytes falls back to bytesFetcher on 403 Cloudflare and HTML 200 responses', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.resetAll();
      await storage.saveMyUnpamToken('valid-token-value');

      final jpeg = <int>[0xFF, 0xD8, 0xFF, 0xE0, 0, 16, 0x4A, 0x46, 0x49, 0x46, 0, 1];
      final htmlChallenge = '<!DOCTYPE html><title>Just a moment...</title>'.codeUnits;
      var dioCall = 0;
      var webFetcherCalls = 0;

      final dio = Dio(BaseOptions(baseUrl: 'https://my.unpam.ac.id'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            dioCall++;
            if (dioCall == 1) {
              handler.resolve(
                Response<List<int>>(
                  requestOptions: options,
                  statusCode: 403,
                  data: htmlChallenge,
                ),
              );
            } else {
              handler.resolve(
                Response<List<int>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: htmlChallenge,
                ),
              );
            }
          },
        ),
      );

      final session = MyUnpamSession(storage, dio: dio);
      session.bytesFetcher = (path, query, token) async {
        webFetcherCalls++;
        return Response<List<int>>(
          requestOptions: RequestOptions(path: path),
          statusCode: 200,
          data: jpeg,
        );
      };

      // Case 1: Dio returns 403 Cloudflare -> bytesFetcher succeeds
      final bytes1 = await session.getBytes('/api/biodata/mahasiswa/foto');
      expect(bytes1, isNotNull);
      expect(AcademicPortalService.isValidImageBytes(bytes1!), isTrue);
      expect(webFetcherCalls, 1);

      // Case 2: Dio returns 200 with HTML challenge -> bytesFetcher succeeds
      final bytes2 = await session.getBytes('/api/biodata/mahasiswa/foto');
      expect(bytes2, isNotNull);
      expect(AcademicPortalService.isValidImageBytes(bytes2!), isTrue);
      expect(webFetcherCalls, 2);
      expect(session.lastBytesBlockedByCloudflare, isFalse);

      // Case 3: Both Dio and bytesFetcher blocked by Cloudflare 403 -> flag set
      session.bytesFetcher = (path, query, token) async {
        return Response<List<int>>(
          requestOptions: RequestOptions(path: path),
          statusCode: 403,
          data: htmlChallenge,
        );
      };
      final blockedBytes = await session.getBytes('/api/biodata/mahasiswa/foto');
      expect(blockedBytes, isNull);
      expect(session.lastBytesBlockedByCloudflare, isTrue);
    });

    testWidgets('StudentKtmCard renders cleanly without overflow at compact and full widths',
        (tester) async {
      final biodata = StudentBiodata(
        nim: '241011750041',
        namaMahasiswa: 'DIMAS ALFA PRATAMA',
        programStudi: StudentProgramStudi(
          idProdi: '57201',
          namaProdi: 'SISTEM INFORMASI',
          jenjangPendidikan: StudentJenjangPendidikan(
            idJenjangPendidikan: 'C',
            namaJenjangPendidikan: 'Sarjana',
            singkatanJenjangPendidikan: 'S1',
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SizedBox(
                  width: 68,
                  child: StudentKtmCard(biodata: biodata, compact: true),
                ),
                SizedBox(
                  width: 340,
                  child: StudentKtmCard(
                    biodata: biodata,
                    photoBytes: Uint8List(0),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('UNIVERSITAS'), findsNWidgets(2));
      expect(find.text('PAMULANG'), findsNWidgets(2));
      expect(find.text('241011750041'), findsNWidgets(2));
      expect(find.text('DIMAS ALFA PRATAMA'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    test('Validates %PDF- magic bytes and MyUnpamSession.postMultipart submits project payload', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      await storage.resetAll();
      await storage.saveMyUnpamToken('valid-test-token');

      expect(AcademicPortalService.isValidPdfBytes('%PDF-1.7\n'.codeUnits), isTrue);
      expect(AcademicPortalService.isValidPdfBytes('<html>err</html>'.codeUnits), isFalse);

      String? capturedAuth;
      String? capturedPath;
      final dio = Dio(BaseOptions(baseUrl: 'https://my.unpam.ac.id'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            capturedAuth = options.headers['Authorization']?.toString();
            capturedPath = options.path;
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: {'message': 'Pengajuan izin berhasil terkirim'},
              ),
            );
          },
        ),
      );

      final session = MyUnpamSession(storage, dio: dio);
      final service = AcademicPortalService(session, storage);
      final message = await service.submitCourseProject(
        idMataKuliah: '22SIF0193',
        idJenisLampiran: '1',
        catatanLampiran: 'test',
      );

      expect(capturedPath, '/api/penugasan-proyek');
      expect(capturedAuth, 'Bearer valid-test-token');
      expect(message, 'Pengajuan izin berhasil terkirim');
    });
  });

  group('HAR Extra Endpoints Model Tests (9 Endpoints)', () {
    test('Parses StudyProgressStatus, PmbDocumentStatus, TelegramConnectionStatus & AttendanceActiveSemester', () {
      final sp = StudyProgressStatus.fromJson(const {
        'posisi_semester': 4,
        'jenjang_pendidikan': 'S1',
        'maksimal_semester': 14,
      });
      expect(sp.currentSemester, 4);
      expect(sp.maxSemester, 14);
      expect(sp.remainingSemesters, 10);
      expect(sp.degreeLevel, 'S1');
      expect(sp.progressRatio, closeTo(4 / 14, 0.001));

      final pmb = PmbDocumentStatus.fromJson(const {
        'message': 'Berkas sudah sesuai',
      });
      expect(pmb.isComplete, isTrue);

      final tg = TelegramConnectionStatus.fromJson(const {
        'kode': 0,
        'message': 'Koneksi telegram OK',
      });
      expect(tg.isConnected, isTrue);

      final sem = AttendanceActiveSemester.fromJson(const {
        'id_semester_registrasi': '20261',
        'nama_semester_registrasi': 'GANJIL 2026/2027',
      });
      expect(sem.semesterId, '20261');
      expect(sem.semesterName, 'GANJIL 2026/2027');
    });

    test('Parses ThesisExploration models (jenis, dosen pembimbing, penelitian, perubahan)', () {
      final type = ThesisTypeOption.fromJson(const {
        'id_jenis_tugas_akhir': '2',
        'nama': 'SKRIPSI',
        'jenjang_pendidikan': 'Strata Satu (S1)',
      });
      expect(type.name, 'SKRIPSI');
      expect(type.degreeLevel, 'Strata Satu (S1)');

      final advisor = ThesisAdvisorOption.fromJson(const {
        'id_dosen': '00004',
        'nidn': '0420076203',
        'nama_dosen': 'Dr. Drs. H. ENAN TRIVANSYAH SASTRI, M.Si',
      });
      expect(advisor.nidn, '0420076203');
      expect(advisor.name, contains('ENAN'));

      final page = ResearchRecommendationPage.fromJson(const {
        'current_page': 1,
        'last_page': 3,
        'data': [
          {
            'usulan_id': 16113,
            'skema_name': 'Penelitian Dosen Pemula (PDP)',
            'judul': 'Penerapan AI untuk Analisis Pembelajaran',
            'createdAt': '2026-01-19 19:50:31',
            'all_anggota': [
              {
                'usulan_id': '16113',
                'nidn': '0412019001',
                'usertype': 'ketua',
                'id_dosen': '03469',
                'nama_dosen': 'ILHAM ALBAR PANE',
              },
            ],
          },
        ],
      });
      expect(page.hasMore, isTrue);
      expect(page.items.length, 1);
      expect(page.items.first.members.first.isLeader, isTrue);
      expect(page.items.first.members.first.name, 'ILHAM ALBAR PANE');

      final change = AdvisorChangeRecord.fromJson(const {
        'id': '10',
        'pembimbing_lama': 'Dosen A',
        'pembimbing_baru': 'Dosen B',
        'status': 'Disetujui',
        'alasan': 'Penyesuaian topik',
      });
      expect(change.oldAdvisor, 'Dosen A');
      expect(change.newAdvisor, 'Dosen B');
      expect(change.status, 'Disetujui');
    });

    test('Parses AcademicHistoryBundle (/api/biodata/mahasiswa/akademik) and AuthorizedPortalApp (/api/portal/aplikasi)', () {
      final history = AcademicHistoryBundle.fromJson(const {
        'ipk': {
          'semester': [
            {
              'id_semester_registrasi': '20242',
              'semester': '1',
              'sks_k_ambil': '20',
              'sks_k_lulus': '20',
              'ipk': '3.55',
              'status_mahasiswa': {'nama_status_mahasiswa': 'AKTIF'},
              'semester_detail': {'nama_semester_registrasi': 'GENAP 2024/2025'},
            },
          ],
          'ajuan_cuti': [],
        },
        'ips': {
          'semester': [
            {'id_semester_registrasi': '20242', 'semester': '1', 'ips': '3.55'},
          ],
        },
      });
      expect(history.hasAny, isTrue);
      expect(history.semesters.length, 1);
      expect(history.semesters.first.ipk, '3.55');
      expect(history.semesters.first.ips, '3.55');
      expect(history.leaveRequestCount, 0);

      final app = AuthorizedPortalApp.fromJson(const {
        'id_aplikasi': 'e4ddae69-3ef9-4ad0-ab9d-1a4c19e0271a',
        'nama_aplikasi': 'LB',
        'app_code': 'LB',
      });
      expect(app.name, 'LB');
      expect(app.appCode, 'LB');
    });
  });
}
