import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/academic/data/my_unpam_session.dart';
import 'package:unpam_mobile/features/academic/presentation/widgets/gpa_chart_card.dart';
import 'package:unpam_mobile/features/academic/presentation/widgets/student_id_card_sheet.dart';
import 'package:unpam_mobile/theme/app_theme.dart';
import 'package:unpam_mobile/features/academic/data/academic_portal_service.dart';
import 'package:unpam_mobile/features/academic/domain/models/academic_extra_models.dart';
import 'package:unpam_mobile/features/academic/domain/models/academic_grades_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/attendance_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/lecture_schedule_model.dart';
import 'package:unpam_mobile/features/academic/domain/models/student_biodata_model.dart';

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

  group('Satu UNPAM Apps Model Tests', () {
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

    test('GpaChartCard.buildPoints falls back to AcademicHistoryBundle and biodata IPK', () {
      const history = AcademicHistoryBundle(
        semesters: [
          AcademicSemesterRecord(
            semesterNumber: '2',
            semesterId: '20251',
            semesterName: 'GANJIL 2025/2026',
            statusName: 'AKTIF',
            ipk: '3,65',
            ips: '3,75',
          ),
          AcademicSemesterRecord(
            semesterNumber: '1',
            semesterId: '20242',
            semesterName: 'GENAP 2024/2025',
            statusName: 'AKTIF',
            ipk: '3.55',
            ips: '3.55',
          ),
        ],
      );

      final pointsFromHistory = GpaChartCard.buildPoints(
        null,
        academicHistory: history,
      );
      expect(pointsFromHistory.length, 2);
      expect(pointsFromHistory.first.semester, 1);
      expect(pointsFromHistory.first.ipk, closeTo(3.55, 0.001));
      expect(pointsFromHistory.last.semester, 2);
      expect(pointsFromHistory.last.ips, closeTo(3.75, 0.001));

      final pointsFromFallback = GpaChartCard.buildPoints(
        null,
        fallbackIpk: 3.42,
      );
      expect(pointsFromFallback.length, 1);
      expect(pointsFromFallback.first.ipk, closeTo(3.42, 0.001));
    });

    testWidgets('GpaChartCard renders chart from AcademicHistoryBundle when grades is null', (tester) async {
      const history = AcademicHistoryBundle(
        semesters: [
          AcademicSemesterRecord(
            semesterNumber: '1',
            semesterId: '20242',
            semesterName: 'GENAP 2024/2025',
            statusName: 'AKTIF',
            ipk: '3.55',
            ips: '3.55',
          ),
          AcademicSemesterRecord(
            semesterNumber: '2',
            semesterId: '20251',
            semesterName: 'GANJIL 2025/2026',
            statusName: 'AKTIF',
            ipk: '3.65',
            ips: '3.75',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GpaChartCard(
              grades: null,
              academicHistory: history,
              isLoading: false,
              errorMessage: 'Network error on /api/rangkuman-nilai',
              onRefresh: () {},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('IPK 3.65'), findsOneWidget);
      expect(find.text('IPS 3.75'), findsOneWidget);
      expect(find.textContaining('Gagal memuat data nilai'), findsNothing);
    });
  });
}
