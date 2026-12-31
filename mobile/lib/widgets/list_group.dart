import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'tappable.dart';

/// Opaque `bg/surface` card with r14 corners. Base of every card and list.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpacing.s16),
    this.color,
    this.semanticLabel,
    required this.child,
  });

  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  /// Defaults to `bg/surface`.
  final Color? color;

  /// See [TappableSurface.semanticLabel].
  final String? semanticLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color ?? context.colors.surface,
      borderRadius: AppRadii.r14,
      clipBehavior: Clip.antiAlias,
      child: TappableSurface(
        onTap: onTap,
        semanticLabel: semanticLabel,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// List group: rows on one card with a separator between them. Takes
/// `MemberRow`, `PermissionRow`, `AuditRow` and `SettingRow`.
class ListGroup extends StatelessWidget {
  const ListGroup({super.key, required this.children}) : _onSheet = false;

  /// On a sheet, which has the colour of a card itself. It looks like a field there.
  const ListGroup.onSheet({super.key, required this.children})
    : _onSheet = true;

  final List<Widget> children;
  final bool _onSheet;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: EdgeInsets.zero,
      color: _onSheet ? context.colors.raised : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0) const _Separator(),
            child,
          ],
        ],
      ),
    );
  }
}

/// One row of a list group that is too long to be built at once. Rows that follow each
/// other without a gap look like one [ListGroup], see `AppPageList.isJoined`.
class ListGroupRow extends StatelessWidget {
  const ListGroupRow({
    super.key,
    required this.isFirst,
    required this.isLast,
    required this.child,
  });

  final bool isFirst;
  final bool isLast;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.surface,
    borderRadius: BorderRadius.vertical(
      top: isFirst ? AppRadii.r14.topLeft : Radius.zero,
      bottom: isLast ? AppRadii.r14.bottomLeft : Radius.zero,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [if (!isFirst) const _Separator(), child],
    ),
  );
}

class _Separator extends StatelessWidget {
  const _Separator();

  @override
  Widget build(BuildContext context) => Divider(
    height: AppSizes.border,
    thickness: AppSizes.border,
    color: context.colors.separator,
  );
}

/// Heading of a section.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key, this.detail, this.trailing});

  final String text;

  /// Smaller, next to [text].
  final String? detail;

  /// Link or button at the end of the line, for example "Tümü".
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: AppSpacing.s12,
      children: [
        Expanded(
          child: Wrap(
            spacing: AppSpacing.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(text, style: AppText.section),
              ),
              if (detail case final detail?)
                Text(
                  detail,
                  style: AppText.footnote.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}
