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
  }) : _style = AppText.button,
       _atEnd = false;

  /// In the size of a field label.
  const AppLink.small({
    super.key,
    required this.label,
    required this.onPressed,
    this.gap = AppSpacing.s16,
  }) : _style = AppText.footnoteStrong,
       _atEnd = false;

  /// At the end of the line of a `SectionHeader`: the text is at the edge of the content.
  const AppLink.trailing({
    super.key,
    required this.label,
    required this.onPressed,
  }) : gap = AppSpacing.s12,
       _style = AppText.footnoteStrong,
       _atEnd = true;

  final String label;

  /// `null` shows it as a plain text.
  final VoidCallback? onPressed;
  final double gap;
  final TextStyle _style;
  final bool _atEnd;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        // The theme moves by itself. An own animation would wait on a hidden page and run
        // when it is opened, also after animations were turned off.
        animationDuration: Duration.zero,
        disabledForegroundColor: context.colors.textSecondary,
        textStyle: onPressed == null
            ? _style.copyWith(fontWeight: AppText.body.fontWeight)
            : _style,
        // The text lines up with the edge of the content.
        padding: EdgeInsets.symmetric(vertical: gap),
        alignment: _atEnd ? Alignment.centerRight : null,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.r8),
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}
