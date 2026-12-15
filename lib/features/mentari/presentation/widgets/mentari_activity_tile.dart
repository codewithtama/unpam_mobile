import 'package:flutter/material.dart';
import '../../../../core/services/file_download_service.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/mentari_module_model.dart';

/// Kartu aktivitas di dalam accordion pertemuan Mentari dengan tombol aksi kontekstual
/// (identik gaya referensi MAU: `Detail` + `Kerjakan` untuk kuis, `Buka Diskusi`, `Buka Link`,
/// `Sudah Diisi`, atau `Konten belum tersedia` / `Belum dibuka`).
class MentariActivityTile extends StatelessWidget {
  final MentariModuleModel module;
  final void Function(MentariModuleModel module)? onTap;
  final void Function(MentariModuleModel module)? onOpenQuizRecap;
  final void Function(String url)? onOpenInAppBrowser;

  const MentariActivityTile({
    super.key,
    required this.module,
    this.onTap,
    this.onOpenQuizRecap,
    this.onOpenInAppBrowser,
  });

  void _triggerPrimaryAction() {
    if (onTap != null) {
      onTap!(module);
    } else if (module.type == MentariModuleType.resource &&
        module.fileUrl != null) {
      FileDownloadService().downloadAndOpenFile(
        url: module.fileUrl!,
        customFileName: module.fileName ?? '${module.name}.pdf',
      );
    } else if (onOpenInAppBrowser != null && module.url.isNotEmpty) {
      onOpenInAppBrowser!(module.url);
    }
  }

  Widget _buildContextualActions(BuildContext context) {
    final colors = context.appColors;
    final hasWarning =
        module.warningAlert != null && module.warningAlert!.trim().isNotEmpty;

    switch (module.type) {
      case MentariModuleType.quiz:
        if (module.rawId.isEmpty) {
          return _UnavailableText(color: colors.textMuted);
        }
        if (hasWarning && !module.isCompleted) {
          return const _LockedStatusBadge(label: 'Belum dibuka');
        }
        return Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.end,
          children: [
            if (onOpenQuizRecap != null)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.accentMuted,
                  foregroundColor: colors.accent,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => onOpenQuizRecap!(module),
                icon: const Icon(Icons.bar_chart_rounded, size: 15),
                label: const Text(
                  'Detail',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    module.isCompleted ? colors.accentMuted : colors.accent,
                foregroundColor:
                    module.isCompleted ? colors.accent : Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                minimumSize: const Size(0, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _triggerPrimaryAction,
              icon: Icon(
                module.isCompleted
                    ? Icons.visibility_outlined
                    : Icons.play_arrow_rounded,
                size: 16,
              ),
              label: Text(
                module.isCompleted ? 'Lihat Hasil' : 'Kerjakan',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );

      case MentariModuleType.forum:
        if (module.rawId.isEmpty) {
          return _UnavailableText(color: colors.textMuted);
        }
        if (hasWarning && !module.isCompleted) {
          return const _LockedStatusBadge(label: 'Belum dibuka');
        }
        return ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.accent,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            minimumSize: const Size(0, 34),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: _triggerPrimaryAction,
          icon: const Icon(Icons.forum_outlined, size: 15),
          label: const Text(
            'Buka Diskusi',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        );

      case MentariModuleType.questionnaire:
        if (module.isCompleted) {
          return InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: _triggerPrimaryAction,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: context.appColors.successMuted,
                borderRadius: BorderRadius.circular(99),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 14,
                    color: AppTheme.successGreen,
                  ),
                  SizedBox(width: 5),
                  Text(
                    'Sudah Diisi',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.successGreen,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        if (module.rawId.isEmpty) {
          return _UnavailableText(color: colors.textMuted);
        }
        return ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.accent,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            minimumSize: const Size(0, 34),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: _triggerPrimaryAction,
          icon: const Icon(Icons.fact_check_outlined, size: 15),
          label: const Text(
            'Isi Kuesioner',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        );

      case MentariModuleType.resource:
        final target = module.fileUrl ?? module.url;
        if (target.isEmpty) {
          return _UnavailableText(color: colors.textMuted);
        }
        return ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.accentMuted,
            foregroundColor: colors.accent,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            minimumSize: const Size(0, 34),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: _triggerPrimaryAction,
          icon: const Icon(Icons.download_rounded, size: 15),
          label: const Text(
            'Unduh Berkas',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        );

      case MentariModuleType.url:
      case MentariModuleType.page:
      case MentariModuleType.other:
        if (module.url.isEmpty) {
          return _UnavailableText(color: colors.textMuted);
        }
        return ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.accentMuted,
            foregroundColor: colors.accent,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            minimumSize: const Size(0, 34),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: _triggerPrimaryAction,
          icon: const Icon(Icons.open_in_new_rounded, size: 14),
          label: const Text(
            'Buka Link',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        );

      case MentariModuleType.assign:
      case MentariModuleType.attendance:
        if (module.rawId.isEmpty) {
          return _UnavailableText(color: colors.textMuted);
        }
        if (hasWarning && !module.isCompleted) {
          return const _LockedStatusBadge(label: 'Belum dibuka');
        }
        final hasFile =
            module.fileUrl != null && module.fileUrl!.trim().isNotEmpty;
        final primaryBtn = ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor:
                module.isCompleted ? colors.accentMuted : colors.accent,
            foregroundColor: module.isCompleted ? colors.accent : Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            minimumSize: const Size(0, 34),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: _triggerPrimaryAction,
          icon: Icon(
            module.isCompleted
                ? Icons.visibility_outlined
                : Icons.assignment_outlined,
            size: 15,
          ),
          label: Text(
            module.isCompleted ? 'Lihat / Edit' : 'Buka Tugas',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        );
        if (!hasFile) return primaryBtn;
        return Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.end,
          children: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.accentMuted,
                foregroundColor: colors.accent,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                minimumSize: const Size(0, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                FileDownloadService().downloadAndOpenFile(
                  url: module.fileUrl!.trim(),
                  customFileName: module.fileName ?? '${module.name}.pdf',
                );
              },
              icon: const Icon(Icons.description_outlined, size: 15),
              label: const Text(
                'File Soal',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
            primaryBtn,
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Color.lerp(
          colors.surfaceAlt,
          colors.surface,
          context.isDarkMode ? 0.55 : 0.88,
        )!,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Material(
        color: Color.lerp(
          colors.surfaceAlt,
          colors.surface,
          context.isDarkMode ? 0.55 : 0.88,
        )!,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _triggerPrimaryAction,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GlassAppIconBadge(
                      icon: module.icon,
                      color: module.color,
                      size: 38,
                      iconSize: 19,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  module.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: colors.textPrimary,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                              if (module.isCompleted) ...[
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.check_circle_rounded,
                                  size: 17,
                                  color: AppTheme.successGreen,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Text(
                                module.typeLabel.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: colors.textMuted,
                                  letterSpacing: 0.2,
                                ),
                              ),
                              if (module.formattedFileSize.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '• ${module.formattedFileSize}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: colors.textMuted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: _buildContextualActions(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UnavailableText extends StatelessWidget {
  final Color color;

  const _UnavailableText({required this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      'Konten belum tersedia',
      style: TextStyle(
        fontSize: 11.5,
        fontStyle: FontStyle.italic,
        color: color,
      ),
    );
  }
}

class _LockedStatusBadge extends StatelessWidget {
  final String label;

  const _LockedStatusBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: context.appColors.warningMuted,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.schedule_rounded,
            size: 13,
            color: AppTheme.accentGold,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.accentGold,
            ),
          ),
        ],
      ),
    );
  }
}
