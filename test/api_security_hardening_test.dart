import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/core/utils/api_path_utils.dart';

void main() {
  group('ApiPathUtils Security Hardening Tests', () {
    test('Encodes path traversal and query/fragment metacharacters', () {
      expect(
        ApiPathUtils.segment(' ../admin?x=1#frag '),
        '..%2Fadmin%3Fx%3D1%23frag',
      );
      expect(ApiPathUtils.segment('2025/01'), '2025%2F01');
      expect(ApiPathUtils.segment('abc-123_DEF'), 'abc-123_DEF');
    });

    test('Throws ArgumentError when path segment is empty or whitespace', () {
      expect(() => ApiPathUtils.segment('   '), throwsArgumentError);
      expect(() => ApiPathUtils.segment(''), throwsArgumentError);
    });
  });
}
