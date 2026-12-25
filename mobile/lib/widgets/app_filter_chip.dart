import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'tappable.dart';

/// `Chip/Filter`: 40 dp high, 48 dp of touch area. Put several of them into a
/// [FilterChipWrap], which keeps the visible gap at 8 dp.
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foreground = selected ? colors.canvas : colors.textSecondary;
    return Tappable(
      onTap: onTap,
      selected: selected,
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSizes.chip),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s16,
          vertical: AppSpacing.s8,
        ),
        decoration: BoxDecoration(
          color: selected ? colors.textPrimary : colors.raised,
          borderRadius: AppRadii.full,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.s8,
          children: [
            if (selected)
              Icon(AppIcons.check, size: AppSizes.iconSmall, color: foreground),
            Flexible(
              child: Text(
                label,
                style: AppText.footnoteStrong.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lays chips out in lines. The rows touch each other because every chip
/// already carries 4 dp of touch area above and below.
class FilterChipWrap extends StatelessWidget {
  const FilterChipWrap({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: AppSpacing.s8, children: children);
}

/// Chips with a [CompactButton] at the end of the line, for landscape. The chips take the
/// lines they need and leave the button its width.
class FilterRow extends StatelessWidget {
  const FilterRow({super.key, required this.chips, required this.button});

  final FilterChipWrap chips;
  final CompactButton button;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSpacing.s16,
    children: [
      Expanded(child: chips),
      button,
    ],
  );
}

/// A secondary button as high as the chips beside it, with the same touch area.
class CompactButton extends StatelessWidget {
  const CompactButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    borderRadius: AppRadii.r12,
    child: Container(
      constraints: const BoxConstraints(minHeight: AppSizes.chip),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s24,
        vertical: AppSpacing.s8,
      ),
      decoration: BoxDecoration(
        color: context.colors.raised,
        borderRadius: AppRadii.r12,
      ),
      child: Text(label, style: AppText.button),
    ),
  );
}
