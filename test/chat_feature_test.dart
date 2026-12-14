import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/features/ai_assistant/domain/models/ai_model_config.dart';
import 'package:unpam_mobile/features/chat/domain/models/chat_models.dart';
import 'package:unpam_mobile/features/portal/presentation/widgets/portal_bottom_nav.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

void main() {
  test('ChatRoomModel and ChatMessageModel parse API JSON cleanly', () {
    final room = ChatRoomModel.fromJson({
      'id': 2,
      'type': 'dm',
      'owner_nim': '241011750001',
      'owner_name': 'Budi Santoso',
      'title': 'Chat Admin (Budi Santoso)',
      'last_message_preview': 'Halo min',
      'last_message_at': '2026-12-13 02:30:00',
    });

    expect(room.id, 2);
    expect(room.isDm, isTrue);
    expect(room.isGroup, isFalse);
    expect(room.ownerNim, '241011750001');
    expect(room.lastMessageAt, isNotNull);

    final msg = ChatMessageModel.fromJson({
      'id': 15,
      'room_id': 2,
      'sender_id': 1,
      'sender_nim': '241011750099',
      'sender_name': 'Admin',
      'sender_role': 'admin',
      'content': 'Mengirim API Key GEMINI',
      'message_type': 'api_key_grant',
      'metadata_json':
          '{"provider_id":"gemini","api_key":"AIzaSyTestKey12345678","note":"Kuota tugas"}',
      'is_deleted': 0,
      'created_at': '2026-12-13 02:35:00',
    });

    expect(msg.isAdminSender, isTrue);
    expect(msg.isApiKeyGrant, isTrue);
    expect(msg.apiKeyGrant?.resolveProvider(), AiProviderType.gemini);
    expect(msg.apiKeyGrant?.maskedKey, 'AIza••••5678');
    expect(msg.apiKeyGrant?.note, 'Kuota tugas');
  });

  testWidgets('PortalBottomNav shows 5 tabs including Chat next to Profile', (
    tester,
  ) async {
    int? selected;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          bottomNavigationBar: PortalBottomNav(
            currentIndex: 0,
            onDestinationSelected: (idx) => selected = idx,
          ),
        ),
      ),
    );

    expect(PortalBottomNav.tabs.length, 5);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);

    await tester.tap(find.text('Chat'));
    await tester.pump();
    expect(selected, 4);
  });

  test('ChatMessageModel parses document payload and round-trips cleanly', () {
    final docMsg = ChatMessageModel.fromJson({
      'id': 88,
      'room_id': 1,
      'sender_id': 5,
      'sender_nim': '20240001',
      'sender_name': 'Siti',
      'sender_role': 'user',
      'content': 'Materi Pertemuan 6',
      'message_type': 'document',
      'metadata_json': {
        'filename': '0123456789abcdef0123456789abcdef.pdf',
        'original_name': 'Pertemuan_6.pdf',
        'mime': 'application/pdf',
        'size_bytes': 153600,
      },
      'is_deleted': 0,
      'created_at': '2026-12-14 04:00:00',
    });

    expect(docMsg.isDocumentMessage, isTrue);
    expect(docMsg.documentPayload?.originalName, 'Pertemuan_6.pdf');
    expect(docMsg.documentPayload?.extensionLabel, 'PDF');
    expect(docMsg.documentPayload?.formattedSize, '150 KB');

    final roundTrip = ChatMessageModel.fromJson(docMsg.toJson());
    expect(roundTrip.isDocumentMessage, isTrue);
    expect(roundTrip.documentPayload?.originalName, 'Pertemuan_6.pdf');
  });
}
