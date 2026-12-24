import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/widgets.dart';
import 'auth_fields.dart';
import 'identity_page.dart';

/// 22. Asks for the code that was sent to the address of the account.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  static const _codeLength = 6;

  final _code = TextEditingController();
  final _codeFocus = FocusNode();

  /// Address of the account. Kept for the moment in which the screen closes after a
  /// sign-out.
  String _address = '';

  /// Of the sheet. It lives here because the sheet still shows it while it closes.
  final _email = TextEditingController();

  @override
  void initState() {
    super.initState();
    _code.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _code.dispose();
    _codeFocus.dispose();
    _email.dispose();
    super.dispose();
  }

  bool get _complete => _code.text.length == _codeLength;

  // The router goes on to 23 when the address is verified.
  Future<void> _verify() async {
    if (!_complete) return;
    final verified = await showFormResult(
      context,
      ref.read(verifyEmailProvider.notifier).submit(_code.text),
    );
    if (!verified) _focusCode();
  }

  /// Returns to the code after a request locked it. The next digit, or a pasted code,
  /// replaces the refused one.
  void _focusCode() {
    if (!mounted) return;
    // The field is still locked in this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Not below the sign-out dialog, which can be opened while a request runs.
      if (!mounted || !ModalRoute.isCurrentOf(context)!) return;
      _code.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _code.text.length,
      );
      _codeFocus.requestFocus();
    });
  }

  void _codeChanged(String code) =>
      ref.read(verifyEmailProvider.notifier).change(code, AuthFields.code);

  Future<void> _resend() async {
    final sent = await showFormResult(
      context,
      ref.read(resendCodeProvider.notifier).submit(null),
    );
    if (sent) _newCodeSent();
  }

  void _newCodeSent() {
    if (!mounted) return;
    _code.clear();
    _codeChanged('');
    _focusCode();
    showGlassSnackbar(context, Strings.newCodeSent);
  }

  Future<void> _changeEmail() async {
    final current = _address;
    _email.text = current;
    final changed = await showGlassSheet<bool>(
      context,
      title: Strings.changeEmail,
      hasUnsavedChanges: () => _email.text.trim() != current,
      content: (sheet) => _EmailSheetField(
        controller: _email,
        onSubmitted: () => _saveEmail(sheet),
      ),
      actions: (sheet) => [
        _SaveEmailButton(onPressed: () => _saveEmail(sheet)),
      ],
    );
    if (changed ?? false) _newCodeSent();
  }

  Future<void> _saveEmail(BuildContext sheet) async {
    final changed = await showFormResult(
      sheet,
      ref.read(changeEmailProvider.notifier).submit(_email.text.trim()),
    );
    if (changed && sheet.mounted) Navigator.of(sheet).pop(true);
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showGlassDialog(
      context,
      title: Strings.signOutTitle,
      message: Strings.signOutText,
      confirmLabel: Strings.signOut,
    );
    if (confirmed && mounted) {
      await ref.read(verifyEmailProvider.notifier).signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(currentUserProvider) case final user?) _address = user.email;
    final form = ref.watch(verifyEmailProvider);
    final resend = ref.watch(resendCodeProvider);
    final error = form.errors[AuthFields.code];
    final busy = form.busy || resend.busy;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) => _confirmSignOut(),
      child: IdentityPage.form(
        onBack: _confirmSignOut,
        title: Strings.titleVerifyEmail,
        text: Strings.verifyEmailText(_address),
        endGap: AppSpacing.s16,
        children: [
          CodeField(
            controller: _code,
            focusNode: _codeFocus,
            length: _codeLength,
            enabled: !busy,
            error: error,
            autofocus: true,
            onChanged: _codeChanged,
            onCompleted: (_) => _verify(),
          ),
          if (error == null)
            _ResendLink.small(
              label: Strings.resendCode,
              onPressed: busy ? null : _resend,
            )
          else
            formGap,
          SubmitButton(
            label: Strings.verify,
            busy: form.busy,
            wait: form.wait,
            onPressed: _complete && !busy ? _verify : null,
          ),
          if (error == null)
            AppLink(
              label: Strings.changeEmail,
              onPressed: busy ? null : _changeEmail,
            )
          else
            _ResendLink(
              label: Strings.requestNewCode,
              onPressed: busy ? null : _resend,
            ),
        ],
      ),
    );
  }
}

/// Asks for a new code. Closed with a countdown until the backend sends the next one.
class _ResendLink extends ConsumerWidget {
  const _ResendLink({required this.label, required this.onPressed})
    : _small = false;

  const _ResendLink.small({required this.label, required this.onPressed})
    : _small = true;

  final String label;
  final VoidCallback? onPressed;
  final bool _small;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Countdown(
      wait: ref.watch(codeWaitProvider),
      builder: (context, left) {
        final text = left == null
            ? label
            : Strings.withCountdown(label, formatCountdown(left));
        final action = left == null ? onPressed : null;
        return _small
            ? AppLink.small(label: text, onPressed: action)
            : AppLink(label: text, onPressed: action);
      },
    );
  }
}

class _EmailSheetField extends ConsumerWidget {
  const _EmailSheetField({required this.controller, required this.onSubmitted});

  final TextEditingController controller;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final form = ref.watch(changeEmailProvider);
    return EmailField(
      controller: controller,
      enabled: !form.busy,
      error: form.errors[AuthFields.email],
      autofocus: true,
      textInputAction: TextInputAction.done,
      onChanged: () => ref
          .read(changeEmailProvider.notifier)
          .change(controller.text.trim(), AuthFields.email),
      onSubmitted: onSubmitted,
    );
  }
}

class _SaveEmailButton extends ConsumerWidget {
  const _SaveEmailButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SubmitButton(
      label: Strings.save,
      busy: ref.watch(changeEmailProvider.select((form) => form.busy)),
      wait: ref.watch(codeWaitProvider),
      onPressed: onPressed,
    );
  }
}

/// 23. The account is ready.
class VerifyEmailDoneScreen extends StatelessWidget {
  const VerifyEmailDoneScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return IdentityPage.message(
      tile: const IconTile.message(
        AppIcons.checkCircle,
        status: StatusKind.success,
      ),
      title: Strings.titleVerifyEmailDone,
      text: Strings.verifyEmailDoneText,
      children: [
        AppButton(
          label: Strings.continueAction,
          // Leads to a stored invite, or to the home screen.
          onPressed: () => context.go(AppRoutes.start),
        ),
      ],
    );
  }
}
