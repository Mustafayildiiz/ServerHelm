import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import '../core/turkish_text.dart';
import 'tappable.dart';

/// Opaque `bg/surface` card with r16 corners. Base of every card and list.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpacing.s16),
    required this.child,
  });

  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colors.surface,
      borderRadius: AppRadii.r16,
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
  const ListGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: EdgeInsets.zero,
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

/// Section header, upper-cased with Turkish rules. Screen readers get [text] as
/// it was written, so that they do not spell the capitals.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key, this.trailing});

  final String text;

  /// Link at the end of the line, for example "Tümü".
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              toUpperTurkish(text),
              semanticsLabel: text,
              style: AppText.footnoteStrong.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}
