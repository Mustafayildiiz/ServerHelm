import 'package:flutter/services.dart';

/// Whether Android may show notifications of the app. See MainActivity.kt.
class NotificationPermission {
  const NotificationPermission();

  static const _channel = MethodChannel('serverhelm/notifications');

  /// False when the user turned off the app or its alerts. A phone that does not answer
  /// counts as allowed, so that nobody is sent to the settings for nothing.
  Future<bool> isAllowed() => _call('isAllowed', otherwise: true);

  /// Shows the question of Android 13 and later. Android answers by itself after the
  /// user has said no twice.
  Future<bool> ask() => _call('askPermission', otherwise: false);

  /// Opens the page of the app in the settings of the phone.
  Future<bool> openSettings() => _call('openSettings', otherwise: false);

  Future<bool> _call(String method, {required bool otherwise}) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? otherwise;
    } on MissingPluginException {
      return otherwise;
    } on PlatformException {
      return otherwise;
    }
  }
}
