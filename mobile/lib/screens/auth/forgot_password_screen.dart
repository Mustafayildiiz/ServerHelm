import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/widgets.dart';
import 'auth_fields.dart';
import 'identity_page.dart';

/// 18. Asks for a reset link.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: ref.read(resetEmailProvider));

  String get _value => _email.text.trim();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final sent = await showFormResult(
      context,
      ref.read(forgotPasswordProvider.notifier).submit(_value),
    );
    if (sent && mounted) {
      context.push(AppRoutes.forgotPasswordSent).ignore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = ref.watch(forgotPasswordProvider);
    return IdentityPage.form(
      onBack: () => goBack(context, fallback: AppRoutes.login),
      title: Strings.titleForgotPassword,
      text: Strings.forgotPasswordText,
      endGap: AppSpacing.s16,
      children: [
        EmailField(
          controller: _email,
          enabled: !form.busy,
          error: form.errors[AuthFields.email],
          autofocus: true,
          textInputAction: TextInputAction.send,
          onChanged: () => ref
              .read(forgotPasswordProvider.notifier)
              .change(_value, AuthFields.email),
          onSubmitted: _submit,
        ),
        formGap,
        SubmitButton(
          label: Strings.sendLink,
          busy: form.busy,
          wait: form.wait,
          onPressed: _submit,
        ),
        AppLink(
          label: Strings.backToLogin,
          onPressed: () => context.go(AppRoutes.login),
        ),
      ],
    );
  }
}

/// 19. The reset link is on its way.
class ForgotPasswordSentScreen extends ConsumerWidget {
  const ForgotPasswordSentScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resend = ref.watch(resendLinkProvider);
    final hasEmailApp = ref.watch(hasEmailAppProvider).value ?? false;
    void back() => goBack(context, fallback: AppRoutes.forgotPassword);

    return IdentityPage.message(
      onBack: back,
      tile: const IconTile.message(AppIcons.envelope),
      title: Strings.titleForgotPasswordSent,
      text: Strings.forgotPasswordSentText(ref.watch(resetEmailProvider)),
      endGap: AppSpacing.s12,
      children: [
        if (hasEmailApp) ...[
          AppButton(
            label: Strings.openEmailApp,
            onPressed: () => ref.read(emailAppProvider).open(),
          ),
          const SizedBox(height: AppSpacing.s12),
        ],
        SubmitButton(
          label: Strings.sendAgain,
          variant: AppButtonVariant.secondary,
          busy: resend.busy,
          wait: resend.wait,
          onPressed: () => showFormResult(
            context,
            ref.read(resendLinkProvider.notifier).submit(null),
          ),
        ),
        AppLink(
          label: Strings.changeEmail,
          gap: AppSpacing.s12,
          onPressed: back,
        ),
      ],
    );
  }
}
