import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';
import '../../../mentari/domain/models/mentari_course_model.dart';
import '../../../mentari/presentation/providers/mentari_provider.dart';
import '../../../mentari/presentation/screens/mentari_course_detail_screen.dart';
import '../../data/portal_ai_text.dart';
import '../../domain/models/lecture_schedule_model.dart';
import '../providers/academic_portal_provider.dart';
import '../widgets/portal_ai_assist.dart';
import '../widgets/portal_state_views.dart';

class LectureScheduleScreen extends StatefulWidget {
  const LectureScheduleScreen({super.key});

  @override
  State<LectureScheduleScreen> createState() => _LectureScheduleScreenState();
}

class _LectureScheduleScreenState extends State<LectureScheduleScreen> {
  String _selectedDay = 'Semua';
  String _selectedPeriod = 'all';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<AcademicPortalProvider>();
      if (!provider.schedule.hasData) {
        provider.fetchSchedule();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AcademicPortalProvider>();
    final resource = provider.schedule;

    return PortalPageScaffold(
      title: 'Jadwal Kuliah',
      subtitle: 'Jadwal kuliah semester berjalan',
      isLoading: resource.isLoading,
      onRefresh: () => provider.fetchSchedule(forceRefresh: true),
      showReconnectAction: false,
      extraActions: [
        IconButton(
          tooltip: 'Unduh PDF Jadwal Kuliah',
          onPressed: () {
            final activeSem =
                provider.schedule.data?.semester?.idSemesterRegistrasi ??
                    provider.attendanceActiveSemester.data?.semesterId;
            downloadAndOpenPortalPdf(
              context,
              download: () => provider.downloadSchedulePdf(
                semesterId: activeSem,
              ),
              label: 'Jadwal Kuliah',
            );
          },
          icon: const Icon(Icons.picture_as_pdf_rounded),
        ),
      ],
      body: _buildBody(context, provider, resource),
      aiContext: PortalAiContext(
        pageTitle: 'Jadwal Kuliah',
        label: 'Jadwal',
        buildPageText: () => PortalAiText.schedule(provider.schedule.data),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AcademicPortalProvider provider,
    PortalResource<LectureScheduleResponse> resource,
  ) {
    final colors = context.appColors;
    final data = resource.data;
    Future<void> retry() => provider.fetchSchedule(forceRefresh: true);

    if (data == null) {
      if (resource.isLoading) {
        return const PortalLoadingView(message: 'Memuat jadwal kuliah...');
      }
      return PortalErrorView(
        icon: Icons.event_busy_rounded,
        title: 'Gagal Memuat Jadwal',
        message: resource.error,
        onRetry: retry,
      );
    }

    List<LectureScheduleItem> list = data.jadwal;
    if (_selectedPeriod == 'daring') {
      list = list.where((item) => item.isOnline).toList();
    } else if (_selectedPeriod == 'luring') {
      list = list.where((item) => !item.isOnline).toList();
    }
    if (_selectedDay != 'Semua') {
      list = list.where((item) => item.dayName == _selectedDay).toList();
    }

    const daysList = ['Semua', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        if (resource.error != null)
          PortalSyncBanner(message: resource.error!, onRetry: retry),
        _buildSemesterHeader(context, data),
        const SizedBox(height: 14),
        _buildPeriodSegment(colors),
        const SizedBox(height: 12),
        _buildDayFilterChips(daysList, colors),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Daftar Jadwal (${list.length} Mata Kuliah)',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (list.isEmpty)
          _buildEmptySchedule(colors)
        else
          ...list.map((item) => _buildScheduleCard(item, colors)),
      ],
    );
  }

  Widget _buildSemesterHeader(
    BuildContext context,
    LectureScheduleResponse data,
  ) {
    final colors = context.appColors;
    final semName = data.semester?.namaSemesterRegistrasi ?? 'Semester Berjalan';
    final mhs = data.mahasiswa;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: colors.accentMuted,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.calendar_month_rounded,
              size: 26,
              color: colors.accent,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  semName,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Kelas: ${mhs?.idKelas ?? '-'} • Shift: ${mhs?.shift?.namaShift ?? 'Reguler'}',
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodSegment(AppColorTokens colors) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          _buildPeriodButton('all', 'Semua', colors),
          _buildPeriodButton('daring', 'Daring', colors),
          _buildPeriodButton('luring', 'Luring', colors),
        ],
      ),
    );
  }

  Widget _buildPeriodButton(
    String periodKey,
    String label,
    AppColorTokens colors,
  ) {
    final isSelected = _selectedPeriod == periodKey;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedPeriod = periodKey),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: isSelected ? colors.accent : colors.surfaceAlt,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected ? Colors.white : colors.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDayFilterChips(List<String> days, AppColorTokens colors) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: days.map((day) {
          final isSelected = _selectedDay == day;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () => setState(() => _selectedDay = day),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? colors.accent : colors.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  day,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isSelected ? Colors.white : colors.textPrimary,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildScheduleCard(LectureScheduleItem item, AppColorTokens colors) {
    final tone = PastelCardTone.of(context, item.hashCode.abs());
    final isOnline = item.isOnline;
    final modeColor = isOnline ? tone.accent : AppTheme.successGreen;
    final modeLabel = isOnline ? 'Online (Daring)' : 'Tatap Muka (Luring)';
    final modeIcon =
        isOnline ? Icons.laptop_chromebook_rounded : Icons.person_pin_circle_rounded;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Material(
        color: tone.background,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openCourseMeetings(item),
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Color.lerp(tone.background, tone.accent, 0.08)!,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.event_note_rounded,
                        size: 16,
                        color: tone.accent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          isOnline
                              ? 'Online (Daring)'
                              : '${item.dayName}, ${item.timeRange}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Color.lerp(tone.background, modeColor, 0.14)!,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(modeIcon, size: 12, color: modeColor),
                      const SizedBox(width: 4),
                      Text(
                        modeLabel,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: modeColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.namaMataKuliah,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      item.idMataKuliah,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontFamily: 'monospace',
                        color: colors.textMuted,
                      ),
                    ),
                    Text(
                      'Kelas ${item.idKelas}',
                      style: TextStyle(fontSize: 11.5, color: colors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(height: 1, color: colors.border),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 15,
                      color: colors.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        item.lecturerDisplayName,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: tone.accent,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 15,
                      color: colors.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        item.locationRoom,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textMuted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
        ),
      ),
    );
  }

  Widget _buildEmptySchedule(AppColorTokens colors) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.accentMuted,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.event_available_rounded,
              size: 36,
              color: colors.accent,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Tidak ada perkuliahan untuk filter ini',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Pilih hari atau mode lain untuk melihat jadwal',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: colors.textMuted),
          ),
        ],
      ),
    );
  }

  Future<void> _openCourseMeetings(LectureScheduleItem item) async {
    final mentari = context.read<MentariProvider>();
    if (mentari.courses.isEmpty && !mentari.isLoading) {
      await mentari.fetchCourses();
      if (!mounted) return;
    }

    final matched = _findMatchingCourse(mentari.courses, item);
    if (matched == null) {
      ThePamsToast.info(
        context,
        'Mata kuliah "${item.namaMataKuliah}" belum tersedia di Mentari LMS.',
      );
      return;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MentariCourseDetailScreen(course: matched),
      ),
    );
  }

  MentariCourseModel? _findMatchingCourse(
    List<MentariCourseModel> courses,
    LectureScheduleItem item,
  ) {
    if (courses.isEmpty) return null;
    final targetCode = item.idMataKuliah.trim().toLowerCase();
    final targetName = _normalizeTitle(item.namaMataKuliah);

    for (final course in courses) {
      final code = (course.courseCode ?? '').trim().toLowerCase();
      if (targetCode.isNotEmpty && code == targetCode) {
        return course;
      }
    }

    for (final course in courses) {
      final courseName = _normalizeTitle(course.fullName);
      if (courseName == targetName ||
          (targetName.isNotEmpty &&
              (courseName.contains(targetName) ||
                  targetName.contains(courseName)))) {
        return course;
      }
    }
    return null;
  }

  String _normalizeTitle(String raw) {
    return raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  }
}
