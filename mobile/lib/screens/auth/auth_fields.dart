import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/auth_providers.dart';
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
    this.autofocus = false,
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
  }) : autofocus = false,
       _autofillHint = AutofillHints.newPassword;

  final String _autofillHint;
  final bool autofocus;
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
      autofocus: autofocus,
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

/// A new password twice, with the rules below (20 and the sheet of 17).
class NewPasswordFields extends StatefulWidget {
  const NewPasswordFields({
    super.key,
    required this.password,
    required this.confirmation,
    this.passwordFocus,
    this.confirmationLabel = Strings.confirmPassword,
    required this.enabled,
    this.error,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController password;
  final TextEditingController confirmation;
  final FocusNode? passwordFocus;
  final String confirmationLabel;
  final bool enabled;

  /// Of the first field.
  final String? error;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;

  /// Whether both rules are met. Until then the form cannot be sent.
  static bool areValid(String password, String confirmation) =>
      isPasswordLongEnough(password) && password == confirmation;

  @override
  State<NewPasswordFields> createState() => _NewPasswordFieldsState();
}

class _NewPasswordFieldsState extends State<NewPasswordFields> {
  final _confirmationFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _confirmationFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _confirmationFocus.dispose();
    super.dispose();
  }

  String get _password => widget.password.text;
  String get _confirmation => widget.confirmation.text;

  bool get _matching => _password.isNotEmpty && _password == _confirmation;

  /// While the user is still typing the same password, nothing is wrong yet.
  bool get _differs =>
      _confirmation.isNotEmpty &&
      !_matching &&
      (!_confirmationFocus.hasFocus || !_password.startsWith(_confirmation));

  void _changed() {
    setState(() {});
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.s16,
    children: [
      PasswordField.fresh(
        label: Strings.newPassword,
        controller: widget.password,
        focusNode: widget.passwordFocus,
        enabled: widget.enabled,
        error: widget.error,
        textInputAction: TextInputAction.next,
        onChanged: _changed,
        // The next control would be the show button of this field.
        onSubmitted: _confirmationFocus.requestFocus,
      ),
      PasswordField.fresh(
        label: widget.confirmationLabel,
        controller: widget.confirmation,
        focusNode: _confirmationFocus,
        enabled: widget.enabled,
        error: _differs ? Strings.passwordsDiffer : null,
        textInputAction: TextInputAction.done,
        onChanged: _changed,
        onSubmitted: widget.onSubmitted,
      ),
      PasswordRules(
        longEnough: isPasswordLongEnough(_password),
        matching: _matching,
      ),
    ],
  );
}
