import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/wait.dart';
import '../models/models.dart';
import 'app_providers.dart';

/// The servers of the user whose name contains a text. [allServers] is every server.
final serversProvider = FutureProvider.autoDispose.family<List<Server>, String>(
  (ref, query) => ref
      .watch(repositoriesProvider)
      .servers
      .servers(query: query == allServers ? null : query),
);

const allServers = '';

/// The newest alerts that are not resolved, for screen 3.
final latestAlertsProvider = FutureProvider.autoDispose<List<Alert>>((
  ref,
) async {
  final page = await ref
      .watch(repositoriesProvider)
      .alerts
      .alerts(statuses: {AlertStatus.open, AlertStatus.acknowledged}, limit: 3);
  return page.items;
});

/// Unread notifications, for the dot on the bell of the root screens.
final unreadCountProvider = FutureProvider.autoDispose<int>((ref) async {
  final page = await ref
      .watch(repositoriesProvider)
      .notifications
      .notifications(limit: 1);
  return page.unreadCount;
});

/// The server that was paired last. Until its agent reports for the first time the
/// backend still calls it `pending`, like a server without an agent.
final pairedServerProvider =
    NotifierProvider<PairedServer, ({String id, Wait wait})?>(PairedServer.new);

class PairedServer extends Notifier<({String id, Wait wait})?> {
  /// How long to wait for the agent (docs/17, 5).
  static const _patience = Duration(seconds: 60);

  @override
  ({String id, Wait wait})? build() => null;

  void set(String id) =>
      state = (id: id, wait: Wait(ref.read(clockProvider)(), _patience));

  void clear() => state = null;
}

/// The wait for the agent of a server that was just paired, otherwise `null`.
final agentWaitProvider = Provider.autoDispose.family<Wait?, String>((ref, id) {
  final paired = ref.watch(pairedServerProvider);
  return paired?.id == id ? paired?.wait : null;
});
