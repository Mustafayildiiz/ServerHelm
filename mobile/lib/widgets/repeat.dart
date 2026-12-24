import 'dart:async';

import 'package:flutter/widgets.dart';

/// Calls [onTick] at a fixed interval while the page is visible.
///
/// Nothing is called while the app is in the background, another page covers this one or
/// another destination is selected; that is made up for when it is visible again.
class Repeat extends StatefulWidget {
  const Repeat({
    super.key,
    required this.every,
    this.onResume = true,
    required this.onTick,
    required this.child,
  });

  /// `null` for no interval.
  final Duration? every;

  /// Whether coming back to the front calls [onTick], also without an interval.
  final bool onResume;
  final VoidCallback onTick;
  final Widget child;

  @override
  State<Repeat> createState() => _RepeatState();
}

class _RepeatState extends State<Repeat> {
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  bool _inFront = true;

  /// `null` until the first build.
  bool? _onScreen;
  bool _isDue = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _inFront = false;
        _update();
      },
      onShow: () {
        _inFront = true;
        if (widget.onResume) _isDue = true;
        _update();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Off for pages below another one and for destinations that are not selected.
    final onScreen = TickerMode.valuesOf(context).enabled;
    if (onScreen && _onScreen == false && widget.every != null) _isDue = true;
    _onScreen = onScreen;
    _update();
  }

  @override
  void didUpdateWidget(Repeat oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.every == widget.every) return;
    _stop();
    _update();
  }

  @override
  void dispose() {
    _stop();
    _lifecycle.dispose();
    super.dispose();
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _tick() {
    if (mounted) widget.onTick();
  }

  void _update() {
    if (!_inFront || _onScreen != true) return _stop();
    if (_isDue) {
      _isDue = false;
      // Providers must not change while widgets are built.
      scheduleMicrotask(_tick);
    }
    if (widget.every case final every?) {
      _timer ??= Timer.periodic(every, (_) => _tick());
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
