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
    required this.child,
  });

  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  /// Defaults to `bg/surface`.
  final Color? color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color ?? context.colors.surface,
      borderRadius: AppRadii.r14,
      clipBehavior: Clip.antiAlias,
      child: TappableSurface(
        onTap: onTap,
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
            if (index > 0)
              Divider(
                height: AppSizes.border,
                thickness: AppSizes.border,
                color: context.colors.separator,
              ),
            child,
          ],
        ],
      ),
    );
  }
}

/// Heading of a section.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key, this.trailing});

  final String text;

  /// Link or button at the end of the line, for example "Tümü".
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: AppSpacing.s12,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(text, style: AppText.section),
          ),
        ),
        ?trailing,
      ],
    );
  }
}
