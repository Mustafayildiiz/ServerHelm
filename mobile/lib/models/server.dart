import 'enums.dart';
import 'json.dart';

class Server {
  const Server({
    required this.id,
    required this.name,
    required this.description,
    required this.status,
    required this.health,
    required this.lastSeenAt,
    required this.bootedAt,
    required this.osInfo,
    required this.agentVersion,
    required this.agentPaired,
    required this.myRole,
    required this.capabilities,
    required this.assignableRoles,
    required this.openAlertCount,
    required this.serviceCount,
    required this.memberCount,
    required this.latestMetrics,
    required this.system,
    required this.terminal,
    required this.createdAt,
  });

  factory Server.fromJson(Json json) => Server(
    id: json.string('id'),
    name: json.string('name'),
    description: json.stringOrNull('description'),
    status: ServerStatus.parse(json.string('status')),
    health: ServerHealth.parse(json.string('health')),
    lastSeenAt: json.timeOrNull('last_seen_at'),
    bootedAt: json.timeOrNull('booted_at'),
    osInfo: json.stringOrNull('os_info'),
    agentVersion: json.stringOrNull('agent_version'),
    agentPaired: json.boolean('agent_paired'),
    myRole: Role.parse(json.string('my_role')),
    capabilities: enumsFromCodes(
      Capability.values,
      json.strings('capabilities'),
    ),
    assignableRoles: enumsFromCodes(
      Role.values,
      json.strings('assignable_roles'),
    ),
    openAlertCount: json.integer('open_alert_count'),
    serviceCount: json.integer('service_count'),
    memberCount: json.integer('member_count'),
    latestMetrics: json.objectOrNull('latest_metrics', MetricSample.fromJson),
    system: json.objectOrNull('system', ServerSystem.fromJson),
    terminal: switch (json.stringOrNull('terminal')) {
      final code? => TerminalAvailability.parse(code),
      null => null,
    },
    createdAt: json.time('created_at'),
  );

  final String id;
  final String name;
  final String? description;
  final ServerStatus status;
  final ServerHealth health;
  final DateTime? lastSeenAt;
  final DateTime? bootedAt;
  final String? osInfo;
  final String? agentVersion;

  /// Whether an agent has its key. While [health] is `pending` it has not connected yet;
  /// pairing again would fail.
  final bool agentPaired;
  final Role myRole;

  /// Role permissions on this server. Those on one service are in
  /// `Service.capabilities`.
  final Set<Capability> capabilities;

  /// Roles the user may give to others; empty without `member.manage`.
  final Set<Role> assignableRoles;
  final int openAlertCount;
  final int serviceCount;
  final int memberCount;

  /// Last known values, also while the server is offline.
  final MetricSample? latestMetrics;

  /// Last known values like [latestMetrics]; `null` also from an older backend.
  final ServerSystem? system;

  /// `null` without [Capability.terminalOpen], and from an older backend.
  final TerminalAvailability? terminal;
  final DateTime createdAt;

  bool can(Capability capability) => capabilities.contains(capability);
}

/// `Server.latest_metrics`.
class MetricSample {
  const MetricSample({
    required this.time,
    required this.cpuPct,
    required this.memPct,
    required this.diskPct,
    required this.tempC,
  });

  factory MetricSample.fromJson(Json json) => MetricSample(
    time: json.time('ts'),
    cpuPct: json.number('cpu_pct'),
    memPct: json.number('mem_pct'),
    diskPct: json.number('disk_pct'),
    tempC: json.numberOrNull('temp_c'),
  );

  final DateTime time;
  final double cpuPct;
  final double memPct;
  final double diskPct;
  final double? tempC;
}

/// `Server.system`. A `null` field is unknown.
class ServerSystem {
  const ServerSystem({
    required this.pingMs,
    required this.power,
    required this.memory,
    required this.disk,
    required this.downloadBps,
    required this.uploadBps,
    required this.rebootRequired,
  });

  factory ServerSystem.fromJson(Json json) => ServerSystem(
    pingMs: json.integerOrNull('ping_ms'),
    power: json.objectOrNull('power', ServerPower.fromJson),
    memory: _amount(json, 'mem'),
    disk: _amount(json, 'disk'),
    downloadBps: json.integerOrNull('net_rx_bps'),
    uploadBps: json.integerOrNull('net_tx_bps'),
    rebootRequired: json.booleanOrNull('reboot_required') ?? false,
  );

  static UsedAmount? _amount(Json json, String name) => switch ((
    json.integerOrNull('${name}_used_bytes'),
    json.integerOrNull('${name}_total_bytes'),
  )) {
    (final used?, final total?) => (used: used, total: total),
    _ => null,
  };

  final int? pingMs;

  /// `null` also when the server has no battery.
  final ServerPower? power;
  final UsedAmount? memory;
  final UsedAmount? disk;
  final int? downloadBps;
  final int? uploadBps;
  final bool rebootRequired;
}

/// Bytes in use and in all.
typedef UsedAmount = ({int used, int total});

class ServerPower {
  const ServerPower({
    required this.onBattery,
    required this.batteryPct,
    required this.healthPct,
  });

  factory ServerPower.fromJson(Json json) => ServerPower(
    onBattery: json.boolean('on_battery'),
    batteryPct: json.number('battery_pct'),
    healthPct: json.numberOrNull('battery_health_pct'),
  );

  final bool onBattery;
  final double batteryPct;

  /// How much of its first capacity the battery still has.
  final double? healthPct;
}

class Metrics {
  const Metrics({required this.bucket, required this.points});

  factory Metrics.fromJson(Json json) => Metrics(
    bucket: Duration(seconds: json.integer('bucket_seconds')),
    points: json.list('points', MetricPoint.fromJson),
  );

  /// Length of one point. The line is cut where two points are more than two buckets
  /// apart (docs/11).
  final Duration bucket;
  final List<MetricPoint> points;
}

class MetricPoint {
  const MetricPoint({
    required this.time,
    required this.cpuAvg,
    required this.cpuMax,
    required this.memAvg,
    required this.memMax,
    required this.diskMax,
    required this.tempMax,
  });

  factory MetricPoint.fromJson(Json json) => MetricPoint(
    time: json.time('ts'),
    cpuAvg: json.number('cpu_avg'),
    cpuMax: json.number('cpu_max'),
    memAvg: json.number('mem_avg'),
    memMax: json.number('mem_max'),
    diskMax: json.number('disk_max'),
    tempMax: json.numberOrNull('temp_max'),
  );

  final DateTime time;
  final double cpuAvg;
  final double cpuMax;
  final double memAvg;
  final double memMax;
  final double diskMax;
  final double? tempMax;
}

class Report {
  const Report({
    required this.days,
    required this.from,
    required this.to,
    required this.uptimePct,
    required this.offline,
    required this.commands,
    required this.alerts,
    required this.dailyCommands,
  });

  factory Report.fromJson(Json json) => Report(
    days: json.integer('days'),
    from: json.time('from'),
    to: json.time('to'),
    uptimePct: json.numberOrNull('uptime_pct'),
    offline: Duration(seconds: json.integer('offline_seconds')),
    commands: json.object('commands', ReportCommands.fromJson),
    alerts: json.object('alerts', ReportAlerts.fromJson),
    dailyCommands: json.list('daily_commands', DailyCommands.fromJson),
  );

  final int days;
  final DateTime from;
  final DateTime to;

  /// `null` when the server was never online.
  final double? uptimePct;
  final Duration offline;
  final ReportCommands commands;
  final ReportAlerts alerts;
  final List<DailyCommands> dailyCommands;
}

class ReportCommands {
  const ReportCommands({
    required this.total,
    required this.succeeded,
    required this.failed,
    required this.denied,
  });

  factory ReportCommands.fromJson(Json json) => ReportCommands(
    total: json.integer('total'),
    succeeded: json.integer('succeeded'),
    failed: json.integer('failed'),
    denied: json.integer('denied'),
  );

  final int total;
  final int succeeded;
  final int failed;

  /// Not part of [total].
  final int denied;
}

class ReportAlerts {
  const ReportAlerts({required this.opened, required this.resolved});

  factory ReportAlerts.fromJson(Json json) => ReportAlerts(
    opened: json.integer('opened'),
    resolved: json.integer('resolved'),
  );

  final int opened;
  final int resolved;
}

class DailyCommands {
  const DailyCommands({required this.date, required this.count});

  factory DailyCommands.fromJson(Json json) =>
      DailyCommands(date: json.date('date'), count: json.integer('count'));

  /// See [Json.date].
  final DateTime date;
  final int count;
}
