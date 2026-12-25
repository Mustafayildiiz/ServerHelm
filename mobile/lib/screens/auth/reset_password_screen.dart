import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/widgets.dart';
import 'auth_fields.dart';
import 'identity_page.dart';

/// 20. Sets a new password with the token of a reset link.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  bool get _isValid =>
      NewPasswordFields.areValid(_password.text, _confirmation.text);

  void _changed() => setState(
    () => ref
        .read(resetPasswordProvider.notifier)
        .change(_password.text, AuthFields.password),
  );

  Future<void> _submit() async {
    if (!_isValid) return;
    final sent = await showFormResult(
      context,
      ref.read(resetPasswordProvider.notifier).submit(_password.text),
    );
    if (!sent || !mounted) return;
    savePassword();
    context.go(AppRoutes.resetPasswordDone);
  }

  // Somebody may still be signed in.
  void _back() => goBack(context, fallback: AppRoutes.start);

  @override
  Widget build(BuildContext context) {
    final form = ref.watch(resetPasswordProvider);
    // After success the token is gone too, but the form stays until 21 covers it.
    if (ref.watch(resetTokenProvider) == null && !form.busy) return _invalid();

    return IdentityPage.form(
      onBack: _back,
      title: Strings.titleResetPassword,
      text: Strings.resetPasswordText,
      children: [
        NewPasswordFields(
          password: _password,
          confirmation: _confirmation,
          enabled: !form.busy,
          error: form.errors[AuthFields.password],
          onChanged: _changed,
          onSubmitted: _submit,
        ),
        formGap,
        SubmitButton(
          label: Strings.updatePassword,
          busy: form.busy,
          wait: form.wait,
          onPressed: _isValid ? _submit : null,
        ),
      ],
    );
  }

  Widget _invalid() => IdentityPage.message(
    onBack: _back,
    tile: const IconTile.message(AppIcons.clock, status: StatusKind.warning),
    title: Strings.titleResetLinkInvalid,
    text: Strings.resetLinkInvalidText,
    endGap: AppSpacing.s12,
    children: [
      AppButton(
        label: Strings.requestNewLink,
        onPressed: () => context.push(AppRoutes.forgotPassword),
      ),
      AppLink(
        label: Strings.backToLogin,
        gap: AppSpacing.s12,
        onPressed: () => context.go(AppRoutes.login),
      ),
    ],
  );
}

/// 21. The new password works.
class ResetPasswordDoneScreen extends StatelessWidget {
  const ResetPasswordDoneScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void login() => context.go(AppRoutes.login);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) => login(),
      child: IdentityPage.message(
        tile: const IconTile.message(
          AppIcons.checkCircle,
          status: StatusKind.success,
        ),
        title: Strings.titleResetPasswordDone,
        text: Strings.resetPasswordDoneText,
        children: [AppButton(label: Strings.login, onPressed: login)],
      ),
    );
  }
}
