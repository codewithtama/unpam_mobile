import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../academic/data/academic_portal_service.dart';
import '../../../mentari/domain/models/mentari_course_model.dart';
import '../../domain/models/schedule_model.dart';
import '../../data/schedule_service.dart';
import '../../data/deadline_reminder_service.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';
enum ScheduleLoadState { idle, loading, loaded, error }

/// Provider state management untuk fitur Jadwal & Deadline Tracker.
class ScheduleProvider extends ChangeNotifier {
  final ScheduleService _service;
  final SharedPreferences _prefs;
  final AcademicPortalService? _academicPortalService;

  List<CourseSchedule> _schedules = [];
  List<CourseDeadline> _deadlines = [];
  Timer? _scheduleAlarmDebounceTimer;

  @override
  void dispose() {
    _scheduleAlarmDebounceTimer?.cancel();
    super.dispose();
  }

  bool _areDeadlinesEqual(List<CourseDeadline> a, List<CourseDeadline> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].dueDate != b[i].dueDate ||
          a[i].namaTugas != b[i].namaTugas ||
          a[i].namaMataKuliah != b[i].namaMataKuliah) {
        return false;
      }
    }
    return true;
  }

  ScheduleLoadState _scheduleState = ScheduleLoadState.idle;
  ScheduleLoadState _deadlineState = ScheduleLoadState.idle;
  String _scheduleError = '';
  String _deadlineError = '';

  ScheduleProvider(
    this._service,
    this._prefs, {
    AcademicPortalService? academicPortalService,
  }) : _academicPortalService = academicPortalService {
    _loadFromCache();
  }

  // ─── Getters ──────────────────────────────────────────────────

  List<CourseSchedule> get schedules => _schedules;
  List<CourseDeadline> get deadlines => _deadlines;
  ScheduleLoadState get scheduleState => _scheduleState;
  ScheduleLoadState get deadlineState => _deadlineState;
  String get scheduleError => _scheduleError;
  String get deadlineError => _deadlineError;

  bool get hasSchedules => _schedules.isNotEmpty;
  bool get hasDeadlines => _deadlines.isNotEmpty;

  bool get isScheduleLoading => _scheduleState == ScheduleLoadState.loading;
  bool get isDeadlineLoading => _deadlineState == ScheduleLoadState.loading;

  List<CourseSchedule> get todaySchedule => _service.getTodaySchedule();

  Map<int, List<CourseSchedule>> get weeklySchedule =>
      _service.getWeeklySchedule();

  List<CourseDeadline> get upcomingDeadlines =>
      _deadlines.where((d) => !d.isOverdue).toList();

  List<CourseDeadline> get overdueDeadlines =>
      _deadlines.where((d) => d.isOverdue).toList();

  DateTime? get lastScheduleSync => _service.lastScheduleSync;
  DateTime? get lastDeadlineSync => _service.lastDeadlineSync;

  // ─── Load dari cache (dijalankan saat init) ───────────────────

  void _loadFromCache() {
    _schedules = _service.loadSchedule();
    if (_schedules.isEmpty && _academicPortalService != null) {
      final cached = _academicPortalService!.getCachedSchedule();
      if (cached != null && cached.jadwal.isNotEmpty) {
        _schedules = cached.jadwal
            .map((e) => CourseSchedule.fromJson(e.toJson()))
            .toList();
        _service.saveSchedule(_schedules);
      }
    }

    _deadlines = _service.loadDeadlines();
    if (_schedules.isNotEmpty) {
      _scheduleState = ScheduleLoadState.loaded;
      DeadlineReminderService().scheduleClassRemindersForToday(todaySchedule, _prefs);
    }
    if (_deadlines.isNotEmpty) {
      _deadlineState = ScheduleLoadState.loaded;
      DeadlineReminderService().scheduleRemindersForDeadlines(_deadlines, _prefs);
    }
  }

  // ─── Sinkronisasi Native Portal & LMS ─────────────────────────

  /// Sinkronkan jadwal kuliah langsung secara native dari REST API My UNPAM
  /// (`/api/jadwal-kuliah` dengan fallback otomatis ke `/api/presensi/mahasiswa/jadwal-kuliah` seperti `presensi.js`).
  Future<void> syncScheduleWithPortal({bool forceRefresh = false}) async {
    if (_academicPortalService == null) return;
    if (_scheduleState == ScheduleLoadState.loading) return;

    _scheduleState = ScheduleLoadState.loading;
    _scheduleError = '';
    notifyListeners();

    try {
      List<CourseSchedule> mapped = [];
      try {
        final response = await _academicPortalService!.fetchLectureSchedule(
          forceRefresh: forceRefresh,
        );
        mapped = response.jadwal
            .map((item) => CourseSchedule.fromJson(item.toJson()))
            .toList();
      } catch (err) {
        AppLogger.warn('ScheduleProvider', err);
      }

      // Fallback ke endpoint presensi.js (/api/presensi/mahasiswa/jadwal-kuliah) jika /api/jadwal-kuliah kosong
      if (mapped.isEmpty) {
        try {
          final attCourses = await _academicPortalService!
              .fetchAttendanceCourses(forceRefresh: forceRefresh);
          var slotIdx = 0;
          const defaultStarts = [
            '07:40',
            '09:20',
            '11:00',
            '13:00',
            '14:40',
            '16:20'
          ];
          const defaultEnds = [
            '09:20',
            '11:00',
            '12:40',
            '14:40',
            '16:20',
            '18:00'
          ];
          for (final ac in attCourses) {
            final start = defaultStarts[slotIdx % defaultStarts.length];
            final end = defaultEnds[slotIdx % defaultEnds.length];
            slotIdx++;
            mapped.add(
              CourseSchedule.fromJson({
                'id_mata_kuliah': ac.idMataKuliah,
                'nama_mata_kuliah': ac.namaMataKuliah,
                'nama_hari': 'Sabtu',
                'jamMulai': start,
                'jamSelesai': end,
                'ruang': 'Kampus UNPAM',
                'nama_dosen': 'Dosen Pengampu',
                'id_kelas': ac.idKelas,
                'id_jenis_perkuliahan': 'TM',
                'keterangan_jenis_perkuliahan': 'Tatap Muka',
              }),
            );
          }
        } catch (err) {
          AppLogger.warn('ScheduleProvider', err);
        }
      }

      if (mapped.isNotEmpty) {
        _schedules = mapped;
        _scheduleState = ScheduleLoadState.loaded;
        _scheduleError = '';
        await _service.saveSchedule(mapped);
        DeadlineReminderService().scheduleClassRemindersForToday(todaySchedule, _prefs);
      } else {
        _scheduleState = ScheduleLoadState.loaded;
      }
    } catch (e) {
      debugPrint('[ScheduleProvider] syncScheduleWithPortal error: $e');
      _scheduleError = e.toString().replaceFirst('Exception: ', '');
      _scheduleState = _schedules.isNotEmpty
          ? ScheduleLoadState.loaded
          : ScheduleLoadState.error;
    } finally {
      notifyListeners();
    }
  }

  /// Memicu sinkronisasi deadline Mentari LMS secara native.
  Future<void> syncDeadlinesWithMentari() async {
    if (_deadlineState == ScheduleLoadState.loading) return;
    _deadlineState = ScheduleLoadState.loading;
    _deadlineError = '';
    notifyListeners();

    try {
      if (ScheduleService.globalDeadlineSyncer != null) {
        await ScheduleService.globalDeadlineSyncer!();
      }
      // Beri toleransi waktu eksekusi AJAX respons asynchronous sebelum menyelesaikan indikator
      await Future.delayed(const Duration(milliseconds: 1400));
      _deadlineState = ScheduleLoadState.loaded;
    } catch (e) {
      debugPrint('[ScheduleProvider] syncDeadlinesWithMentari error: $e');
      _deadlineError = e.toString().replaceFirst('Exception: ', '');
      _deadlineState =
          _deadlines.isNotEmpty ? ScheduleLoadState.loaded : ScheduleLoadState.error;
    } finally {
      notifyListeners();
    }
  }

  // ─── Dipanggil dari PortalWebViewScreen saat JS scraper mengirim data ──

  /// Terima dan simpan jadwal yang di-scrape dari MyUnpam WebView.
  Future<void> onScheduleExtracted(List<CourseSchedule> extracted) async {
    if (extracted.isEmpty) return;
    _schedules = extracted;
    _scheduleState = ScheduleLoadState.loaded;
    _scheduleError = '';
    await _service.saveSchedule(extracted);
    notifyListeners();
  }

  /// Sinkronkan atau perkaya Jadwal Kuliah dari daftar mata kuliah Mentari LMS:
  /// - Jika jadwal My UNPAM masih kosong, bangun jadwal dari metadata Mentari (`namaHari`, `namaDosen`, `idKelas`, `kodeMataKuliah`).
  /// - Jika jadwal My UNPAM sudah ada tetapi nama dosen kosong, lengkapi dengan `namaDosen` dari Mentari.
  Future<void> syncFromMentariCourses(List<MentariCourseModel> courses) async {
    if (courses.isEmpty) return;

    if (_schedules.isEmpty) {
      final fallback = <CourseSchedule>[];
      var slotIdx = 0;
      const defaultStarts = ['07:40', '09:20', '11:00', '13:00', '14:40', '16:20'];
      const defaultEnds = ['09:20', '11:00', '12:40', '14:40', '16:20', '18:00'];

      for (final c in courses) {
        if (c.isPkkmbCourse) continue;
        final title = c.cleanTitle.trim();
        if (title.isEmpty) continue;
        final day = c.detectedDayName;
        final start = defaultStarts[slotIdx % defaultStarts.length];
        final end = defaultEnds[slotIdx % defaultEnds.length];
        slotIdx++;

        fallback.add(
          CourseSchedule.fromJson({
            'id_mata_kuliah': c.kodeMataKuliah ?? c.cleanCode,
            'nama_mata_kuliah': title,
            'nama_hari': day,
            'jamMulai': start,
            'jamSelesai': end,
            'ruang': 'E-Learning / Mentari',
            'nama_dosen': c.namaDosen ?? 'Dosen Pengampu',
            'id_kelas': c.idKelas ?? c.cleanCode,
            'id_jenis_perkuliahan': 'OL',
            'keterangan_jenis_perkuliahan': 'Online',
          }),
        );
      }

      if (fallback.isNotEmpty) {
        _schedules = fallback;
        _scheduleState = ScheduleLoadState.loaded;
        _scheduleError = '';
        await _service.saveSchedule(fallback);
        notifyListeners();
      }
      return;
    }

    // Jika jadwal My UNPAM sudah ada, perkaya nama dosen jika masih kosong
    var changed = false;
    final enriched = _schedules.map((s) {
      if (s.dosen.trim().isNotEmpty && s.dosen != '-') return s;
      MentariCourseModel? match;
      for (final c in courses) {
        if ((c.kodeMataKuliah != null &&
                c.kodeMataKuliah!.toLowerCase() == s.kode.toLowerCase()) ||
            c.cleanTitle.toLowerCase() == s.namaMataKuliah.toLowerCase()) {
          match = c;
          break;
        }
      }
      if (match?.namaDosen != null && match!.namaDosen!.trim().isNotEmpty) {
        changed = true;
        return CourseSchedule(
          kode: s.kode,
          namaMataKuliah: s.namaMataKuliah,
          hari: s.hari,
          jamMulai: s.jamMulai,
          jamSelesai: s.jamSelesai,
          ruang: s.ruang,
          dosen: match.namaDosen!.trim(),
          kelas: s.kelas.isNotEmpty ? s.kelas : (match.idKelas ?? ''),
          hariIndex: s.hariIndex,
          jenisPerkuliahan: s.jenisPerkuliahan,
          idJenisPerkuliahan: s.idJenisPerkuliahan,
        );
      }
      return s;
    }).toList();

    if (changed) {
      _schedules = enriched;
      await _service.saveSchedule(enriched);
      notifyListeners();
    }
  }

  /// Ganti seluruh tanggungan Mentari (`mentari_*`) dengan daftar tanggungan aktif terbaru.
  /// Jika [activeDeadlines] kosong, seluruh cache tanggungan Mentari lama dibersihkan agar tidak menumpuk.
  Future<void> replaceMentariDeadlines(List<CourseDeadline> activeDeadlines) async {
    final preservedNonMentari = _deadlines
        .where((d) => !d.id.startsWith('mentari_'))
        .toList();

    final freshMentari = activeDeadlines.map((d) {
      final courseName = _resolveCourseName(d.namaMataKuliah, d.url);
      return CourseDeadline(
        id: d.id,
        namaTugas: d.namaTugas,
        namaMataKuliah: courseName,
        dueDate: d.dueDate,
        tipe: d.tipe,
        url: d.url,
      );
    }).toList();

    final replaced = [...preservedNonMentari, ...freshMentari]
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    if (_areDeadlinesEqual(_deadlines, replaced)) {
      return;
    }

    _deadlines = replaced;
    _deadlineState = ScheduleLoadState.loaded;
    _deadlineError = '';
    await _service.saveDeadlines(replaced);
    notifyListeners();

    _scheduleAlarmDebounceTimer?.cancel();
    _scheduleAlarmDebounceTimer = Timer(const Duration(seconds: 2), () {
      DeadlineReminderService().scheduleRemindersForDeadlines(replaced, _prefs);
    });
  }

  /// Terima dan simpan deadline yang di-scrape dari Mentari WebView (dengan merge akumulatif).
  Future<void> onDeadlinesExtracted(List<CourseDeadline> extracted) async {
    if (extracted.isEmpty) return;

    final map = <String, CourseDeadline>{};
    for (final d in _deadlines) {
      final key = d.id.isNotEmpty ? d.id : '${d.namaMataKuliah}_${d.namaTugas}';
      map[key] = d;
    }
    for (final d in extracted) {
      final courseName = _resolveCourseName(d.namaMataKuliah, d.url);
      final item = CourseDeadline(
        id: d.id,
        namaTugas: d.namaTugas,
        namaMataKuliah: courseName,
        dueDate: d.dueDate,
        tipe: d.tipe,
        url: d.url,
      );
      final key = item.id.isNotEmpty ? item.id : '${item.namaMataKuliah}_${item.namaTugas}';
      map[key] = item;
    }

    final merged = map.values.toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    // Cek apakah data benar-benar berubah sebelum menulis ke disk dan menyentuh platform channel
    if (_areDeadlinesEqual(_deadlines, merged)) {
      return;
    }

    _deadlines = merged;
    _deadlineState = ScheduleLoadState.loaded;
    _deadlineError = '';
    await _service.saveDeadlines(merged);
    notifyListeners();

    // Debounce penjadwalan alarm native AlarmManager agar tidak membanjiri IPC platform channel
    _scheduleAlarmDebounceTimer?.cancel();
    _scheduleAlarmDebounceTimer = Timer(const Duration(milliseconds: 2000), () async {
      await DeadlineReminderService()
          .scheduleRemindersForDeadlines(_deadlines, _prefs);
    });
  }

  String _resolveCourseName(String rawCourse, String url) {
    var clean = rawCourse.trim();
    // Bersihkan format Mentari LMS: "[3] JARINGAN KOMPUTER # 04SIFE001 (Sabtu) [E-1]" -> "JARINGAN KOMPUTER"
    final bracketMatch =
        RegExp(r'^\[\d+\]\s*(.*?)(?:\s*#.*)?$').firstMatch(clean);
    if (bracketMatch != null) {
      final extracted = bracketMatch.group(1)?.trim();
      if (extracted != null && extracted.isNotEmpty) {
        clean = extracted;
      }
    }

    if (clean.isNotEmpty &&
        clean != 'Mata Kuliah' &&
        clean != 'Mata Kuliah Mentari' &&
        !clean.startsWith('http')) {
      return clean;
    }
    for (final s in _schedules) {
      if (s.kode.isNotEmpty && url.contains(s.kode)) return s.namaMataKuliah;
      if (s.kelas.isNotEmpty && url.contains(s.kelas)) return s.namaMataKuliah;
      if (s.ruang.isNotEmpty && url.contains(s.ruang)) return s.namaMataKuliah;
    }
    return clean.isNotEmpty ? clean : 'Mata Kuliah';
  }

  /// Tandai bahwa scraping sedang berjalan.
  void setScheduleLoading() {
    _scheduleState = ScheduleLoadState.loading;
    notifyListeners();
  }

  void setDeadlineLoading() {
    _deadlineState = ScheduleLoadState.loading;
    notifyListeners();
  }

  /// Tandai error scraping jadwal.
  void setScheduleError(String msg) {
    _scheduleState = ScheduleLoadState.error;
    _scheduleError = msg;
    notifyListeners();
  }

  void setDeadlineError(String msg) {
    _deadlineState = ScheduleLoadState.error;
    _deadlineError = msg;
    notifyListeners();
  }
}
