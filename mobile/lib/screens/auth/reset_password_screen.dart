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
  final _confirmationFocus = FocusNode();
  bool _sent = false;

  @override
  void initState() {
    super.initState();
    _confirmationFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    _confirmationFocus.dispose();
    super.dispose();
  }

  bool get _longEnough => isPasswordLongEnough(_password.text);

  bool get _matching =>
      _password.text.isNotEmpty && _password.text == _confirmation.text;

  /// While the user is still typing the same password, nothing is wrong yet.
  bool get _differs =>
      _confirmation.text.isNotEmpty &&
      !_matching &&
      (!_confirmationFocus.hasFocus ||
          !_password.text.startsWith(_confirmation.text));

  void _changed() => setState(
    () => ref
        .read(resetPasswordProvider.notifier)
        .change(_password.text, AuthFields.password),
  );

  Future<void> _submit() async {
    if (!_longEnough || !_matching) return;
    final sent = await showFormResult(
      context,
      ref.read(resetPasswordProvider.notifier).submit(_password.text),
    );
    if (!sent || !mounted) return;
    setState(() => _sent = true);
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
      savesInput: _sent,
      children: [
        PasswordField.fresh(
          label: Strings.newPassword,
          controller: _password,
          enabled: !form.busy,
          error: form.errors[AuthFields.password],
          textInputAction: TextInputAction.next,
          onChanged: _changed,
          // The next control would be the show button of this field.
          onSubmitted: _confirmationFocus.requestFocus,
        ),
        formGap,
        PasswordField.fresh(
          label: Strings.confirmPassword,
          controller: _confirmation,
          focusNode: _confirmationFocus,
          enabled: !form.busy,
          error: _differs ? Strings.passwordsDiffer : null,
          textInputAction: TextInputAction.done,
          onChanged: _changed,
          onSubmitted: _submit,
        ),
        formGap,
        PasswordRules(longEnough: _longEnough, matching: _matching),
        formGap,
        SubmitButton(
          label: Strings.updatePassword,
          busy: form.busy,
          wait: form.wait,
          onPressed: _longEnough && _matching ? _submit : null,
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
