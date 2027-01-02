import 'package:flutter/services.dart';

/// Keeps the network of the app while another one is in front, for two minutes at most. See
/// `TerminalService.kt`.
class BackgroundConnection {
  const BackgroundConnection();

  static const _channel = MethodChannel('serverhelm/background_connection');

  Future<void> set({required bool keep}) async {
    try {
      await _channel.invokeMethod<void>('set', keep);
    } on MissingPluginException {
      // Not on Android.
    }
  }
}
