import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/wait.dart';
import '../providers/app_providers.dart';

/// Rebuilds once per second while [wait] runs.
class Countdown extends ConsumerStatefulWidget {
  const Countdown({super.key, required this.wait, required this.builder});

  final Wait? wait;

  /// Gets the time left, `null` when there is nothing to wait for.
  final Widget Function(BuildContext context, Duration? left) builder;

  @override
  ConsumerState<Countdown> createState() => _CountdownState();
}

class _CountdownState extends ConsumerState<Countdown> {
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  Duration? _left;

  @override
  void initState() {
    super.initState();
    // Timers stand still while the phone sleeps.
    _lifecycle = AppLifecycleListener(onResume: () => setState(_update));
    _update();
  }

  @override
  void didUpdateWidget(Countdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.wait != widget.wait) _update();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _update() {
    _timer?.cancel();
    final left = widget.wait?.left(ref.read(clockProvider)()) ?? Duration.zero;
    if (left == Duration.zero) {
      _left = null;
      return;
    }
    _left = left;
    // Until the shown second is over.
    final part = left.inMicroseconds % Duration.microsecondsPerSecond;
    _timer = Timer(
      part == 0 ? const Duration(seconds: 1) : Duration(microseconds: part),
      () => setState(_update),
    );
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _left);
}
