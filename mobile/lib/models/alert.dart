import 'account.dart';
import 'enums.dart';
import 'json.dart';

class AlertRule {
  const AlertRule({
    required this.id,
    required this.serverId,
    required this.serviceId,
    required this.kind,
    required this.operator,
    required this.threshold,
    required this.durationSeconds,
    required this.severity,
    required this.enabled,
  });

  factory AlertRule.fromJson(Json json) {
    final operator = json.stringOrNull('operator');
    return AlertRule(
      id: json.string('id'),
      serverId: json.string('server_id'),
      serviceId: json.stringOrNull('service_id'),
      kind: AlertKind.parse(json.string('metric')),
      operator: operator == null ? null : AlertOperator.parse(operator),
      threshold: json.numberOrNull('threshold'),
      durationSeconds: json.integer('duration_s'),
      severity: AlertSeverity.parse(json.string('severity')),
      enabled: json.boolean('enabled'),
    );
  }

  final String id;
  final String serverId;

  /// `null` for all services, and for kinds that are not about a service.
  final String? serviceId;
  final AlertKind kind;

  /// Set together with [threshold], for metric kinds only.
  final AlertOperator? operator;
  final double? threshold;
  final int durationSeconds;
  final AlertSeverity severity;
  final bool enabled;
}

/// Body of `POST /servers/{id}/alert-rules`.
class NewAlertRule {
  const NewAlertRule({
    required this.kind,
    required this.durationSeconds,
    required this.severity,
    this.serviceId,
    this.operator,
    this.threshold,
    this.enabled = true,
  });

  final AlertKind kind;
  final int durationSeconds;
  final AlertSeverity severity;
  final String? serviceId;
  final AlertOperator? operator;
  final double? threshold;
  final bool enabled;

  Map<String, Object?> toJson() => {
    'service_id': serviceId,
    'metric': kind.code,
    'operator': operator?.code,
    'threshold': threshold,
    'duration_s': durationSeconds,
    'severity': severity.code,
    'enabled': enabled,
  };
}

/// Body of `PATCH /alert-rules/{id}`; `null` leaves a value as it is.
class AlertRuleChanges {
  const AlertRuleChanges({
    this.threshold,
    this.operator,
    this.durationSeconds,
    this.severity,
    this.enabled,
  });

  final double? threshold;
  final AlertOperator? operator;
  final int? durationSeconds;
  final AlertSeverity? severity;
  final bool? enabled;

  Map<String, Object?> toJson() => {
    'threshold': ?threshold,
    'operator': ?operator?.code,
    'duration_s': ?durationSeconds,
    'severity': ?severity?.code,
    'enabled': ?enabled,
  };
}

class Alert {
  const Alert({
    required this.id,
    required this.serverId,
    required this.serverName,
    required this.serviceId,
    required this.serviceName,
    required this.ruleId,
    required this.kind,
    required this.severity,
    required this.threshold,
    required this.value,
    required this.title,
    required this.status,
    required this.openedAt,
    required this.acknowledgedBy,
    required this.acknowledgedAt,
    required this.resolvedBy,
    required this.resolvedAt,
    required this.canAck,
  });

  factory Alert.fromJson(Json json) => Alert(
    id: json.string('id'),
    serverId: json.string('server_id'),
    serverName: json.string('server_name'),
    serviceId: json.stringOrNull('service_id'),
    serviceName: json.stringOrNull('service_name'),
    ruleId: json.stringOrNull('rule_id'),
    kind: AlertKind.parse(json.string('metric')),
    severity: AlertSeverity.parse(json.string('severity')),
    threshold: json.numberOrNull('threshold'),
    value: json.numberOrNull('value'),
    title: json.string('title'),
    status: AlertStatus.parse(json.string('status')),
    openedAt: json.time('opened_at'),
    acknowledgedBy: json.objectOrNull('acknowledged_by', UserRef.fromJson),
    acknowledgedAt: json.timeOrNull('acknowledged_at'),
    resolvedBy: json.objectOrNull('resolved_by', UserRef.fromJson),
    resolvedAt: json.timeOrNull('resolved_at'),
    canAck: json.boolean('can_ack'),
  );

  final String id;
  final String serverId;
  final String serverName;
  final String? serviceId;
  final String? serviceName;

  /// `null` when the rule was deleted.
  final String? ruleId;
  final AlertKind kind;
  final AlertSeverity severity;

  /// Threshold and value at the time of opening, for metric kinds only.
  final double? threshold;
  final double? value;
  final String title;
  final AlertStatus status;
  final DateTime openedAt;
  final UserRef? acknowledgedBy;
  final DateTime? acknowledgedAt;

  /// `null` on a resolved alert means that the system resolved it.
  final UserRef? resolvedBy;
  final DateTime? resolvedAt;

  /// Whether the user may acknowledge and resolve it.
  final bool canAck;
}

/// One row of the notification list. The name avoids a clash with Flutter's
/// `Notification`.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.alertId,
    required this.title,
    required this.body,
    required this.readAt,
    required this.createdAt,
  });

  factory AppNotification.fromJson(Json json) => AppNotification(
    id: json.string('id'),
    alertId: json.stringOrNull('alert_id'),
    title: json.string('title'),
    body: json.string('body'),
    readAt: json.timeOrNull('read_at'),
    createdAt: json.time('created_at'),
  );

  final String id;

  /// `null` when the alert no longer exists.
  final String? alertId;
  final String title;
  final String body;
  final DateTime? readAt;
  final DateTime createdAt;

  AppNotification withReadAt(DateTime time) => AppNotification(
    id: id,
    alertId: alertId,
    title: title,
    body: body,
    readAt: time,
    createdAt: createdAt,
  );
}

/// Answer to `GET /notifications`.
class NotificationPage {
  const NotificationPage({
    required this.items,
    required this.nextCursor,
    required this.unreadCount,
  });

  factory NotificationPage.fromJson(Json json) => NotificationPage(
    items: json.list('items', AppNotification.fromJson),
    nextCursor: json.stringOrNull('next_cursor'),
    unreadCount: json.integer('unread_count'),
  );

  final List<AppNotification> items;
  final String? nextCursor;
  final int unreadCount;
}
