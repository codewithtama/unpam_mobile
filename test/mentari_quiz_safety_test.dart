import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unpam_mobile/core/services/storage_service.dart';
import 'package:unpam_mobile/features/mentari/data/mentari_service.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_interactive_models.dart';
import 'package:unpam_mobile/features/mentari/domain/models/mentari_module_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('MentariQuizQuestionModel.fromJson mengekstrak imageUrls dari HTML', () {
    final q = MentariQuizQuestionModel.fromJson({
      'id': 'q1',
      'sort': 1,
      'deskripsi':
          '<p>Perhatikan grafik berikut:</p><img src="/uploads/soal/grafik1.png" /><img src="https://cdn.example.com/q2.jpg">',
      'list_jawaban': [
        {'id': 'o1', 'jawaban': 'A', 'sort': 1},
        {'id': 'o2', 'jawaban': 'B', 'sort': 2},
      ],
    });

    expect(q.imageUrls, [
      'https://mentari.unpam.ac.id/uploads/soal/grafik1.png',
      'https://cdn.example.com/q2.jpg',
    ]);
  });

  test('isQuizMutationAccepted menolak payload error terselubung di HTTP 200', () {
    expect(MentariService.isQuizMutationAccepted({'status': false}), isFalse);
    expect(MentariService.isQuizMutationAccepted({'success': false}), isFalse);
    expect(
      MentariService.isQuizMutationAccepted({'error': 'Waktu habis'}),
      isFalse,
    );
    expect(
      MentariService.isQuizMutationAccepted('{"status": false}'),
      isFalse,
    );

    expect(MentariService.isQuizMutationAccepted({'status': true}), isTrue);
    expect(MentariService.isQuizMutationAccepted(null), isTrue);
    expect(MentariService.isQuizMutationAccepted(''), isTrue);
  });

  test('submitQuizAndFetchGrade menolak submit kosong agar nilai tidak menjadi 0', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.getInstance();
    final service = MentariService(storage);
    const module = MentariModuleModel(
      id: 1,
      rawId: 'sub_123',
      name: 'Pretest',
      type: MentariModuleType.quiz,
      url: 'https://mentari.unpam.ac.id/quiz/123',
    );

    expect(
      () => service.submitQuizAndFetchGrade(module, const {}),
      throwsA(isA<MentariAuthException>()),
    );
  });
}
