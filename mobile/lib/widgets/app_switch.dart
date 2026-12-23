import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

/// `Switch`: 52×32 with a 24 dp thumb in both states.
class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  final bool value;

  /// `null` disables the switch.
  final ValueChanged<bool>? onChanged;

  /// Spoken name. Leave it out only where a parent merges it with a text.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    WidgetStateProperty<Color> pick(Color on, Color off) =>
        WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? on : off,
        );
    final toggle = Switch(
      value: value,
      onChanged: onChanged,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      padding: EdgeInsets.zero,
      thumbColor: pick(colors.onAccent, colors.textTertiary),
      trackColor: pick(colors.accent, colors.raised),
      trackOutlineColor: pick(colors.accent, colors.textTertiary),
      trackOutlineWidth: const WidgetStatePropertyAll(AppSizes.focusBorder),
      // An empty icon keeps the thumb at 24 dp when the switch is off.
      thumbIcon: const WidgetStatePropertyAll(Icon(null)),
    );
    if (semanticLabel == null) return toggle;
    return Semantics(container: true, label: semanticLabel, child: toggle);
  }
}
