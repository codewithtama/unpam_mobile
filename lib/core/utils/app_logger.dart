import 'package:flutter/foundation.dart';

/// Centralized lightweight logger for non-fatal and recovered errors.
/// Emits contextual warnings only in debug/profile builds so production
/// remains quiet while developers retain full diagnostic visibility.
abstract final class AppLogger {
  static void warn(
    String tag,
    Object error, {
    String? context,
    StackTrace? stackTrace,
  }) {
    if (!kDebugMode) return;
    final prefix = context == null || context.isEmpty
        ? '[$tag]'
        : '[$tag:$context]';
    debugPrint('$prefix $error');
    if (stackTrace != null) {
      debugPrintStack(label: prefix, stackTrace: stackTrace, maxFrames: 4);
    }
  }
}
