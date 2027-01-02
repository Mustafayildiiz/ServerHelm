/// What the widgets show, as texts and names of colours and icons. `HomeWidgets.kt` only
/// draws it.
library;

import '../core/format.dart';
import '../core/strings.dart';
import '../models/models.dart';
import '../screens/labels.dart';
import '../widgets/widgets.dart';
import 'home_widgets.dart';
import 'widget_target.dart';

typedef WidgetView = Map<String, Object?>;

/// The user is not a member any more, or the server is gone.
WidgetView noAccessView() => {
  'type': 'message',
  'icon': 'lock',
  'title': Strings.widgetNoAccess,
  'text': Strings.widgetNoAccessText,
  'target': WidgetTarget.servers,
};

WidgetView alertsView(List<Server> servers, List<Alert> alerts, DateTime now) {
  final count = servers.fold(0, (sum, server) => sum + server.openAlertCount);
  final newest = alerts.firstOrNull;
  if (count == 0 || newest == null) {
    return {
      'type': 'alerts',
      'count': '',
      'title': Strings.widgetNoAlerts,
      'text': Strings.widgetAllServers,
      'target': WidgetTarget.alerts,
    };
  }
  return {
    'type': 'alerts',
    'count': count > 99 ? '99+' : '$count',
    'title': newest.title,
    'text': '${newest.serverName}, ${_time(newest.openedAt, now)}',
    'target': count == 1 ? WidgetTarget.alert(newest.id) : WidgetTarget.alerts,
  };
}

WidgetView serverView(Server server, DateTime now) {
  final badge = healthBadge(server.health);
  final isOnline = switch (server.health) {
    ServerHealth.ok || ServerHealth.warning => true,
    _ => false,
  };
  final metrics = isOnline ? server.latestMetrics : null;
  return {
    'type': 'server',
    'title': server.name,
    'icon': _healthIcon(server.health),
    'status': badge.label,
    'detail': isOnline
        ? [
            formatUptime(server.bootedAt, now),
            if (metrics?.tempC case final celsius?) formatTemperature(celsius),
          ].where((text) => text != noValue).join(', ')
        : badge.label,
    'meters': [
      for (final (label, percent) in [
        (Strings.cpu, metrics?.cpuPct),
        (Strings.ram, metrics?.memPct),
        (Strings.disk, metrics?.diskPct),
      ])
        {
          'label': label,
          'value': formatPercent(percent),
          'percent': percent?.round().clamp(0, 100) ?? 0,
          'level': MeterLevel.fromPercent(percent).name,
        },
    ],
    // Only a tall widget has room for these.
    'facts': [
      if (isOnline) ...[
        if (server.system?.pingMs case final ms?)
          {'label': Strings.ping, 'value': formatPing(ms)},
        if (server.system?.power case final power?)
          {
            'label': Strings.power,
            'value': (power.onBattery ? Strings.onBattery : Strings.pluggedIn)(
              formatPercent(power.batteryPct),
            ),
          },
      ],
    ],
    'target': WidgetTarget.server(server.id),
  };
}

WidgetView servicesView(
  Server server,
  List<ChosenService> chosen,
  List<Service> services,
) {
  final byId = {for (final service in services) service.id: service};
  return {
    'type': 'services',
    'title': server.name,
    'server_id': server.id,
    'rows': [
      for (final (:id, :name) in chosen) _row(server, id, name, byId[id]),
    ],
    'target': WidgetTarget.services(server.id),
  };
}

WidgetView _row(Server server, String id, String name, Service? service) {
  final status = service?.status ?? ServiceStatus.missing;
  final active = service?.activeCommand;
  final isStarting = active?.action == CommandAction.start;
  return {
    'id': id,
    'name': service?.name ?? name,
    'label': isStarting ? Strings.widgetStarting : serviceStatusLabel(status),
    'icon': isStarting
        ? 'clock'
        : switch (status) {
            ServiceStatus.running => 'success',
            ServiceStatus.stopped => 'stop',
            ServiceStatus.restarting => 'restart',
            ServiceStatus.unhealthy => 'warning',
            ServiceStatus.missing => 'missing',
            ServiceStatus.unknown => 'info',
          },
    'can_start':
        status == ServiceStatus.stopped &&
        active == null &&
        server.status == ServerStatus.online &&
        service!.can(Capability.serviceStart),
    'target': WidgetTarget.service(id),
  };
}

String _healthIcon(ServerHealth health) => switch (health) {
  ServerHealth.ok => 'success',
  ServerHealth.warning => 'warning',
  ServerHealth.offline => 'offline',
  ServerHealth.pending => 'clock',
  ServerHealth.unknown => 'info',
};

/// The time of today, or the day.
String _time(DateTime time, DateTime now) {
  final (day, today) = (time.toLocal(), now.toLocal());
  final isToday =
      day.year == today.year &&
      day.month == today.month &&
      day.day == today.day;
  return isToday ? formatClock(time) : formatDay(time);
}
