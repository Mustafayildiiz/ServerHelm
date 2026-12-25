import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../tappable.dart';
import 'glass_surface.dart';
import 'glass_top_bar.dart';

/// `Glass/FAB`: the floating "+" button. [label] says what it adds.
class GlassFab extends StatelessWidget {
  const GlassFab({super.key, required this.label, required this.onPressed});

  final String label;
  final AnchoredCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: AppSizes.fab,
      child: FloatingSurface(
        child: Tappable(
          onTap: () => onPressed(context),
          semanticLabel: label,
          child: Icon(AppIcons.plus, color: context.colors.accent),
        ),
      ),
    );
  }
}
