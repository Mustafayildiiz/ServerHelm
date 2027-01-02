import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/models/json.dart';
import 'package:serverhelm/models/models.dart';

import '../support/api_docs.dart';

Map<String, Object?> _fake(String name) =>
    jsonDecode(File('assets/fake/$name.json').readAsStringSync())
        as Map<String, Object?>;

List<Object?> _items(String name) => _fake(name)['items']! as List<Object?>;

/// File in `assets/fake/`, object in docs/11 and the model for both. Files that hold
/// one object instead of a list have [single] set.
final _files =
    <({String file, String object, Function(Json) parse, bool single})>[
      (file: 'users', object: 'User', parse: User.fromJson, single: false),
      (
        file: 'servers',
        object: 'Server',
        parse: Server.fromJson,
        single: false,
      ),
      (
        file: 'services',
        object: 'Service',
        parse: Service.fromJson,
        single: false,
      ),
      (
        file: 'commands',
        object: 'Command',
        parse: Command.fromJson,
        single: false,
      ),
      (
        file: 'members',
        object: 'Member',
        parse: Member.fromJson,
        single: false,
      ),
      (
        file: 'member_permissions',
        object: 'MemberPermissions',
        parse: MemberPermissions.fromJson,
        single: true,
      ),
      (
        file: 'invites',
        object: 'Invite',
        parse: Invite.fromJson,
        single: false,
      ),
      (
        file: 'alert_rules',
        object: 'AlertRule',
        parse: AlertRule.fromJson,
        single: false,
      ),
      (file: 'alerts', object: 'Alert', parse: Alert.fromJson, single: false),
      (
        file: 'notifications',
        object: 'Notification',
        parse: AppNotification.fromJson,
        single: false,
      ),
      (
        file: 'audit_logs',
        object: 'AuditLog',
        parse: AuditLog.fromJson,
        single: false,
      ),
      (
        file: 'metrics',
        object: 'Metrics',
        parse: Metrics.fromJson,
        single: true,
      ),
      (file: 'report', object: 'Report', parse: Report.fromJson, single: true),
    ];

void main() {
  for (final entry in _files) {
    test('${entry.file}.json is a documented ${entry.object}', () {
      final documented = {
        ...documentedExample(entry.object),
        if (entry.object == 'Server') ...{
          'system': documentedExample('ServerSystem'),
          'terminal': 'ready',
        },
      };
      final values = entry.single ? [_fake(entry.file)] : _items(entry.file);

      expect(values, isNotEmpty);
      for (final value in values) {
        expect(shapeDifferences(documented, value), isEmpty);
        entry.parse(Json(value));
      }
    });

    test('the docs/11 example of ${entry.object} parses', () {
      entry.parse(Json(documentedExample(entry.object)));
    });
  }

  test('notification_preferences.json is documented', () {
    final json = _fake('notification_preferences');
    final documented = documentedExample('NotificationPreference');

    expect(shapeDifferences(documented, json['general']), isEmpty);
    for (final server in json['servers']! as List<Object?>) {
      expect(
        shapeDifferences({
          'server_id': 'uuid',
          'server_name': 'Ev Sunucusu',
          ...documented,
        }, server),
        isEmpty,
      );
    }
    final preferences = NotificationPreferences.fromJson(Json(json));
    expect(preferences.general.toJson(), json['general']);
    expect(preferences.servers.single.preference.quietStart, '23:00');
  });

  test('invite_preview.json parses', () {
    final preview = InvitePreview.fromJson(Json(_fake('invite_preview')));

    expect(preview.role, Role.operator);
    expect(preview.invitedBy.displayName, 'Mustafa Yıldız');
    expect(preview.alreadyMember, isFalse);
  });

  test('errors.json holds every documented code with its text', () {
    final errors = _fake('errors');
    final codes = documentedErrorCodes();
    final messages = documentedErrorMessages();

    expect(errors.keys, unorderedEquals(codes.keys));
    for (final MapEntry(key: code, :value) in errors.entries) {
      expect(value, {'status': codes[code], 'message': messages[code]});
    }
  });

  test('no other file is in assets/fake', () {
    final names = [
      for (final file in Directory('assets/fake').listSync())
        file.uri.pathSegments.last.split('.').first,
    ];
    expect(
      names,
      unorderedEquals([
        for (final entry in _files) entry.file,
        'notification_preferences',
        'invite_preview',
        'errors',
      ]),
    );
  });

  test('the samples show every known value', () {
    final servers = _items('servers').map((v) => Server.fromJson(Json(v)));
    final services = _items('services').map((v) => Service.fromJson(Json(v)));
    final commands = _items('commands').map((v) => Command.fromJson(Json(v)));
    final alerts = _items('alerts').map((v) => Alert.fromJson(Json(v)));

    expect(
      servers.map((server) => server.health),
      containsAll([
        ServerHealth.ok,
        ServerHealth.warning,
        ServerHealth.offline,
      ]),
    );
    expect(services.map((service) => service.status).toSet(), {
      for (final status in ServiceStatus.values)
        if (status != ServiceStatus.unknown) status,
    });
    expect(
      commands.map((command) => command.status),
      containsAll([
        CommandStatus.queued,
        CommandStatus.succeeded,
        CommandStatus.failed,
        CommandStatus.rejected,
        CommandStatus.timeout,
      ]),
    );
    expect(alerts.map((alert) => alert.status).toSet(), {
      AlertStatus.open,
      AlertStatus.acknowledged,
      AlertStatus.resolved,
    });
  });
}
