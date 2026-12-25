import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'list_group.dart';

/// `Card/Stat`: one large number with a label and a caption. Use [StatCardRow]
/// to put cards side by side.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.caption,
  });

  final String label;
  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final secondary = AppText.footnote.copyWith(
      color: context.colors.textSecondary,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.statCard),
      child: SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.s4,
          children: [
            Text(label, style: secondary),
            // Two cards share a row on a phone; a long value shrinks instead
            // of breaking in the middle of a number.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                softWrap: false,
                style: AppText.largeTitle.tabular,
              ),
            ),
            Text(caption, style: secondary),
          ],
        ),
      ),
    );
  }
}

/// [StatCard]s side by side with the same width and height, even when the label
/// of only one of them wraps.
class StatCardRow extends StatelessWidget {
  const StatCardRow({super.key, required this.cards});

  final List<StatCard> cards;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.s16,
        children: [for (final card in cards) Expanded(child: card)],
      ),
    );
  }
}
