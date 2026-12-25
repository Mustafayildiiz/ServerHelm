import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'tappable.dart';

/// `Segment`: one choice out of two or three equal parts.
class Segment<T> extends StatelessWidget {
  const Segment({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  /// Value and label of every part, in display order.
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.raised,
      borderRadius: AppRadii.r12,
      child: Padding(
        // The parts reach the top and bottom edge so that each of them has 48
        // dp of touch area; the visible gap comes from their inner padding.
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.s4,
            children: [
              for (final MapEntry(key: value, value: label) in options.entries)
                Expanded(
                  child: _SegmentPart(
                    label: label,
                    selected: value == selected,
                    onTap: onChanged == null ? null : () => onChanged!(value),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentPart extends StatelessWidget {
  const _SegmentPart({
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
      inGroup: true,
      borderRadius: AppRadii.r8,
      minHeight: AppSizes.segment,
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSizes.segmentItem),
        margin: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? colors.controlThumb : null,
          borderRadius: AppRadii.r8,
        ),
        // A label that is too wide at a large text scale shrinks instead of breaking.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: AppText.footnoteStrong.copyWith(
              color: selected ? colors.textPrimary : colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
