import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/repositories/fake/fake_backend.dart';
import 'package:serverhelm/repositories/repositories.dart';
import 'package:serverhelm/services/api_exception.dart';
import 'package:serverhelm/services/session.dart';

import '../support/fake_api.dart';

void main() {
  late FakeApi api;
  late Repositories repositories;

  setUp(() async {
    api = await FakeApi.start();
    repositories = api.repositories;
  });

  Matcher throwsCode(ApiErrorCode code) =>
      throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

  Future<Server> serverNamed(String name) async =>
      (await repositories.servers.servers()).firstWhere((s) => s.name == name);

  Future<Service> serviceNamed(String name) async {
    for (final server in await repositories.servers.servers()) {
      for (final service in await repositories.services.services(server.id)) {
        if (service.name == name) return service;
      }
    }
    throw StateError(name);
  }

  Future<void> register() async {
    await api.session.open(
      await repositories.auth.register(
        displayName: 'Mert Yalın',
        email: 'yeni@serverhelm.test',
        password: testPassword,
      ),
    );
  }

  test('sample times move with the clock', () async {
    await api.signIn(ownerEmail);
    final alerts = await repositories.alerts.alerts();

    expect(alerts.items.first.openedAt, DateTime.utc(2030, 5, 6, 7, 3, 9));
  });

  group('accounts', () {
    test('sample users sign in with any long password', () async {
      final response = await repositories.auth.login(
        email: ' SAHIP@serverhelm.test',
        password: testPassword,
      );
      expect(response.user.displayName, 'Mustafa Yıldız');

      for (final (email, password) in [
        (ownerEmail, 'short'),
        ('kimse@serverhelm.test', testPassword),
      ]) {
        await expectLater(
          repositories.auth.login(email: email, password: password),
          throwsCode(ApiErrorCode.invalidCredentials),
        );
      }
    });

    test('a call without a session is refused', () {
      expect(
        repositories.servers.servers(),
        throwsCode(ApiErrorCode.unauthorized),
      );
    });

    test(
      'registration needs a verified address before anything else',
      () async {
        await register();
        expect((await repositories.account.me()).emailVerified, isFalse);
        await expectLater(
          repositories.servers.servers(),
          throwsCode(ApiErrorCode.emailNotVerified),
        );

        await expectLater(
          repositories.account.verifyEmail('000000'),
          throwsCode(ApiErrorCode.codeIncorrect),
        );
        final user = await repositories.account.verifyEmail(
          FakeBackend.verificationCode,
        );
        expect(user.emailVerified, isTrue);
        expect(await repositories.servers.servers(), isEmpty);
        await expectLater(
          repositories.account.resendVerification(),
          throwsCode(ApiErrorCode.emailAlreadyVerified),
        );
      },
    );

    test('a new code has to wait 60 seconds, also after registering', () async {
      await register();
      api.pass(const Duration(seconds: 18));
      final tooEarly = throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', ApiErrorCode.rateLimited)
            .having((e) => e.retryAfter, 'wait', const Duration(seconds: 42)),
      );
      await expectLater(repositories.account.resendVerification(), tooEarly);
      await expectLater(
        repositories.account.changeEmail('baska@serverhelm.test'),
        tooEarly,
      );

      api.pass(const Duration(seconds: 42));
      final user = await repositories.account.changeEmail(
        'baska@serverhelm.test',
      );
      expect(user.email, 'baska@serverhelm.test');
    });

    test('a code ends after five wrong attempts or 15 minutes', () async {
      await register();
      for (var i = 0; i < 5; i++) {
        await expectLater(
          repositories.account.verifyEmail('000000'),
          throwsCode(ApiErrorCode.codeIncorrect),
        );
      }
      await expectLater(
        repositories.account.verifyEmail(FakeBackend.verificationCode),
        throwsCode(ApiErrorCode.codeExpired),
      );

      api.pass(const Duration(minutes: 1));
      await repositories.account.resendVerification();
      api.pass(const Duration(minutes: 15));
      await expectLater(
        repositories.account.verifyEmail(FakeBackend.verificationCode),
        throwsCode(ApiErrorCode.codeExpired),
      );
    });

    test('a reset link works once', () async {
      Future<void> reset(String token) =>
          repositories.auth.resetPassword(token: token, password: testPassword);
      await reset('test-reset-token');
      await expectLater(
        reset('test-reset-token'),
        throwsCode(ApiErrorCode.resetLinkInvalid),
      );
      await expectLater(
        reset(FakeBackend.expiredResetToken),
        throwsCode(ApiErrorCode.resetLinkInvalid),
      );
    });
  });

  group('permissions', () {
    test('the owner sees everything, including unknown V2 rights', () async {
      await api.signIn(ownerEmail);
      final server = await serverNamed('Ev Sunucusu');

      expect(
        server.capabilities,
        containsAll([
          Capability.serverManage,
          Capability.memberManage,
          Capability.auditRead,
        ]),
      );
      expect(server.assignableRoles, {Role.admin, Role.operator, Role.viewer});
      expect(server.health, ServerHealth.ok);
      expect((await serverNamed('Atölye Mini PC')).openAlertCount, 2);
    });

    test('the operator may use what docs/12 lists', () async {
      await api.signIn(operatorEmail);

      expect((await serviceNamed('minecraft')).capabilities, {
        Capability.serviceStart,
        Capability.serviceStop,
        Capability.logsRead,
      });
      expect((await serviceNamed('jellyfin')).capabilities, {
        Capability.serviceStop,
      });
      final nextcloud = await serviceNamed('nextcloud');
      expect(nextcloud.capabilities, isEmpty);
      await expectLater(
        repositories.services.run(
          nextcloud.id,
          CommandAction.start,
          idempotencyKey: 'test-key-1',
        ),
        throwsCode(ApiErrorCode.forbidden),
      );
      final server = await serverNamed('Ev Sunucusu');
      await expectLater(
        repositories.members.members(server.id),
        throwsCode(ApiErrorCode.forbidden),
      );
    });

    test('a removed permission takes effect at once', () async {
      await api.signIn(operatorEmail);
      final jellyfin = await serviceNamed('jellyfin');
      final operator = await repositories.account.me();

      await api.signIn(ownerEmail);
      await repositories.members.updatePermissions(
        jellyfin.serverId,
        operator.id,
        role: Role.operator,
        grants: const [],
      );

      await api.signIn(operatorEmail);
      await expectLater(
        repositories.services.run(
          jellyfin.id,
          CommandAction.stop,
          idempotencyKey: 'test-key-1',
        ),
        throwsCode(ApiErrorCode.forbidden),
      );
      expect((await serviceNamed('jellyfin')).capabilities, isEmpty);
    });

    test('a stranger gets not_found', () async {
      await api.signIn(ownerEmail);
      final server = await serverNamed('Ev Sunucusu');
      await register();
      await repositories.account.verifyEmail(FakeBackend.verificationCode);

      for (final call in [
        () => repositories.servers.server(server.id),
        () => repositories.services.services(server.id),
        () => repositories.alerts.rules(server.id),
        () => repositories.servers.server('unknown'),
      ]) {
        await expectLater(call(), throwsCode(ApiErrorCode.notFound));
      }
      expect((await repositories.alerts.alerts()).items, isEmpty);
      expect((await repositories.notifications.notifications()).items, isEmpty);
    });

    test('only the owner gives the terminal', () async {
      await api.signIn(ownerEmail);
      const manage = [PermissionGrant.all('member.manage')];
      Future<MemberPermissions> save(
        List<PermissionGrant> grants, {
        bool? terminal,
      }) => repositories.members.updatePermissions(
        homeServer,
        adminId,
        role: Role.admin,
        grants: grants,
        terminal: terminal,
      );
      Future<bool> mayOpen() async {
        await api.signIn(adminEmail);
        final server = await repositories.servers.server(homeServer);
        await api.signIn(ownerEmail);
        expect(server.terminal != null, server.can(Capability.terminalOpen));
        return server.can(Capability.terminalOpen);
      }

      expect(await mayOpen(), isFalse);
      await expectLater(
        save(const [], terminal: true),
        throwsCode(ApiErrorCode.validationFailed),
      );
      expect((await save(manage, terminal: true)).terminal!.allowed, isTrue);
      expect(await mayOpen(), isTrue);
      await save(manage);
      expect(await mayOpen(), isTrue);
      await save(const []);
      expect(await mayOpen(), isFalse);

      await api.signIn(adminEmail);
      await expectLater(
        repositories.terminals.open(homeServer, password: testPassword),
        throwsCode(ApiErrorCode.forbidden),
      );
    });

    test('nobody gives more than they have', () async {
      await api.signIn(adminEmail);
      final server = await serverNamed('Ev Sunucusu');
      final members = await repositories.members.members(server.id);
      Member withRole(Role role) => members.firstWhere((m) => m.role == role);
      final viewer = withRole(Role.viewer).userId;
      Future<MemberPermissions> save(
        String userId,
        Role role,
        List<PermissionGrant> grants,
      ) => repositories.members.updatePermissions(
        server.id,
        userId,
        role: role,
        grants: grants,
      );

      expect(
        {for (final m in members) m.role: (m.canEdit, m.customized)},
        {
          Role.owner: (false, false),
          Role.admin: (false, false),
          Role.operator: (true, true),
          Role.viewer: (true, false),
        },
      );
      await expectLater(
        repositories.members.remove(server.id, withRole(Role.owner).userId),
        throwsCode(ApiErrorCode.ownerProtected),
      );
      await expectLater(
        save(viewer, Role.admin, const []),
        throwsCode(ApiErrorCode.roleCeiling),
      );
      await expectLater(
        save(viewer, Role.viewer, const [PermissionGrant.all('member.manage')]),
        throwsCode(ApiErrorCode.permissionCeiling),
      );

      final changed = await save(viewer, Role.operator, const [
        PermissionGrant.all('report.view'),
      ]);
      expect(changed.member.role, Role.operator);
      expect(changed.member.customized, isTrue);
      expect(changed.grants.where((grant) => !grant.isOff), const [
        PermissionGrant.all('report.view'),
      ]);
      expect(changed.grantable.where((grant) => grant.isOff), const [
        PermissionGrant.none('member.manage'),
      ]);
      expect(
        {for (final preset in changed.presets) preset.role: preset.assignable},
        {Role.admin: false, Role.operator: true, Role.viewer: true},
      );
    });
  });

  group('commands', () {
    Future<Command> run(Service service, CommandAction action, String key) =>
        repositories.services.run(service.id, action, idempotencyKey: key);

    test('move through their states with the clock', () async {
      await api.signIn(ownerEmail);
      final minecraft = await serviceNamed('minecraft');
      final id = (await run(minecraft, CommandAction.stop, 'test-key-1')).id;

      Future<CommandStatus> status() async =>
          (await repositories.services.command(id)).status;

      expect(await status(), CommandStatus.queued);
      expect((await serviceNamed('minecraft')).activeCommand!.id, id);
      api.pass(const Duration(seconds: 1));
      expect(await status(), CommandStatus.sent);
      api.pass(const Duration(seconds: 1));
      expect(await status(), CommandStatus.acked);
      api.pass(const Duration(seconds: 3));
      expect(await status(), CommandStatus.succeeded);

      final command = await repositories.services.command(id);
      expect(command.result!.success, isTrue);
      expect(command.sentAt, isNotNull);
      expect(command.finishedAt, isNotNull);
      final service = await serviceNamed('minecraft');
      expect(service.status, ServiceStatus.stopped);
      expect(service.activeCommand, isNull);
    });

    test('end as planned by a test', () async {
      await api.signIn(ownerEmail);
      final minecraft = await serviceNamed('minecraft');
      for (final (key, plan) in [
        ('test-key-1', const CommandResultPlan.fail('test')),
        ('test-key-2', const CommandResultPlan.reject('test')),
      ]) {
        api.backend.planNextCommand(plan);
        final id = (await run(minecraft, CommandAction.stop, key)).id;
        api.pass(const Duration(seconds: 5));
        final command = await repositories.services.command(id);

        expect(command.status, plan.status);
        expect(command.result!.message, 'test');
        expect(
          command.ackedAt,
          plan.status == CommandStatus.rejected ? isNull : isNotNull,
        );
        expect((await serviceNamed('minecraft')).status, ServiceStatus.running);
      }
    });

    test('time out after 5 minutes without an agent', () async {
      await api.signIn(ownerEmail);
      final samba = await serviceNamed('samba');
      expect(samba.activeCommand!.status, CommandStatus.queued);
      final queued = await repositories.services.commands(
        samba.serverId,
        statuses: {CommandStatus.queued},
      );
      expect(queued.items.single.id, samba.activeCommand!.id);

      api.pass(const Duration(minutes: 4));
      expect((await serviceNamed('samba')).activeCommand, isNull);
      final command = await repositories.services.command(
        samba.activeCommand!.id,
      );
      expect(command.status, CommandStatus.timeout);
      expect(command.result, isNull);
    });

    test('follow the rules for repeated and parallel calls', () async {
      await api.signIn(ownerEmail);
      final minecraft = await serviceNamed('minecraft');
      final first = await run(minecraft, CommandAction.stop, 'test-key-1');

      final again = await run(minecraft, CommandAction.stop, 'test-key-1');
      expect(again.id, first.id);
      await expectLater(
        run(minecraft, CommandAction.start, 'test-key-1'),
        throwsCode(ApiErrorCode.idempotencyConflict),
      );
      await expectLater(
        run(minecraft, CommandAction.start, 'test-key-2'),
        throwsCode(ApiErrorCode.commandInProgress),
      );
      await expectLater(
        run(await serviceNamed('grafana'), CommandAction.start, 'test-key-3'),
        throwsCode(ApiErrorCode.serviceMissing),
      );
    });

    test('logs arrive with the result', () async {
      await api.signIn(operatorEmail);
      final minecraft = await serviceNamed('minecraft');
      final id = (await repositories.services.requestLogs(
        minecraft.id,
        lines: 3,
        idempotencyKey: 'test-key-1',
      )).id;
      expect((await serviceNamed('minecraft')).activeCommand, isNull);

      api.pass(const Duration(seconds: 5));
      final command = await repositories.services.command(id);
      expect('\n'.allMatches(command.result!.output!), hasLength(3));
    });

    test('of others are hidden without command.history', () async {
      await api.signIn(operatorEmail);
      final server = await serverNamed('Ev Sunucusu');
      final operator = await repositories.account.me();
      final own = await repositories.services.commands(server.id);
      expect(own.items, isNotEmpty);
      expect(own.items.every((c) => c.requestedBy.id == operator.id), isTrue);

      await api.signIn(ownerEmail);
      final all = await repositories.services.commands(server.id);
      expect(all.items.length, greaterThan(own.items.length));
      final other = all.items.firstWhere(
        (c) => c.requestedBy.id != operator.id,
      );

      await api.signIn(operatorEmail);
      await expectLater(
        repositories.services.command(other.id),
        throwsCode(ApiErrorCode.notFound),
      );
    });
  });

  group('servers', () {
    test('are filtered by name and health', () async {
      await api.signIn(ownerEmail);
      final byName = await repositories.servers.servers(query: 'ATÖLYE');
      expect(byName, hasLength(2));
      final byHealth = await repositories.servers.servers(
        health: ServerHealth.offline,
      );
      expect(byHealth.single.name, 'Atölye NAS');
    });

    test('are created, paired, revoked and deleted', () async {
      await api.signIn(ownerEmail);
      final created = await repositories.servers.create(name: ' Yeni ');
      expect(created.name, 'Yeni');
      expect(created.status, ServerStatus.pending);
      expect(created.health, ServerHealth.pending);
      expect(created.myRole, Role.owner);
      expect(created.latestMetrics, isNull);
      expect(created.agentPaired, isFalse);
      final metrics = await repositories.servers.metrics(
        created.id,
        MetricsRange.hour,
      );
      expect(metrics.points, isEmpty);

      await expectLater(
        repositories.servers.pair(created.id, 'AAAA-AAAA'),
        throwsCode(ApiErrorCode.pairingCodeInvalid),
      );
      final paired = await repositories.servers.pair(created.id, 'k7f29qxm');
      expect(paired.status, ServerStatus.pending);
      expect(paired.agentPaired, isTrue);
      api.pass(const Duration(seconds: 5));
      final online = await repositories.servers.server(created.id);
      expect(online.status, ServerStatus.online);
      await expectLater(
        repositories.servers.pair(created.id, FakeBackend.pairingCode),
        throwsCode(ApiErrorCode.serverAlreadyPaired),
      );

      final revoked = await repositories.servers.revokeAgent(created.id);
      expect(revoked.status, ServerStatus.pending);
      expect(revoked.agentPaired, isFalse);
      await repositories.servers.delete(created.id);
      await expectLater(
        repositories.servers.server(created.id),
        throwsCode(ApiErrorCode.notFound),
      );
    });

    test('can be created after the last one was deleted', () async {
      await api.signIn(ownerEmail);
      for (final server in await repositories.servers.servers()) {
        await repositories.servers.delete(server.id);
      }
      expect(await repositories.servers.servers(), isEmpty);
      expect((await repositories.alerts.alerts()).items, isEmpty);

      await repositories.servers.create(name: 'Yeni', description: 'Test');
      final server = (await repositories.servers.servers()).single;
      expect(server.description, 'Test');
      expect(server.memberCount, 1);
      expect(server.serviceCount, 0);
    });

    test('lose their description when it is emptied', () async {
      await api.signIn(ownerEmail);
      final server = await serverNamed('Ev Sunucusu');
      final renamed = await repositories.servers.update(server.id, name: 'Ev');
      expect(renamed.description, 'Salondaki mini PC');
      final emptied = await repositories.servers.update(
        server.id,
        description: '',
      );
      expect(emptied.name, 'Ev');
      expect(emptied.description, isNull);
    });

    test('have metrics for every range, with a gap', () async {
      await api.signIn(viewerEmail);
      final server = await serverNamed('Ev Sunucusu');
      for (final (range, length) in [
        (MetricsRange.hour, const Duration(hours: 1)),
        (MetricsRange.day, const Duration(days: 1)),
        (MetricsRange.week, const Duration(days: 7)),
      ]) {
        final metrics = await repositories.servers.metrics(server.id, range);
        final points = metrics.points;
        expect(
          points.last.time.difference(points.first.time),
          lessThan(length),
        );
        final gaps = [
          for (var i = 1; i < points.length; i++)
            if (points[i].time.difference(points[i - 1].time) >
                metrics.bucket * 2)
              i,
        ];
        expect(gaps, hasLength(1));
      }
    });

    test('have a report for every period', () async {
      await api.signIn(adminEmail);
      final server = await serverNamed('Ev Sunucusu');
      for (final days in [7, 30, 90]) {
        final report = await repositories.servers.report(server.id, days: days);
        expect(report.dailyCommands, hasLength(days));
        expect(report.dailyCommands.last.date, DateTime.utc(2030, 5, 6));
        expect(
          report.dailyCommands.fold(0, (sum, day) => sum + day.count),
          report.commands.total,
        );
      }
    });

    test('have an empty report before the first agent', () async {
      await api.signIn(adminEmail);
      final server = await repositories.servers.create(name: 'Depo');
      final report = await repositories.servers.report(server.id, days: 7);
      expect(report.uptimePct, isNull);
      expect(report.offline, Duration.zero);
      expect(report.commands.total, 0);
      expect(report.dailyCommands, hasLength(7));
    });
  });

  group('invites', () {
    Future<void> joinReady() async {
      await register();
      await repositories.account.verifyEmail(FakeBackend.verificationCode);
    }

    test('are previewed and accepted', () async {
      await joinReady();
      final preview = await repositories.invites.preview('aaaabbbbcccc');
      expect(preview.serverName, 'Ev Sunucusu');
      expect(preview.alreadyMember, isFalse);

      final server = await repositories.invites.accept(FakeBackend.inviteCode);
      expect(server.myRole, Role.operator);
      expect(server.capabilities, contains(Capability.alertAck));
      expect(
        (await repositories.invites.preview(FakeBackend.inviteCode))
            .alreadyMember,
        isTrue,
      );
      await expectLater(
        repositories.invites.accept(FakeBackend.inviteCode),
        throwsCode(ApiErrorCode.alreadyMember),
      );
    });

    test('for one use are exhausted after it', () async {
      await api.signIn(ownerEmail);
      final home = await serverNamed('Ev Sunucusu');
      final before = await repositories.invites.invites(home.id);
      final created = await repositories.invites.create(
        home.id,
        role: Role.viewer,
        expiresInDays: 7,
        maxUses: 1,
      );
      expect(created.url, endsWith('/davet/${created.code}'));
      expect(created.code, matches(r'^\w{4}-\w{4}-\w{4}$'));
      expect(
        await repositories.invites.invites(home.id),
        hasLength(before.length + 1),
      );

      await joinReady();
      await repositories.invites.accept(created.code);
      await expectLater(
        repositories.invites.accept(created.code),
        throwsCode(ApiErrorCode.inviteExhausted),
      );
    });

    test('have a sample code for every error', () async {
      await joinReady();
      for (final (code, error) in [
        (FakeBackend.expiredInviteCode, ApiErrorCode.inviteExpired),
        (FakeBackend.revokedInviteCode, ApiErrorCode.inviteRevoked),
        (FakeBackend.usedInviteCode, ApiErrorCode.inviteExhausted),
        ('GGGG-GGGG-GGGG', ApiErrorCode.inviteNotFound),
      ]) {
        await expectLater(
          repositories.invites.preview(code),
          throwsCode(error),
        );
      }
    });

    test('end when they are revoked', () async {
      await api.signIn(ownerEmail);
      final home = await serverNamed('Ev Sunucusu');
      final invites = await repositories.invites.invites(home.id);
      await repositories.invites.revoke(home.id, invites.first.id);
      expect(
        await repositories.invites.invites(home.id),
        hasLength(invites.length - 1),
      );
    });
  });

  group('alerts and notifications', () {
    test('are filtered by status', () async {
      await api.signIn(ownerEmail);
      final active = await repositories.alerts.alerts(
        statuses: {AlertStatus.open, AlertStatus.acknowledged},
      );
      expect(active.items, hasLength(3));
      final page = await repositories.alerts.alerts(limit: 2);
      expect(page.items, hasLength(2));
      final next = await repositories.alerts.alerts(
        limit: 50,
        cursor: page.nextCursor,
      );
      expect(next.items, hasLength(3));
      expect(next.nextCursor, isNull);
    });

    test('are acknowledged and resolved', () async {
      await api.signIn(viewerEmail);
      final seen = (await repositories.alerts.alerts()).items.first;
      expect(seen.canAck, isFalse);
      await expectLater(
        repositories.alerts.acknowledge(seen.id),
        throwsCode(ApiErrorCode.forbidden),
      );

      await api.signIn(operatorEmail);
      final acknowledged = await repositories.alerts.acknowledge(seen.id);
      expect(acknowledged.status, AlertStatus.acknowledged);
      expect(acknowledged.acknowledgedBy!.displayName, 'Emre Tiryaki');
      final resolved = await repositories.alerts.resolve(seen.id);
      expect(resolved.status, AlertStatus.resolved);
      await expectLater(
        repositories.alerts.acknowledge(seen.id),
        throwsCode(ApiErrorCode.alertAlreadyResolved),
      );
    });

    test('rules are created, changed and deleted', () async {
      await api.signIn(adminEmail);
      final server = await serverNamed('Atölye Mini PC');
      final rules = await repositories.alerts.rules(server.id);
      expect(rules, hasLength(6));
      final created = await repositories.alerts.createRule(
        server.id,
        const NewAlertRule(
          kind: AlertKind.serviceDown,
          durationSeconds: 60,
          severity: AlertSeverity.critical,
        ),
      );
      final changed = await repositories.alerts.updateRule(
        created.id,
        const AlertRuleChanges(enabled: false),
      );
      expect(changed.enabled, isFalse);
      expect(changed.durationSeconds, 60);

      final cpu = rules.firstWhere((rule) => rule.kind == AlertKind.cpu);
      await repositories.alerts.deleteRule(cpu.id);
      final alert = (await repositories.alerts.alerts()).items.first;
      expect(alert.status, AlertStatus.resolved);
      expect(alert.ruleId, isNull);
    });

    test('notifications are read one by one or together', () async {
      await api.signIn(ownerEmail);
      final page = await repositories.notifications.notifications();
      expect(page.unreadCount, 2);
      await repositories.notifications.markRead(page.items.first.id);
      Future<int> unread() async =>
          (await repositories.notifications.notifications()).unreadCount;
      expect(await unread(), 1);
      await repositories.notifications.markAllRead();
      expect(await unread(), 0);

      await api.signIn(adminEmail);
      expect(await unread(), 2);
    });

    test('preferences are saved per server', () async {
      await api.signIn(ownerEmail);
      final server = await serverNamed('Ev Sunucusu');
      final before = await repositories.notifications.preferences();
      await repositories.notifications.updateGeneralPreference(
        before.general.withPush(false),
      );
      await repositories.notifications.updateServerPreference(
        server.id,
        before.general,
      );
      final after = await repositories.notifications.preferences();
      expect(after.general.pushEnabled, isFalse);
      expect(after.servers.map((s) => s.serverName), [
        'Atölye NAS',
        'Ev Sunucusu',
      ]);
      await repositories.notifications.deleteServerPreference(server.id);
      expect(
        (await repositories.notifications.preferences()).servers,
        hasLength(1),
      );
    });
  });

  test('the audit log is filtered and paged', () async {
    await api.signIn(ownerEmail);
    final server = await serverNamed('Ev Sunucusu');
    final denied = await repositories.audit.logs(
      server.id,
      result: AuditResult.denied,
    );
    expect(denied.items, hasLength(2));
    final byTarget = await repositories.audit.logs(server.id, query: 'jelly');
    expect(byTarget.items, hasLength(2));
    final recent = await repositories.audit.logs(
      server.id,
      from: DateTime.utc(2030, 5, 6),
    );
    expect(recent.items, isNotEmpty);
    // The start counts and the end does not (docs/11, backend).
    final newest = recent.items.first.createdAt;
    expect(
      (await repositories.audit.logs(server.id, from: newest)).items,
      hasLength(1),
    );
    expect(
      (await repositories.audit.logs(server.id, to: newest)).items,
      isNot(contains(predicate<AuditLog>((log) => log.createdAt == newest))),
    );
    final page = await repositories.audit.logs(server.id, limit: 5);
    expect(page.items, hasLength(5));
    expect(page.nextCursor, isNotNull);

    final other = await serverNamed('Atölye NAS');
    expect((await repositories.audit.logs(other.id)).items, isEmpty);
  });

  test('a planned failure hits one call and ends the session like the real '
      'client', () async {
    await api.signIn(ownerEmail);
    api.backend.failNext(const ApiException.network());
    await expectLater(
      repositories.servers.servers(),
      throwsCode(ApiErrorCode.network),
    );
    await repositories.servers.servers();
    expect(api.session.state.value, isA<SignedIn>());

    api.backend.failNext(api.backend.error(ApiErrorCode.accountDisabled));
    await expectLater(
      repositories.servers.servers(),
      throwsCode(ApiErrorCode.accountDisabled),
    );
    expect(
      api.session.state.value,
      isA<SignedOut>().having(
        (state) => state.reason,
        'reason',
        SessionEndReason.accountDisabled,
      ),
    );
  });

  test('every error text of the backend is available', () {
    for (final code in ApiErrorCode.values) {
      if (code case ApiErrorCode.network || ApiErrorCode.unknown) continue;
      expect(api.backend.error(code).message, isNotEmpty);
    }
  });

  group('devices', () {
    test('a token moves to the user who signs in next', () async {
      await api.signIn(ownerEmail);
      await repositories.notifications.registerDevice('test-device');
      await api.signIn(viewerEmail);
      await repositories.notifications.registerDevice('test-device');
      expect(api.backend.devices, {'test-device': viewerId});
      await repositories.auth.logout(
        refreshToken: 'test-refresh',
        fcmToken: 'test-device',
      );
      expect(api.backend.devices, isEmpty);
    });

    test('an unverified user has none', () async {
      await register();
      await expectLater(
        repositories.notifications.registerDevice('test-device'),
        throwsCode(ApiErrorCode.emailNotVerified),
      );
    });
  });

  test('an account is deleted with the right password and no server', () async {
    final account = repositories.account;
    await api.signIn(ownerEmail);
    await expectLater(
      account.delete('x'),
      throwsCode(ApiErrorCode.invalidCredentials),
    );
    await expectLater(
      account.delete(testPassword),
      throwsCode(ApiErrorCode.ownedServersExist),
    );
  });

  test('a wrong current password has its own message', () async {
    await api.signIn(ownerEmail);
    await expectLater(
      repositories.account.changePassword(
        currentPassword: 'x',
        newPassword: testPassword,
      ),
      throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', ApiErrorCode.invalidCredentials)
            .having((e) => e.message, 'message', 'Mevcut parola hatalı.'),
      ),
    );
  });
}
