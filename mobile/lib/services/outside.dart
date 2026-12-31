import 'package:flutter/services.dart';

/// Opens web pages and the mail app, see `MainActivity.kt`.
class Outside {
  const Outside();

  static const _channel = MethodChannel('serverhelm/outside');

  /// [address] starts with `https:` or `mailto:`. Returns `false` when no app opens it.
  Future<bool> open(String address) async =>
      await _call<bool>('open', address) ?? false;

  /// For example "15", `null` when the phone does not say.
  Future<String?> androidVersion() => _call<String>('androidVersion');

  Future<T?> _call<T>(String method, [String? argument]) async {
    try {
      return await _channel.invokeMethod<T>(method, argument);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
