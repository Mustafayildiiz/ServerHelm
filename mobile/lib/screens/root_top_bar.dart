import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/routes.dart';
import '../providers/server_providers.dart';
import '../widgets/widgets.dart';
import 'alerts/alert_list_screen.dart';
import 'servers/server_list_screen.dart';

/// Top bar of the first screen of each destination (docs/17, Üst bar). The screen
/// refreshes [unreadCountProvider] together with its own data.
GlassTopBar rootTopBar(
  BuildContext context,
  WidgetRef ref, {
  required String title,
}) => GlassTopBar.root(
  title: title,
  onSearch: () => context.go(AppRoutes.servers, extra: SearchRequest()),
  onNotifications: () =>
      context.go(AppRoutes.alerts, extra: NotificationsRequest()),
  hasUnread: ref.watch(
    unreadCountProvider.select((count) => (count.value ?? 0) > 0),
  ),
);
