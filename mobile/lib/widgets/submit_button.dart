import 'package:flutter/widgets.dart';

import '../core/format.dart';
import '../core/strings.dart';
import '../core/wait.dart';
import 'app_button.dart';
import 'countdown.dart';

/// Button that sends a form (docs/17, Form): busy while the request runs, closed with a
/// countdown while [wait] runs.
class SubmitButton extends StatelessWidget {
  const SubmitButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.wait,
    this.variant = AppButtonVariant.primary,
    this.expand = true,
    this.oneLine = false,
  });

  final String label;

  /// `null` shows the disabled style.
  final VoidCallback? onPressed;
  final bool busy;
  final Wait? wait;
  final AppButtonVariant variant;
  final bool expand;

  /// See [AppButton.oneLine].
  final bool oneLine;

  @override
  Widget build(BuildContext context) {
    return Countdown(
      wait: wait,
      builder: (context, left) => AppButton(
        label: left == null
            ? label
            : Strings.withCountdown(label, formatCountdown(left)),
        variant: variant,
        busy: busy,
        expand: expand,
        oneLine: oneLine,
        onPressed: left == null ? onPressed : null,
      ),
    );
  }
}

/// A main button with a text as the `tool` of an `AppPage`: at the end of the header row
/// in landscape, as wide as its label.
class HeaderButton extends StatelessWidget {
  const HeaderButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.wait,
  });

  final String label;

  /// `null` shows the disabled style.
  final VoidCallback? onPressed;
  final bool busy;
  final Wait? wait;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: SubmitButton(
      label: label,
      busy: busy,
      wait: wait,
      expand: false,
      oneLine: true,
      onPressed: onPressed,
    ),
  );
}
