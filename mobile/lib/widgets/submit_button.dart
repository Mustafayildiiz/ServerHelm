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
  });

  final String label;

  /// `null` shows the disabled style.
  final VoidCallback? onPressed;
  final bool busy;
  final Wait? wait;
  final AppButtonVariant variant;
  final bool expand;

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
        onPressed: left == null ? onPressed : null,
      ),
    );
  }
}
