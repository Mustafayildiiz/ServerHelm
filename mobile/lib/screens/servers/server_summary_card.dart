import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../models/models.dart';
import '../../providers/app_providers.dart';
import '../../providers/customization_provider.dart';
import '../../providers/server_providers.dart';
import '../../widgets/widgets.dart';
import '../labels.dart';

/// `Card/Server` of a [server], on screens 4 and 6, and larger on screen 3 (docs/17, 3).
class ServerSummaryCard extends ConsumerStatefulWidget {
  const ServerSummaryCard({
    super.key,
    required this.server,
    this.isOverview = false,
    this.onTap,
    required this.onEdit,
  });

  final Server server;

  /// Screen 3: gauges, and temperature, ping, battery and alerts below them. The screen itself says what
  /// an offline agent means.
  final bool isOverview;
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
    final (mark, look) = ref.watch(
      customizationProvider.select(
        (custom) => (custom.looks[server.id], custom.cardLook),
      ),
    );
    // Old values would mislead here: the power may be back.
    final system = server.health == ServerHealth.offline ? null : server.system;
    return Keep(
      // Without the time of the metrics, which changes with every refresh.
      value: (
        name: server.name,
        mark: mark,
        look: look,
        subtitle: switch (server.health) {
          ServerHealth.offline || ServerHealth.pending => lastSeen,
          _ => formatUptime(server.bootedAt, now),
        },
        health: server.health,
        cpu: metrics?.cpuPct,
        ram: metrics?.memPct,
        disk: metrics?.diskPct,
        note: switch (server.health) {
          ServerHealth.offline =>
            widget.isOverview ? null : Strings.offlineNote,
          ServerHealth.pending when connecting => Strings.paired,
          ServerHealth.pending =>
            managed ? Strings.pendingNote : Strings.pendingMemberNote,
          _ => null,
        },
        overview: widget.isOverview
            ? (
                temperature: metrics?.tempC,
                ping: system?.pingMs,
                battery: switch (system?.power) {
                  ServerPower(onBattery: true, :final batteryPct) => batteryPct,
                  _ => null,
                },
                alerts: server.openAlertCount,
              )
            : null,
        managed: managed,
        opens: widget.onTap != null,
      ),
      builder: (_, shown) {
        final paired = shown.health != ServerHealth.pending;
        final meters = [
          if (paired) ...[
            (Strings.cpu, shown.cpu),
            (Strings.ram, shown.ram),
            (Strings.disk, shown.disk),
          ],
        ];
        final status = healthBadge(shown.health);
        final isOffline = shown.health == ServerHealth.offline;
        final editLabel = Strings.editServerNamed(shown.name);
        // The callbacks of the newest widget, because this one is kept.
        final onEdit = shown.managed ? () => widget.onEdit() : null;
        final onTap = shown.opens ? () => widget.onTap?.call() : null;
        return switch (shown.overview) {
          null => ServerCard(
            name: shown.name,
            mark: shown.mark,
            subtitle: shown.subtitle,
            status: status,
            isOffline: isOffline,
            meters: meters,
            note: shown.note,
            editLabel: editLabel,
            onEdit: onEdit,
            onTap: onTap,
          ),
          final overview => ServerCard.overview(
            name: shown.name,
            mark: shown.mark,
            look: shown.look,
            subtitle: shown.subtitle,
            status: status,
            isOffline: isOffline,
            meters: meters,
            details: [
              if (paired) ...[
                if (overview.temperature case final celsius?)
                  (Strings.temperature, formatTemperature(celsius)),
                if (overview.ping case final ms?)
                  (Strings.ping, formatPing(ms)),
                if (overview.battery case final percent?)
                  (null, Strings.onBattery(formatPercent(percent))),
                if (overview.alerts > 0)
                  (null, Strings.openAlerts(overview.alerts)),
              ],
            ],
            note: shown.note,
            // The way to pair, or something to wait for.
            noteIcon: shown.note == Strings.pendingNote
                ? AppIcons.qrCode
                : AppIcons.clock,
            editLabel: editLabel,
            onEdit: onEdit,
            onTap: onTap,
          ),
        };
      },
    );
  }
}
