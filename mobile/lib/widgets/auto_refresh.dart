import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import '../services/api_exception.dart';
import 'api_errors.dart';
import 'repeat.dart';

/// Loads the data of a screen again (docs/05, Yenileme): when pulled down, when the app
/// comes back to the front, and at a fixed interval while the screen is visible.
///
/// Nothing is loaded while the screen is not visible, see [Repeat]. The first load is not part of this, the provider does it.
class AutoRefresh extends StatefulWidget {
  const AutoRefresh({
    super.key,
    required this.onRefresh,
    this.onPull,
    this.every,
    this.onResume = true,
    this.edgeOffset = 0,
    required this.child,
  });

  /// Interval of the lists and the server detail (docs/05, Yenileme).
  static const usual = Duration(seconds: 30);

  /// Usually `() => ref.refresh(provider.future)`.
  final Future<void> Function() onRefresh;

  /// Runs as well when the page is pulled down, for what is loaded less often.
  final VoidCallback? onPull;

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
  Future<void>? _running;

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
  Future<void> _refreshQuietly() => _refresh();

  Future<void> _pull() async {
    widget.onPull?.call();
    final error = await _refresh();
    if (error == null || !mounted) return;
    // `DataView` handles these two.
    if (error.code case ApiErrorCode.notFound || ApiErrorCode.forbidden) return;
    showApiError(context, error);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Repeat(
      every: widget.every,
      onResume: widget.onResume,
      onTick: _refreshQuietly,
      child: RefreshIndicator(
        onRefresh: _pull,
        edgeOffset: widget.edgeOffset,
        color: colors.accent,
        backgroundColor: colors.raised,
        child: widget.child,
      ),
    );
  }
}
