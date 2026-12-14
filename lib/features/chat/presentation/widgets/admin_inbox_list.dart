import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/widgets/pastel_card_tone.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../theme/app_theme.dart';
import '../providers/chat_provider.dart';
import '../screens/chat_room_screen.dart';

class AdminInboxList extends StatelessWidget {
  final ChatProvider chat;

  const AdminInboxList({super.key, required this.chat});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final rooms = chat.adminDmRooms;
    if (rooms.isEmpty) {
      return Center(
        child: Text(
          'Belum ada pesan masuk dari mahasiswa.',
          style: TextStyle(color: colors.textMuted, fontSize: 13),
        ),
      );
    }

    return ThePamsRefreshIndicator(
      color: colors.accent,
      onRefresh: chat.refreshRooms,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
        itemCount: rooms.length,
        itemBuilder: (ctx, idx) {
          final room = rooms[idx];
          final tone = PastelCardTone.of(ctx, idx);
          final name = room.ownerName ?? room.title;
          final timeStr = room.lastMessageAt != null
              ? DateFormat('dd/MM HH:mm').format(room.lastMessageAt!)
              : '';
          final unread = chat.unreadCountForRoom(room.id);
          return ThePamsStaggeredEntry(
            key: ValueKey('admin-inbox-${room.id}'),
            index: idx,
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: tone.background,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Material(
                color: tone.background,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ChatRoomScreen(room: room),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: Color.lerp(
                              tone.background,
                              tone.accent,
                              0.16,
                            )!,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            name.isNotEmpty ? name[0].toUpperCase() : 'M',
                            style: TextStyle(
                              color: tone.accent,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: colors.textPrimary,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                room.lastMessageType == 'image'
                                    ? '📷 Gambar'
                                    : (room.lastMessagePreview
                                                ?.trim()
                                                .isNotEmpty ==
                                            true
                                        ? (room.lastMessagePreview!
                                                .startsWith('e2ee_v1:')
                                            ? '🔒 Pesan terenkripsi'
                                            : room.lastMessagePreview!)
                                        : 'NIM ${room.ownerNim ?? '-'}'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              timeStr,
                              style: TextStyle(
                                color: colors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                            if (unread > 0) ...[
                              const SizedBox(height: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: tone.accent,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  unread > 99 ? '99+' : '$unread',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
