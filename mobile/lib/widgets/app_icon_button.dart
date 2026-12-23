import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'tappable.dart';

/// `Button/Icon`: 48 dp round button. [label] is what a screen reader says.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.danger = false,
    this.showDot = false,
  });

  final IconData icon;
  final String label;

  /// `null` disables the button but keeps it visible.
  final VoidCallback? onPressed;
  final bool danger;

  /// Accent dot, for example when a filter is active.
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = onPressed == null
        ? colors.textTertiary
        : danger
        ? colors.error
        : colors.textPrimary;
    return Material(
      color: colors.raised,
      shape: const CircleBorder(),
      child: Tappable(
        onTap: onPressed,
        semanticLabel: label,
        child: IconWithDot(
          icon: icon,
          color: color,
          dotColor: showDot ? colors.accent : null,
        ),
      ),
    );
  }
}

/// Icon with an optional 8 dp dot at its top right corner.
class IconWithDot extends StatelessWidget {
  const IconWithDot({super.key, required this.icon, this.color, this.dotColor});

  final IconData icon;
  final Color? color;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Icon(icon, color: color),
        if (dotColor case final dotColor?)
          Positioned(
            top: 0,
            right: 0,
            child: Container(
              width: AppSizes.unreadDot,
              height: AppSizes.unreadDot,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
  }
}
