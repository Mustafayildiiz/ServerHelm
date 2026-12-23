import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import '../core/turkish_text.dart';

/// 40 dp circle at the start of a card or row: an icon or a person's initials.
/// Decorative, the text next to it carries the meaning.
class LeadingCircle extends StatelessWidget {
  const LeadingCircle.icon(
    IconData this.icon, {
    super.key,
    this.color,
    this.background,
  }) : name = null;

  const LeadingCircle.avatar(String this.name, {super.key})
    : icon = null,
      color = null,
      background = null;

  final IconData? icon;
  final String? name;

  /// Default to `text/secondary` on `bg/raised`.
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foreground = color ?? colors.textSecondary;
    return Container(
      width: AppSizes.leading,
      height: AppSizes.leading,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background ?? colors.raised,
        shape: BoxShape.circle,
      ),
      child: name == null
          ? Icon(icon, color: foreground)
          : ExcludeSemantics(
              child: Text(
                initialsOf(name!),
                // The circle has a fixed size, so its letters do not scale.
                textScaler: TextScaler.noScaling,
                style: AppText.bodyStrong.copyWith(color: foreground),
              ),
            ),
    );
  }
}
