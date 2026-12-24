import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/strings.dart';
import '../../models/models.dart';
import '../../providers/app_providers.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';

/// `Card/Server` of a [server], the same on screens 3, 4 and 6 (docs/17, 3).
class ServerSummaryCard extends ConsumerWidget {
  const ServerSummaryCard({super.key, required this.server, this.onTap});

  final Server server;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    // Right after pairing the agent does not have its key yet.
    final connecting =
        server.agentPaired ||
        !(ref.watch(agentWaitProvider(server.id))?.isOver(now) ?? true);
    final lastSeen = switch (server.lastSeenAt) {
      final time? => Strings.lastSeen(formatElapsed(time, now)),
      null => null,
    };
    return ServerCard(
      name: server.name,
      subtitle: switch (server.health) {
        ServerHealth.offline || ServerHealth.pending => lastSeen,
        _ => formatUptime(server.bootedAt, now),
      },
      badge: healthBadge(server.health),
      cpuPercent: server.latestMetrics?.cpuPct,
      ramPercent: server.latestMetrics?.memPct,
      note: switch (server.health) {
        ServerHealth.offline => Strings.offlineNote,
        ServerHealth.pending when connecting => Strings.paired,
        ServerHealth.pending =>
          server.can(Capability.serverManage)
              ? Strings.pendingNote
              : Strings.pendingMemberNote,
        _ => null,
      },
      onTap: onTap,
    );
  }
}
