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
class ServerSummaryCard extends ConsumerStatefulWidget {
  const ServerSummaryCard({
    super.key,
    required this.server,
    this.showCpu = true,
    this.onTap,
    required this.onEdit,
  });

  final Server server;

  /// Off on screen 3, where the gauges show it.
  final bool showCpu;
  final VoidCallback? onTap;

  /// Opens "Sunucuyu düzenle". The pencil is shown only with `server.manage`.
  final VoidCallback onEdit;

  @override
  ConsumerState<ServerSummaryCard> createState() => _ServerSummaryCardState();
}

class _ServerSummaryCardState extends ConsumerState<ServerSummaryCard> {
  @override
  Widget build(BuildContext context) {
    final server = widget.server;
    final now = ref.watch(clockProvider)();
    // Right after pairing the agent does not have its key yet.
    final connecting =
        server.agentPaired ||
        !(ref.watch(agentWaitProvider(server.id))?.isOver(now) ?? true);
    final lastSeen = switch (server.lastSeenAt) {
      final time? => Strings.lastSeen(formatElapsed(time, now)),
      null => null,
    };
    final managed = server.can(Capability.serverManage);
    final metrics = server.latestMetrics;
    return Keep(
      // Without the time of the metrics, which changes with every refresh.
      value: (
        name: server.name,
        subtitle: switch (server.health) {
          ServerHealth.offline || ServerHealth.pending => lastSeen,
          _ => formatUptime(server.bootedAt, now),
        },
        health: server.health,
        cpu: metrics?.cpuPct,
        ram: metrics?.memPct,
        disk: metrics?.diskPct,
        note: switch (server.health) {
          ServerHealth.offline => Strings.offlineNote,
          ServerHealth.pending when connecting => Strings.paired,
          ServerHealth.pending =>
            managed ? Strings.pendingNote : Strings.pendingMemberNote,
          _ => null,
        },
        showCpu: widget.showCpu,
        managed: managed,
        opens: widget.onTap != null,
      ),
      builder: (_, shown) => ServerCard(
        name: shown.name,
        subtitle: shown.subtitle,
        status: healthBadge(shown.health),
        isOffline: shown.health == ServerHealth.offline,
        meters: [
          if (shown.health != ServerHealth.pending) ...[
            if (shown.showCpu) (Strings.cpu, shown.cpu),
            (Strings.ram, shown.ram),
            (Strings.disk, shown.disk),
          ],
        ],
        note: shown.note,
        editLabel: Strings.editServerNamed(shown.name),
        // The callbacks of the newest widget, because this one is kept.
        onEdit: shown.managed ? () => widget.onEdit() : null,
        onTap: shown.opens ? () => widget.onTap?.call() : null,
      ),
    );
  }
}
