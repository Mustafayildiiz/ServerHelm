import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/notification_providers.dart';
import '../../providers/push_provider.dart';
import '../../widgets/widgets.dart';
import 'preferences_sheet.dart';

/// "Bildirimler" on screen 17. The switches change the general preference at once.
class NotificationSection extends ConsumerWidget {
  const NotificationSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Without push there is nothing that the permission would be good for.
    final isBlocked =
        ref.watch(pushProvider) &&
        ref.watch(notificationsAllowedProvider).value == false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppPage.hasHeaderRow(context) ? AppSpacing.s12 : AppSpacing.s16,
      children: [
        if (isBlocked)
          InfoBanner(
            kind: BannerKind.warning,
            title: Strings.notificationsOff,
            message: Strings.notificationsOffText,
            action: AppButton.secondary(
              label: Strings.openSettings,
              onPressed: () =>
                  ref.read(notificationPermissionProvider).openSettings(),
            ),
          ),
        DataView(
          value: ref.watch(preferencesProvider),
          errorTitle: Strings.preferencesFailed,
          onRetry: () => ref.invalidate(preferencesProvider),
          list: null,
          builder: (context, preferences) => _rows(context, ref, preferences),
        ),
      ],
    );
  }

  Widget _rows(
    BuildContext context,
    WidgetRef ref,
    NotificationPreferences preferences,
  ) {
    final busy = ref.watch(togglePreferenceProvider).busy;
    final general =
        (busy ? ref.read(togglePreferenceProvider.notifier).wanted : null) ??
        preferences.general;
    final hours =
        general.quietHours ??
        ref.read(preferencesProvider.notifier).lastQuietHours;

    void save(NotificationPreference preference) => showChangeResult(
      context,
      ref.read(togglePreferenceProvider.notifier).submit(preference),
      reload: () => ref.invalidate(preferencesProvider),
    );

    return ListGroup(
      children: [
        ToggleRow(
          label: Strings.pushAlerts,
          value: general.pushEnabled,
          onChanged: busy ? null : (on) => save(general.withPush(on)),
        ),
        ToggleRow(
          label: Strings.quietHours,
          description: Strings.timeRange(hours.start, hours.end),
          value: general.quietHours != null,
          onChanged: busy
              ? null
              : (on) => save(
                  on
                      ? general.withQuietHours(hours.start, hours.end)
                      : general.withQuietHours(null, null),
                ),
        ),
        SettingRow(
          icon: AppIcons.bell,
          label: Strings.notificationPreferences,
          // It starts with what is saved now.
          onTap: busy
              ? null
              : () => showPreferencesSheet(context, ref, preferences),
        ),
      ],
    );
  }
}
