import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_providers.dart';
import '../../providers/notification_providers.dart';
import '../../widgets/widgets.dart';
import '../auth/auth_fields.dart';
import 'delete_account_sheet.dart';

/// "Hesap" on screen 17, with the sheets for the name, the password and the end of the account.
class AccountSection extends ConsumerStatefulWidget {
  const AccountSection({super.key});

  @override
  ConsumerState<AccountSection> createState() => _AccountSectionState();
}

class _AccountSectionState extends ConsumerState<AccountSection> {
  // Of the sheets. They live here because those still show them while they close.
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _current = TextEditingController();
  final _fresh = TextEditingController();
  final _confirmation = TextEditingController();
  final _freshFocus = FocusNode();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _current.dispose();
    _fresh.dispose();
    _confirmation.dispose();
    _freshFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListGroup(
    children: [
      SettingRow(
        icon: AppIcons.user,
        label: Strings.editProfile,
        value: Strings.editProfileValue,
        onTap: _editProfile,
      ),
      SettingRow(
        icon: AppIcons.lock,
        label: Strings.changePassword,
        onTap: _changePassword,
      ),
      SettingRow(
        icon: AppIcons.trash,
        label: Strings.deleteAccount,
        danger: true,
        onTap: () => showDeleteAccount(context),
      ),
    ],
  );

  Future<void> _editProfile() async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    _name.text = user.displayName;
    _email.text = user.email;
    await showGlassSheet<void>(
      context,
      title: Strings.editProfile,
      hasUnsavedChanges: () => _name.text.trim() != user.displayName,
      content: (sheet) => Consumer(
        builder: (_, ref, _) {
          final form = ref.watch(editProfileProvider);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.s16,
            children: [
              AppTextField(
                label: Strings.displayName,
                hint: Strings.displayNameHint,
                controller: _name,
                enabled: !form.busy,
                error: form.errors[AuthFields.displayName],
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                onChanged: (_) => ref
                    .read(editProfileProvider.notifier)
                    .change(_name.text.trim(), AuthFields.displayName),
                onSubmitted: (_) => _saveProfile(sheet),
              ),
              AppTextField(
                label: Strings.email,
                controller: _email,
                enabled: false,
              ),
              const PageNote(Strings.emailFixed),
            ],
          );
        },
      ),
      actions: (sheet) => [
        Consumer(
          builder: (_, ref, _) {
            final form = ref.watch(editProfileProvider);
            return SubmitButton(
              label: Strings.save,
              busy: form.busy,
              wait: form.wait,
              onPressed: () => _saveProfile(sheet),
            );
          },
        ),
      ],
    );
  }

  Future<void> _saveProfile(BuildContext sheet) async {
    // Every error is shown at a field, so none is thrown.
    final form = ref.read(editProfileProvider.notifier);
    final saved = await form.submit(_name.text.trim());
    if (!saved) {
      if (sheet.mounted) showFirstError(sheet);
      return;
    }
    if (sheet.mounted) Navigator.of(sheet).pop();
    if (mounted) showGlassSnackbar(context, Strings.nameUpdated);
  }

  bool get _isPasswordValid =>
      _current.text.isNotEmpty &&
      NewPasswordFields.areValid(_fresh.text, _confirmation.text);

  PasswordValues get _passwords => (current: _current.text, fresh: _fresh.text);

  Future<void> _changePassword() async {
    final fields = [_current, _fresh, _confirmation];
    for (final field in fields) {
      field.clear();
    }
    final changed = await showGlassSheet<bool>(
      context,
      title: Strings.changePassword,
      hasUnsavedChanges: () => fields.any((field) => field.text.isNotEmpty),
      content: (sheet) => Consumer(
        builder: (_, ref, _) {
          final form = ref.watch(changePasswordProvider);
          void changed(String field) => ref
              .read(changePasswordProvider.notifier)
              .change(_passwords, field);
          return AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.s16,
              children: [
                PasswordField.current(
                  label: Strings.currentPassword,
                  hint: null,
                  controller: _current,
                  enabled: !form.busy,
                  error: form.errors[PasswordChanger.current],
                  textInputAction: TextInputAction.next,
                  onChanged: () => changed(PasswordChanger.current),
                  onSubmitted: _freshFocus.requestFocus,
                ),
                NewPasswordFields(
                  password: _fresh,
                  confirmation: _confirmation,
                  passwordFocus: _freshFocus,
                  confirmationLabel: Strings.confirmNewPassword,
                  enabled: !form.busy,
                  error: form.errors[PasswordChanger.fresh],
                  onChanged: () => changed(PasswordChanger.fresh),
                  onSubmitted: () => _savePassword(sheet),
                ),
              ],
            ),
          );
        },
      ),
      actions: (sheet) => [
        ListenableBuilder(
          listenable: Listenable.merge(fields),
          builder: (_, _) => Consumer(
            builder: (_, ref, _) {
              final form = ref.watch(changePasswordProvider);
              return SubmitButton(
                label: Strings.updatePassword,
                busy: form.busy,
                wait: form.wait,
                onPressed: _isPasswordValid ? () => _savePassword(sheet) : null,
              );
            },
          ),
        ),
      ],
    );
    if ((changed ?? false) && mounted) {
      showGlassSnackbar(context, Strings.passwordChanged);
    }
  }

  Future<void> _savePassword(BuildContext sheet) async {
    if (!_isPasswordValid) return;
    // Every error is shown at a field, so none is thrown.
    final form = ref.read(changePasswordProvider.notifier);
    if (!await form.submit(_passwords)) {
      if (sheet.mounted) showFirstError(sheet);
      return;
    }
    if (!sheet.mounted) {
      // Closed in the meantime. The user has to know which password is right now.
      if (mounted) showGlassSnackbar(context, Strings.passwordChanged);
      return;
    }
    savePassword();
    Navigator.of(sheet).pop(true);
  }
}
