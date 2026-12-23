import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'list_group.dart';

/// `Card/Stat`: one large number with a label and a caption.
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
              child: Text(value, style: AppText.largeTitle),
            ),
            Text(caption, style: secondary),
          ],
        ),
      ),
    );
  }
}
