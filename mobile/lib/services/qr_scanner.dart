import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';

import '../core/strings.dart';

/// Reads QR codes with the camera. Tests replace it.
abstract interface class QrScanner {
  /// Whether the user allows the camera. Does not ask.
  Future<bool> isAllowed();

  /// Asks for the camera where Android still shows the question, and returns whether it
  /// is allowed now.
  Future<bool> askPermission();

  /// Opens the page of the app in the Android settings.
  Future<void> openSettings();

  /// The picture of the camera. The camera runs as long as this widget exists, so build
  /// it only when the camera is allowed. [onRead] gets the content of a code again and
  /// again while the camera sees it.
  Widget preview({required ValueChanged<String> onRead});
}

/// The permission is handled in `MainActivity.kt`, the picture by a package that reads
/// the code on the device.
class CameraQrScanner implements QrScanner {
  const CameraQrScanner();

  static const _channel = MethodChannel('serverhelm/camera');

  @override
  Future<bool> isAllowed() => _call('isAllowed');

  @override
  Future<bool> askPermission() => _call('askPermission');

  @override
  Future<void> openSettings() => _call('openSettings');

  @override
  Widget preview({required ValueChanged<String> onRead}) =>
      _CameraPreview(onRead: onRead);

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

class _CameraPreview extends StatefulWidget {
  const _CameraPreview({required this.onRead});

  final ValueChanged<String> onRead;

  @override
  State<_CameraPreview> createState() => _CameraPreviewState();
}

class _CameraPreviewState extends State<_CameraPreview> {
  static const _viewKey = ValueKey('camera');

  @override
  Widget build(BuildContext context) => QRView(
    key: _viewKey,
    formatsAllowed: const [BarcodeFormat.qrcode],
    cameraErrorMessage: Strings.errorInternal,
    cameraRetryLabel: Strings.retry,
    // The view closes this stream and the camera when it goes away.
    onQRViewCreated: (controller) =>
        controller.scannedDataStream.listen((barcode) {
          if (barcode.code case final code? when mounted) widget.onRead(code);
        }),
  );
}
