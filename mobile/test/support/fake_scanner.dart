import 'package:flutter/widgets.dart';
import 'package:serverhelm/services/qr_scanner.dart';

/// A camera for tests: [see] holds a QR code in front of it.
class FakeScanner implements QrScanner {
  FakeScanner({this.allowed = false, this.grants = true});

  /// Whether Android gives the camera to the app now.
  bool allowed;

  /// What the user answers when asked.
  bool grants;

  int questions = 0;
  int settingsOpened = 0;

  /// How often the camera was started.
  int starts = 0;
  ValueChanged<String>? _onRead;

  bool get isRunning => _onRead != null;

  void see(String content) => _onRead!(content);

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Future<bool> askPermission() async {
    questions++;
    return allowed = allowed || grants;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Widget preview({required ValueChanged<String> onRead}) =>
      _FakePreview(this, onRead);
}

class _FakePreview extends StatefulWidget {
  const _FakePreview(this.scanner, this.onRead);

  final FakeScanner scanner;
  final ValueChanged<String> onRead;

  @override
  State<_FakePreview> createState() => _FakePreviewState();
}

class _FakePreviewState extends State<_FakePreview> {
  @override
  void initState() {
    super.initState();
    widget.scanner
      ..starts += 1
      .._onRead = widget.onRead;
  }

  @override
  void didUpdateWidget(_FakePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.scanner._onRead = widget.onRead;
  }

  @override
  void dispose() {
    widget.scanner._onRead = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
