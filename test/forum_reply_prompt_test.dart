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

  test(
    'MentariNativeForumScreen.groupPosts groups nested student and lecturer replies under their root post',
    () {
      final root1 = MentariForumPostModel(
        id: 'p1',
        authorName: 'Mahasiswa A',
        authorNim: '241011750001',
        content: 'Jawaban diskusi Mahasiswa A',
        createdAt: DateTime(2026, 12, 6, 10, 0),
        replyLevel: 1,
      );
      final child1 = MentariForumPostModel(
        id: 'p2',
        authorName: 'Mahasiswa B',
        authorNim: '241011750002',
        content: 'Setuju dengan Mahasiswa A',
        createdAt: DateTime(2026, 12, 6, 10, 5),
        parentId: 'p1',
        replyLevel: 2,
      );
      final lecturerReply = MentariForumPostModel(
        id: 'p3',
        authorName: 'Dosen Pengampu',
        authorNim: '',
        content: 'Penjelasan sudah tepat.',
        createdAt: DateTime(2026, 12, 6, 10, 10),
        parentId: 'p1',
        replyLevel: 2,
        isLecturer: true,
      );
      final root2 = MentariForumPostModel(
        id: 'p4',
        authorName: 'Mahasiswa C',
        authorNim: '241011750003',
        content: 'Jawaban diskusi Mahasiswa C',
        createdAt: DateTime(2026, 12, 6, 10, 15),
        replyLevel: 1,
      );

      final groups = MentariNativeForumScreen.groupPosts([
        root1,
        child1,
        lecturerReply,
        root2,
      ]);

      expect(groups.length, 2);
      expect(groups[0].root.id, 'p1');
      expect(groups[0].children.map((c) => c.id).toList(), ['p2', 'p3']);
      expect(groups[0].children.any((c) => c.isLecturer), isTrue);
      expect(groups[1].root.id, 'p4');
      expect(groups[1].children, isEmpty);
    },
  );
}
