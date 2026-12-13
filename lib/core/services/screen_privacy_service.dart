import 'package:flutter/services.dart';

class ScreenPrivacyService {
  ScreenPrivacyService._();

  static const MethodChannel _channel =
      MethodChannel('com.unpam.mobile.lms/privacy');

  static Future<void> setSecureScreen(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>(
        'setSecureScreen',
        {'enabled': enabled},
      );
    } on MissingPluginException {
      // Ignored in unit/widget tests or non-Android platforms.
    } catch (_) {}
  }
}
