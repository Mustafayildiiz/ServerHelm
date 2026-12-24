import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import '../services/api_exception.dart';
import 'api_errors.dart';

/// Loads the data of a screen again (docs/05, Yenileme): when pulled down, when the app
/// comes back to the front, and at a fixed interval while the screen is visible.
///
/// Nothing is loaded while the app is in the background, another page covers the screen
/// or another destination is selected; that is made up for when it is visible again.
/// The first load is not part of this, the provider does it.
class AutoRefresh extends StatefulWidget {
  const AutoRefresh({
    super.key,
    required this.onRefresh,
    this.every,
    this.onResume = true,
    this.edgeOffset = 0,
    required this.child,
  });

  /// Interval of the lists and the server detail (docs/05, Yenileme).
  static const usual = Duration(seconds: 30);

  /// Usually `() => ref.refresh(provider.future)`.
  final Future<void> Function() onRefresh;

  /// Interval, `null` for screens without one.
  final Duration? every;

  /// Whether coming back to the front refreshes. Off for the service detail.
  final bool onResume;

  /// Top padding of the page, so that the spinner appears below the top bar.
  final double edgeOffset;

  /// A scroll view that can always be pulled (`AlwaysScrollableScrollPhysics`).
  final Widget child;

  @override
  State<AutoRefresh> createState() => _AutoRefreshState();
}

class _AutoRefreshState extends State<AutoRefresh> {
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  Future<void>? _running;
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
  void didUpdateWidget(AutoRefresh oldWidget) {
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

  void _update() {
    if (!_inFront || _onScreen != true) return _stop();
    if (_isDue) {
      _isDue = false;
      // Providers must not change while widgets are built.
      scheduleMicrotask(_refreshQuietly);
    }
    if (widget.every case final every?) {
      _timer ??= Timer.periodic(every, (_) => _refreshQuietly());
    }
  }

  /// Runs [AutoRefresh.onRefresh], or joins a run that has not ended yet. Returns why
  /// it failed.
  Future<ApiException?> _refresh() async {
    try {
      await (_running ??= widget.onRefresh().whenComplete(
        () => _running = null,
      ));
      return null;
    } on Exception catch (error) {
      final known = findApiException(error);
      if (known == null) rethrow;
      return known;
    }
  }

  /// Errors are left to the provider and `DataView`, which keeps the data.
  Future<void> _refreshQuietly() async {
    if (mounted) await _refresh();
  }

  Future<void> _pull() async {
    final error = await _refresh();
    if (error == null || !mounted) return;
    // `DataView` handles these two.
    if (error.code case ApiErrorCode.notFound || ApiErrorCode.forbidden) return;
    showApiError(context, error);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return RefreshIndicator(
      onRefresh: _pull,
      edgeOffset: widget.edgeOffset,
      color: colors.accent,
      backgroundColor: colors.raised,
      child: widget.child,
    );
  }
}
