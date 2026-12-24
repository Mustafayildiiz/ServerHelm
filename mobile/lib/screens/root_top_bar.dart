import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/routes.dart';
import '../providers/server_providers.dart';
import '../widgets/widgets.dart';
import 'servers/server_list_screen.dart';

/// Top bar of the first screen of each destination (docs/17, Üst bar). The screen
/// refreshes [unreadCountProvider] together with its own data.
GlassTopBar rootTopBar(BuildContext context, WidgetRef ref) => GlassTopBar.root(
  onSearch: () =>
      context.go(AppRoutes.servers, extra: ServerListRequest.search()),
  onNotifications: () => context.go(AppRoutes.alerts),
  hasUnread: (ref.watch(unreadCountProvider).value ?? 0) > 0,
);
