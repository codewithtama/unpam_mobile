import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../core/network/cloudflare_clearance_modal.dart';
import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../theme/app_theme.dart';
import '../../data/portal_ai_text.dart';
import '../../domain/models/academic_extra_models.dart';
import '../../domain/models/student_biodata_model.dart';
import '../providers/academic_portal_provider.dart';
import '../widgets/portal_ai_assist.dart';
import '../widgets/portal_state_views.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
class StudentProfileScreen extends StatefulWidget {
  const StudentProfileScreen({super.key});

  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends State<StudentProfileScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<AcademicPortalProvider>();
      final currentBiodata = provider.biodata.data;
      if (currentBiodata == null) {
        provider.fetchBiodata();
      } else if (!currentBiodata.isDetailComplete) {
        provider.fetchBiodata(forceRefresh: true);
      }
      if (provider.studentPhotoBytes == null &&
          !provider.isLoadingStudentPhoto) {
        provider.fetchStudentPhoto();
      }
      if (!provider.profileAccountStatus.hasData) {
        provider.fetchProfileAccountStatus();
      }
      if (!provider.academicHistory.hasData) {
        provider.fetchAcademicHistory();
      }
      if (!provider.authorizedPortalApps.hasData) {
        provider.fetchAuthorizedPortalApps();
      }
    });
  }

  Future<void> _refreshProfile(AcademicPortalProvider provider) => Future.wait([
        provider.fetchBiodata(forceRefresh: true),
        provider.fetchStudentPhoto(forceRefresh: true),
        provider.fetchProfileAccountStatus(),
        provider.fetchAcademicHistory(),
        provider.fetchAuthorizedPortalApps(),
      ]);

  Future<void> _reloadStudentPhoto(AcademicPortalProvider portal) async {
    if (portal.isLoadingStudentPhoto) return;
    await portal.fetchStudentPhoto(forceRefresh: true);
    if (!mounted) return;
    if (portal.studentPhotoBytes != null) {
      ThePamsToast.success(context, 'Foto profil berhasil diperbarui');
      return;
    }
    if (portal.photoNeedsCloudflareVerify) {
      final cleared = await CloudflareClearanceModal.show(
        context,
        targetUrl: 'https://my.unpam.ac.id/',
        portalTitle: 'My UNPAM',
      );
      if (cleared == true && mounted) {
        await portal.retryStudentPhotoAfterClearance();
        if (!mounted) return;
        if (portal.studentPhotoBytes != null) {
          ThePamsToast.success(context, 'Foto profil berhasil dimuat');
        }
      }
      return;
    }
    ThePamsToast.info(
      context,
      'Foto profil belum tersedia. Pastikan akun My UNPAM terhubung.',
    );
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ThePamsToast.success(context, '$label berhasil disalin');
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AcademicPortalProvider>();
    final resource = provider.biodata;

    return PortalPageScaffold(
      title: 'Profil Mahasiswa',
      subtitle: 'Identitas akademik, biodata, & KTM',
      isLoading: resource.isLoading,
      onRefresh: () => _refreshProfile(provider),
      body: _buildBody(context, provider, resource),
      aiContext: PortalAiContext(
        pageTitle: 'Profil Mahasiswa',
        label: 'Biodata',
        buildPageText: () => PortalAiText.biodata(provider.biodata.data),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    AcademicPortalProvider provider,
    PortalResource<StudentBiodata> resource,
  ) {
    final colors = context.appColors;
    final biodata = resource.data;
    Future<void> retry() => provider.fetchBiodata(forceRefresh: true);

    if (biodata == null) {
      if (resource.isLoading) {
        return const PortalLoadingView(message: 'Memuat biodata mahasiswa...');
      }
      return PortalErrorView(
        icon: Icons.person_off_rounded,
        title: 'Gagal Memuat Profil',
        message: resource.error,
        onRetry: retry,
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        if (resource.error != null)
          PortalSyncBanner(message: resource.error!, onRetry: retry),
        _buildHeroProfileCard(context, biodata),
        const SizedBox(height: 14),
        _buildQuickMetricsRow(biodata, provider, colors),
        if (provider.profileAccountStatus.data?.hasAny == true) ...[
          const SizedBox(height: 14),
          _buildAccountStatusCard(
            provider.profileAccountStatus.data!,
            provider.authorizedPortalApps.data ?? const [],
            colors,
          ),
        ],
        if (provider.academicHistory.data?.hasAny == true) ...[
          const SizedBox(height: 18),
          _buildSectionHeader(
            'Riwayat Akademik per Semester',
            Icons.auto_graph_rounded,
            colors,
          ),
          const SizedBox(height: 8),
          _buildAcademicHistoryCard(provider.academicHistory.data!, colors),
        ],
        const SizedBox(height: 14),
        _buildAcademicCard(biodata, colors),
        const SizedBox(height: 12),
        _buildPersonalCard(biodata, colors),
        const SizedBox(height: 12),
        _buildParentsCard(biodata, colors),
        const SizedBox(height: 12),
        _buildHighSchoolCard(biodata, colors),
      ],
    );
  }

  Widget _buildHeroProfileCard(BuildContext context, StudentBiodata biodata) {
    final colors = context.appColors;
    final initials = biodata.namaMahasiswa.isNotEmpty
        ? biodata.namaMahasiswa
            .split(' ')
            .take(2)
            .map((e) => e.isNotEmpty ? e[0] : '')
            .join('')
        : 'M';

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            children: [
              Builder(
                builder: (ctx) {
                  final portal = ctx.watch<AcademicPortalProvider>();
                  final photoBytes = portal.studentPhotoBytes;
                  final isLoadingPhoto = portal.isLoadingStudentPhoto;
                  return InkWell(
                    borderRadius: BorderRadius.circular(36),
                    onTap: isLoadingPhoto
                        ? null
                        : () => _reloadStudentPhoto(portal),
                    child: CircleAvatar(
                      radius: 34,
                      backgroundColor: Color.lerp(
                        colors.surface,
                        colors.accent,
                        0.16,
                      )!,
                      child: CircleAvatar(
                        radius: 31,
                        backgroundColor: colors.accentMuted,
                        backgroundImage: photoBytes != null
                            ? MemoryImage(photoBytes)
                            : null,
                        child: photoBytes != null
                            ? null
                            : isLoadingPhoto
                                ? const ThePamsMiniLoader(size: 26)
                                : Text(
                                    initials,
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: colors.accent,
                                    ),
                                  ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      biodata.namaMahasiswa,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    InkWell(
                      onTap: () => _copyToClipboard(biodata.nim, 'NIM'),
                      borderRadius: BorderRadius.circular(4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'NIM: ${biodata.nim}',
                            style: TextStyle(
                              color: colors.accent,
                              fontSize: 13,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.copy_rounded,
                            size: 13,
                            color: colors.accent,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      biodata.programStudi?.namaProdi ?? 'Program Studi',
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildHeroTag(
                  'Kelas',
                  biodata.idKelas ?? '-',
                  Icons.meeting_room_rounded,
                  colors,
                ),
                Container(
                  height: 24,
                  width: 1,
                  color: colors.border,
                ),
                _buildHeroTag(
                  'Shift',
                  biodata.shift?.namaShift ?? 'Reguler',
                  Icons.schedule_rounded,
                  colors,
                ),
                Container(
                  height: 24,
                  width: 1,
                  color: colors.border,
                ),
                _buildHeroTag(
                  'Status',
                  biodata.statusMahasiswa?.namaStatusMahasiswa ?? 'Aktif',
                  Icons.verified_user_rounded,
                  colors,
                  isStatus: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroTag(
    String label,
    String value,
    IconData icon,
    AppColorTokens colors, {
    bool isStatus = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 15,
          color: isStatus ? AppTheme.successGreen : colors.accent,
        ),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: colors.textMuted,
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: isStatus ? AppTheme.successGreen : colors.textPrimary,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQuickMetricsRow(
    StudentBiodata biodata,
    AcademicPortalProvider provider,
    AppColorTokens colors,
  ) {
    final history = provider.academicHistory.data?.semesters ?? const [];
    String resolvedIpk = (biodata.ipkSemesterBerjalan ?? '').trim();
    if (resolvedIpk.isEmpty || (double.tryParse(resolvedIpk) ?? 0) <= 0) {
      for (final rec in history.reversed) {
        final v = (rec.ipk ?? '').trim();
        if (v.isNotEmpty && (double.tryParse(v) ?? 0) > 0) {
          resolvedIpk = v;
          break;
        }
      }
    }
    if (resolvedIpk.isEmpty) resolvedIpk = '0.00';

    int resolvedSks = int.tryParse((biodata.sksSemesterBerjalan ?? '').trim()) ?? 0;
    if (resolvedSks <= 0) {
      for (final rec in history) {
        final s = int.tryParse((rec.sksPassed ?? '').trim()) ?? 0;
        if (s > resolvedSks) resolvedSks = s;
      }
    }

    String resolvedSemester = (biodata.semester ?? '').trim();
    if (resolvedSemester.isEmpty) {
      final pos = provider.profileAccountStatus.data?.studyProgress?.currentSemester;
      if (pos != null && pos > 0) {
        resolvedSemester = '$pos';
      } else if (history.isNotEmpty) {
        resolvedSemester = history.last.semesterNumber;
      } else {
        resolvedSemester = '1';
      }
    }
    resolvedSemester = resolvedSemester.replaceFirst(RegExp(r'^0+'), '');
    if (resolvedSemester.isEmpty) resolvedSemester = '1';

    return Row(
      children: [
        Expanded(
          child: _buildMetricTile(
            'IPK Berjalan',
            resolvedIpk,
            Icons.stars_rounded,
            AppTheme.accentGold,
            colors,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildMetricTile(
            'Total SKS',
            '$resolvedSks SKS',
            Icons.school_rounded,
            colors.accent,
            colors,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildMetricTile(
            'Semester',
            'Ke-$resolvedSemester',
            Icons.calendar_month_rounded,
            AppTheme.successGreen,
            colors,
          ),
        ),
      ],
    );
  }

  Widget _buildMetricTile(
    String label,
    String value,
    IconData icon,
    Color iconColor,
    AppColorTokens colors,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: Color.lerp(colors.surface, iconColor, 0.14)!,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 19, color: iconColor),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 10.5, color: colors.textMuted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildAccountStatusCard(
    ProfileAccountStatusBundle bundle,
    List<AuthorizedPortalApp> portalApps,
    AppColorTokens colors,
  ) {
    final sp = bundle.studyProgress;
    final pmb = bundle.pmbDocument;
    final tg = bundle.telegramStatus;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (sp != null) ...[
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: colors.accentMuted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.timeline_rounded,
                    size: 18,
                    color: colors.accent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Progres Masa Studi',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Semester ${sp.currentSemester} dari ${sp.maxSemester} • Sisa ${sp.remainingSemesters} semester',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.textMuted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.accentMuted,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    sp.degreeLevel,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: colors.accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: sp.progressRatio,
                minHeight: 7,
                backgroundColor: colors.surfaceAlt,
                valueColor: AlwaysStoppedAnimation<Color>(colors.accent),
              ),
            ),
          ],
          if (sp != null && (pmb != null || tg != null))
            Divider(height: 22, color: colors.border),
          if (pmb != null || tg != null)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (pmb != null)
                  _buildStatusPill(
                    icon: pmb.isComplete
                        ? Icons.verified_rounded
                        : Icons.info_outline_rounded,
                    label: 'Berkas PMB: ${pmb.message}',
                    accentColor: pmb.isComplete
                        ? AppTheme.successGreen
                        : AppTheme.accentGold,
                    colors: colors,
                  ),
                if (tg != null)
                  _buildStatusPill(
                    icon: tg.isConnected
                        ? Icons.send_rounded
                        : Icons.link_off_rounded,
                    label: 'Telegram: ${tg.message}',
                    accentColor: tg.isConnected
                        ? AppTheme.successGreen
                        : colors.textMuted,
                    colors: colors,
                  ),
              ],
            ),
          if (portalApps.isNotEmpty) ...[
            Divider(height: 22, color: colors.border),
            Text(
              'Akses Portal Terotorisasi',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: colors.textMuted,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: portalApps.map((app) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.accentMuted,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    app.name,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colors.accent,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAcademicHistoryCard(
    AcademicHistoryBundle history,
    AppColorTokens colors,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < history.semesters.length; i++) ...[
            if (i > 0) Divider(height: 16, color: colors.border),
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: colors.accentMuted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'S${history.semesters[i].semesterNumber}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: colors.accent,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        history.semesters[i].semesterName,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${history.semesters[i].statusName} • SKS Lulus: ${history.semesters[i].sksPassed ?? "-"}',
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'IPK ${history.semesters[i].ipk ?? "-"}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: colors.accent,
                      ),
                    ),
                    if (history.semesters[i].ips != null)
                      Text(
                        'IPS ${history.semesters[i].ips}',
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
          Divider(height: 20, color: colors.border),
          Row(
            children: [
              Icon(
                Icons.event_available_rounded,
                size: 15,
                color: colors.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                history.leaveRequestCount == 0
                    ? 'Riwayat ajuan cuti: Belum pernah mengajukan cuti'
                    : 'Riwayat ajuan cuti: ${history.leaveRequestCount} pengajuan',
                style: TextStyle(
                  fontSize: 11.5,
                  color: colors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusPill({
    required IconData icon,
    required String label,
    required Color accentColor,
    required AppColorTokens colors,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Color.lerp(colors.surface, accentColor, 0.14)!,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accentColor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(
    String title,
    IconData icon,
    AppColorTokens colors,
  ) {
    return Row(
      children: [
        Icon(icon, size: 18, color: colors.accent),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            color: colors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildAcademicCard(StudentBiodata biodata, AppColorTokens colors) {
    final prodi = biodata.programStudi;
    return _buildPastelSectionCard(
      title: 'Informasi Akademik',
      icon: Icons.school_rounded,
      toneIndex: 0,
      children: [
      _buildInfoRow('Program Studi', prodi?.namaProdi ?? '-', colors),
      _buildInfoRow('Fakultas', prodi?.fakultas?.namaFakultas ?? '-', colors),
      _buildInfoRow(
        'Jenjang',
        prodi?.jenjangPendidikan?.namaJenjangPendidikan ?? '-',
        colors,
      ),
      _buildInfoRow(
        'Gelar Kelulusan',
        prodi?.jenjangPendidikan?.gelarJenjangPendidikan ?? '-',
        colors,
      ),
      _buildInfoRow(
        'Ketua Program Studi',
        prodi?.pejabat?.namaPejabat ?? '-',
        colors,
      ),
      _buildInfoRow(
        'Dekan Fakultas',
        prodi?.fakultas?.pejabat?.namaPejabat ?? '-',
        colors,
      ),
      _buildInfoRow('Tanggal Diterima', biodata.formattedAcceptedDate, colors),
      _buildInfoRow('Kelas', biodata.idKelas ?? '-', colors),
      _buildInfoRow('Shift Perkuliahan', biodata.shift?.namaShift ?? '-', colors),
      _buildInfoRow(
        'Email Resmi Prodi',
        prodi?.emailProdi ?? '-',
        colors,
        isEmail: true,
      ),
    ]);
  }

  Widget _buildPersonalCard(StudentBiodata biodata, AppColorTokens colors) {
    return _buildPastelSectionCard(
      title: 'Data Pribadi',
      icon: Icons.person_rounded,
      toneIndex: 1,
      children: [
      _buildInfoRow('Nama Lengkap', biodata.namaMahasiswa, colors),
      _buildInfoRow(
        'Tempat, Tanggal Lahir',
        biodata.formattedBirthPlaceAndDate,
        colors,
      ),
      _buildInfoRow('Jenis Kelamin', biodata.jenisKelaminLabel, colors),
      _buildInfoRow('Agama', biodata.agamaLabel, colors),
      _buildInfoRow(
        'NIK (KTP)',
        biodata.noIdentitas ?? '-',
        colors,
        isCopyable: true,
      ),
      _buildInfoRow(
        'Email Pribadi',
        biodata.alamatEmail ?? '-',
        colors,
        isCopyable: true,
        isEmail: true,
      ),
      _buildInfoRow(
        'No. WhatsApp / HP',
        biodata.noHpMahasiswa ?? '-',
        colors,
        isCopyable: true,
      ),
      _buildInfoRow(
        'Pekerjaan Saat Ini',
        biodata.pekerjaan?.isNotEmpty == true ? biodata.pekerjaan! : '-',
        colors,
      ),
      _buildInfoRow(
        'Alamat Domisili',
        biodata.alamatMahasiswa ?? '-',
        colors,
      ),
    ]);
  }

  Widget _buildParentsCard(StudentBiodata biodata, AppColorTokens colors) {
    return _buildPastelSectionCard(
      title: 'Data Orang Tua / Wali',
      icon: Icons.family_restroom_rounded,
      toneIndex: 2,
      children: [
      _buildInfoRow('Nama Ayah / Wali', biodata.namaOrangTua ?? '-', colors),
      _buildInfoRow('Nama Ibu Kandung', biodata.namaIbuKandung ?? '-', colors),
      _buildInfoRow(
        'Pekerjaan Orang Tua',
        biodata.pekerjaanOrangTua ?? '-',
        colors,
      ),
      _buildInfoRow(
        'No. HP Orang Tua',
        biodata.primaryParentPhone ?? '-',
        colors,
        isCopyable: true,
      ),
      _buildInfoRow('Alamat Orang Tua', biodata.alamatOrangTua ?? '-', colors),
    ]);
  }

  Widget _buildHighSchoolCard(StudentBiodata biodata, AppColorTokens colors) {
    return _buildPastelSectionCard(
      title: 'Pendidikan Asal',
      icon: Icons.account_balance_rounded,
      toneIndex: 3,
      children: [
      _buildInfoRow('Asal Sekolah', biodata.asalSekolah ?? '-', colors),
      _buildInfoRow(
        'Alamat Sekolah Asal',
        biodata.alamatSekolahAsal ?? '-',
        colors,
      ),
      _buildInfoRow(
        'Nomor STTB / Ijazah',
        biodata.nomorSttb ?? '-',
        colors,
        isCopyable: true,
      ),
      _buildInfoRow(
        'Tanggal Kelulusan / STTB',
        biodata.tanggalSttb ?? '-',
        colors,
      ),
    ]);
  }

  Widget _buildPastelSectionCard({
    required String title,
    required IconData icon,
    required int toneIndex,
    required List<Widget> children,
  }) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, toneIndex);
    return Container(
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
              color: Color.lerp(tone.background, tone.accent, 0.08)!,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: Row(
              children: [
                Icon(icon, size: 16, color: tone.accent),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(
    String label,
    String value,
    AppColorTokens colors, {
    bool isCopyable = false,
    bool isEmail = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: colors.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(':', style: TextStyle(color: colors.textMuted, fontSize: 12.5)),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isEmail ? colors.accent : colors.textPrimary,
                    ),
                  ),
                ),
                if (isCopyable && value != '-') ...[
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () => _copyToClipboard(value, label),
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.copy_rounded,
                        size: 14,
                        color: colors.accent,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
