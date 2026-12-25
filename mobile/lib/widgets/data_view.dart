import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/routes.dart';
import '../core/theme/theme.dart';
import '../services/api_exception.dart';
import 'api_errors.dart';
import 'feedback_state.dart';

/// The loading, error and data state of a screen or section (docs/05, Durumlar).
///
/// Data that is already there stays when loading it again fails. There are two
/// exceptions: after a 403 the user may not see it any more, and after a 404 the screen
/// leaves to [list], if there is one.
class DataView<T> extends StatefulWidget {
  const DataView({
    super.key,
    required this.value,
    required this.errorTitle,
    required this.onRetry,
    required this.builder,
    this.frame,
    this.loadingCards = 1,
    this.list = AppRoutes.servers,
  });

  final AsyncValue<T> value;

  /// For example "Sunucular yüklenemedi" (docs/17).
  final String errorTitle;
  final VoidCallback onRetry;

  /// Also draws the empty state, which differs per screen.
  final Widget Function(BuildContext context, T data) builder;

  /// Puts the loading or error state into the page. For a page that [builder] draws as a
  /// whole; a section needs none.
  final Widget Function(Widget state)? frame;

  /// Skeleton cards while loading.
  final int loadingCards;

  /// `null` for a section that the rest of the screen does not depend on: it shows a 404
  /// like any other error.
  final String? list;

  /// Whether [value] is shown, and not the loading or error state. For controls of the
  /// page that are outside of this widget.
  static bool shows(AsyncValue<Object?> value) =>
      value.hasValue &&
      switch (_errorOf(value)?.code) {
        ApiErrorCode.notFound || ApiErrorCode.forbidden => false,
        _ => true,
      };

  static ApiException? _errorOf(AsyncValue<Object?> value) =>
      switch (value.error) {
        final error? =>
          findApiException(error) ?? const ApiException.unreadable(),
        null => null,
      };

  @override
  State<DataView<T>> createState() => _DataViewState<T>();
}

class _DataViewState<T> extends State<DataView<T>> {
  ApiException? get _error => DataView._errorOf(widget.value);

  bool get _isGone =>
      widget.list != null && _error?.code == ApiErrorCode.notFound;

  @override
  void initState() {
    super.initState();
    if (_isGone) _leave();
  }

  @override
  void didUpdateWidget(DataView<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isGone && widget.value.error != oldWidget.value.error) _leave();
  }

  void _leave() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    if (widget.list case final list?) leaveToList(context, list);
  });

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final error = _error;
    if (DataView.shows(value)) {
      return widget.builder(context, value.requireValue);
    }
    final state = error == null || (value.isLoading && !value.hasValue)
        ? _loading()
        : FeedbackState.error(
            title: widget.errorTitle,
            message: error.message,
            onRetry: widget.onRetry,
          );
    return widget.frame?.call(state) ?? state;
  }

  Widget _loading() => widget.loadingCards == 1
      ? const FeedbackState.loading()
      : Column(
          spacing: AppSpacing.s16,
          children: [
            for (var i = 0; i < widget.loadingCards; i++)
              // A screen reader says it once.
              ExcludeSemantics(
                excluding: i > 0,
                child: const FeedbackState.loading(),
              ),
          ],
        );
}
