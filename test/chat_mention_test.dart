import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/features/chat/domain/models/chat_models.dart';
import 'package:unpam_mobile/features/chat/presentation/widgets/mention_text_controller.dart';

void main() {
  group('MentionTextEditingController.extractMentionQuery', () {
    test('ignores email addresses without word boundary', () {
      expect(
        MentionTextEditingController.extractMentionQuery(
          'kirim ke budi@student.unpam.ac.id',
          33,
        ),
        isNull,
      );
    });

    test('triggers on @ at start or after whitespace and supports multi-word', () {
      expect(MentionTextEditingController.extractMentionQuery('@', 1), '');
      expect(
        MentionTextEditingController.extractMentionQuery('halo @budi san', 14),
        'budi san',
      );
      expect(
        MentionTextEditingController.extractMentionQuery(
          'halo @satu dua tiga empat',
          25,
        ),
        isNull,
      );
    });
  });

  group('MentionTextEditingController behavior', () {
    test('insertMention replaces query, tracks activeMentions, and atomic backspace deletes whole token', () {
      final controller = MentionTextEditingController();
      controller.value = const TextEditingValue(
        text: 'Halo @budi',
        selection: TextSelection.collapsed(offset: 10),
      );

      controller.insertMention(
        const ChatMentionCandidate(
          userId: 5,
          nim: '202410101',
          name: 'Budi Santoso',
        ),
      );

      expect(controller.text, 'Halo @Budi Santoso ');
      expect(controller.activeMentions.length, 1);
      expect(controller.activeMentions.first.name, 'Budi Santoso');

      // Simulate backspace right after '@Budi Santoso' (removing trailing space first)
      controller.value = const TextEditingValue(
        text: 'Halo @Budi Santoso',
        selection: TextSelection.collapsed(offset: 18),
      );
      // Now backspace at end of '@Budi Santoso' should delete entire '@Budi Santoso'
      controller.value = const TextEditingValue(
        text: 'Halo @Budi Santos',
        selection: TextSelection.collapsed(offset: 17),
      );

      expect(controller.text, 'Halo ');
      expect(controller.activeMentions, isEmpty);
      controller.dispose();
    });

    testWidgets('buildTextSpan highlights multi-word mention cleanly', (tester) async {
      final controller = MentionTextEditingController(
        mentionColor: Colors.blue,
      );
      controller.value = const TextEditingValue(
        text: '@bu',
        selection: TextSelection.collapsed(offset: 3),
      );
      controller.insertMention(
        const ChatMentionCandidate(
          userId: 5,
          nim: '202410101',
          name: 'Budi Santoso',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) {
                final span = controller.buildTextSpan(
                  context: ctx,
                  style: const TextStyle(color: Colors.black),
                  withComposing: false,
                );
                expect(span.children, isNotNull);
                expect(
                  span.children!
                      .whereType<TextSpan>()
                      .any((s) => s.text == '@Budi Santoso'),
                  isTrue,
                );
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      controller.dispose();
    });
  });

  group('ChatMessageModel mentions', () {
    test('parses metadata.mentions and detects mentionsUser & isEveryone', () {
      final msg = ChatMessageModel.fromJson({
        'id': 100,
        'room_id': 1,
        'sender_id': 2,
        'sender_nim': '20240002',
        'sender_name': 'Ani',
        'sender_role': 'user',
        'content': 'Halo @Budi Santoso cek tugas',
        'message_type': 'text',
        'metadata_json': {
          'mentions': [
            {'user_id': 5, 'nim': '202410101', 'name': 'Budi Santoso'},
          ],
        },
        'created_at': '2026-12-14T04:00:00Z',
      });

      expect(msg.mentions.length, 1);
      expect(msg.mentions.first.name, 'Budi Santoso');
      expect(msg.mentionsUser(userId: 5), isTrue);
      expect(msg.mentionsUser(nim: '202410101'), isTrue);
      expect(msg.mentionsUser(userId: 99, nim: '999', name: 'Other'), isFalse);

      final everyoneMsg = ChatMessageModel.fromJson({
        'id': 101,
        'room_id': 1,
        'sender_id': 1,
        'sender_nim': 'admin',
        'sender_name': 'Admin',
        'sender_role': 'admin',
        'content': '@semua harap kumpul',
        'message_type': 'text',
        'metadata_json': {
          'mentions': [
            {'nim': '', 'name': 'semua', 'is_everyone': true},
          ],
        },
        'created_at': '2026-12-14T04:01:00Z',
      });
      expect(everyoneMsg.mentionsUser(userId: 999), isTrue);
    });
  });
}
