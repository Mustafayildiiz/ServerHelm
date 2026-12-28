import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'sliding_mark.dart';
import 'tappable.dart';

/// `Segment`: one choice out of two or three equal parts. The pill slides to the chosen
/// part, and a finger can pull it there.
///
/// Give it a [GlobalKey] if its page puts it into another list after a choice. The pill
/// jumps otherwise.
class Segment<T> extends StatelessWidget {
  const Segment({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.disabled = const {},
  });

  /// Value and label of every part, in display order.
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T>? onChanged;

  /// Options that cannot be chosen.
  final Set<T> disabled;

  static const double _gap = AppSpacing.s4;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final values = options.keys.toList();
    final count = values.length;
    final onChanged = this.onChanged;
    // The selected part does nothing: choosing it again must not undo what was changed
    // below it.
    void choose(T value) {
      if (value != selected && !disabled.contains(value)) onChanged!(value);
    }

    return Material(
      color: colors.raised,
      borderRadius: AppRadii.full,
      child: SlidingMark(
        index: values.indexOf(selected),
        drag: onChanged == null
            ? null
            : MarkDrag(
                count: count,
                stride: (width) => (width - 2 * _gap + _gap) / count,
                onSelected: (index) => choose(values[index]),
              ),
        painter: (mark) => MarkPainter(
          mark: mark,
          color: colors.controlThumb,
          count: count,
          gap: _gap,
          inset: const EdgeInsets.all(_gap),
        ),
        builder: (context, mark) => Padding(
          // The parts reach the top and bottom edge so that each of them has 48
          // dp of touch area; the visible gap comes from the painter.
          padding: const EdgeInsets.symmetric(horizontal: _gap),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: _gap,
              children: [
                for (final (index, value) in values.indexed)
                  Expanded(
                    child: _SegmentPart(
                      label: options[value]!,
                      selected: value == selected,
                      color: Color.lerp(
                        disabled.contains(value)
                            ? colors.textTertiary
                            : colors.textSecondary,
                        colors.textPrimary,
                        markCoverage(mark, index),
                      )!,
                      onTap:
                          onChanged == null ||
                              value != selected && disabled.contains(value)
                          ? null
                          : () => choose(value),
                    ),
                  ),
              ],
            ),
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
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    selected: selected,
    inGroup: true,
    minHeight: AppSizes.segment,
    child: Container(
      constraints: const BoxConstraints(minHeight: AppSizes.segmentItem),
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
      alignment: Alignment.center,
      // A label that is too wide at a large text scale shrinks instead of breaking.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: AppText.footnoteStrong.copyWith(color: color),
        ),
      ),
    ),
  );
}
