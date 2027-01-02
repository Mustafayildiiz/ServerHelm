import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/auth_providers.dart';
import '../../widgets/widgets.dart';
import '../auth/auth_fields.dart';

/// "Hesabı sil" (17 and 22). The password stands for the confirmation. Afterwards the
/// router goes on to the login screen, which says that the account is gone.
Future<void> showDeleteAccount(BuildContext context) {
  final password = TextEditingController();
  return showGlassSheet<void>(
    context,
    title: Strings.deleteAccount,
    content: (sheet) => _DeleteAccount(
      password: password,
      onSubmitted: () => _delete(sheet, password.text),
      onShowServers: () {
        Navigator.of(sheet).pop();
        context.go(AppRoutes.servers);
      },
    ),
    actions: (sheet) => [
      ListenableBuilder(
        listenable: password,
        builder: (_, _) => Consumer(
          builder: (_, ref, _) {
            final form = ref.watch(deleteAccountProvider);
            return SubmitButton(
              label: Strings.deleteAccount,
              variant: AppButtonVariant.quietDanger,
              busy: form.busy,
              wait: form.wait,
              onPressed: password.text.isEmpty
                  ? null
                  : () => _delete(sheet, password.text),
            );
          },
        ),
      ),
    ],
  );
}

Future<void> _delete(BuildContext sheet, String password) async {
  if (password.isEmpty) return;
  // Every error is shown in the sheet, so none is thrown.
  final deleted = await ProviderScope.containerOf(
    sheet,
    listen: false,
  ).read(deleteAccountProvider.notifier).submit(password);
  if (!deleted && sheet.mounted) showFirstError(sheet);
}

class _DeleteAccount extends ConsumerStatefulWidget {
  const _DeleteAccount({
    required this.password,
    required this.onSubmitted,
    required this.onShowServers,
  });

  /// Disposed with this widget, which the sheet keeps until it is closed.
  final TextEditingController password;
  final VoidCallback onSubmitted;
  final VoidCallback onShowServers;

  @override
  ConsumerState<_DeleteAccount> createState() => _DeleteAccountState();
}

class _DeleteAccountState extends ConsumerState<_DeleteAccount> {
  final _ownedServers = GlobalKey();

  @override
  void dispose() {
    widget.password.dispose();
    super.dispose();
  }

  /// On a low screen the box would appear outside the visible part.
  void _showOwnedServers() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_ownedServers.currentContext case final box? when mounted) {
      Scrollable.ensureVisible(
        box,
        alignment: 0.5,
        duration: AppMotion.of(context, AppMotion.enterDuration),
        curve: AppMotion.curve,
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    final form = ref.watch(deleteAccountProvider);
    ref.listen(deleteAccountProvider, (_, form) {
      if (form.errors.containsKey(AccountDeleter.ownedServers)) {
        _showOwnedServers();
      }
    });
    final secondary = AppText.callout.copyWith(
      color: context.colors.textSecondary,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s16,
      children: [
        const Text(Strings.deleteAccountText, style: AppText.bodyStrong),
        Column(
          spacing: AppSpacing.s8,
          children: [
            for (final effect in Strings.deleteAccountEffects)
              BulletItem(child: Text(effect, style: secondary)),
          ],
        ),
        if (form.errors.containsKey(AccountDeleter.ownedServers))
          InfoBanner(
            key: _ownedServers,
            kind: BannerKind.warning,
            title: Strings.ownedServersTitle,
            message: Strings.ownedServersText,
            action: AppButton.secondary(
              label: Strings.toServers,
              onPressed: widget.onShowServers,
            ),
          ),
        PasswordField.current(
          label: Strings.password,
          hint: null,
          controller: widget.password,
          enabled: !form.busy,
          error: form.errors[AuthFields.password],
          textInputAction: TextInputAction.done,
          onChanged: () => ref
              .read(deleteAccountProvider.notifier)
              .change(widget.password.text, AuthFields.password),
          onSubmitted: widget.onSubmitted,
        ),
      ],
    );
  }
}
