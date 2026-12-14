import 'dart:convert';

import '../../../academic/domain/models/student_biodata_model.dart';
import '../../../ai_assistant/domain/models/ai_model_config.dart';

class ChatUserSession {
  final int userId;
  final String nim;
  final String name;
  final String role;
  final String? realtimeKey;
  final String? realtimeCluster;

  const ChatUserSession({
    required this.userId,
    required this.nim,
    required this.name,
    required this.role,
    this.realtimeKey,
    this.realtimeCluster,
  });

  bool get isAdmin => role.toLowerCase() == 'admin';

  factory ChatUserSession.fromJson(
    Map<String, dynamic> json, {
    String? realtimeKey,
    String? realtimeCluster,
  }) {
    return ChatUserSession(
      userId: _parseInt(json['id']) ?? 0,
      nim: (json['nim'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      role: (json['role'] ?? 'user').toString(),
      realtimeKey: realtimeKey,
      realtimeCluster: realtimeCluster,
    );
  }
}

class ChatRoomModel {
  final int id;
  final String type;
  final String? ownerNim;
  final String? ownerName;
  final String? peerPublicKey;
  final DateTime? peerLastSeenAt;
  final int? pinnedMessageId;
  final String? pinnedMessageContent;
  final int? disappearSeconds;
  final int slowModeSeconds;
  final bool announcementsOnly;
  final String title;
  final String? lastMessagePreview;
  final DateTime? lastMessageAt;
  final int? lastMessageId;
  final int? lastSenderId;
  final String? lastSenderName;
  final String? lastMessageType;
  final int unreadCount;

  const ChatRoomModel({
    required this.id,
    required this.type,
    this.ownerNim,
    this.ownerName,
    this.peerPublicKey,
    this.peerLastSeenAt,
    this.pinnedMessageId,
    this.pinnedMessageContent,
    this.disappearSeconds,
    this.slowModeSeconds = 0,
    this.announcementsOnly = false,
    required this.title,
    this.lastMessagePreview,
    this.lastMessageAt,
    this.lastMessageId,
    this.lastSenderId,
    this.lastSenderName,
    this.lastMessageType,
    this.unreadCount = 0,
  });

  bool get isGroup => type == 'group';
  bool get isDm => type == 'dm';

  ChatRoomModel copyWith({
    String? lastMessagePreview,
    int? slowModeSeconds,
    bool? announcementsOnly,
    int? unreadCount,
  }) {
    return ChatRoomModel(
      id: id,
      type: type,
      ownerNim: ownerNim,
      ownerName: ownerName,
      peerPublicKey: peerPublicKey,
      peerLastSeenAt: peerLastSeenAt,
      pinnedMessageId: pinnedMessageId,
      pinnedMessageContent: pinnedMessageContent,
      disappearSeconds: disappearSeconds,
      slowModeSeconds: slowModeSeconds ?? this.slowModeSeconds,
      announcementsOnly: announcementsOnly ?? this.announcementsOnly,
      title: title,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
      lastMessageAt: lastMessageAt,
      lastMessageId: lastMessageId,
      lastSenderId: lastSenderId,
      lastSenderName: lastSenderName,
      lastMessageType: lastMessageType,
      unreadCount: unreadCount ?? this.unreadCount,
    );
  }

  factory ChatRoomModel.fromJson(Map<String, dynamic> json) {
    return ChatRoomModel(
      id: _parseInt(json['id']) ?? 0,
      type: (json['type'] ?? 'dm').toString(),
      ownerNim: json['owner_nim']?.toString(),
      ownerName: json['owner_name']?.toString(),
      peerPublicKey: json['peer_public_key']?.toString(),
      peerLastSeenAt: _parseUtcDate(json['peer_last_seen_at']),
      pinnedMessageId: _parseInt(json['pinned_message_id']),
      pinnedMessageContent: json['pinned_message_content']?.toString(),
      disappearSeconds: _parseInt(json['disappear_seconds']),
      slowModeSeconds: _parseInt(json['slow_mode_seconds']) ?? 0,
      announcementsOnly: _parseBool(json['announcements_only']),
      title: (json['title'] ?? '').toString(),
      lastMessagePreview: json['last_message_preview']?.toString(),
      lastMessageAt: _parseUtcDate(json['last_message_at']),
      lastMessageId: _parseInt(json['last_message_id']),
      lastSenderId: _parseInt(json['last_sender_id']),
      lastSenderName: json['last_sender_name']?.toString(),
      lastMessageType: json['last_message_type']?.toString(),
      unreadCount: _parseInt(json['unread_count']) ?? 0,
    );
  }
}

class ApiKeyGrantPayload {
  final String providerId;
  final String apiKey;
  final String? note;

  const ApiKeyGrantPayload({
    required this.providerId,
    required this.apiKey,
    this.note,
  });

  AiProviderType? resolveProvider() {
    final normalized = providerId.trim().toLowerCase();
    for (final p in AiProviderType.values) {
      if (p.name.toLowerCase() == normalized) return p;
    }
    return null;
  }

  String get maskedKey {
    final trimmed = apiKey.trim();
    if (trimmed.length <= 8) return '••••••••';
    return '${trimmed.substring(0, 4)}••••${trimmed.substring(trimmed.length - 4)}';
  }

  factory ApiKeyGrantPayload.fromJson(Map<String, dynamic> json) {
    return ApiKeyGrantPayload(
      providerId: (json['provider_id'] ?? '').toString(),
      apiKey: (json['api_key'] ?? '').toString(),
      note: json['note']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'provider_id': providerId,
        'api_key': apiKey,
        if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
      };
}

class ChatImagePayload {
  final String filename;
  final String mime;

  const ChatImagePayload({
    required this.filename,
    required this.mime,
  });

  factory ChatImagePayload.fromJson(Map<String, dynamic> json) {
    return ChatImagePayload(
      filename: (json['filename'] ?? '').toString(),
      mime: (json['mime'] ?? 'image/jpeg').toString(),
    );
  }
}

class ChatDocumentPayload {
  final String filename;
  final String originalName;
  final String mime;
  final int sizeBytes;

  const ChatDocumentPayload({
    required this.filename,
    required this.originalName,
    required this.mime,
    this.sizeBytes = 0,
  });

  String get extensionLabel {
    final dot = originalName.lastIndexOf('.');
    if (dot >= 0 && dot < originalName.length - 1) {
      return originalName.substring(dot + 1).toUpperCase();
    }
    return 'FILE';
  }

  String get formattedSize {
    if (sizeBytes <= 0) return '';
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Map<String, dynamic> toJson() => {
        'filename': filename,
        'original_name': originalName,
        'mime': mime,
        'size_bytes': sizeBytes,
      };

  factory ChatDocumentPayload.fromJson(Map<String, dynamic> json) {
    final fname = (json['filename'] ?? '').toString();
    final orig = (json['original_name'] ?? '').toString().trim();
    return ChatDocumentPayload(
      filename: fname,
      originalName: orig.isNotEmpty ? orig : fname,
      mime: (json['mime'] ?? 'application/octet-stream').toString(),
      sizeBytes: _parseInt(json['size_bytes']) ?? 0,
    );
  }
}

class ChatPollPayload {
  final String question;
  final List<String> options;
  final List<int> counts;
  final int? myVote;

  const ChatPollPayload({
    required this.question,
    required this.options,
    required this.counts,
    this.myVote,
  });

  int get totalVotes => counts.fold(0, (sum, c) => sum + c);

  ChatPollPayload copyWith({
    List<int>? counts,
    int? myVote,
    bool clearMyVote = false,
  }) {
    return ChatPollPayload(
      question: question,
      options: options,
      counts: counts ?? this.counts,
      myVote: clearMyVote ? null : (myVote ?? this.myVote),
    );
  }

  factory ChatPollPayload.fromJson(
    Map<String, dynamic> meta,
    Map<String, dynamic>? pollVotes,
  ) {
    final rawOpts = meta['options'] is List ? meta['options'] as List : const [];
    final opts = rawOpts
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    final rawCounts = pollVotes?['counts'] is List
        ? pollVotes!['counts'] as List
        : const [];
    final counts = List<int>.generate(
      opts.length,
      (i) => i < rawCounts.length ? (_parseInt(rawCounts[i]) ?? 0) : 0,
      growable: false,
    );
    return ChatPollPayload(
      question: (meta['question'] ?? '').toString(),
      options: opts,
      counts: counts,
      myVote: _parseInt(pollVotes?['my_vote']),
    );
  }
}

enum ChatSendStatus { sent, sending, failed }

class ChatMentionEntry {
  final int? userId;
  final String nim;
  final String name;
  final bool isEveryone;

  const ChatMentionEntry({
    this.userId,
    required this.nim,
    required this.name,
    this.isEveryone = false,
  });

  String get triggerText => '@$name';

  factory ChatMentionEntry.fromJson(Map<String, dynamic> json) {
    return ChatMentionEntry(
      userId: _parseInt(json['user_id']),
      nim: (json['nim'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      isEveryone: _parseBool(json['is_everyone']),
    );
  }

  Map<String, dynamic> toJson() => {
        if (userId != null) 'user_id': userId,
        'nim': nim,
        'name': name,
        if (isEveryone) 'is_everyone': true,
      };
}

class ChatMentionCandidate {
  final int? userId;
  final String nim;
  final String name;
  final String role;
  final bool isOnline;
  final bool isEveryone;

  const ChatMentionCandidate({
    this.userId,
    required this.nim,
    required this.name,
    this.role = 'user',
    this.isOnline = false,
    this.isEveryone = false,
  });

  bool get isAdmin => role.toLowerCase() == 'admin';

  factory ChatMentionCandidate.fromJson(Map<String, dynamic> json) {
    return ChatMentionCandidate(
      userId: _parseInt(json['id']),
      nim: (json['nim'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      role: (json['role'] ?? 'user').toString(),
      isOnline: _parseBool(json['is_online']),
      isEveryone: _parseBool(json['is_everyone']),
    );
  }

  ChatMentionEntry toEntry() => ChatMentionEntry(
        userId: userId,
        nim: nim,
        name: name,
        isEveryone: isEveryone,
      );
}

class ChatMessageModel {
  final int id;
  final int roomId;
  final int senderId;
  final String senderNim;
  final String senderName;
  final String senderRole;
  final int? replyToId;
  final String? replyToContent;
  final String? replyToSenderName;
  final String content;
  final String messageType;
  final ApiKeyGrantPayload? apiKeyGrant;
  final ChatImagePayload? imagePayload;
  final ChatDocumentPayload? documentPayload;
  final ChatPollPayload? pollPayload;
  final bool isEncrypted;
  final DateTime? editedAt;
  final DateTime? expiresAt;
  final DateTime? readAt;
  final int readCount;
  final Map<String, int> reactions;
  final List<ChatMentionEntry> mentions;
  final bool isDeleted;
  final DateTime createdAt;
  final ChatSendStatus sendStatus;

  const ChatMessageModel({
    required this.id,
    required this.roomId,
    required this.senderId,
    required this.senderNim,
    required this.senderName,
    required this.senderRole,
    this.replyToId,
    this.replyToContent,
    this.replyToSenderName,
    required this.content,
    required this.messageType,
    this.apiKeyGrant,
    this.imagePayload,
    this.documentPayload,
    this.pollPayload,
    this.isEncrypted = false,
    this.editedAt,
    this.expiresAt,
    this.readAt,
    this.readCount = 0,
    this.reactions = const {},
    this.mentions = const [],
    this.isDeleted = false,
    required this.createdAt,
    this.sendStatus = ChatSendStatus.sent,
  });

  bool get isAdminSender => senderRole.toLowerCase() == 'admin';
  bool get isReadByOthers => readAt != null || readCount > 0;

  bool mentionsUser({int? userId, String? nim, String? name}) {
    for (final m in mentions) {
      if (m.isEveryone) return true;
      if (userId != null && m.userId == userId) return true;
      if (nim != null && nim.isNotEmpty && m.nim == nim) return true;
    }
    if (name != null && name.trim().isNotEmpty) {
      final escaped = RegExp.escape(name.trim());
      if (RegExp(
        '(?:^|\\s)@$escaped(?=\\s|\$|[.,!?:;])',
        caseSensitive: false,
      ).hasMatch(content)) {
        return true;
      }
    }
    return false;
  }
  bool get isApiKeyGrant => messageType == 'api_key_grant' && apiKeyGrant != null;
  bool get isImageMessage =>
      messageType == 'image' &&
      imagePayload != null &&
      imagePayload!.filename.isNotEmpty;
  bool get isDocumentMessage =>
      messageType == 'document' &&
      documentPayload != null &&
      documentPayload!.filename.isNotEmpty;
  bool get isPollMessage => messageType == 'poll' && pollPayload != null;

  ChatMessageModel copyWith({
    int? id,
    String? content,
    ChatPollPayload? pollPayload,
    DateTime? editedAt,
    DateTime? readAt,
    int? readCount,
    Map<String, int>? reactions,
    bool? isDeleted,
    ChatSendStatus? sendStatus,
  }) {
    return ChatMessageModel(
      id: id ?? this.id,
      roomId: roomId,
      senderId: senderId,
      senderNim: senderNim,
      senderName: senderName,
      senderRole: senderRole,
      replyToId: replyToId,
      replyToContent: replyToContent,
      replyToSenderName: replyToSenderName,
      content: content ?? this.content,
      messageType: messageType,
      apiKeyGrant: apiKeyGrant,
      imagePayload: imagePayload,
      documentPayload: documentPayload,
      pollPayload: pollPayload ?? this.pollPayload,
      isEncrypted: isEncrypted,
      editedAt: editedAt ?? this.editedAt,
      expiresAt: expiresAt,
      readAt: readAt ?? this.readAt,
      readCount: readCount ?? this.readCount,
      reactions: reactions ?? this.reactions,
      isDeleted: isDeleted ?? this.isDeleted,
      createdAt: createdAt,
      sendStatus: sendStatus ?? this.sendStatus,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'room_id': roomId,
        'sender_id': senderId,
        'sender_nim': senderNim,
        'sender_name': senderName,
        'sender_role': senderRole,
        if (replyToId != null) 'reply_to_id': replyToId,
        if (replyToContent != null) 'reply_to_content': replyToContent,
        if (replyToSenderName != null)
          'reply_to_sender_name': replyToSenderName,
        'content': content,
        'message_type': messageType,
        if (apiKeyGrant != null) 'metadata_json': apiKeyGrant!.toJson(),
        if (imagePayload != null)
          'metadata_json': {
            'filename': imagePayload!.filename,
            'mime': imagePayload!.mime,
          },
        if (documentPayload != null) 'metadata_json': documentPayload!.toJson(),
        if (mentions.isNotEmpty && messageType == 'text')
          'metadata_json': {
            'mentions': mentions.map((m) => m.toJson()).toList(growable: false),
          },
        'is_deleted': isDeleted ? 1 : 0,
        'created_at': createdAt.toUtc().toIso8601String(),
      };

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    final msgType = (json['message_type'] ?? 'text').toString();
    Map<String, dynamic>? metaMap;
    final rawMeta = json['metadata_json'];
    if (rawMeta is String && rawMeta.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawMeta);
        if (decoded is Map<String, dynamic>) {
          metaMap = decoded;
        }
      } catch (_) {}
    } else if (rawMeta is Map<String, dynamic>) {
      metaMap = rawMeta;
    }

    ApiKeyGrantPayload? grant;
    ChatImagePayload? image;
    ChatDocumentPayload? document;
    ChatPollPayload? poll;
    if (metaMap != null) {
      if (msgType == 'api_key_grant') {
        grant = ApiKeyGrantPayload.fromJson(metaMap);
      } else if (msgType == 'image') {
        image = ChatImagePayload.fromJson(metaMap);
      } else if (msgType == 'document') {
        document = ChatDocumentPayload.fromJson(metaMap);
      } else if (msgType == 'poll') {
        final rawVotes = json['poll_votes'] is Map
            ? (json['poll_votes'] as Map).cast<String, dynamic>()
            : null;
        poll = ChatPollPayload.fromJson(metaMap, rawVotes);
      }
    }
    final parsedMentions = <ChatMentionEntry>[];
    final rawMentions = metaMap?['mentions'];
    if (rawMentions is List) {
      for (final item in rawMentions) {
        if (item is Map) {
          final entry = ChatMentionEntry.fromJson(item.cast<String, dynamic>());
          if (entry.name.trim().isNotEmpty) {
            parsedMentions.add(entry);
          }
        }
      }
    }

    final parsedReactions = <String, int>{};
    if (json['reactions'] is Map) {
      (json['reactions'] as Map).forEach((k, v) {
        final cnt = _parseInt(v) ?? 0;
        if (cnt > 0) parsedReactions[k.toString()] = cnt;
      });
    }

    return ChatMessageModel(
      id: _parseInt(json['id']) ?? 0,
      roomId: _parseInt(json['room_id']) ?? 0,
      senderId: _parseInt(json['sender_id']) ?? 0,
      senderNim: (json['sender_nim'] ?? '').toString(),
      senderName: (json['sender_name'] ?? '').toString(),
      senderRole: (json['sender_role'] ?? 'user').toString(),
      replyToId: _parseInt(json['reply_to_id']),
      replyToContent: json['reply_to_content']?.toString(),
      replyToSenderName: json['reply_to_sender_name']?.toString(),
      content: (json['content'] ?? '').toString(),
      messageType: msgType,
      apiKeyGrant: grant,
      imagePayload: image,
      documentPayload: document,
      pollPayload: poll,
      isEncrypted: _parseBool(json['is_encrypted']),
      editedAt: _parseUtcDate(json['edited_at']),
      expiresAt: _parseUtcDate(json['expires_at']),
      readAt: _parseUtcDate(json['read_at']),
      readCount: _parseInt(json['read_count']) ?? 0,
      reactions: parsedReactions,
      mentions: parsedMentions,
      isDeleted: _parseBool(json['is_deleted']),
      createdAt: _parseUtcDate(json['created_at']) ?? DateTime.now(),
    );
  }
}

int? _parseInt(dynamic raw) {
  if (raw == null) return null;
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(raw.toString().trim());
}

bool _parseBool(dynamic raw) {
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  final s = raw?.toString().trim().toLowerCase();
  return s == '1' || s == 'true';
}

DateTime? _parseUtcDate(dynamic raw) {
  if (raw == null) return null;
  final str = raw.toString().trim();
  if (str.isEmpty) return null;
  final normalized = str.contains('T') ? str : '${str.replaceFirst(' ', 'T')}Z';
  return DateTime.tryParse(normalized)?.toLocal();
}

class AdminDashboardUser {
  final int id;
  final String nim;
  final String name;
  final String role;
  final DateTime? lastSeenAt;
  final bool isOnline;
  final String? currentActivity;
  final String? currentCourse;
  final String? currentSection;
  final DateTime? mutedUntil;
  final bool isBlocked;
  final String? blockReason;

  const AdminDashboardUser({
    required this.id,
    required this.nim,
    required this.name,
    required this.role,
    this.lastSeenAt,
    required this.isOnline,
    this.currentActivity,
    this.currentCourse,
    this.currentSection,
    this.mutedUntil,
    this.isBlocked = false,
    this.blockReason,
  });

  bool get isAdmin => role.toLowerCase() == 'admin';
  bool get isInMentari =>
      currentSection != null && currentSection!.trim().isNotEmpty;

  factory AdminDashboardUser.fromJson(Map<String, dynamic> json) {
    return AdminDashboardUser(
      id: _parseInt(json['id']) ?? 0,
      nim: (json['nim'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      role: (json['role'] ?? 'user').toString(),
      lastSeenAt: _parseUtcDate(json['last_seen_at']),
      isOnline: _parseBool(json['is_online']),
      currentActivity: json['current_activity']?.toString(),
      currentCourse: json['current_course']?.toString(),
      currentSection: json['current_section']?.toString(),
      mutedUntil: _parseUtcDate(json['muted_until']),
      isBlocked: _parseBool(json['is_blocked']),
      blockReason: json['block_reason']?.toString(),
    );
  }
}

class AdminDashboardData {
  final int onlineCount;
  final int activeMentariCount;
  final int activeTodayCount;
  final int totalUsers;
  final List<AdminDashboardUser> users;

  const AdminDashboardData({
    required this.onlineCount,
    required this.activeMentariCount,
    required this.activeTodayCount,
    required this.totalUsers,
    required this.users,
  });

  factory AdminDashboardData.fromJson(Map<String, dynamic> json) {
    final summary =
        (json['summary'] as Map?)?.cast<String, dynamic>() ?? const {};
    final rawUsers = (json['users'] as List?) ?? const [];
    return AdminDashboardData(
      onlineCount: _parseInt(summary['online_count']) ?? 0,
      activeMentariCount: _parseInt(summary['active_mentari_count']) ?? 0,
      activeTodayCount: _parseInt(summary['active_today_count']) ?? 0,
      totalUsers: _parseInt(summary['total_users']) ?? 0,
      users: rawUsers
          .whereType<Map>()
          .map((m) => AdminDashboardUser.fromJson(m.cast<String, dynamic>()))
          .toList(growable: false),
    );
  }
}

class ChatProfileSyncPayload {
  final String? prodi;
  final String? fakultas;
  final String? semester;
  final String? kelas;
  final String? shift;
  final String? studentStatus;
  final String? email;
  final String? phone;

  const ChatProfileSyncPayload({
    this.prodi,
    this.fakultas,
    this.semester,
    this.kelas,
    this.shift,
    this.studentStatus,
    this.email,
    this.phone,
  });

  static String? _clean(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static ChatProfileSyncPayload? fromBiodata(StudentBiodata? biodata) {
    if (biodata == null) return null;
    final payload = ChatProfileSyncPayload(
      prodi: _clean(biodata.programStudi?.namaProdi),
      fakultas: _clean(biodata.programStudi?.fakultas?.namaFakultas),
      semester: _clean(biodata.semester),
      kelas: _clean(biodata.idKelas),
      shift: _clean(biodata.shift?.namaShift),
      studentStatus: _clean(biodata.statusMahasiswa?.namaStatusMahasiswa),
      email: _clean(biodata.alamatEmail),
      phone: _clean(biodata.noHpMahasiswa),
    );
    return payload.isEmpty ? null : payload;
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    void put(String key, String? val) {
      final cleaned = _clean(val);
      if (cleaned != null) map[key] = cleaned;
    }

    put('prodi', prodi);
    put('fakultas', fakultas);
    put('semester', semester);
    put('kelas', kelas);
    put('shift', shift);
    put('student_status', studentStatus);
    put('email', email);
    put('phone', phone);
    return map;
  }

  bool get isEmpty => toJson().isEmpty;

  String get syncKey =>
      '${prodi ?? ''}|${fakultas ?? ''}|${semester ?? ''}|${kelas ?? ''}|${shift ?? ''}|${studentStatus ?? ''}';
}

class AdminSharedIpAccount {
  final String nim;
  final String name;

  const AdminSharedIpAccount({
    required this.nim,
    required this.name,
  });

  factory AdminSharedIpAccount.fromJson(Map<String, dynamic> json) {
    return AdminSharedIpAccount(
      nim: (json['nim'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
    );
  }
}

class AdminUserDetailData {
  final int id;
  final String nim;
  final String name;
  final String role;
  final String? prodi;
  final String? fakultas;
  final String? semester;
  final String? kelas;
  final String? shift;
  final String? studentStatus;
  final String? emailMasked;
  final String? phoneMasked;
  final String? deviceModel;
  final String? appVersion;
  final String? lastIp;
  final bool biodataVerified;
  final bool isOnline;
  final String presenceState;
  final DateTime? lastSeenAt;
  final String? currentActivity;
  final String? currentCourse;
  final String? currentSection;
  final DateTime? mutedUntil;
  final bool isBlocked;
  final String? blockReason;
  final int totalMessages;
  final int deletedMessages;
  final int sharedIpNimCount;
  final List<AdminSharedIpAccount> sharedIpAccounts;
  final List<String> riskFlags;
  final DateTime? createdAt;

  const AdminUserDetailData({
    required this.id,
    required this.nim,
    required this.name,
    required this.role,
    this.prodi,
    this.fakultas,
    this.semester,
    this.kelas,
    this.shift,
    this.studentStatus,
    this.emailMasked,
    this.phoneMasked,
    this.deviceModel,
    this.appVersion,
    this.lastIp,
    this.biodataVerified = false,
    this.isOnline = false,
    this.presenceState = 'offline',
    this.lastSeenAt,
    this.currentActivity,
    this.currentCourse,
    this.currentSection,
    this.mutedUntil,
    this.isBlocked = false,
    this.blockReason,
    this.totalMessages = 0,
    this.deletedMessages = 0,
    this.sharedIpNimCount = 0,
    this.sharedIpAccounts = const [],
    this.riskFlags = const [],
    this.createdAt,
  });

  bool get isAdmin => role.toLowerCase() == 'admin';
  bool get isMuted =>
      mutedUntil != null && mutedUntil!.isAfter(DateTime.now().toUtc());
  bool get hasRiskFlags => riskFlags.isNotEmpty;

  factory AdminUserDetailData.fromJson(Map<String, dynamic> json) {
    final rawAccounts = (json['shared_ip_accounts'] as List?) ?? const [];
    final rawFlags = (json['risk_flags'] as List?) ?? const [];
    return AdminUserDetailData(
      id: _parseInt(json['id']) ?? 0,
      nim: (json['nim'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      role: (json['role'] ?? 'user').toString(),
      prodi: json['prodi']?.toString(),
      fakultas: json['fakultas']?.toString(),
      semester: json['semester']?.toString(),
      kelas: json['kelas']?.toString(),
      shift: json['shift']?.toString(),
      studentStatus: json['student_status']?.toString(),
      emailMasked: json['email_masked']?.toString(),
      phoneMasked: json['phone_masked']?.toString(),
      deviceModel: json['device_model']?.toString(),
      appVersion: json['app_version']?.toString(),
      lastIp: json['last_ip']?.toString(),
      biodataVerified: _parseBool(json['biodata_verified']),
      isOnline: _parseBool(json['is_online']),
      presenceState: (json['presence_state'] ?? 'offline').toString(),
      lastSeenAt: _parseUtcDate(json['last_seen_at']),
      currentActivity: json['current_activity']?.toString(),
      currentCourse: json['current_course']?.toString(),
      currentSection: json['current_section']?.toString(),
      mutedUntil: _parseUtcDate(json['muted_until']),
      isBlocked: _parseBool(json['is_blocked']),
      blockReason: json['block_reason']?.toString(),
      totalMessages: _parseInt(json['total_messages']) ?? 0,
      deletedMessages: _parseInt(json['deleted_messages']) ?? 0,
      sharedIpNimCount: _parseInt(json['shared_ip_nim_count']) ?? 0,
      sharedIpAccounts: rawAccounts
          .whereType<Map>()
          .map((m) => AdminSharedIpAccount.fromJson(m.cast<String, dynamic>()))
          .toList(growable: false),
      riskFlags: rawFlags.map((e) => e.toString()).toList(growable: false),
      createdAt: _parseUtcDate(json['created_at']),
    );
  }
}

class ChatMessageReader {
  final int userId;
  final String nim;
  final String name;
  final String role;
  final DateTime? readAt;

  const ChatMessageReader({
    required this.userId,
    required this.nim,
    required this.name,
    required this.role,
    this.readAt,
  });

  bool get isAdmin => role.toLowerCase() == 'admin';

  factory ChatMessageReader.fromJson(Map<String, dynamic> json) {
    return ChatMessageReader(
      userId: _parseInt(json['id']) ?? 0,
      nim: (json['nim'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      role: (json['role'] ?? 'user').toString(),
      readAt: _parseUtcDate(json['read_at']),
    );
  }
}
