import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/routes.dart';
import '../services/api_exception.dart';
import 'api_errors.dart';
import 'feedback_state.dart';

/// The loading, error and data state of a screen or section (docs/05, Durumlar).
///
/// Data that is already there stays when loading it again fails. There are two
/// exceptions: after a 403 the user may not see it any more, and after a 404 the screen
/// leaves to [list].
class DataView<T> extends StatefulWidget {
  const DataView({
    super.key,
    required this.value,
    required this.errorTitle,
    required this.onRetry,
    required this.builder,
    this.list = AppRoutes.servers,
  });

  final AsyncValue<T> value;

  /// For example "Sunucular yüklenemedi" (docs/17).
  final String errorTitle;
  final VoidCallback onRetry;

  /// Also draws the empty state, which differs per screen.
  final Widget Function(BuildContext context, T data) builder;
  final String list;

  @override
  State<DataView<T>> createState() => _DataViewState<T>();
}

class _DataViewState<T> extends State<DataView<T>> {
  ApiException? get _error => switch (widget.value.error) {
    final error? => findApiException(error) ?? const ApiException.unreadable(),
    null => null,
  };

  bool get _isGone => _error?.code == ApiErrorCode.notFound;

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
    if (mounted) leaveToList(context, widget.list);
  });

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final error = _error;
    final denied = _isGone || error?.code == ApiErrorCode.forbidden;
    if (value.hasValue && !denied) {
      return widget.builder(context, value.requireValue);
    }
    if (error == null || (value.isLoading && !value.hasValue)) {
      return const FeedbackState.loading();
    }
    return FeedbackState.error(
      title: widget.errorTitle,
      message: error.message,
      onRetry: widget.onRetry,
    );
  }
}
