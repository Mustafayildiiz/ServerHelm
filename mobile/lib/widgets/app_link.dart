import 'package:flutter/material.dart';

import '../core/theme/theme.dart';

/// A small link at the end of a line of its own, above a list.
class HeaderLink extends StatelessWidget {
  const HeaderLink({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: AppLink.small(label: label, onPressed: onPressed),
  );
}

/// Text that works as a button, for example "Parolamı unuttum".
///
/// The free space above and below the text belongs to the touch area. Put nothing else
/// between the link and its neighbours: [gap] is their distance to the text.
class AppLink extends StatelessWidget {
  const AppLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.gap = AppSpacing.s16,
  }) : _style = AppText.button;

  /// In the size of a field label.
  const AppLink.small({
    super.key,
    required this.label,
    required this.onPressed,
    this.gap = AppSpacing.s16,
  }) : _style = AppText.footnoteStrong;

  final String label;

  /// `null` shows it as a plain text.
  final VoidCallback? onPressed;
  final double gap;
  final TextStyle _style;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        disabledForegroundColor: context.colors.textSecondary,
        textStyle: onPressed == null
            ? _style.copyWith(fontWeight: AppText.body.fontWeight)
            : _style,
        // The text lines up with the edge of the content.
        padding: EdgeInsets.symmetric(vertical: gap),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.r8),
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}
