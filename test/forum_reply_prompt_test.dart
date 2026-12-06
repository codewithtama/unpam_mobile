import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/ai_assistant/data/ai_service.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_interactive_models.dart';
import 'package:unpam_mobile/features/mentari/presentation/screens/mentari_native_forum_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Peer forum reply fallback does not use rigid "Izin menanggapi pendapat dari rekan" template',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.getInstance();
      final aiService = AiService(storage);

      final reply = await aiService.askRawLlm(
        systemPrompt: 'Berdiskusi aktif di forum kelas Mentari.',
        userPrompt:
            'Mata Kuliah: JARINGAN KOMPUTER\nPendapat Teman Sekelas (ARIEF ALIFIAN):\n"""Topologi star lebih mudah dirawat."""',
      );

      expect(
        reply.toLowerCase(),
        isNot(contains('izin menanggapi pendapat dari rekan')),
      );
      expect(
        reply.toLowerCase(),
        isNot(contains('saya setuju dengan penjelasan yang diberikan')),
      );
      expect(reply, contains('ARIEF ALIFIAN'));
    },
  );

  test(
    'MentariNativeForumScreen.canReplyToPost disallows nested replies (replyLevel >= 2)',
    () {
      final rootPost = MentariForumPostModel(
        id: 'p1',
        authorName: 'Mahasiswa A',
        authorNim: '241011750001',
        content: 'Pendapat utama',
        createdAt: DateTime(2026, 12, 6, 10, 0),
        replyLevel: 1,
      );
      final nestedReply = MentariForumPostModel(
        id: 'p2',
        authorName: 'Mahasiswa B',
        authorNim: '241011750002',
        content: 'Menanggapi Mahasiswa A',
        createdAt: DateTime(2026, 12, 6, 10, 5),
        parentId: 'p1',
        replyLevel: 2,
      );

      expect(MentariNativeForumScreen.canReplyToPost(rootPost), isTrue);
      expect(MentariNativeForumScreen.canReplyToPost(nestedReply), isFalse);
    },
  );
}
