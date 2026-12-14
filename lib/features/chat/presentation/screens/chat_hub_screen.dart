import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/widgets/campus_curved_header.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/pams_segmented_tabs.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../../core/widgets/the_pams_loading.dart';
import '../../../../core/widgets/the_pams_toast.dart';
import '../../../../theme/app_theme.dart';
import '../../../academic/presentation/providers/academic_portal_provider.dart';
import '../../domain/models/chat_models.dart';
import '../providers/chat_provider.dart';
import '../widgets/admin_inbox_list.dart';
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
    final nim = (portal.biodata.data?.nim ?? '').trim();
    final isAdmin = chat.session?.isAdmin ?? false;

    return LiquidGlassScaffold(
      body: Column(
        children: [
          GestureDetector(
            onLongPress: isAdmin
                ? _confirmExitAdminMode
                : _showAdminPassphraseDialog,
            child: CampusCurvedHeader(
              title: 'Chat & Bantuan',
              subtitle: isAdmin
                  ? 'Mode Admin Aktif • Komunitas & Inbox'
                  : 'Komunitas & DM Admin',
              showBackButton: false,
              actions: [
                if (isAdmin)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: GestureDetector(
                      onTap: _confirmExitAdminMode,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colors.accentMuted,
                          borderRadius: BorderRadius.circular(8),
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
                    ThePamsLottie(
                      assetPath: ThePamsLottieAssets.login,
                      size: 160,
                      repeat: true,
                      fallbackIcon: Icons.lock_person_rounded,
                      fallbackColor: colors.accent,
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
              ? const ShimmerSkeletonList(
                  message: 'Menghubungkan ke server chat...',
                  itemCount: 4,
                  showHeaderCard: true,
                )
              : chat.errorMessage != null && chat.rooms.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const ThePamsLottie(
                              assetPath: ThePamsLottieAssets.error404,
                              size: 160,
                              repeat: true,
                              fallbackIcon: Icons.cloud_off_rounded,
                              fallbackColor: AppTheme.dangerRed,
                            ),
                            const SizedBox(height: 10),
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
                          child: PamsSegmentedTabs(
                            tabs: [
                              PamsSegmentedTabItem(
                                label: 'Grup Komunitas',
                                badgeCount: chat.groupUnreadCount,
                              ),
                              PamsSegmentedTabItem(
                                label: isAdmin
                                    ? 'Inbox Pengguna (${chat.adminDmRooms.length})'
                                    : 'Chat Admin',
                                badgeCount: chat.dmUnreadCount,
                              ),
                            ],
                            selectedIndex: _selectedSubTab,
                            onSelected: (idx) =>
                                setState(() => _selectedSubTab = idx),
                          ),
                        ),
                        Expanded(
                          child: _selectedSubTab == 0
                              ? (chat.groupRoom != null
                                  ? ChatRoomView(
                                      key: ValueKey('room_${chat.groupRoom!.id}'),
                                      room: chat.groupRoom!,
                                      embeddedInBottomNav: true,
                                    )
                                  : const SizedBox.shrink())
                              : isAdmin
                                  ? AdminInboxList(chat: chat)
                                  : (chat.personalDmRoom != null
                                      ? ChatRoomView(
                                          key: ValueKey(
                                            'room_${chat.personalDmRoom!.id}',
                                          ),
                                          room: chat.personalDmRoom!,
                                          embeddedInBottomNav: true,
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

