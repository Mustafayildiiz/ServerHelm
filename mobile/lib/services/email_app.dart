import 'package:flutter/services.dart';

/// Opens the inbox of the default mail app, see `MainActivity.kt`. A `mailto:` link
/// would open an empty message instead.
class EmailApp {
  const EmailApp();

  static const _channel = MethodChannel('serverhelm/email_app');

  Future<bool> isAvailable() => _call('isAvailable');

  /// Returns `false` when there is no such app.
  Future<bool> open() => _call('open');

  Future<bool> _call(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
