import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../theme/app_theme.dart';
import '../../domain/models/chat_models.dart';

class AdminStatCard extends StatelessWidget {
  final String label;
  final String value;
  final int toneIndex;

  const AdminStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.toneIndex,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final tone = PastelCardTone.of(context, toneIndex);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: tone.accent,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class AdminUserActivityTile extends StatelessWidget {
  final AdminDashboardUser user;
  final VoidCallback onTap;
  final VoidCallback onToggleMute;

  const AdminUserActivityTile({
    super.key,
    required this.user,
    required this.onTap,
    required this.onToggleMute,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isMuted =
        user.mutedUntil != null && user.mutedUntil!.isAfter(DateTime.now());
    final lastSeenStr = user.lastSeenAt != null
        ? DateFormat('dd/MM HH:mm').format(user.lastSeenAt!)
        : '-';

    final parts = <String>[
      if (user.currentActivity != null && user.currentActivity!.isNotEmpty)
        user.currentActivity!,
      if (user.currentSection != null && user.currentSection!.isNotEmpty)
        user.currentSection!,
    ];
    final activityLine = parts.isNotEmpty
        ? (user.currentCourse != null && user.currentCourse!.isNotEmpty
            ? '${parts.join(' • ')} — ${user.currentCourse}'
            : parts.join(' • '))
        : 'Belum ada aktivitas';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: user.isBlocked
            ? Border.all(color: AppTheme.dangerRed, width: 1.5)
            : null,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: user.isOnline ? AppTheme.successGreen : colors.textMuted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          user.nim,
                          style:
                              TextStyle(fontSize: 11.5, color: colors.textMuted),
                        ),
                        if (user.isBlocked) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: colors.dangerMuted,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'DIBLOKIR',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.dangerRed,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      activityLine,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: user.isInMentari ? colors.accent : colors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user.isOnline
                          ? 'Online sekarang'
                          : 'Terakhir aktif: $lastSeenStr',
                      style: TextStyle(fontSize: 10.5, color: colors.textMuted),
                    ),
                  ],
                ),
              ),
              if (!user.isAdmin)
                IconButton(
                  tooltip: isMuted ? 'Unmute' : 'Mute 1 Jam',
                  onPressed: onToggleMute,
                  icon: Icon(
                    isMuted ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                    size: 19,
                    color: isMuted ? AppTheme.dangerRed : colors.textMuted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
