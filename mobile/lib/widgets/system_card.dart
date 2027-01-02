import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'list_group.dart';

/// One cell of a [SystemCard].
typedef SystemValue = ({String label, String value, bool warning});

/// `Card/System`: labels with their values, in two columns or, with large text, in one.
class SystemCard extends StatelessWidget {
  const SystemCard(this.values, {super.key});

  final List<SystemValue> values;

  @override
  Widget build(BuildContext context) {
    final columns = MediaQuery.textScalerOf(context).scale(1) > 1.5 ? 1 : 2;
    return SurfaceCard(
      child: Column(
        spacing: AppSpacing.s12,
        children: [
          for (var i = 0; i < values.length; i += columns)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.s16,
              children: [
                for (var j = i; j < i + columns; j++)
                  Expanded(
                    child: j < values.length
                        ? _Cell(values[j])
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.cell);

  final SystemValue cell;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          cell.label,
          style: AppText.footnote.copyWith(color: context.colors.textSecondary),
        ),
        Row(
          spacing: AppSpacing.s4,
          children: [
            if (cell.warning)
              Icon(
                AppIcons.warning,
                size: AppSizes.iconSmall,
                color: context.colors.warning,
              ),
            Flexible(
              child: Text(cell.value, style: AppText.bodyStrong.tabular),
            ),
          ],
        ),
      ],
    ),
  );
}
