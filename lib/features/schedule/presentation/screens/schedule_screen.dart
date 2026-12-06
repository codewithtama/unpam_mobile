import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../theme/app_theme.dart';
import '../../../academic/data/my_unpam_session.dart';
import '../../../academic/presentation/providers/academic_portal_provider.dart';
import '../../../academic/presentation/widgets/portal_state_views.dart';
import '../../../mentari/presentation/providers/mentari_provider.dart';
import '../../domain/models/schedule_model.dart';
import '../providers/schedule_provider.dart';

/// Layar Jadwal Kuliah dengan header melengkung Royal Cobalt terpadu,
/// filter Semester & Kelas ber-indikator ceklis, dan tata letak responsif.
class ScheduleScreen extends StatefulWidget {
  final VoidCallback? onOpenMyUnpamJadwal;
  final VoidCallback? onOpenMentariDeadline;
  final void Function(String url)? onOpenDeadlineUrl;
  final Future<void> Function()? onSyncSchedule;
  final Future<void> Function()? onSyncDeadline;
  final int initialTabIndex;

  const ScheduleScreen({
    super.key,
    this.initialTabIndex = 0,
    this.onOpenMyUnpamJadwal,
    this.onOpenMentariDeadline,
    this.onOpenDeadlineUrl,
    this.onSyncSchedule,
    this.onSyncDeadline,
  });

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  String? _selectedSemester;
  String _selectedKelas = 'Semua Kelas';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<ScheduleProvider>();
      if (!provider.hasSchedules) {
        provider.syncScheduleWithPortal();
      }
      final portal = Provider.of<AcademicPortalProvider?>(context, listen: false);
      if (portal != null && !portal.biodata.hasData && !portal.biodata.isLoading) {
        portal.fetchBiodata();
      }
    });
  }

  Future<void> _syncSchedule() async {
    final session = context.read<MyUnpamSession>();
    if (!session.hasToken || session.needsLogin) {
      await reconnectPortal(context, () async {
        if (!mounted) return;
        await context.read<ScheduleProvider>().syncScheduleWithPortal(
              forceRefresh: true,
            );
        if (!mounted) return;
        await context.read<AcademicPortalProvider>().fetchBiodata(
              forceRefresh: true,
            );
      });
      return;
    }
    if (widget.onSyncSchedule != null) {
      await widget.onSyncSchedule!.call();
    } else if (mounted) {
      await context.read<ScheduleProvider>().syncScheduleWithPortal(
            forceRefresh: true,
          );
    }
  }

  String _formatTimeRange(CourseSchedule item) {
    final start = item.jamMulai.replaceAll(':', '.').trim();
    final end = item.jamSelesai.replaceAll(':', '.').trim();
    if (start.isNotEmpty && end.isNotEmpty) return '$start - $end';
    if (start.isNotEmpty) return start;
    return '-';
  }

  String _formatRoom(CourseSchedule item) {
    final raw = item.ruang.trim();
    if (raw.isEmpty) return item.isOnline ? 'E-Learning / Online' : 'Ruang -';
    if (raw.toLowerCase().startsWith('ruang')) return raw;
    return 'Ruang $raw';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final width = MediaQuery.sizeOf(context).width;
    final hPad = AppBreakpoints.horizontalPaddingFor(width);
    final scheduleProv = context.watch<ScheduleProvider>();
    final portalProv = Provider.of<AcademicPortalProvider?>(context);
    final mentariProv = Provider.of<MentariProvider?>(context);

    if (!scheduleProv.hasSchedules &&
        !scheduleProv.isScheduleLoading &&
        mentariProv != null &&
        mentariProv.hasCourses) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          scheduleProv.syncFromMentariCourses(mentariProv.courses);
        }
      });
    }

    final enrichedBiodata = mentariProv != null
        ? mentariProv.enrichBiodataFromCourses(portalProv?.biodata.data)
        : portalProv?.biodata.data;
    final activeSemester =
        enrichedBiodata?.semester?.trim().isNotEmpty == true
            ? enrichedBiodata!.semester!.trim()
            : '4';
    final currentSemester = _selectedSemester ?? activeSemester;

    final allSchedules = scheduleProv.schedules;
    final kelasSet = <String>{};
    for (final s in allSchedules) {
      if (s.kelas.trim().isNotEmpty) {
        kelasSet.add(s.kelas.trim());
      }
    }
    final kelasOptions = ['Semua Kelas', ...kelasSet.toList()..sort()];
    if (!kelasOptions.contains(_selectedKelas)) {
      _selectedKelas = 'Semua Kelas';
    }

    final filtered = _selectedKelas == 'Semua Kelas'
        ? allSchedules
        : allSchedules.where((s) => s.kelas.trim() == _selectedKelas).toList();

    final grouped = <String, List<CourseSchedule>>{};
    final sortedSchedules = List<CourseSchedule>.from(filtered)
      ..sort((a, b) {
        final dayCmp = a.hariIndex.compareTo(b.hariIndex);
        if (dayCmp != 0) return dayCmp;
        return a.jamMulai.compareTo(b.jamMulai);
      });
    for (final s in sortedSchedules) {
      final dayName = s.hari.trim().isNotEmpty ? s.hari.trim() : 'Lainnya';
      grouped.putIfAbsent(dayName, () => []).add(s);
    }

    return Column(
      children: [
        CampusCurvedHeader(
          title: 'Jadwal Kuliah',
          subtitle: 'Semester $currentSemester • ${filtered.length} mata kuliah',
        ),
        AdaptiveContentFrame(
          padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 8),
          child: Row(
            children: [
              Expanded(
                child: _FilterDropdownPill<String>(
                  icon: Icons.school_outlined,
                  value: currentSemester,
                  items: List.generate(8, (i) => '${i + 1}'),
                  labelBuilder: (val) => 'Semester $val',
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedSemester = val);
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _FilterDropdownPill<String>(
                  icon: Icons.groups_outlined,
                  value: _selectedKelas,
                  items: kelasOptions,
                  labelBuilder: (val) => val,
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedKelas = val);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: AdaptiveContentFrame(
            child: ThePamsRefreshIndicator(
              color: colors.accent,
              onRefresh: _syncSchedule,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: scheduleProv.isScheduleLoading &&
                        !scheduleProv.hasSchedules &&
                        scheduleProv.deadlines.isEmpty
                    ? ScheduleLoadingSkeleton(
                        key: const ValueKey('schedule-skeleton'),
                        horizontalPadding: hPad,
                      )
                    : (grouped.isEmpty && scheduleProv.deadlines.isEmpty)
                        ? ListView(
                            key: const ValueKey('schedule-empty'),
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(28),
                          children: [
                            const SizedBox(height: 36),
                            const Center(
                              child: ThePamsLottie(
                                assetPath: ThePamsLottieAssets.empty,
                                size: 168,
                                repeat: true,
                                fallbackIcon: Icons.event_available_outlined,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Belum ada jadwal kuliah tersedia',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Tarik ke bawah atau tekan tombol sinkronisasi untuk memuat jadwal dari My UNPAM.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                ElevatedButton.icon(
                                  onPressed: () =>
                                      reconnectPortal(context, () async {
                                    if (!mounted) return;
                                    await context
                                        .read<ScheduleProvider>()
                                        .syncScheduleWithPortal(
                                          forceRefresh: true,
                                        );
                                  }),
                                  icon: const Icon(Icons.login_rounded, size: 18),
                                  label: const Text('Login Satu UNPAM'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _syncSchedule,
                                  icon: const Icon(Icons.sync_rounded, size: 18),
                                  label: const Text('Sinkronkan Jadwal'),
                                ),
                              ],
                            ),
                          ],
                        )
                        : ListView(
                            key: const ValueKey('schedule-loaded'),
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 28),
                            children: [
                              if (scheduleProv.isScheduleLoading)
                                const Padding(
                                  padding: EdgeInsets.only(bottom: 10),
                                  child: ThePamsStatusPill(
                                    message: 'Memperbarui jadwal kuliah...',
                                    assetPath: ThePamsLottieAssets.refresh,
                                  ),
                                ),
                              if (scheduleProv.deadlines.isNotEmpty) ...[
                              Padding(
                                padding:
                                    const EdgeInsets.only(top: 4, bottom: 10),
                                child: Text(
                                  'Tenggat E-Learning Aktif (${scheduleProv.deadlines.length})',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ),
                              AdaptiveResponsiveRows(
                                runSpacing: 10,
                                children: [
                                  for (final dl in scheduleProv.deadlines)
                                    Container(
                                      decoration: BoxDecoration(
                                        color: colors.surfaceAlt,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: ListTile(
                                        onTap: () {
                                          if (dl.url.isNotEmpty) {
                                            widget.onOpenDeadlineUrl
                                                ?.call(dl.url);
                                          }
                                        },
                                        title: Text(
                                          dl.namaTugas,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: colors.textPrimary,
                                          ),
                                        ),
                                        subtitle: Text(
                                          dl.namaMataKuliah,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: colors.textMuted,
                                          ),
                                        ),
                                        trailing: Icon(
                                          Icons.chevron_right_rounded,
                                          color: colors.textMuted,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                            ],
                            for (var dayIdx = 0;
                                dayIdx < grouped.entries.length;
                                dayIdx++)
                              Builder(
                                builder: (_) {
                                  final entry =
                                      grouped.entries.elementAt(dayIdx);
                                  return ThePamsStaggeredEntry(
                                    key: ValueKey('schedule-day-${entry.key}'),
                                    index: dayIdx,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 6,
                                            bottom: 10,
                                          ),
                                          child: Row(
                                            children: [
                                              Text(
                                                entry.key,
                                                style: TextStyle(
                                                  fontSize: 15.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: colors.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: colors.accentMuted,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  '${entry.value.length} MK',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: colors.accent,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        AdaptiveResponsiveRows(
                                          runSpacing: 12,
                                          children: [
                                            for (var cardIdx = 0;
                                                cardIdx < entry.value.length;
                                                cardIdx++)
                                              _ScheduleCardTile(
                                                dayLabel: entry.value[cardIdx]
                                                        .hari
                                                        .trim()
                                                        .isNotEmpty
                                                    ? entry.value[cardIdx].hari
                                                        .trim()
                                                    : entry.key,
                                                timeRange: _formatTimeRange(
                                                  entry.value[cardIdx],
                                                ),
                                                courseName: entry.value[cardIdx]
                                                    .namaMataKuliah,
                                                lecturer: entry.value[cardIdx]
                                                        .dosen
                                                        .isNotEmpty
                                                    ? entry.value[cardIdx].dosen
                                                    : 'Dosen Pengampu',
                                                roomLabel: _formatRoom(
                                                  entry.value[cardIdx],
                                                ),
                                                kelas:
                                                    entry.value[cardIdx].kelas,
                                                toneIndex: cardIdx,
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            const SizedBox(height: 6),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  size: 16,
                                  color: colors.textMuted,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Jadwal yang tampil hanya yang telah diaktifkan oleh dosen terkait.',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: colors.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            ],
                          ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class ScheduleLoadingSkeleton extends StatelessWidget {
  final double horizontalPadding;

  const ScheduleLoadingSkeleton({
    super.key,
    this.horizontalPadding = 16,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(horizontalPadding, 8, horizontalPadding, 28),
      children: [
        const ThePamsStatusPill(
          message: 'Memuat jadwal kuliah & tenggat aktif...',
        ),
        const SizedBox(height: 12),
        ThePamsShimmer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var day = 0; day < 2; day++) ...[
                if (day > 0) const SizedBox(height: 14),
                const Row(
                  children: [
                    ShimmerSkeletonBox(width: 72, height: 15, borderRadius: 6),
                    SizedBox(width: 8),
                    ShimmerSkeletonBox(width: 44, height: 20, borderRadius: 8),
                  ],
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < 2; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: colors.border),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            ShimmerSkeletonBox(
                              width: 96,
                              height: 14,
                              borderRadius: 6,
                            ),
                            SizedBox(width: 8),
                            ShimmerSkeletonBox(
                              width: 58,
                              height: 20,
                              borderRadius: 99,
                            ),
                          ],
                        ),
                        SizedBox(height: 10),
                        ShimmerSkeletonBox(
                          width: double.infinity,
                          height: 15,
                          borderRadius: 6,
                        ),
                        SizedBox(height: 8),
                        ShimmerSkeletonBox(
                          width: 160,
                          height: 12,
                          borderRadius: 6,
                        ),
                        SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: ShimmerSkeletonBox(
                                height: 12,
                                borderRadius: 6,
                              ),
                            ),
                            SizedBox(width: 12),
                            ShimmerSkeletonBox(
                              width: 64,
                              height: 20,
                              borderRadius: 8,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FilterDropdownPill<T> extends StatelessWidget {
  final IconData icon;
  final T value;
  final List<T> items;
  final String Function(T) labelBuilder;
  final ValueChanged<T?> onChanged;

  const _FilterDropdownPill({
    required this.icon,
    required this.value,
    required this.items,
    required this.labelBuilder,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Icon(icon, size: 17, color: colors.accent),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                icon: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: colors.textMuted,
                ),
                dropdownColor: colors.surface,
                selectedItemBuilder: (ctx) => items
                    .map(
                      (item) => Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          labelBuilder(item),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                    )
                    .toList(),
                items: items
                    .map(
                      (item) => DropdownMenuItem<T>(
                        value: item,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                labelBuilder(item),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: item == value
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: item == value
                                      ? colors.accent
                                      : colors.textPrimary,
                                ),
                              ),
                            ),
                            if (item == value)
                              Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: colors.accent,
                              ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleCardTone {
  final Color background;
  final Color accent;

  const _ScheduleCardTone({
    required this.background,
    required this.accent,
  });

  static _ScheduleCardTone of(BuildContext context, int index) {
    final isDark = context.isDarkMode;
    switch (index % 4) {
      case 0:
        return isDark
            ? const _ScheduleCardTone(
                background: Color(0xFF2B1C1E),
                accent: Color(0xFFFCA5A5),
              )
            : const _ScheduleCardTone(
                background: Color(0xFFFCECEC),
                accent: Color(0xFFC2410C),
              );
      case 1:
        return isDark
            ? const _ScheduleCardTone(
                background: Color(0xFF17281E),
                accent: Color(0xFF86EFAC),
              )
            : const _ScheduleCardTone(
                background: Color(0xFFEAF6EA),
                accent: Color(0xFF15803D),
              );
      case 2:
        return isDark
            ? const _ScheduleCardTone(
                background: Color(0xFF172536),
                accent: Color(0xFF93C5FD),
              )
            : const _ScheduleCardTone(
                background: Color(0xFFE8F3FC),
                accent: Color(0xFF1D4ED8),
              );
      default:
        return isDark
            ? const _ScheduleCardTone(
                background: Color(0xFF2B2416),
                accent: Color(0xFFFCD34D),
              )
            : const _ScheduleCardTone(
                background: Color(0xFFFEF6E7),
                accent: Color(0xFFB45309),
              );
    }
  }
}

class _ScheduleCardTile extends StatelessWidget {
  final String dayLabel;
  final String timeRange;
  final String courseName;
  final String lecturer;
  final String roomLabel;
  final String kelas;
  final int toneIndex;

  const _ScheduleCardTile({
    required this.dayLabel,
    required this.timeRange,
    required this.courseName,
    required this.lecturer,
    required this.roomLabel,
    required this.kelas,
    required this.toneIndex,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = _ScheduleCardTone.of(context, toneIndex);
    final metaLine = kelas.trim().isNotEmpty
        ? '${kelas.trim()} • $roomLabel'
        : roomLabel;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.calendar_today_outlined,
              size: 14,
              color: colors.textMuted,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                '$dayLabel, $timeRange',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: colors.textMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
          decoration: BoxDecoration(
            color: tone.background,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                courseName.toUpperCase(),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                metaLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colors.textMuted,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(
                    Icons.person_outline_rounded,
                    size: 16,
                    color: tone.accent,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      lecturer.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: tone.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
