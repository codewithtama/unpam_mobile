/// Helpers for safely encoding dynamic path segments in REST API requests
/// to prevent client-side path traversal or parameter pollution.
abstract final class ApiPathUtils {
  /// Trims and percent-encodes a single URL path segment.
  /// Throws [ArgumentError] if the trimmed value is empty.
  static String segment(String raw, {String name = 'segment'}) {
    final clean = raw.trim();
    if (clean.isEmpty) {
      throw ArgumentError.value(raw, name, 'Path segment cannot be empty');
    }
    return Uri.encodeComponent(clean);
  }
}
