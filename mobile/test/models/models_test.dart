import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/models/json.dart';
import 'package:serverhelm/models/models.dart';

import '../support/api_docs.dart';

Json _changed(String object, Map<String, Object?> changes) =>
    Json({...documentedExample(object), ...changes});

void main() {
  group('unknown values', () {
    test('of single fields become the unknown member', () {
      final server = Server.fromJson(
        _changed('Server', {
          'status': 'sleeping',
          'health': 'sleepy',
          'my_role': 'auditor',
        }),
      );
      expect(server.status, ServerStatus.unknown);
      expect(server.health, ServerHealth.unknown);
      expect(server.myRole, Role.unknown);

      final service = Service.fromJson(
        _changed('Service', {
          'status': 'paused',
          'kind': 'vm',
          'active_command': {'id': '1', 'action': 'backup', 'status': 'held'},
        }),
      );
      expect(service.status, ServiceStatus.unknown);
      expect(service.kind, ServiceKind.unknown);
      expect(service.activeCommand!.action, CommandAction.unknown);
      expect(service.activeCommand!.status, CommandStatus.unknown);

      final alert = Alert.fromJson(
        _changed('Alert', {'metric': 'gpu', 'severity': 'x', 'status': 'y'}),
      );
      expect(alert.kind, AlertKind.unknown);
      expect(alert.severity, AlertSeverity.unknown);
      expect(alert.status, AlertStatus.unknown);

      final rule = AlertRule.fromJson(
        _changed('AlertRule', {'operator': 'eq'}),
      );
      expect(rule.operator, AlertOperator.unknown);

      final log = AuditLog.fromJson(
        _changed('AuditLog', {'action': 'backup.finished', 'result': 'x'}),
      );
      expect(log.action, 'backup.finished');
      expect(log.result, AuditResult.unknown);
    });

    test('of capability and role lists are left out', () {
      final server = Server.fromJson(
        _changed('Server', {
          'capabilities': ['server.view', 'backup.run', 'ai.summary', ''],
          'assignable_roles': ['viewer', 'auditor'],
        }),
      );
      expect(server.capabilities, {Capability.serverView});
      expect(server.can(Capability.serverManage), isFalse);
      expect(server.assignableRoles, {Role.viewer});
    });

    test('of alert kinds survive a save', () {
      final preference = NotificationPreference.fromJson(
        _changed('NotificationPreference', {
          'alert_kinds': ['cpu', 'backup_failed'],
        }),
      );
      final saved = preference
          .withKind(AlertKind.cpu, enabled: false)
          .withKind(AlertKind.disk, enabled: true)
          .withQuietHours(null, null)
          .withPush(false)
          .toJson();

      expect(saved, {
        'push_enabled': false,
        'alert_kinds': ['backup_failed', 'disk'],
        'quiet_start': null,
        'quiet_end': null,
        'timezone': 'Europe/Istanbul',
      });
    });
  });

  test('values that may be null are accepted', () {
    final server = Server.fromJson(
      _changed('Server', {
        for (final key in [
          'description',
          'last_seen_at',
          'booted_at',
          'os_info',
          'agent_version',
          'latest_metrics',
        ])
          key: null,
      }),
    );
    expect(server.latestMetrics, isNull);

    final rule = AlertRule.fromJson(
      _changed('AlertRule', {'operator': null, 'threshold': null}),
    );
    expect(rule.operator, isNull);
    expect(rule.threshold, isNull);

    Alert.fromJson(
      _changed('Alert', {'rule_id': null, 'threshold': null, 'value': null}),
    );
    AuditLog.fromJson(
      _changed('AuditLog', {
        'actor': null,
        'target_type': null,
        'target_id': null,
      }),
    );
    expect(
      Report.fromJson(_changed('Report', {'uptime_pct': null})).uptimePct,
      isNull,
    );
  });

  test('whole numbers are accepted where a fraction is possible', () {
    final server = Server.fromJson(
      _changed('Server', {
        'latest_metrics': {
          'ts': '2026-01-31T14:32:00Z',
          'cpu_pct': 34,
          'mem_pct': 61.2,
          'disk_pct': 72,
          'temp_c': null,
        },
      }),
    );
    expect(server.latestMetrics!.cpuPct, 34.0);
    expect(server.latestMetrics!.tempC, isNull);
  });

  test('times are UTC and report days are calendar days', () {
    final user = User.fromJson(
      _changed('User', {'created_at': '2026-01-31T17:32:00+03:00'}),
    );
    expect(user.createdAt, DateTime.utc(2026, 1, 31, 14, 32));

    final report = Report.fromJson(Json(documentedExample('Report')));
    expect(report.dailyCommands.single.date, DateTime.utc(2026, 1, 31));
  });

  test('a wrong value is an error that does not repeat the value', () {
    const secret = 'test-access-token';
    for (final json in <Map<String, Object?>>[
      {'access_token': 1, 'refresh_token': secret},
      {'access_token': secret, 'refresh_token': secret, 'user': secret},
      {'access_token': secret},
    ]) {
      expect(
        () => AuthResponse.fromJson(Json(json)),
        throwsA(
          isA<FormatException>().having(
            (error) => '$error',
            'text',
            isNot(contains(secret)),
          ),
        ),
      );
    }
    expect(
      () => User.fromJson(_changed('User', {'created_at': secret})),
      throwsFormatException,
    );
    expect(() => Json('<html>'), throwsFormatException);
  });

  test('unfinished commands are the ones to poll', () {
    expect(CommandStatus.values.where((status) => !status.isFinal), [
      CommandStatus.queued,
      CommandStatus.sent,
      CommandStatus.acked,
    ]);
  });

  test('changes to an alert rule contain only what changed', () {
    expect(const AlertRuleChanges(enabled: false).toJson(), {'enabled': false});
    expect(
      const AlertRuleChanges(
        threshold: 80,
        operator: AlertOperator.below,
        durationSeconds: 60,
        severity: AlertSeverity.critical,
      ).toJson(),
      {
        'threshold': 80.0,
        'operator': 'lt',
        'duration_s': 60,
        'severity': 'critical',
      },
    );
  });
}
