import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/customization.dart';
import '../core/format.dart';
import '../core/routes.dart';
import '../core/strings.dart';
import '../core/theme/theme.dart';
import '../models/models.dart';
import '../providers/app_providers.dart';
import '../providers/customization_provider.dart';
import '../providers/server_providers.dart';
import '../providers/service_providers.dart';
import '../widgets/widgets.dart';
import 'alerts/alert_parts.dart';
import 'labels.dart';
import 'servers/metric_chart_card.dart';
import 'services/service_card.dart';
import 'services/service_list_screen.dart';

/// The open alerts of all servers in one row: the only one itself, or how many there are.
class HomeAlerts extends ConsumerWidget {
  const HomeAlerts({super.key, required this.count, required this.alerts});

  final int count;

  /// Newest first, at least one.
  final List<Alert> alerts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final newest = alerts.first;
    if (count == 1) {
      return AlertTile(
        key: ValueKey(newest.id),
        alert: newest,
        now: ref.watch(clockProvider)(),
        onTap: () => context.push(AppRoutes.alert(newest.id)),
      );
    }
    final worst = alerts.firstWhere(
      (alert) => alert.severity == AlertSeverity.critical,
      orElse: () => newest,
    );
    return Keep(
      value: (
        label: alertLabel(worst),
        title: Strings.openAlerts(count),
        subtitle: Strings.latestAlert(newest.title, newest.serverName),
      ),
      builder: (context, shown) => AlertRow(
        kind: shown.label.$1,
        severity: shown.label.$2,
        title: shown.title,
        subtitle: shown.subtitle,
        onTap: () => context.go(AppRoutes.alerts),
      ),
    );
  }
}

/// The services of [server] that the user pinned, or up to four of them, those that need
/// attention first.
class HomeServices extends ConsumerWidget implements StartsWithHeading {
  const HomeServices(this.server, {super.key});

  final Server server;

  static const _most = 4;

  static int _urgency(Service service) => switch (service.status) {
    ServiceStatus.unhealthy => 0,
    ServiceStatus.stopped => 1,
    ServiceStatus.restarting => 2,
    _ => 3,
  };

  static int _compare(Service a, Service b) {
    final order = _urgency(a).compareTo(_urgency(b));
    return order != 0 ? order : a.name.compareTo(b.name);
  }

  /// [services] with the pinned ones in front, but behind what is unhealthy.
  static List<Service> _arrange(List<Service> services, List<String> pins) {
    int rank(Service service) => switch (pins.indexOf(service.id)) {
      _ when service.status == ServiceStatus.unhealthy => -1,
      -1 => pins.length,
      final place => place,
    };
    return [
      for (var i = -1; i <= pins.length; i++)
        ...services.where((service) => rank(service) == i),
    ];
  }

  /// The first ones of [services], and always those that are pinned and those with a
  /// command that was sent here: their row tells how it ended. With pins, nothing that is
  /// unhealthy is left out either.
  static List<Service> _choose(
    WidgetRef ref,
    List<Service> services,
    List<String> pins,
  ) {
    final hasPins = services.any((service) => pins.contains(service.id));
    final always = {
      for (final service in services)
        // Listens to each of them, whatever the others say.
        if (_isFollowed(ref, service) ||
            pins.contains(service.id) ||
            hasPins && service.status == ServiceStatus.unhealthy)
          service.id,
    };
    final others = services
        .where((service) => !always.contains(service.id))
        .take(_most - always.length.clamp(0, _most))
        .map((service) => service.id)
        .toSet();
    return [
      for (final service in services)
        if (always.contains(service.id) || others.contains(service.id)) service,
    ];
  }

  static bool _isFollowed(WidgetRef ref, Service service) {
    final lane = (serviceId: service.id, isLog: false);
    final hasCommand = ref.watch(
      followedCommandProvider(lane).select((state) => state.command != null),
    );
    final isSending = ref.watch(
      sendCommandProvider(lane).select((state) => state.busy),
    );
    return hasCommand || isSending;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = servicesProvider((
      serverId: server.id,
      query: allServices,
    ));
    final pins =
        ref.watch(
          customizationProvider.select((custom) => custom.pins[server.id]),
        ) ??
        const <String>[];
    return DataView(
      value: ref.watch(provider),
      list: null,
      errorTitle: Strings.servicesFailed,
      frame: _withoutHeading,
      onRetry: () => ref.invalidate(provider),
      builder: (context, all) {
        final services = [
          for (final service in all)
            if (service.status != ServiceStatus.missing) service,
        ]..sort(_compare);
        final isOffline = server.health == ServerHealth.offline;
        return _Section(
          title: Strings.titleServices,
          detail: switch (services) {
            [] => null,
            _ when isOffline => Strings.lastKnownState,
            _ => Strings.groupRunning(
              services.where((service) => service.isUp).length,
              services.length,
            ),
          },
          onAll: () => context.push(AppRoutes.services(server.id)),
          child: services.isEmpty
              ? ServiceListScreen.noServicesState
              : ListGroup(
                  children: [
                    for (final service in _choose(
                      ref,
                      _arrange(services, pins),
                      pins,
                    ))
                      ServiceCard.compact(
                        key: ValueKey(service.id),
                        service: service,
                        isOffline: isOffline,
                        onReload: () {
                          // Screen 9 may be open in another tab. It does not refresh
                          // itself.
                          ref.invalidate(serviceProvider(service.id));
                          return ref.refresh(provider.future);
                        },
                        onTap: () =>
                            context.push(AppRoutes.service(service.id)),
                      ),
                  ],
                ),
        );
      },
    );
  }
}

/// The CPU of the last day of [server].
class HomeChart extends ConsumerWidget {
  const HomeChart(this.server, {super.key});

  final Server server;

  @override
  Widget build(BuildContext context, WidgetRef ref) => DataView(
    value: ref.watch(lastDayProvider(server.id)),
    list: null,
    errorTitle: Strings.metricsFailed,
    onRetry: () => ref.invalidate(lastDayProvider(server.id)),
    builder: (_, metrics) => Keep(
      value: metrics,
      builder: (context, metrics) => MetricChartCard.overview(
        metrics: metrics,
        onTap: () => context.push(AppRoutes.metrics(server.id)),
      ),
    ),
  );
}

/// The last commands on [server].
class HomeCommands extends ConsumerWidget implements StartsWithHeading {
  const HomeCommands(this.server, {super.key});

  final Server server;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = recentCommandsProvider(server.id);
    final now = ref.watch(clockProvider)();
    return DataView(
      value: ref.watch(provider),
      list: null,
      errorTitle: Strings.recentCommandsFailed,
      frame: _withoutHeading,
      onRetry: () => ref.invalidate(provider),
      builder: (context, commands) => _Section(
        title: Strings.recentCommands,
        onAll: server.can(Capability.auditRead)
            ? () => context.push(AppRoutes.audit(server.id))
            : null,
        child: Keep(
          value: [
            for (final command in commands)
              (
                status: command.status,
                title: Strings.withDetail(
                  command.serviceName,
                  actionLabel(command.action),
                ),
                detail: [
                  if (command.status != CommandStatus.succeeded)
                    commandStatusLabel(command.status),
                  command.requestedBy.displayName,
                  formatElapsed(command.createdAt, now),
                ].join(', '),
              ),
          ],
          builder: (_, rows) => ListGroup(
            children: [
              for (final row in rows)
                CommandRow(
                  badge: commandBadge(row.status),
                  title: row.title,
                  detail: row.detail,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The loading or error state of a section, with the whole gap above it.
Widget _withoutHeading(Widget state) => Padding(
  padding: const EdgeInsets.only(top: AppSpacing.s8),
  child: state,
);

/// A heading as high as the touch area of its link, also without one.
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    this.detail,
    required this.onAll,
    required this.child,
  });

  final String title;
  final String? detail;
  final VoidCallback? onAll;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.touch),
        child: SectionHeader(
          title,
          detail: detail,
          trailing: onAll == null
              ? null
              : AppLink.trailing(label: Strings.all, onPressed: onAll),
        ),
      ),
      child,
    ],
  );
}
