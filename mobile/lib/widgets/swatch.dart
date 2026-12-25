import 'package:flutter/material.dart';

import '../core/theme/theme.dart';
import 'tappable.dart';

/// `Swatch`: one main colour to choose. The selected one has a ring and a check.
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
      child: Container(
        width: AppSizes.touch,
        height: AppSizes.touch,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: selected
              ? Border.all(color: colors.accent, width: AppSizes.focusBorder)
              : null,
        ),
        child: Container(
          width: AppSizes.swatch,
          height: AppSizes.swatch,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: colors.accent,
          ),
          child: selected
              ? Icon(
                  AppIcons.check,
                  size: AppSizes.swatchCheck,
                  color: colors.onAccent,
                )
              : null,
        ),
      ),
    );
  }
}
