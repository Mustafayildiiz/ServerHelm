import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../providers/app_providers.dart';
import '../../providers/appearance_provider.dart';
import '../../providers/notification_providers.dart';
import '../../providers/server_providers.dart';
import '../../providers/update_provider.dart';
import '../../widgets/widgets.dart';
import '../auth/sign_out.dart';
import '../root_top_bar.dart';
import '../update_row.dart';
import 'account_section.dart';
import 'notification_section.dart';

/// 17. Settings: the profile, the look, notifications and the account.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  /// The look is on this phone only, so there is nothing to load for it.
  Future<void> _refresh(WidgetRef ref) {
    ref
      ..invalidate(unreadCountProvider)
      ..invalidate(notificationsAllowedProvider);
    return (
      ref.refresh(preferencesProvider.future),
      ref.read(authServiceProvider).syncUser(),
    ).wait;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    topBar: rootTopBar(context, ref, title: Strings.navSettings),
    builder: (context, padding) => AutoRefresh(
      edgeOffset: padding.top,
      onRefresh: () => _refresh(ref),
      child: AppPageColumns(
        padding: padding,
        leading: const [
          _Profile(),
          SectionHeader(Strings.appearance),
          AppearanceSection(),
        ],
        trailing: [
          const SectionHeader(Strings.notifications),
          const NotificationSection(),
          const SectionHeader(Strings.account),
          const AccountSection(),
          const SectionHeader(Strings.information),
          ListGroup(
            children: [
              SettingRow(
                icon: AppIcons.question,
                label: Strings.titleHelp,
                onTap: () => context.push(AppRoutes.help),
              ),
              SettingRow(
                icon: AppIcons.info,
                label: Strings.titleAbout,
                onTap: () => context.push(AppRoutes.about),
              ),
            ],
          ),
          if (ref.watch(updateProvider) case final version?)
            UpdateRow.settings(version),
          AppButton.secondary(
            label: Strings.signOut,
            onPressed: () => confirmSignOut(context, ref),
          ),
          PageNote(Strings.version(appVersion), textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _Profile extends ConsumerWidget {
  const _Profile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // `null` for the moment in which the screen closes after a sign-out.
    final user = ref.watch(currentUserProvider);
    return ListGroup(
      children: [
        MemberRow(name: user?.displayName ?? '', detail: user?.email ?? ''),
      ],
    );
  }
}

/// The look of the app on this phone. Every choice applies at once.
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(appearanceProvider);
    final notifier = ref.read(appearanceProvider.notifier);
    return ListGroup(
      children: [
        ThemeRow(selected: appearance.theme, onChanged: notifier.setTheme),
        AccentRow(selected: appearance.accent, onChanged: notifier.setAccent),
        ToggleRow(
          label: Strings.glassEffect,
          description: Strings.glassEffectText,
          value: appearance.glass,
          onChanged: notifier.setGlass,
        ),
        // Shows the choice of the user, also while the phone removes animations.
        ToggleRow(
          label: Strings.animations,
          description: Strings.animationsText,
          value: appearance.motion,
          onChanged: notifier.setMotion,
        ),
      ],
    );
  }
}
