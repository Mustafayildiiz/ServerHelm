import 'package:flutter/services.dart';

/// Hands a text to another app through the share sheet of Android, see
/// `MainActivity.kt`.
class ShareSheet {
  const ShareSheet();

  static const _channel = MethodChannel('serverhelm/share');

  /// Returns `false` when the sheet could not be opened. [text] may hold a secret, so
  /// the reason is not passed on.
  Future<bool> open(String text) async {
    try {
      return await _channel.invokeMethod<bool>('open', text) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
