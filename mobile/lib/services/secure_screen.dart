import 'package:flutter/services.dart';

/// Keeps what is on the screen out of screenshots and of the list of recent apps, see
/// `MainActivity.kt`.
class SecureScreen {
  const SecureScreen();

  static const _channel = MethodChannel('serverhelm/secure_screen');

  Future<void> set({required bool secure}) async {
    try {
      await _channel.invokeMethod<void>('set', secure);
    } on MissingPluginException {
      // Not on Android.
    }
  }
}
