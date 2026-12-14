import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../core/providers/theme_provider.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';
import '../../../academic/presentation/providers/academic_portal_provider.dart';
import '../../domain/models/chat_models.dart';
import '../providers/chat_provider.dart';
import 'chat_room_screen.dart';

class ChatHubScreen extends StatefulWidget {
  const ChatHubScreen({super.key});

  @override
  State<ChatHubScreen> createState() => _ChatHubScreenState();
}

class _ChatHubScreenState extends State<ChatHubScreen> {
  int _selectedSubTab = 0; // 0 = Grup Komunitas, 1 = Chat Admin / Inbox
  bool _didInit = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInit) {
      _didInit = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _initChatSession();
      });
    }
  }

  Future<void> _initChatSession() async {
    final portal = context.read<AcademicPortalProvider>();
    final chat = context.read<ChatProvider>();

    final biodata = portal.biodata.data;
    final nim = (biodata?.nim ?? '').trim();
    final name =
        (biodata?.namaMahasiswa ?? 'Mahasiswa UNPAM').trim();

    if (nim.isEmpty) return;
    await chat.initialize(
      nim: nim,
      name: name,
      profile: ChatProfileSyncPayload.fromBiodata(biodata),
    );
  }

  Future<void> _showAdminPassphraseDialog() async {
    final controller = TextEditingController();
    final chat = context.read<ChatProvider>();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Aktivasi Mode Admin'),
        content: TextField(
          controller: controller,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Admin Passphrase',
            hintText: 'Masukkan passphrase admin...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              final pass = controller.text.trim();
              if (pass.isEmpty) return;
              final err = await chat.elevateAdmin(pass);
              if (!ctx.mounted) return;
              if (err != null) {
                ThePamsToast.error(ctx, err);
              } else {
                Navigator.of(ctx).pop();
                if (mounted) {
                  ThePamsToast.success(context, 'Mode Admin aktif!');
                }
              }
            },
            child: const Text('Aktifkan'),
          ),
        ],
      ),
    );
    controller.dispose();
  }

  Future<void> _confirmExitAdminMode() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Mode Admin?'),
        content: const Text(
          'Anda akan kembali ke mode pengguna biasa dan fitur Admin akan disembunyikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final err = await context.read<ChatProvider>().demoteAdmin();
    if (!mounted) return;
    if (err != null) {
      ThePamsToast.error(context, err);
    } else {
      ThePamsToast.success(context, 'Berhasil keluar dari Mode Admin.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final chat = context.watch<ChatProvider>();
    final portal = context.watch<AcademicPortalProvider>();
    final themeProv = Provider.of<ThemeProvider?>(context);
    final nim = (portal.biodata.data?.nim ?? '').trim();
    final isAdmin = chat.session?.isAdmin ?? false;
    final topPad = MediaQuery.paddingOf(context).top;

    return LiquidGlassScaffold(
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            padding: EdgeInsets.fromLTRB(20, topPad + 12, 10, 14),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onLongPress: isAdmin
                        ? _confirmExitAdminMode
                        : _showAdminPassphraseDialog,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Chat & Bantuan',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                color: colors.textPrimary,
                              ),
                            ),
                            if (isAdmin) ...[
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: _confirmExitAdminMode,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.accentMuted,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: colors.accent),
                                  ),
                                  child: Text(
                                    'ADMIN',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: colors.accent,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Komunitas & DM Admin',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Muat ulang',
                  onPressed: () {
                    if (chat.session == null) {
                      _initChatSession();
                    } else {
                      chat.refreshRooms();
                      final activeId = chat.activeRoomId;
                      if (activeId != null) {
                        chat.pollNow(activeId);
                      }
                    }
                  },
                  icon: Icon(Icons.refresh_rounded, color: colors.textPrimary),
                ),
                if (themeProv != null)
                  IconButton(
                    tooltip:
                        themeProv.isDarkMode ? 'Mode Terang' : 'Mode Gelap',
                    onPressed: themeProv.toggleTheme,
                    icon: Icon(
                      themeProv.isDarkMode
                          ? Icons.light_mode_rounded
                          : Icons.dark_mode_rounded,
                      color: colors.textPrimary,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: AdaptiveContentFrame(
              child: nim.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.lock_person_outlined,
                      size: 48,
                      color: colors.textMuted,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Silakan login akun UNPAM terlebih dahulu agar identitas NIM Anda terhubung ke fitur Chat.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.textMuted, fontSize: 13.5),
                    ),
                  ],
                ),
              ),
            )
          : chat.isInitializing
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: colors.accent),
                      const SizedBox(height: 10),
                      Text(
                        'Menghubungkan ke server chat...',
                        style: TextStyle(color: colors.textMuted, fontSize: 13),
                      ),
                    ],
                  ),
                )
              : chat.errorMessage != null && chat.rooms.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              chat.errorMessage!,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.textMuted),
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _initChatSession,
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Coba Lagi'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: _SubTabButton(
                                  label: 'Grup Komunitas',
                                  unreadCount: chat.groupUnreadCount,
                                  selected: _selectedSubTab == 0,
                                  onTap: () =>
                                      setState(() => _selectedSubTab = 0),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _SubTabButton(
                                  label: isAdmin
                                      ? 'Inbox Pengguna (${chat.adminDmRooms.length})'
                                      : 'Chat Admin',
                                  unreadCount: chat.dmUnreadCount,
                                  selected: _selectedSubTab == 1,
                                  onTap: () =>
                                      setState(() => _selectedSubTab = 1),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: _selectedSubTab == 0
                              ? (chat.groupRoom != null
                                  ? ChatRoomView(
                                      key: ValueKey('room_${chat.groupRoom!.id}'),
                                      room: chat.groupRoom!,
                                    )
                                  : const SizedBox.shrink())
                              : isAdmin
                                  ? _AdminInboxList(chat: chat)
                                  : (chat.personalDmRoom != null
                                      ? ChatRoomView(
                                          key: ValueKey(
                                            'room_${chat.personalDmRoom!.id}',
                                          ),
                                          room: chat.personalDmRoom!,
                                        )
                                      : const SizedBox.shrink()),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SubTabButton extends StatelessWidget {
  final String label;
  final int unreadCount;
  final bool selected;
  final VoidCallback onTap;

  const _SubTabButton({
    required this.label,
    this.unreadCount = 0,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? colors.accent : colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? colors.accent : colors.border,
          ),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : colors.textPrimary,
                ),
              ),
            ),
            if (unreadCount > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: selected ? Colors.white : AppTheme.dangerRed,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  unreadCount > 99 ? '99+' : '$unreadCount',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: selected ? colors.accent : Colors.white,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AdminInboxList extends StatelessWidget {
  final ChatProvider chat;

  const _AdminInboxList({required this.chat});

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

    return RefreshIndicator(
      onRefresh: chat.refreshRooms,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: rooms.length,
        itemBuilder: (ctx, idx) {
          final room = rooms[idx];
          final name = room.ownerName ?? room.title;
          final timeStr = room.lastMessageAt != null
              ? DateFormat('dd/MM HH:mm').format(room.lastMessageAt!)
              : '';
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.border),
            ),
            child: ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              leading: CircleAvatar(
                backgroundColor: colors.accentMuted,
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : 'M',
                  style: TextStyle(
                    color: colors.accent,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              title: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                  fontSize: 13.5,
                ),
              ),
              subtitle: Text(
                room.lastMessageType == 'image'
                    ? '📷 Gambar'
                    : (room.lastMessagePreview?.trim().isNotEmpty == true
                        ? (room.lastMessagePreview!.startsWith('e2ee_v1:')
                            ? '🔒 Pesan terenkripsi'
                            : room.lastMessagePreview!)
                        : 'NIM ${room.ownerNim ?? '-'}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: colors.textMuted, fontSize: 12),
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    timeStr,
                    style: TextStyle(color: colors.textMuted, fontSize: 11),
                  ),
                  if (chat.unreadCountForRoom(room.id) > 0) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: colors.accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        chat.unreadCountForRoom(room.id) > 99
                            ? '99+'
                            : '${chat.unreadCountForRoom(room.id)}',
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
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ChatRoomScreen(room: room),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
