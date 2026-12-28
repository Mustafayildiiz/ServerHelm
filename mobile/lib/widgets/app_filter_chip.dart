import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'sliding_mark.dart';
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
    return Tappable(
      onTap: onTap,
      selected: selected,
      child: SelectionFade(
        selected: selected,
        builder: (context, amount) {
          // Changes quickly in the middle. With the pace of the background the label
          // would have the same grey for a moment and disappear.
          final foreground = Color.lerp(
            colors.textSecondary,
            colors.canvas,
            const Interval(0.4, 0.6).transform(amount),
          )!;
          return Container(
            constraints: const BoxConstraints(minHeight: AppSizes.chip),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s16,
              vertical: AppSpacing.s8,
            ),
            decoration: BoxDecoration(
              color: Color.lerp(colors.raised, colors.textPrimary, amount),
              borderRadius: AppRadii.full,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (amount > 0)
                  ClipRect(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: amount,
                      child: Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.s8),
                        child: Icon(
                          AppIcons.check,
                          size: AppSizes.iconSmall,
                          color: foreground,
                        ),
                      ),
                    ),
                  ),
                Flexible(
                  child: Text(
                    label,
                    style: AppText.footnoteStrong.copyWith(color: foreground),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// `Chip/Action`: a secondary action inside a page, with the size of a filter.
class AppActionChip extends StatelessWidget {
  const AppActionChip({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tappable(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSizes.chip),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s12,
          AppSpacing.s8,
          AppSpacing.s16,
          AppSpacing.s8,
        ),
        decoration: BoxDecoration(
          color: colors.raised,
          borderRadius: AppRadii.full,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.s8,
          children: [
            Icon(icon, size: AppSizes.iconSmall, color: colors.textPrimary),
            Flexible(
              child: Text(
                label,
                style: AppText.footnoteStrong.copyWith(
                  color: colors.textPrimary,
                ),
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
