import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../features/updater/domain/models/app_update_info.dart';

import 'package:unpam_mobile/core/utils/app_logger.dart';
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  FlutterLocalNotificationsPlugin get plugin => _plugin;
  bool _isInitialized = false;
  void Function(AppUpdateInfo info)? onUpdateNotificationTap;
  AppUpdateInfo? _pendingUpdateInfo;
  void Function(String? payload)? onDeadlineNotificationTap;
  String? _pendingDeadlinePayload;

  static const MethodChannel _settingsChannel = MethodChannel(
    'com.unpam.mobile.lms/notification_settings',
  );

  static const String _channelId = 'the_pams_update_channel_v2';
  static const String _channelName = 'Pembaruan Aplikasi The PAMs';
  static const String _channelDesc = 'Pemberitahuan ketika versi baru aplikasi The PAMs tersedia.';

  static const String _downloadChannelId = 'the_pams_download_progress_channel';
  static const String _downloadChannelName = 'Status Pengunduhan Pembaruan';
  static const String _downloadChannelDesc = 'Menampilkan kemajuan pengunduhan pembaruan APK The PAMs';
  static const int _downloadNotificationId = 1002;

  static const String deadlineChannelId = 'the_pams_deadline_reminder_v2';
  static const String deadlineChannelName = 'Reminder Deadline Akademik';
  static const String deadlineChannelDesc =
      'Pengingat tenggat waktu tugas, kuis, dan ujian perkuliahan.';

  static const String androidSmallIconName = 'ic_stat_the_pams';
  static const String androidLargeIconName = 'ic_notif_logo';
  static const Color androidAccentColor = Color(0xFF1D4ED8);

  static const String forumReplyChannelId = 'the_pams_forum_reply_v3';
  static const String forumReplyChannelName = 'Balasan Forum Diskusi';
  static const String forumReplyChannelDesc =
      'Notifikasi pop-up saat dosen atau teman membalas jawaban Anda di forum.';

  static const String aiKeyReminderChannelId = 'the_pams_ai_key_reminder_v2';
  static const String aiKeyReminderChannelName = 'Pengingat Konfigurasi AI';
  static const String aiKeyReminderChannelDesc =
      'Pengingat untuk memasang API key AI agar seluruh fitur AI berjalan maksimal.';

  static const String chatMessageChannelId = 'the_pams_chat_message_v1';
  static const String chatMessageChannelName = 'Pesan Chat & Komunitas';
  static const String chatMessageChannelDesc =
      'Notifikasi pop-up saat ada pesan baru di DM maupun Grup Komunitas.';

  void Function(Map<String, dynamic> data)? onForumReplyNotificationTap;
  Map<String, dynamic>? _pendingForumReplyPayload;

  void Function(Map<String, dynamic> data)? onChatNotificationTap;
  Map<String, dynamic>? _pendingChatPayload;

  VoidCallback? onAiKeySetupNotificationTap;
  bool _pendingAiKeySetupTap = false;

  DateTime _lastNotifUpdateTime = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastReportedProgress = -1;

  Future<void> initialize({
    void Function(AppUpdateInfo info)? onUpdateTap,
    void Function(String? payload)? onDeadlineTap,
    void Function(Map<String, dynamic> data)? onForumReplyTap,
    void Function(Map<String, dynamic> data)? onChatTap,
    VoidCallback? onAiKeySetupTap,
  }) async {
    if (onUpdateTap != null) {
      onUpdateNotificationTap = onUpdateTap;
      if (_pendingUpdateInfo != null) {
        final pending = _pendingUpdateInfo!;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          onUpdateNotificationTap?.call(pending);
        });
      }
    }
    if (onDeadlineTap != null) {
      onDeadlineNotificationTap = onDeadlineTap;
      if (_pendingDeadlinePayload != null) {
        final pending = _pendingDeadlinePayload;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          onDeadlineNotificationTap?.call(pending);
        });
      }
    }
    if (onForumReplyTap != null) {
      onForumReplyNotificationTap = onForumReplyTap;
      if (_pendingForumReplyPayload != null) {
        final pending = _pendingForumReplyPayload!;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          onForumReplyNotificationTap?.call(pending);
        });
      }
    }
    if (onChatTap != null) {
      onChatNotificationTap = onChatTap;
      if (_pendingChatPayload != null) {
        final pending = _pendingChatPayload!;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          onChatNotificationTap?.call(pending);
        });
      }
    }
    if (onAiKeySetupTap != null) {
      onAiKeySetupNotificationTap = onAiKeySetupTap;
      if (_pendingAiKeySetupTap) {
        _pendingAiKeySetupTap = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          onAiKeySetupNotificationTap?.call();
        });
      }
    }
    if (_isInitialized) return;

    const androidSettings = AndroidInitializationSettings(androidSmallIconName);
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) {
          try {
            final data = jsonDecode(payload);
            if (data is Map<String, dynamic> && data['type'] == 'forum_reply') {
              _pendingForumReplyPayload = data;
              onForumReplyNotificationTap?.call(data);
              return;
            }
            if (data is Map<String, dynamic> && data['type'] == 'chat_message') {
              _pendingChatPayload = data;
              onChatNotificationTap?.call(data);
              return;
            }
            if (data is Map<String, dynamic> && data['type'] == 'ai_key_setup') {
              _pendingAiKeySetupTap = true;
              onAiKeySetupNotificationTap?.call();
              return;
            }
            if (data is Map<String, dynamic> && data['type'] == 'deadline') {
              _pendingDeadlinePayload = payload;
              onDeadlineNotificationTap?.call(payload);
              return;
            }
            final target = AppUpdateInfo.fromJson(data as Map<String, dynamic>);
            _pendingUpdateInfo = target;
            onUpdateNotificationTap?.call(target);
            return;
          } catch (err) {
            AppLogger.warn('NotificationService', err);
          }
        }
      },
    );

    if (Platform.isAndroid) {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      // Hapus kanal versi lama agar Android tidak men-cache prioritas rendah / pengaturan lama.
      const legacyChannelIds = [
        'the_pams_update_channel_v1',
        'the_pams_deadline_reminder_v1',
        'the_pams_forum_reply_v1',
        'the_pams_forum_reply_v2',
        'the_pams_ai_key_reminder_v1',
      ];
      for (final legacyId in legacyChannelIds) {
        try {
          await androidPlugin?.deleteNotificationChannel(channelId: legacyId);
        } catch (err) {
          AppLogger.warn('NotificationService', err);
        }
      }

      const channel = AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDesc,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        enableLights: true,
        showBadge: true,
      );
      await androidPlugin?.createNotificationChannel(channel);

      const downloadChannel = AndroidNotificationChannel(
        _downloadChannelId,
        _downloadChannelName,
        description: _downloadChannelDesc,
        importance: Importance.low,
        playSound: false,
        enableVibration: false,
        showBadge: false,
      );
      await androidPlugin?.createNotificationChannel(downloadChannel);

      const deadlineChannel = AndroidNotificationChannel(
        deadlineChannelId,
        deadlineChannelName,
        description: deadlineChannelDesc,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        enableLights: true,
        showBadge: true,
      );
      await androidPlugin?.createNotificationChannel(deadlineChannel);

      const forumReplyChannel = AndroidNotificationChannel(
        forumReplyChannelId,
        forumReplyChannelName,
        description: forumReplyChannelDesc,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        enableLights: true,
        showBadge: true,
      );
      await androidPlugin?.createNotificationChannel(forumReplyChannel);

      const aiKeyReminderChannel = AndroidNotificationChannel(
        aiKeyReminderChannelId,
        aiKeyReminderChannelName,
        description: aiKeyReminderChannelDesc,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        enableLights: true,
        showBadge: true,
      );
      await androidPlugin?.createNotificationChannel(aiKeyReminderChannel);

      const chatMessageChannel = AndroidNotificationChannel(
        chatMessageChannelId,
        chatMessageChannelName,
        description: chatMessageChannelDesc,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        enableLights: true,
        showBadge: true,
      );
      await androidPlugin?.createNotificationChannel(chatMessageChannel);
    }

    // Periksa apakah aplikasi dibuka langsung dari ketukan notifikasi saat status terminated
    try {
      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails != null &&
          launchDetails.didNotificationLaunchApp &&
          launchDetails.notificationResponse?.payload != null) {
        final rawPayload = launchDetails.notificationResponse!.payload!;
        try {
          final data = jsonDecode(rawPayload);
          if (data is Map<String, dynamic> && data['type'] == 'forum_reply') {
            _pendingForumReplyPayload = data;
            if (onForumReplyNotificationTap != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                onForumReplyNotificationTap?.call(data);
              });
            }
          } else if (data is Map<String, dynamic> && data['type'] == 'ai_key_setup') {
            _pendingAiKeySetupTap = true;
            if (onAiKeySetupNotificationTap != null) {
              _pendingAiKeySetupTap = false;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                onAiKeySetupNotificationTap?.call();
              });
            }
          } else if (data is Map<String, dynamic> && data['type'] == 'deadline') {
            _pendingDeadlinePayload = rawPayload;
            if (onDeadlineNotificationTap != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                onDeadlineNotificationTap?.call(rawPayload);
              });
            }
          } else if (data is Map<String, dynamic>) {
            _pendingUpdateInfo = AppUpdateInfo.fromJson(data);
            if (onUpdateNotificationTap != null && _pendingUpdateInfo != null) {
              final pending = _pendingUpdateInfo!;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                onUpdateNotificationTap?.call(pending);
              });
            }
          }
        } catch (err) {
          AppLogger.warn('NotificationService', err);
        }
      }
    } catch (err) {
      AppLogger.warn('NotificationService', err);
    }

    _isInitialized = true;
  }

  /// Memeriksa apakah izin notifikasi sistem sudah aktif (Android 13+ / iOS).
  Future<bool> areNotificationsEnabled() async {
    if (kIsWeb) return false;
    try {
      if (Platform.isAndroid) {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        return await androidPlugin?.areNotificationsEnabled() ?? true;
      }
      return true;
    } catch (err) {
      AppLogger.warn('NotificationService', err);
      return false;
    }
  }

  /// Meminta izin notifikasi (wajib di Android 13+)
  Future<bool> requestPermission() async {
    if (kIsWeb) return false;

    try {
      if (Platform.isAndroid) {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        final granted = await androidPlugin?.requestNotificationsPermission();
        return granted ?? false;
      } else if (Platform.isIOS || Platform.isMacOS) {
        final darwinPlugin = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
        final granted = await darwinPlugin?.requestPermissions(alert: true, badge: true, sound: true);
        return granted ?? false;
      }
      return true;
    } catch (err) {
      AppLogger.warn('NotificationService', err);
      return false;
    }
  }

  /// Memastikan izin notifikasi aktif; meminta izin jika belum diberikan.
  Future<bool> ensurePermissionGranted() async {
    if (await areNotificationsEnabled()) return true;
    return requestPermission();
  }

  /// Mengevaluasi dari daftar kanal Android apakah [channelId] layak tampil heads-up.
  @visibleForTesting
  static bool isChannelHeadsUpEligibleFromList(
    List<AndroidNotificationChannel>? channels,
    String channelId,
  ) {
    if (channels == null || channels.isEmpty) return true;
    for (final channel in channels) {
      if (channel.id == channelId) {
        return channel.importance.value >= Importance.high.value;
      }
    }
    return true;
  }

  /// Memeriksa apakah kanal notifikasi masih berstatus High/Max di pengaturan OS Android.
  Future<bool> isChannelHeadsUpEligible(String channelId) async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      if (!_isInitialized) await initialize();
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final channels = await androidPlugin?.getNotificationChannels();
      return isChannelHeadsUpEligibleFromList(channels, channelId);
    } catch (err) {
      AppLogger.warn('NotificationService', err);
      return true;
    }
  }

  /// Membuka pengaturan kanal notifikasi Android secara langsung (untuk mengaktifkan pop-up/layar kunci).
  Future<bool> openChannelNotificationSettings(String channelId) async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final opened = await _settingsChannel.invokeMethod<bool>(
        'openChannelNotificationSettings',
        {'channelId': channelId},
      );
      return opened ?? false;
    } catch (err) {
      AppLogger.warn('NotificationService', err);
      return false;
    }
  }

  /// Membuka pengaturan notifikasi aplikasi di Android.
  Future<bool> openAppNotificationSettings() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final opened = await _settingsChannel.invokeMethod<bool>(
        'openAppNotificationSettings',
      );
      return opened ?? false;
    } catch (err) {
      AppLogger.warn('NotificationService', err);
      return false;
    }
  }

  /// Menghasilkan ID notifikasi tes yang unik agar Android tidak menganggapnya update diam-diam.
  @visibleForTesting
  static int nextTestNotificationId({int? nowMillis}) {
    final ts = nowMillis ?? DateTime.now().millisecondsSinceEpoch;
    return 3900 + (ts % 900);
  }

  /// Mengirim notifikasi tes pop-up dengan ID baru setiap kali dipanggil.
  Future<bool> showTestPopupNotification() {
    return showForumReplyNotification(
      id: nextTestNotificationId(),
      title: 'Tes Notifikasi Forum • The PAMs',
      body: 'Notifikasi pop-up & layar kunci The PAMs di HP Anda aktif.',
      payload: '{"type":"forum_reply_test"}',
    );
  }

  /// Menampilkan notifikasi banner melayang (heads-up) di status bar HP
  Future<void> showUpdateNotification(AppUpdateInfo updateInfo) async {
    if (!updateInfo.hasUpdate) return;
    try {
      if (!_isInitialized) {
        await initialize();
      }

      await requestPermission();

      _pendingUpdateInfo = updateInfo;

      final androidDetails = AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.max,
        priority: Priority.max,
        visibility: NotificationVisibility.public,
        audioAttributesUsage: AudioAttributesUsage.notificationEvent,
        showWhen: true,
        icon: androidSmallIconName,
        largeIcon: const DrawableResourceAndroidBitmap(androidLargeIconName),
        color: androidAccentColor,
        enableLights: true,
        enableVibration: true,
        playSound: true,
        channelShowBadge: true,
        ticker: 'Pembaruan Tersedia',
        styleInformation: BigTextStyleInformation(
          '${updateInfo.releaseTitle}\n\nKetuk untuk mengunduh dan memasang versi terbaru.',
          contentTitle: 'Pembaruan The PAMs ${updateInfo.latestVersion} Tersedia! 🚀',
          summaryText: 'Pembaruan Tersedia (${updateInfo.latestVersion})',
        ),
      );

      final notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      );

      final title = 'Pembaruan The PAMs ${updateInfo.latestVersion} Tersedia! 🚀';
      final body = '${updateInfo.releaseTitle} telah dirilis. Ketuk untuk mengunduh dan memasang versi terbaru.';

      await _plugin.show(
        id: 1001,
        title: title,
        body: body,
        notificationDetails: notificationDetails,
        payload: jsonEncode(updateInfo.toJson()),
      );
    } catch (e) {
      debugPrint('Failed to show update notification: $e');
    }
  }

  /// Menampilkan / memperbarui progress notifikasi download APK di status bar Android
  Future<void> updateDownloadProgress({
    required int receivedBytes,
    required int totalBytes,
    String? title,
  }) async {
    try {
      if (kIsWeb || !Platform.isAndroid) return;
      if (!_isInitialized) await initialize();

      final now = DateTime.now();
      final progressPercent = totalBytes > 0
          ? ((receivedBytes / totalBytes) * 100).toInt().clamp(0, 100)
          : 0;

      // Throttle notification updates: minimal 400ms sekali atau jika persentase berubah
      if (now.difference(_lastNotifUpdateTime).inMilliseconds < 400 &&
          progressPercent == _lastReportedProgress &&
          progressPercent < 100) {
        return;
      }

      _lastNotifUpdateTime = now;
      _lastReportedProgress = progressPercent;

      final receivedMb = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
      final totalMb = totalBytes > 0
          ? '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
          : '...';

      final androidDetails = AndroidNotificationDetails(
        _downloadChannelId,
        _downloadChannelName,
        channelDescription: _downloadChannelDesc,
        importance: Importance.low,
        priority: Priority.low,
        showWhen: false,
        ongoing: true,
        autoCancel: false,
        onlyAlertOnce: true,
        showProgress: totalBytes > 0,
        maxProgress: 100,
        progress: progressPercent,
        icon: androidSmallIconName,
        largeIcon: const DrawableResourceAndroidBitmap(androidLargeIconName),
        color: androidAccentColor,
      );

      final notificationDetails = NotificationDetails(android: androidDetails);

      await _plugin.show(
        id: _downloadNotificationId,
        title: title ?? 'Mengunduh Pembaruan The PAMs ($progressPercent%)',
        body: '$receivedMb MB / $totalMb',
        notificationDetails: notificationDetails,
      );
    } catch (err) {
      AppLogger.warn('NotificationService', err);
    }
  }

  /// Pengait khusus pengujian unit agar `_notifyNewForumReplies` dapat diuji tanpa channel native.
  @visibleForTesting
  Future<bool> Function({
    required int id,
    required String title,
    required String body,
    String? payload,
  })? debugForumReplySender;

  /// Menampilkan notifikasi pop-up (heads-up seperti WA/Telegram) saat ada balasan baru di forum.
  /// Mengembalikan `true` jika notifikasi berhasil dikirim dengan izin aktif.
  Future<bool> showForumReplyNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    final sender = debugForumReplySender;
    if (sender != null) {
      return sender(id: id, title: title, body: body, payload: payload);
    }
    try {
      if (!_isInitialized) await initialize();
      final permitted = await ensurePermissionGranted();
      if (!permitted) {
        AppLogger.warn(
          'NotificationService',
          'Notifikasi balasan forum dibatalkan: izin notifikasi tidak aktif.',
        );
        return false;
      }
      final androidDetails = AndroidNotificationDetails(
        forumReplyChannelId,
        forumReplyChannelName,
        channelDescription: forumReplyChannelDesc,
        importance: Importance.max,
        priority: Priority.max,
        visibility: NotificationVisibility.public,
        audioAttributesUsage: AudioAttributesUsage.notificationEvent,
        category: AndroidNotificationCategory.message,
        ticker: title,
        playSound: true,
        enableVibration: true,
        enableLights: true,
        styleInformation: BigTextStyleInformation(
          body,
          contentTitle: title,
        ),
        icon: androidSmallIconName,
        largeIcon: const DrawableResourceAndroidBitmap(androidLargeIconName),
        color: androidAccentColor,
      );
      final details = NotificationDetails(
        android: androidDetails,
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      );
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payload,
      );
      return true;
    } catch (err) {
      AppLogger.warn('NotificationService', err);
      return false;
    }
  }

  /// Pengait khusus pengujian unit untuk memverifikasi notifikasi chat baru.
  @visibleForTesting
  Future<bool> Function({
    required int id,
    required String title,
    required String body,
    String? payload,
  })? debugChatNotificationSender;

  /// Menampilkan notifikasi pop-up saat ada pesan baru di DM maupun Grup Komunitas.
  Future<bool> showChatMessageNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    final sender = debugChatNotificationSender;
    if (sender != null) {
      return sender(id: id, title: title, body: body, payload: payload);
    }
    try {
      if (!_isInitialized) await initialize();
      final permitted = await ensurePermissionGranted();
      if (!permitted) return false;

      final androidDetails = AndroidNotificationDetails(
        chatMessageChannelId,
        chatMessageChannelName,
        channelDescription: chatMessageChannelDesc,
        importance: Importance.max,
        priority: Priority.max,
        visibility: NotificationVisibility.public,
        audioAttributesUsage: AudioAttributesUsage.notificationEvent,
        category: AndroidNotificationCategory.message,
        ticker: title,
        playSound: true,
        enableVibration: true,
        enableLights: true,
        styleInformation: BigTextStyleInformation(
          body,
          contentTitle: title,
        ),
        icon: androidSmallIconName,
        largeIcon: const DrawableResourceAndroidBitmap(androidLargeIconName),
        color: androidAccentColor,
      );
      final details = NotificationDetails(
        android: androidDetails,
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      );
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payload,
      );
      return true;
    } catch (err) {
      AppLogger.warn('NotificationService', err);
      return false;
    }
  }

  /// Pengait khusus pengujian unit untuk memverifikasi pengingat API key AI.
  @visibleForTesting
  Future<bool> Function()? debugAiKeyReminderSender;

  /// Menampilkan notifikasi pop-up pengingat agar pengguna memasang API key AI.
  Future<bool> showAiKeyReminderNotification() async {
    final sender = debugAiKeyReminderSender;
    if (sender != null) {
      return sender();
    }
    try {
      if (!_isInitialized) await initialize();
      final permitted = await ensurePermissionGranted();
      if (!permitted) return false;

      const title = 'Pasang API Key AI untuk Fitur Maksimal';
      const body =
          'Masukkan API key Gemini / Groq / OpenRouter / NVIDIA NIM agar AI Forum, Tugas PDF, & Kuis berjalan optimal.';
      const androidDetails = AndroidNotificationDetails(
        aiKeyReminderChannelId,
        aiKeyReminderChannelName,
        channelDescription: aiKeyReminderChannelDesc,
        importance: Importance.max,
        priority: Priority.max,
        visibility: NotificationVisibility.public,
        audioAttributesUsage: AudioAttributesUsage.notificationEvent,
        category: AndroidNotificationCategory.recommendation,
        ticker: title,
        playSound: true,
        enableVibration: true,
        enableLights: true,
        styleInformation: BigTextStyleInformation(
          body,
          contentTitle: title,
        ),
        icon: androidSmallIconName,
        largeIcon: DrawableResourceAndroidBitmap(androidLargeIconName),
        color: androidAccentColor,
      );
      const details = NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      );
      await _plugin.show(
        id: 3200,
        title: title,
        body: body,
        notificationDetails: details,
        payload: jsonEncode({'type': 'ai_key_setup'}),
      );
      return true;
    } catch (err) {
      AppLogger.warn('NotificationService', err);
      return false;
    }
  }

  /// Menghapus notifikasi progress pengunduhan setelah selesai / dibatalkan
  Future<void> cancelDownloadNotification() async {
    try {
      _lastReportedProgress = -1;
      await _plugin.cancel(id: _downloadNotificationId);
    } catch (err) {
      AppLogger.warn('NotificationService', err);
    }
  }
}
