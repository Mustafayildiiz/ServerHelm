import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_providers.dart';
import '../../services/session.dart';
import '../../widgets/widgets.dart';
import 'auth_fields.dart';
import 'identity_page.dart';

/// 2. Registration.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _displayName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  RegisterValues get _values => (
    displayName: _displayName.text.trim(),
    email: _email.text.trim(),
    password: _password.text,
  );

  @override
  void dispose() {
    _displayName.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _changed(String field) =>
      ref.read(registerProvider.notifier).change(_values, field);

  // The router leaves this screen when the session opens.
  void _submit() => showFormResult(
    context,
    ref.read(registerProvider.notifier).submit(_values),
  );

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionProvider, (_, session) {
      if (session is SignedIn) savePassword();
    });
    final form = ref.watch(registerProvider);
    return IdentityPage.entrance(
      title: Strings.titleRegister,
      text: Strings.registerText,
      children: [
        AppTextField(
          label: Strings.displayName,
          hint: Strings.displayNameHint,
          controller: _displayName,
          enabled: !form.busy,
          error: form.errors[AuthFields.displayName],
          keyboardType: TextInputType.name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.name],
          onChanged: (_) => _changed(AuthFields.displayName),
        ),
        formGap,
        EmailField(
          controller: _email,
          enabled: !form.busy,
          error: form.errors[AuthFields.email],
          textInputAction: TextInputAction.next,
          onChanged: () => _changed(AuthFields.email),
        ),
        formGap,
        PasswordField.fresh(
          label: Strings.password,
          hint: Strings.ruleLength,
          controller: _password,
          enabled: !form.busy,
          error: form.errors[AuthFields.password],
          textInputAction: TextInputAction.done,
          onChanged: () => _changed(AuthFields.password),
          onSubmitted: _submit,
        ),
        formGap,
        SubmitButton(
          label: Strings.register,
          busy: form.busy,
          wait: form.wait,
          onPressed: _submit,
        ),
        AppLink.small(
          label: Strings.toLogin,
          onPressed: form.busy
              ? null
              : () => goBack(context, fallback: AppRoutes.login),
        ),
      ],
    );
  }
}
