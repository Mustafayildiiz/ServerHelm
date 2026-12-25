import 'package:flutter/widgets.dart';

import '../services/api_exception.dart';
import 'feedback_state.dart';

/// The end of a list with further pages. Loads the next one as soon as it is built, which
/// is shortly before it comes into view.
///
/// After an [error] only the user tries again.
class LoadMore extends StatefulWidget {
  const LoadMore({
    super.key,
    required this.errorTitle,
    required this.isLoading,
    required this.error,
    required this.onLoad,
  });

  final String errorTitle;
  final bool isLoading;
  final ApiException? error;
  final VoidCallback onLoad;

  @override
  State<LoadMore> createState() => _LoadMoreState();
}

class _LoadMoreState extends State<LoadMore> {
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LoadMore oldWidget) {
    super.didUpdateWidget(oldWidget);
    _load();
  }

  void _load() {
    if (widget.isLoading || widget.error != null) return;
    // Providers must not change while widgets are built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onLoad();
    });
  }

  @override
  Widget build(BuildContext context) => switch (widget.error) {
    null => const FeedbackState.loading(),
    final error => FeedbackState.error(
      title: widget.errorTitle,
      message: error.message,
      onRetry: widget.onLoad,
    ),
  };
}
