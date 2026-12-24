import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

/// Title block with a badge on the right. When the badge would leave less than
/// [AppSizes.minTitle] for the title (long status, large text), it moves below.
class TitleWithBadge extends StatelessWidget {
  const TitleWithBadge({
    super.key,
    this.leading,
    required this.title,
    required this.badge,
    required this.badgeLabel,
    this.unbroken = '',
  });

  final Widget? leading;
  final Widget title;
  final Widget badge;

  /// Text inside [badge], needed to know its width before layout.
  final String badgeLabel;

  /// Text of [title] whose words must not be broken to make room for the badge.
  final String unbroken;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final leadingWidth = leading == null
            ? 0
            : AppSizes.leading + AppSpacing.s12;
        final titleWidth =
            constraints.maxWidth -
            leadingWidth -
            AppSpacing.s12 -
            _badgeWidth(context);
        final fits =
            titleWidth >=
            math.max(
              MediaQuery.textScalerOf(context).scale(AppSizes.minTitle),
              _longestWord(context),
            );
        return Row(
          spacing: AppSpacing.s12,
          children: [
            ?leading,
            Expanded(
              child: fits
                  ? title
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: AppSpacing.s8,
                      children: [title, badge],
                    ),
            ),
            if (fits) badge,
          ],
        );
      },
    );
  }

  double _longestWord(BuildContext context) => unbroken
      .split(RegExp(r'[\s-]+'))
      .map((word) => measureTextWidth(context, word, AppText.headline))
      .reduce(math.max);

  double _badgeWidth(BuildContext context) =>
      measureTextWidth(context, badgeLabel, AppText.footnoteStrong) +
      AppSpacing.s8 +
      AppSizes.iconSmall +
      AppSpacing.s4 +
      AppSpacing.s12;
}

/// Width of [text] on one line at the current text scale.
double measureTextWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}
