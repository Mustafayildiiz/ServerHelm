import 'package:flutter/material.dart';

import '../core/strings.dart';
import '../core/theme/theme.dart';
import 'app_button.dart';
import 'list_group.dart';

/// `State/Feedback`: the loading, empty and error state of every data screen.
class FeedbackState extends StatelessWidget {
  const FeedbackState.loading({super.key})
    : _kind = _FeedbackKind.loading,
      icon = null,
      title = null,
      message = null,
      actionLabel = null,
      onAction = null;

  /// [actionLabel] and [onAction] are optional and belong together.
  const FeedbackState.empty({
    super.key,
    required IconData this.icon,
    required String this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  }) : _kind = _FeedbackKind.empty;

  const FeedbackState.error({
    super.key,
    required String this.title,
    required String this.message,
    required VoidCallback onRetry,
  }) : _kind = _FeedbackKind.error,
       icon = AppIcons.xCircle,
       actionLabel = Strings.retry,
       onAction = onRetry;

  final _FeedbackKind _kind;
  final IconData? icon;
  final String? title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(AppSpacing.s32),
      child: Semantics(
        liveRegion: true,
        container: true,
        explicitChildNodes: true,
        child: SizedBox(
          width: double.infinity,
          child: Column(
            spacing: AppSpacing.s16,
            children: _kind == _FeedbackKind.loading
                ? _loading(context)
                : _message(context),
          ),
        ),
      ),
    );
  }

  List<Widget> _loading(BuildContext context) {
    final colors = context.colors;
    return [
      for (final width in _skeletonWidths)
        FractionallySizedBox(
          widthFactor: width,
          child: Container(
            height: AppSizes.skeletonLine,
            decoration: BoxDecoration(
              color: colors.raised,
              borderRadius: AppRadii.r8,
            ),
          ),
        ),
      Text(
        Strings.loading,
        style: AppText.footnote.copyWith(color: colors.textSecondary),
      ),
    ];
  }

  List<Widget> _message(BuildContext context) {
    final colors = context.colors;
    final failed = _kind == _FeedbackKind.error;
    return [
      Container(
        width: AppSizes.feedbackIcon,
        height: AppSizes.feedbackIcon,
        decoration: BoxDecoration(
          color: failed ? colors.errorBg : colors.raised,
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: AppSizes.iconLarge,
          color: failed ? colors.error : colors.textSecondary,
        ),
      ),
      Text(title!, style: AppText.headline, textAlign: TextAlign.center),
      if (message case final message?)
        Text(
          message,
          textAlign: TextAlign.center,
          style: AppText.callout.copyWith(color: colors.textSecondary),
        ),
      if (onAction != null && actionLabel != null)
        AppButton.secondary(
          label: actionLabel!,
          onPressed: onAction,
          expand: false,
        ),
    ];
  }

  /// Share of the width taken by each skeleton line.
  static const _skeletonWidths = [0.9, 0.75, 0.6];
}

enum _FeedbackKind { loading, empty, error }
