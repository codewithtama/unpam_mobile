import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../theme/app_theme.dart';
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
      subtitle: 'Jadwal perkuliahan resmi semester berjalan',
      isLoading: resource.isLoading,
      onRefresh: () => provider.fetchSchedule(forceRefresh: true),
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
    if (_selectedPeriod != 'all') {
      list = list.where((item) => item.idPeriode == _selectedPeriod).toList();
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
    final isDark = context.isDarkMode;
    final semName = data.semester?.namaSemesterRegistrasi ?? 'Semester Berjalan';
    final mhs = data.mahasiswa;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF1A2D6B), Color(0xFF2845C7)]
              : const [Color(0xFF355CEB), Color(0xFF2845C7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryBlue.withValues(alpha: isDark ? 0.28 : 0.22),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.calendar_month_rounded,
              size: 26,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  semName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Kelas: ${mhs?.idKelas ?? '-'} • Shift: ${mhs?.shift?.namaShift ?? 'Reguler'}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.86),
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
    return LiquidGlassSurface(
      borderRadius: 14,
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          _buildPeriodButton('all', 'Semua Periode', colors),
          _buildPeriodButton('1', 'Periode 1', colors),
          _buildPeriodButton('2', 'Periode 2', colors),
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
            color: isSelected ? colors.accent : Colors.transparent,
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
            child: ChoiceChip(
              label: Text(day),
              selected: isSelected,
              onSelected: (selected) {
                if (selected) setState(() => _selectedDay = day);
              },
              selectedColor: colors.accent,
              backgroundColor: colors.surface,
              side: BorderSide(
                color: isSelected ? colors.accent : colors.border,
              ),
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isSelected ? Colors.white : colors.textPrimary,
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: tone.accent.withValues(alpha: 0.08),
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
                          '${item.dayName}, ${item.timeRange}',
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
                    color: modeColor.withValues(alpha: 0.14),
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
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.accentMuted,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Periode ${item.idPeriode}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: colors.accent,
                        ),
                      ),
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
    );
  }

  Widget _buildEmptySchedule(AppColorTokens colors) {
    return LiquidGlassSurface(
      borderRadius: 18,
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
            'Pilih hari atau periode lain untuk melihat jadwal',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: colors.textMuted),
          ),
        ],
      ),
    );
  }
}
