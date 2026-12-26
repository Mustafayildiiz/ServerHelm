import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'sliding_mark.dart';
import 'tappable.dart';

/// `Swatch`: one main colour to choose. The selected one has a check, and the ring of the
/// row around it.
class ColorSwatchButton extends StatelessWidget {
  const ColorSwatchButton({
    super.key,
    required this.accent,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final AppAccent accent;

  /// Spoken name of the colour.
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(Theme.of(context).brightness, accent);
    return Tappable(
      onTap: onTap,
      semanticLabel: label,
      selected: selected,
      inGroup: true,
      child: SizedBox.square(
        dimension: AppSizes.touch,
        child: Center(
          child: Container(
            width: AppSizes.swatch,
            height: AppSizes.swatch,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.accent,
            ),
            child: SelectionFade(
              selected: selected,
              builder: (_, amount) => amount > 0
                  ? Icon(
                      AppIcons.check,
                      size: AppSizes.swatchCheck,
                      color: colors.onAccent.withValues(alpha: amount),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}
