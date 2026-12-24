import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/strings.dart';
import '../../widgets/widgets.dart';

/// "E-posta" on 1, 2, 18 and 22.
class EmailField extends StatelessWidget {
  const EmailField({
    super.key,
    required this.controller,
    required this.enabled,
    this.error,
    this.autofocus = false,
    this.textInputAction,
    required this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final bool enabled;
  final String? error;
  final bool autofocus;
  final TextInputAction? textInputAction;
  final VoidCallback onChanged;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      label: Strings.email,
      hint: Strings.emailHint,
      controller: controller,
      enabled: enabled,
      error: error,
      autofocus: autofocus,
      keyboardType: TextInputType.emailAddress,
      textInputAction: textInputAction,
      autofillHints: const [AutofillHints.username, AutofillHints.email],
      onChanged: (_) => onChanged(),
      onSubmitted: (_) => onSubmitted?.call(),
    );
  }
}

/// Lets the system offer to save the typed password. Call it as soon as the backend has
/// accepted it: when the screen closes it is too late, because the screens below close
/// too and drop what was typed.
void savePassword() => TextInput.finishAutofillContext();

/// A password with a show/hide button.
class PasswordField extends StatelessWidget {
  /// The password of an existing account.
  const PasswordField.current({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    required this.enabled,
    this.focusNode,
    this.error,
    this.textInputAction,
    required this.onChanged,
    this.onSubmitted,
  }) : _autofillHint = AutofillHints.password;

  /// A password that the user chooses now.
  const PasswordField.fresh({
    super.key,
    required this.label,
    this.hint,
    required this.controller,
    required this.enabled,
    this.focusNode,
    this.error,
    this.textInputAction,
    required this.onChanged,
    this.onSubmitted,
  }) : _autofillHint = AutofillHints.newPassword;

  final String _autofillHint;
  final String label;
  final String? hint;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool enabled;
  final String? error;
  final TextInputAction? textInputAction;
  final VoidCallback onChanged;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      label: label,
      hint: hint,
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      error: error,
      obscure: true,
      textInputAction: textInputAction,
      autofillHints: [_autofillHint],
      onChanged: (_) => onChanged(),
      onSubmitted: (_) => onSubmitted?.call(),
    );
  }
}
