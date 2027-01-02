import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'list_group.dart';

/// A `ListGroup` whose rows can be dragged to another place by their handle. A screen
/// reader gets "Yukarı taşı" and "Aşağı taşı" instead.
///
/// As long as the page itself scrolls; for a long list use [SliverReorderGroup].
class ReorderGroup extends StatelessWidget {
  const ReorderGroup({
    super.key,
    required this.onMoved,
    required this.children,
  });

  /// See [SliverReorderGroup.onMoved].
  final void Function(int from, int to) onMoved;

  /// See [SliverReorderGroup.children].
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    shrinkWrap: true,
    primary: false,
    physics: const NeverScrollableScrollPhysics(),
    slivers: [SliverReorderGroup(onMoved: onMoved, children: children)],
  );
}

/// Scrolls the page when a row is dragged to its edge.
class SliverReorderGroup extends StatelessWidget {
  const SliverReorderGroup({
    super.key,
    required this.onMoved,
    required this.children,
  });

  /// The row at `from` is at `to` now.
  final void Function(int from, int to) onMoved;

  /// Each with a key of its own. Nothing is in front of them but the handle.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SliverReorderableList(
    itemCount: children.length,
    onReorderItem: onMoved,
    proxyDecorator: (row, _, _) => _Lifted(child: row),
    itemBuilder: (context, index) => ListGroupRow(
      key: children[index].key,
      isFirst: index == 0,
      isLast: index == children.length - 1,
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: SizedBox(
              width: AppSizes.touch + AppSpacing.s4,
              height: AppSizes.touch,
              child: Icon(
                AppIcons.dotsSixVertical,
                color: context.colors.textSecondary,
              ),
            ),
          ),
          Expanded(child: children[index]),
        ],
      ),
    ),
  );
}

/// The row under the finger.
class _Lifted extends StatelessWidget {
  const _Lifted({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadii.r14,
        boxShadow: [
          BoxShadow(
            color: colors.barShadow,
            blurRadius: AppSpacing.s16,
            offset: const Offset(0, AppSpacing.s4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: AppRadii.r14,
        // The row has the colour of a card.
        child: Theme(
          data: theme.copyWith(
            extensions: [colors.copyWith(surface: colors.raised)],
          ),
          child: child,
        ),
      ),
    );
  }
}
