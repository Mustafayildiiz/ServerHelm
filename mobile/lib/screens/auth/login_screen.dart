import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_providers.dart';
import '../../services/session.dart';
import '../../widgets/widgets.dart';
import '../debug/component_gallery_screen.dart';
import 'auth_fields.dart';
import 'identity_page.dart';

/// 1. Login.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  LoginValues get _values =>
      (email: _email.text.trim(), password: _password.text);

  @override
  void initState() {
    super.initState();
    // Providers must not change while widgets are built.
    WidgetsBinding.instance.addPostFrameCallback((_) => _explainSignOut());
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Says once why the last session ended.
  void _explainSignOut() {
    if (!mounted) return;
    if (ref.read(sessionProvider) case SignedOut(:final reason?)) {
      showGlassSnackbar(
        context,
        switch (reason) {
          SessionEndReason.expired => Strings.sessionExpired,
          SessionEndReason.accountDisabled => Strings.accountDisabled,
          SessionEndReason.accountDeleted => Strings.accountDeleted,
        },
        kind: reason == SessionEndReason.accountDeleted
            ? SnackbarKind.success
            : SnackbarKind.error,
      );
      ref.read(sessionManagerProvider).clearEndReason();
    }
  }

  void _changed(String field) =>
      ref.read(loginProvider.notifier).change(_values, field);

  // The router leaves this screen when the session opens.
  void _submit() =>
      showFormResult(context, ref.read(loginProvider.notifier).submit(_values));

  void _forgotPassword() {
    ref.read(resetEmailProvider.notifier).set(_values.email);
    context.push(AppRoutes.forgotPassword);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionProvider, (_, session) {
      if (session is SignedIn) savePassword();
    });
    final form = ref.watch(loginProvider);
    return IdentityPage.entrance(
      tile: GestureDetector(
        // The way to the component gallery. The design has no place for a button.
        onLongPress: kDebugMode
            ? () => context.push(ComponentGalleryScreen.route)
            : null,
        excludeFromSemantics: true,
        child: const IconTile.brand(),
      ),
      title: Strings.appName,
      text: Strings.loginText,
      children: [
        EmailField(
          controller: _email,
          enabled: !form.busy,
          error: form.errors[AuthFields.email],
          textInputAction: TextInputAction.next,
          onChanged: () => _changed(AuthFields.email),
        ),
        formGap,
        PasswordField.current(
          label: Strings.password,
          hint: Strings.passwordHint,
          controller: _password,
          enabled: !form.busy,
          error: form.errors[AuthFields.password],
          textInputAction: TextInputAction.done,
          onChanged: () => _changed(AuthFields.password),
          onSubmitted: _submit,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: AppLink.small(
            label: Strings.forgotPassword,
            onPressed: form.busy ? null : _forgotPassword,
          ),
        ),
        SubmitButton(
          label: Strings.login,
          busy: form.busy,
          wait: form.wait,
          onPressed: _submit,
        ),
        AppLink.small(
          label: Strings.toRegister,
          onPressed: form.busy ? null : () => context.push(AppRoutes.register),
        ),
      ],
    );
  }
}
