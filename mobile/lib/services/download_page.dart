import 'package:flutter/services.dart';

/// Opens the address of the newest APK in the browser, see `MainActivity.kt`.
///
/// The address is fixed there, so that no message and no answer can lead elsewhere.
class DownloadPage {
  const DownloadPage();

  static const _channel = MethodChannel('serverhelm/download');

  /// Returns `false` when no app could open it.
  Future<bool> open() async {
    try {
      return await _channel.invokeMethod<bool>('open') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
