import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/repositories/fake/fake_backend.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/api_docs.dart';
import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

void main() {
  Future<TestApp> startWith(WidgetTester tester, ServerHttp http) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
    );
    await app.go(AppRoutes.server('s1'));
    return app;
  }

  Future<TestApp> start(WidgetTester tester, String server) async {
    final app = await TestApp.start(tester, session: TestSession.verified);
    await app.go(AppRoutes.server(server));
    return app;
  }

  Future<void> openMenu(TestApp app) async {
    await app.tester.tap(find.bySemanticsLabel(Strings.more));
    await app.settle();
  }

  group('page', () {
    testWidgets('shows the server and what is known about it', (tester) async {
      await startWith(
        tester,
        ServerHttp(
          servers: [
            serverJson(
              's1',
              values: {
                'description': 'Salondaki mini PC',
                'os_info': 'Ubuntu 24.04',
                'agent_version': '1.0.0',
                'service_count': 6,
                'member_count': 4,
                'capabilities': [
                  'server.view',
                  'service.view',
                  'member.manage',
                  'report.view',
                  'audit.read',
                  'server.manage',
                ],
              },
            ),
          ],
        ),
      );
      expect(find.byType(ServerCard), findsOneWidget);
      expect(
        find.text('Salondaki mini PC\nUbuntu 24.04 · ajan 1.0.0'),
        findsOneWidget,
      );
      expect(
        [
          for (final row in tester.widgetList<SettingRow>(
            find.byType(SettingRow),
          ))
            (row.label, row.value),
        ],
        [
          ('Metrikler', 'CPU, RAM, Disk'),
          ('Servisler', '6'),
          ('Konsol', 'Komut ve log'),
          ('Üyeler', '4'),
          ('Raporlar', null),
          ('Denetim kaydı', null),
          ('Sunucuyu düzenle', null),
          ('Sunucuyu sil', null),
        ],
      );
    });

    group('system', () {
      Future<List<(String, String, bool)>> cells(
        WidgetTester tester, {
        Map<String, Object?>? system,
        num? temperature = 63,
        String health = 'ok',
      }) async {
        final sample = documentedExample('Server')['latest_metrics']! as Map;
        await startWith(
          tester,
          ServerHttp(
            servers: [
              serverJson(
                's1',
                health: health,
                values: {
                  'system': system,
                  'latest_metrics': {...sample, 'temp_c': temperature},
                },
              ),
            ],
          ),
        );
        return [
          for (final card in tester.widgetList<SystemCard>(
            find.byType(SystemCard),
          ))
            for (final cell in card.values)
              (cell.label, cell.value, cell.warning),
        ];
      }

      final example = documentedExample('ServerSystem');

      testWidgets('of a laptop', (tester) async {
        expect(await cells(tester, system: example), [
          ('Ping', '42 ms', false),
          ('Güç', 'Prizde, %100', false),
          ('İndirme', '1,2 MB/sn', false),
          ('Yükleme', '0,3 MB/sn', false),
          ('RAM', '4,2 / 13,5 GB', false),
          ('Disk', '23 / 466 GB', false),
          ('Sıcaklık', '63 °C', false),
          ('Pil sağlığı', '%73', false),
        ]);
        expect(find.byType(InfoBanner), findsNothing);
      });

      testWidgets('on battery, and with an update that waits', (tester) async {
        final values = await cells(
          tester,
          system: {
            ...example,
            'reboot_required': true,
            'power': {
              'on_battery': true,
              'battery_pct': 64.4,
              'battery_health_pct': null,
            },
          },
        );
        expect(values[1], ('Güç', 'Pilde, %64', true));
        expect(values.last.$1, 'Sıcaklık');
        expect(
          [
            for (final banner in tester.widgetList<InfoBanner>(
              find.byType(InfoBanner),
            ))
              (banner.title, banner.message),
          ],
          [
            (
              'Sunucu pille çalışıyor',
              '%64 kaldı. Fişi veya elektriği kontrol et.',
            ),
            (
              'Yeniden başlatma gerekiyor',
              'Sistem güncellemesi yeniden başlatınca tamamlanır.',
            ),
          ],
        );
      });

      testWidgets('without a battery: the temperature moves up', (
        tester,
      ) async {
        final values = await cells(tester, system: {...example, 'power': null});
        expect(
          [for (final (label, _, _) in values) label],
          ['Ping', 'Sıcaklık', 'İndirme', 'Yükleme', 'RAM', 'Disk'],
        );
      });

      testWidgets('of an old agent or backend', (tester) async {
        expect(await cells(tester), [('Sıcaklık', '63 °C', false)]);
      });

      testWidgets('is left out without any value', (tester) async {
        expect(await cells(tester, temperature: null), isEmpty);
        expect(find.text('Sistem'), findsNothing);
      });

      testWidgets('is left out while the server is offline', (tester) async {
        final system = {
          ...example,
          'reboot_required': true,
          'power': {
            'on_battery': true,
            'battery_pct': 64,
            'battery_health_pct': null,
          },
        };
        expect(await cells(tester, system: system, health: 'offline'), isEmpty);
        expect(find.text('Sunucu pille çalışıyor'), findsNothing);
        expect(find.text('Yeniden başlatma gerekiyor'), findsNothing);
      });
    });

    testWidgets('leaves out what is not known', (tester) async {
      await startWith(
        tester,
        ServerHttp(
          servers: [
            serverJson(
              's1',
              values: {
                'description': null,
                'os_info': null,
                'agent_version': null,
                'latest_metrics': null,
              },
            ),
          ],
        ),
      );
      expect(find.textContaining('ajan'), findsNothing);
      expect(find.textContaining('null'), findsNothing);
      // CPU, RAM and disk.
      expect(find.text('-'), findsNWidgets(3));
    });

    for (final (label, path) in [
      (Strings.titleMetrics, '/metrics'),
      (Strings.titleServices, '/services'),
      (Strings.titleConsole, '/console'),
      (Strings.titleMembers, '/members'),
      (Strings.titleReports, '/reports'),
      (Strings.titleAudit, '/audit'),
    ]) {
      testWidgets('"$label" opens its screen and back returns', (tester) async {
        final app = await start(tester, homeServer);
        await app.tap(label);
        expect(app.path, '${AppRoutes.server(homeServer)}$path');
        await app.back();
        expect(app.path, AppRoutes.server(homeServer));
      });
    }

    testWidgets('loading, then an error with another try', (tester) async {
      final answer = Completer<void>();
      final http = ServerHttp(servers: [serverJson('s1')])
        ..on['GET /servers/s1'] = (request) async {
          await answer.future;
          return noConnection(request);
        };
      final app = await startWith(tester, http);
      expect(find.text(Strings.loading), findsOneWidget);
      expect(find.text(Strings.titleServer), findsOneWidget);

      answer.complete();
      await app.settle();
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      http.on.clear();
      await app.tap(Strings.retry);
      expect(find.byType(ServerCard), findsOneWidget);
    });

    testWidgets('a server that is gone leads to the list, for good', (
      tester,
    ) async {
      final http = ServerHttp(servers: [serverJson('s1')]);
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        http: http,
      );
      // Opened from the home screen, which keeps its pages.
      await app.tap('Ev Sunucusu');
      http.servers = [];
      await tester.pump(const Duration(seconds: 30));
      await app.settle();
      expect(app.path, AppRoutes.servers);
      expect(find.text(Strings.errorNoAccess), findsOneWidget);

      await app.openTab(AppDestination.home);
      expect(app.path, AppRoutes.home);
      expect(find.text(Strings.noServers), findsOneWidget);
    });

    testWidgets('is loaded again every 30 seconds while it is visible', (
      tester,
    ) async {
      final http = ServerHttp(servers: [serverJson('s1')]);
      final app = await startWith(tester, http);
      int loads() => http.count('GET /servers/s1');
      expect(loads(), 1);
      await tester.pump(const Duration(seconds: 30));
      await app.settle();
      expect(loads(), 2);
      // Only an offline server has a queue. The overview asks for the last commands.
      expect(
        http.requests.where(
          (request) =>
              request.call == 'GET /servers/s1/commands' &&
              request.uri.queryParameters['status'] == 'queued',
        ),
        isEmpty,
      );

      await app.push(AppRoutes.metrics('s1'));
      await tester.pump(const Duration(minutes: 1));
      expect(loads(), 2);
    });
  });

  group('offline', () {
    Map<String, Object?> command(String service, String action) => {
      ...documentedExample('Command'),
      'service_name': service,
      'action': action,
      'status': 'queued',
    };

    ServerHttp offline(List<Map<String, Object?>> commands) =>
        ServerHttp(servers: [serverJson('s1', health: 'offline')])
          ..on['GET /servers/s1/commands'] = (_) =>
              jsonAnswer(200, {'items': commands, 'next_cursor': null});

    testWidgets('lists what waits for the agent', (tester) async {
      final http = offline([
        command('nextcloud', 'start'),
        command('jellyfin', 'restart'),
      ]);
      await startWith(tester, http);
      final request = http.requests.lastWhere(
        (request) => request.call == 'GET /servers/s1/commands',
      );
      expect(request.uri.queryParameters, {'status': 'queued'});
      expect(find.text('2 komut kuyrukta bekliyor'), findsOneWidget);
      expect(find.text(Strings.queuedText), findsOneWidget);
      expect(find.text('Kuyruktaki komutlar'), findsOneWidget);
      expect(find.text('nextcloud · Başlat'), findsOneWidget);
      expect(find.text('jellyfin · Yeniden başlat'), findsOneWidget);
      expect(find.text('Kuyrukta'), findsNWidgets(2));
      expect(find.text(Strings.offlineText), findsOneWidget);
    });

    testWidgets('without a queue only the note stays', (tester) async {
      await startWith(tester, offline([]));
      expect(find.textContaining('kuyrukta bekliyor'), findsNothing);
      expect(find.text('Kuyruktaki komutlar'), findsNothing);
      expect(find.text(Strings.offlineText), findsOneWidget);
    });

    testWidgets('a queue that cannot be loaded hides nothing else', (
      tester,
    ) async {
      final http = offline([])
        ..on['GET /servers/s1/commands'] = (_) => errorAnswer(500, 'internal');
      await startWith(tester, http);
      expect(find.byType(ServerCard), findsOneWidget);
      expect(find.text(Strings.offlineText), findsOneWidget);
      expect(find.byType(GlassSnackbar), findsNothing);
    });

    // The queued command of the sample data belongs to the owner. A member of that
    // server without `command.history` gets only their own ones.
    for (final (name, id, count) in [
      ('with command.history', adminId, 1),
      ('without command.history', operatorId, 0),
    ]) {
      testWidgets('$name the queue has $count commands of others', (
        tester,
      ) async {
        final app = await TestApp.start(
          tester,
          session: TestSession.verified,
          userId: id,
        );
        final backend = app.backend!;
        backend.members[nasServer] = [...backend.members[homeServer]!];
        await app.go(AppRoutes.server(nasServer));
        expect(
          find.text('samba · Yeniden başlat'),
          count == 1 ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('1 komut kuyrukta bekliyor'),
          count == 1 ? findsOneWidget : findsNothing,
        );
        expect(find.text(Strings.offlineText), findsOneWidget);
      });
    }

    testWidgets('expired commands leave the queue', (tester) async {
      final app = await start(tester, nasServer);
      expect(find.text('samba · Yeniden başlat'), findsOneWidget);
      await app.sleep(const Duration(minutes: 5));
      await app.settle();
      expect(find.text('samba · Yeniden başlat'), findsNothing);
      expect(find.text(Strings.offlineText), findsOneWidget);
    });
  });

  group('pairing', () {
    Future<void> addAndPair(TestApp app) async {
      await app.go(AppRoutes.servers);
      await app.tester.tap(find.byType(GlassFab));
      await app.settle();
      await app.tap(Strings.titleAddServer);
      await app.enter(Strings.serverName, 'Depo');
      await app.tap(Strings.continueAction);
      await app.enter(Strings.pairingCode, FakeBackend.pairingCode);
      await app.tap(Strings.pair);
    }

    testWidgets('from adding a server until it is online', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await addAndPair(app);
      expect(app.path, startsWith('${AppRoutes.servers}/'));
      expect(app.path, isNot(endsWith('/pair')));
      expect(find.byType(GlassSnackbar), findsOneWidget);
      // Neither asked to pair again, nor online yet.
      expect(serverCard(Strings.healthPending), findsOneWidget);
      expect(find.text(Strings.pairingUnfinished), findsNothing);
      expect(find.text(Strings.pendingNote), findsNothing);
      expect(find.text(Strings.paired), findsNWidgets(2));

      // The agent reports five seconds later.
      await tester.pump(const Duration(seconds: 6));
      await app.settle();
      expect(serverCard(Strings.healthOk), findsOneWidget);
      expect(find.byType(Meter), findsNWidgets(3));

      await app.back();
      expect(app.path, AppRoutes.servers);
      expect(find.text('Depo'), findsOneWidget);
    });

    testWidgets('looks every 3 seconds, and stops when it is online', (
      tester,
    ) async {
      final http = ServerHttp(servers: [serverJson('s1', health: 'pending')]);
      http.on['POST /servers/s1/pair'] = (_) =>
          jsonAnswer(200, http.servers.single);
      final app = await startWith(tester, http);
      int loads() => http.count('GET /servers/s1');
      await tester.pump(const Duration(seconds: 9));
      expect(loads(), 1);

      await app.tap(Strings.pair);
      expect(app.path, AppRoutes.pairServer('s1'));
      await app.enter(Strings.pairingCode, 'K7F2-9QXM');
      await app.tap(Strings.pair);
      expect(app.path, AppRoutes.server('s1'));
      http.requests.clear();
      await tester.pump(const Duration(seconds: 3));
      expect(loads(), 1);
      await tester.pump(const Duration(seconds: 3));
      expect(loads(), 2);

      http.servers = [serverJson('s1')];
      await tester.pump(const Duration(seconds: 3));
      await app.settle();
      expect(serverCard(Strings.healthOk), findsOneWidget);
      http.requests.clear();
      await tester.pump(const Duration(seconds: 20));
      expect(loads(), 0);
    });

    testWidgets('gives up after 60 seconds, even without a connection', (
      tester,
    ) async {
      final http = ServerHttp(servers: [serverJson('s1', health: 'pending')]);
      http.on['POST /servers/s1/pair'] = (_) =>
          jsonAnswer(200, http.servers.single);
      final app = await startWith(tester, http);
      await app.tap(Strings.pair);
      await app.enter(Strings.pairingCode, 'K7F2-9QXM');
      await app.tap(Strings.pair);
      http.on['GET /servers/s1'] = noConnection;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(seconds: 3));
      }
      await app.settle();
      expect(find.text(Strings.pairingUnfinished), findsOneWidget);
      expect(find.text(Strings.pendingNote), findsOneWidget);
      http.requests.clear();
      await tester.pump(const Duration(seconds: 29));
      expect(http.count('GET /servers/s1'), 0);
      await tester.pump(const Duration(seconds: 3));
      expect(http.count('GET /servers/s1'), 1);
    });

    /// Pairs `s1`, whose agent never reports. [hasKey] says when it has its key.
    Future<TestApp> pairSilentAgent(
      WidgetTester tester,
      bool Function() hasKey,
    ) async {
      final http = ServerHttp(servers: [serverJson('s1', health: 'pending')]);
      Map<String, Object?> server() => serverJson(
        's1',
        health: 'pending',
        values: {'agent_paired': hasKey()},
      );
      http.on['GET /servers/s1'] = (_) => jsonAnswer(200, server());
      http.on['POST /servers/s1/pair'] = (_) => jsonAnswer(200, server());
      final app = await startWith(tester, http);
      await app.tap(Strings.pair);
      await app.enter(Strings.pairingCode, 'K7F2-9QXM');
      await app.tap(Strings.pair);
      expect(app.path, AppRoutes.server('s1'));
      return app;
    }

    testWidgets('does not ask again before the agent has its key', (
      tester,
    ) async {
      var hasKey = false;
      final app = await pairSilentAgent(tester, () => hasKey);
      for (var i = 0; i < 4; i++) {
        expect(find.text(Strings.pairingUnfinished), findsNothing);
        expect(find.text(Strings.pendingNote), findsNothing);
        await tester.pump(const Duration(seconds: 3));
        await app.settle();
        hasKey = i >= 1;
      }

      // With the key it is paired, however long the agent takes.
      await tester.pump(const Duration(minutes: 2));
      await app.settle();
      expect(find.text(Strings.pairingUnfinished), findsNothing);
      expect(find.text(Strings.paired), findsOneWidget);
    });

    testWidgets('asks again when the agent never fetched its key', (
      tester,
    ) async {
      final app = await pairSilentAgent(tester, () => false);
      await tester.pump(const Duration(seconds: 58));
      expect(find.text(Strings.pairingUnfinished), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await app.settle();
      expect(find.text(Strings.pairingUnfinished), findsOneWidget);
    });

    testWidgets('a paired server that never reported is not paired again', (
      tester,
    ) async {
      final http = ServerHttp(
        servers: [
          serverJson('s1', health: 'pending', values: {'agent_paired': true}),
        ],
      );
      final app = await startWith(tester, http);
      expect(find.text(Strings.pairingUnfinished), findsNothing);
      await app.tap(Strings.paired);
      expect(app.path, AppRoutes.server('s1'));

      // The way out is to revoke the key.
      http.on['POST /servers/s1/agent/revoke'] = (_) {
        http.servers = [serverJson('s1', health: 'pending')];
        return jsonAnswer(200, http.servers.single);
      };
      await app.tap(Strings.editServer);
      await app.tap(Strings.revokeAgent);
      await app.tap(Strings.revoke);
      expect(find.text(Strings.pairingUnfinished), findsOneWidget);
    });

    testWidgets('can be continued later from the detail', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.push(AppRoutes.addServer);
      await app.enter(Strings.serverName, 'Depo');
      await app.tap(Strings.continueAction);
      await app.back();
      await app.back();
      await app.tap('Depo');
      expect(find.text(Strings.pairingUnfinished), findsOneWidget);
      await app.tap(Strings.pair);
      await app.enter(Strings.pairingCode, FakeBackend.pairingCode);
      await app.tap(Strings.pair);
      await tester.pump(const Duration(seconds: 6));
      await app.settle();
      expect(serverCard(Strings.healthOk), findsOneWidget);
    });
  });

  group('edit', () {
    testWidgets('opens from the pencil on the card, if allowed', (
      tester,
    ) async {
      final pencil = find.bySemanticsLabel(
        Strings.editServerNamed('Ev Sunucusu'),
      );
      final http = ServerHttp(servers: [serverJson('s1')]);
      final app = await startWith(tester, http);
      await tester.tap(pencil);
      await app.settle();
      expect(find.byType(GlassSheet), findsOneWidget);
      expect(app.path, AppRoutes.server('s1'));
      await app.back();

      http.servers = [
        serverJson(
          's1',
          values: {
            'capabilities': ['server.view'],
          },
        ),
      ];
      await tester.pump(const Duration(seconds: 30));
      await app.settle();
      expect(pencil, findsNothing);
    });

    testWidgets('changes name and description', (tester) async {
      final app = await start(tester, homeServer);
      await app.tap(Strings.editServer);
      expect(
        tester
            .widget<TextField>(app.field(Strings.serverName))
            .controller!
            .text,
        'Ev Sunucusu',
      );
      await app.enter(Strings.serverName, ' Yeni ad ');
      await app.enter(Strings.serverDescription, '');
      await app.tap(Strings.save);
      expect(find.byType(GlassSheet), findsNothing);
      expect(find.text('Sunucu güncellendi'), findsOneWidget);
      // In the bar and on the card.
      expect(find.text('Yeni ad'), findsNWidgets(2));
      expect(find.textContaining('Salondaki'), findsNothing);

      await app.back();
      expect(find.text('Yeni ad'), findsOneWidget);
    });

    testWidgets('checks the values and sends once', (tester) async {
      final http = ServerHttp(servers: [serverJson('s1')]);
      final answer = Completer<void>();
      http.on['PATCH /servers/s1'] = (_) async {
        await answer.future;
        return jsonAnswer(200, http.servers.single);
      };
      final app = await startWith(tester, http);
      await app.tap(Strings.editServer);
      await app.enter(Strings.serverName, ' ');
      await app.tap(Strings.save);
      expect(find.text(Strings.errorServerName), findsOneWidget);
      expect(http.count('PATCH /servers/s1'), 0);

      await app.enter(Strings.serverName, 'Depo');
      await app.enter(Strings.serverDescription, 'Raf');
      final save = find.widgetWithText(AppButton, Strings.save);
      await tester.tap(save);
      await tester.tap(save);
      await tester.pump();
      await tester.tap(save);
      await tester.pump();
      // Nothing else can be started now.
      for (final label in [Strings.revokeAgent, Strings.deleteServer]) {
        final button = find.descendant(
          of: find.byType(GlassSheet),
          matching: find.widgetWithText(AppButton, label),
        );
        expect(tester.widget<AppButton>(button).onPressed, isNull);
      }
      answer.complete();
      await app.settle();
      expect(http.count('PATCH /servers/s1'), 1);
      expect(
        http.requests
            .lastWhere((request) => request.call == 'PATCH /servers/s1')
            .body,
        {'name': 'Depo', 'description': 'Raf'},
      );
    });

    testWidgets('asks before changes are lost', (tester) async {
      final app = await start(tester, homeServer);
      await app.tap(Strings.editServer);
      await app.enter(Strings.serverName, 'Yeni ad');
      await app.back();
      expect(find.text(Strings.discardTitle), findsOneWidget);
      await app.tap(Strings.delete);
      expect(find.byType(GlassSheet), findsNothing);
      expect(find.text('Yeni ad'), findsNothing);
    });

    testWidgets('has no key to revoke while there is no agent', (tester) async {
      final app = await startWith(
        tester,
        ServerHttp(servers: [serverJson('s1', health: 'pending')]),
      );
      await openMenu(app);
      expect(find.text(Strings.revokeAgent), findsNothing);
      await app.tap(Strings.editServer);
      expect(find.byType(GlassSheet), findsOneWidget);
      expect(find.text(Strings.revokeAgent), findsNothing);
      expect(find.text(Strings.save), findsOneWidget);
    });
  });

  group('revoke the agent key', () {
    for (final fromSheet in [true, false]) {
      testWidgets(fromSheet ? 'from the sheet' : 'from the menu', (
        tester,
      ) async {
        final app = await start(tester, homeServer);
        if (fromSheet) {
          await app.tap(Strings.editServer);
        } else {
          await openMenu(app);
        }
        await app.tap(Strings.revokeAgent);
        expect(find.byType(GlassSheet), findsNothing);
        expect(find.text(Strings.revokeTitle), findsOneWidget);
        expect(find.text(Strings.revokeText), findsOneWidget);
        await app.tap(Strings.cancel);
        expect(serverCard(Strings.healthOk), findsOneWidget);

        await openMenu(app);
        await app.tap(Strings.revokeAgent);
        await app.tap(Strings.revoke);
        expect(find.text('Ajan anahtarı iptal edildi'), findsOneWidget);
        expect(serverCard(Strings.healthPending), findsOneWidget);
        expect(find.text(Strings.pairingUnfinished), findsOneWidget);
      });
    }

    testWidgets('right after pairing: the agent is not awaited any more', (
      tester,
    ) async {
      final http = ServerHttp(servers: [serverJson('s1', health: 'pending')]);
      http.on['POST /servers/s1/pair'] = (_) =>
          jsonAnswer(200, http.servers.single);
      http.on['POST /servers/s1/agent/revoke'] = (_) {
        http.servers = [serverJson('s1', health: 'pending')];
        return jsonAnswer(200, http.servers.single);
      };
      final app = await startWith(tester, http);
      await app.tap(Strings.pair);
      await app.enter(Strings.pairingCode, 'K7F2-9QXM');
      http.servers = [serverJson('s1')];
      await app.tap(Strings.pair);
      expect(serverCard(Strings.healthOk), findsOneWidget);

      await openMenu(app);
      await app.tap(Strings.revokeAgent);
      await app.tap(Strings.revoke);
      expect(find.text(Strings.pairingUnfinished), findsOneWidget);
      expect(find.text(Strings.pendingNote), findsOneWidget);
    });

    testWidgets('works again after a 429', (tester) async {
      final http = ServerHttp(servers: [serverJson('s1')]);
      http.on['POST /servers/s1/agent/revoke'] = (_) => errorAnswer(
        429,
        'rate_limited',
        message: 'Yavaş.',
        headers: {'retry-after': '60'},
      );
      final app = await startWith(tester, http);
      for (var i = 1; i <= 2; i++) {
        await openMenu(app);
        await app.tap(Strings.revokeAgent);
        await app.tap(Strings.revoke);
        expect(http.count('POST /servers/s1/agent/revoke'), i);
        expect(find.text('Yavaş.'), findsOneWidget);
      }
    });
  });

  group('delete', () {
    AppButton confirm(WidgetTester tester) => tester.widget<AppButton>(
      find.widgetWithText(AppButton, Strings.delete),
    );

    testWidgets('needs the exact name', (tester) async {
      final app = await start(tester, homeServer);
      await app.tap(Strings.deleteServer);
      expect(find.text('Ev Sunucusu silinsin mi?'), findsOneWidget);
      expect(find.text(Strings.deleteServerText), findsOneWidget);
      for (final (text, opens) in [
        ('', false),
        ('Ev', false),
        ('ev sunucusu', false),
        ('Ev Sunucusu', true),
        ('Ev Sunucusu 2', false),
      ]) {
        await app.enter(Strings.serverName, text);
        expect(confirm(tester).onPressed != null, opens, reason: '"$text"');
      }
      await app.tap(Strings.cancel);
      expect(app.backend!.servers, hasLength(3));

      // The name has to be typed again.
      await app.tap(Strings.deleteServer);
      expect(confirm(tester).onPressed, isNull);
    });

    testWidgets('leads to the list, for good', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      // Opened from the home screen, which keeps its pages.
      await app.tap('Ev Sunucusu');
      await app.tap(Strings.editServer);
      await app.tap(Strings.deleteServer);
      expect(find.byType(GlassSheet), findsNothing);
      await app.enter(Strings.serverName, 'Ev Sunucusu');
      await app.tap(Strings.delete);
      expect(app.path, AppRoutes.servers);
      expect(find.text(Strings.serverDeleted), findsOneWidget);
      expect(find.text(Strings.errorNoAccess), findsNothing);
      expect(find.text('Ev Sunucusu'), findsNothing);
      expect(app.backend!.servers, hasLength(2));

      await app.openTab(AppDestination.home);
      expect(app.path, AppRoutes.home);
      expect(find.text('Ev Sunucusu'), findsNothing);
      await tester.pump(const Duration(seconds: 30));
      await app.settle();
      expect(find.text(Strings.errorNoAccess), findsNothing);
    });

    testWidgets('a refresh in the meantime does not disturb it', (
      tester,
    ) async {
      final http = ServerHttp(servers: [serverJson('s1')]);
      final answer = Completer<void>();
      http.on['DELETE /servers/s1'] = (_) async {
        http.servers = [];
        await answer.future;
        return jsonAnswer(204, null);
      };
      final app = await startWith(tester, http);
      await app.tap(Strings.deleteServer);
      await app.enter(Strings.serverName, 'Ev Sunucusu');
      await app.tap(Strings.delete);
      await tester.pump(const Duration(seconds: 31));
      await app.settle();
      expect(app.path, AppRoutes.server('s1'));
      answer.complete();
      await app.settle();
      expect(app.path, AppRoutes.servers);
      expect(find.text(Strings.serverDeleted), findsOneWidget);
      expect(http.count('DELETE /servers/s1'), 1);
    });
  });

  testWidgets('an error in the sheet is shown in the sheet', (tester) async {
    final http = ServerHttp(servers: [serverJson('s1')])
      ..on['PATCH /servers/s1'] = noConnection;
    final app = await startWith(tester, http);
    await app.tap(Strings.editServer);
    await app.enter(Strings.serverName, 'Depo');
    await app.tap(Strings.save);
    expect(
      find.descendant(
        of: find.byType(FieldError),
        matching: find.text(Strings.errorNetwork),
      ),
      findsOneWidget,
    );
    expect(find.byType(GlassSnackbar), findsNothing);
  });
}
