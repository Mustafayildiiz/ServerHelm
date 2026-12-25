import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../app_page.dart';
import 'glass_surface.dart';

enum SnackbarKind {
  success(AppIcons.checkCircle),
  error(AppIcons.xCircle),
  info(AppIcons.info);

  const SnackbarKind(this.icon);

  final IconData icon;
}

/// Shows a message for 4 seconds, replacing the current one. `AppPage` decides
/// where it floats: above the tab bar, or above the floating button.
void showGlassSnackbar(
  BuildContext context,
  String message, {
  SnackbarKind kind = SnackbarKind.success,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: _AboveKeyboard(
          child: GlassSnackbar(message: message, kind: kind),
        ),
        duration: AppMotion.snackbar,
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        clipBehavior: Clip.none,
        // The space around the message must not swallow taps.
        hitTestBehavior: HitTestBehavior.deferToChild,
      ),
    );
}

/// The page puts the message above the menu. An open keyboard is higher than that.
class _AboveKeyboard extends StatelessWidget {
  const _AboveKeyboard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      bottom: math.max(
        0,
        MediaQuery.viewInsetsOf(context).bottom +
            AppSpacing.s16 -
            AppPage.snackbarBottomOf(context),
      ),
    ),
    child: child,
  );
}

/// `Glass/Snackbar`. Use [showGlassSnackbar] to show it.
class GlassSnackbar extends StatelessWidget {
  const GlassSnackbar({
    super.key,
    required this.message,
    this.kind = SnackbarKind.success,
  });

  final String message;
  final SnackbarKind kind;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return FloatingSurface(
      borderRadius: AppRadii.r14,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSizes.snackbar - 2 * AppSizes.border,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s16,
            vertical: AppSpacing.s12,
          ),
          child: Row(
            spacing: AppSpacing.s12,
            children: [
              Icon(
                kind.icon,
                color: switch (kind) {
                  SnackbarKind.success => colors.success,
                  SnackbarKind.error => colors.error,
                  SnackbarKind.info => colors.accent,
                },
              ),
              Expanded(
                child: Text(
                  message,
                  style: AppText.callout.copyWith(color: colors.textPrimary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
