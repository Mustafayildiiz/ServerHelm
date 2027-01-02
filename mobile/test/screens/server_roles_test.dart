import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

/// What the four sample users see of the same server.
const _roles = [
  (name: 'owner', id: ownerId, monitoring: 6, manages: true),
  (name: 'admin', id: adminId, monitoring: 6, manages: false),
  (name: 'operator', id: operatorId, monitoring: 3, manages: false),
  (name: 'viewer', id: viewerId, monitoring: 3, manages: false),
];

const _monitoring = [
  Strings.titleMetrics,
  Strings.titleServices,
  Strings.titleConsole,
  Strings.titleMembers,
  Strings.titleReports,
  Strings.titleAudit,
];

void main() {
  List<String> rows(WidgetTester tester) => [
    for (final row in tester.widgetList<SettingRow>(find.byType(SettingRow)))
      row.label,
  ];

  for (final role in _roles) {
    group('${role.name}:', () {
      Future<TestApp> start(WidgetTester tester) =>
          TestApp.start(tester, session: TestSession.verified, userId: role.id);

      /// The server has no agent any more.
      Future<TestApp> startPending(WidgetTester tester) async {
        final app = await start(tester);
        final backend = app.backend!;
        backend.agentRevoked(backend.find(backend.servers, homeServer));
        await tester.pump(const Duration(seconds: 30));
        await app.settle();
        return app;
      }

      testWidgets('rows, management and menu of the detail', (tester) async {
        final app = await start(tester);
        await app.go(AppRoutes.server(homeServer));
        expect(rows(tester), [
          for (final row in _monitoring.take(role.monitoring)) ...[
            row,
            // Only the owner has it from the beginning.
            if (row == Strings.titleConsole && role.manages)
              Strings.titleTerminal,
          ],
          if (role.manages) ...[Strings.editServer, Strings.deleteServer],
        ]);
        expect(
          find.text('Yönetim (yalnızca sahip)'),
          role.manages ? findsOneWidget : findsNothing,
        );

        final more = find.bySemanticsLabel(Strings.more);
        if (!role.manages) return expect(more, findsNothing);
        await tester.tap(more);
        await app.settle();
        final menu = tester.widget<GlassContextMenu>(
          find.byWidgetPredicate((widget) => widget is GlassContextMenu),
        );
        expect(
          [for (final item in menu.items) item.label],
          [Strings.editServer, Strings.revokeAgent, Strings.deleteServer],
        );
      });

      testWidgets('a server without an agent', (tester) async {
        final app = await startPending(tester);
        final note = role.manages
            ? Strings.pendingNote
            : Strings.pendingMemberNote;
        expect(find.text(note), findsOneWidget);
        await app.go(AppRoutes.servers);
        expect(find.text(note), findsOneWidget);

        await app.tap('Ev Sunucusu');
        expect(find.text(note), findsOneWidget);
        final pair = find.widgetWithText(AppButton, Strings.pair);
        expect(pair, role.manages ? findsOneWidget : findsNothing);
        expect(
          find.text(Strings.pairingUnfinished),
          role.manages ? findsOneWidget : findsNothing,
        );

        // The hint on the card is an instruction only for who can follow it.
        await app.tap(note);
        expect(
          app.path,
          role.manages
              ? AppRoutes.pairServer(homeServer)
              : AppRoutes.server(homeServer),
        );
      });

      testWidgets('everybody can add a server and join one', (tester) async {
        final app = await start(tester);
        await app.go(AppRoutes.servers);
        expect(find.text('Ev Sunucusu'), findsOneWidget);
        await tester.tap(find.byType(GlassFab));
        await app.settle();
        expect(find.text(Strings.titleAddServer), findsOneWidget);
        expect(find.text(Strings.joinWithCode), findsOneWidget);
        await app.tap(Strings.titleAddServer);
        await app.enter(Strings.serverName, 'Depo');
        await app.tap(Strings.continueAction);
        expect(app.path, endsWith('/pair'));
      });
    });
  }

  // The app must not know what a role may do.
  for (final (capability, label) in [
    ('server.view', Strings.titleMetrics),
    ('service.view', Strings.titleServices),
    ('member.manage', Strings.titleMembers),
    ('report.view', Strings.titleReports),
    ('audit.read', Strings.titleAudit),
    ('server.manage', Strings.deleteServer),
  ]) {
    testWidgets('$capability alone shows "$label", whatever the role is', (
      tester,
    ) async {
      final http = ServerHttp(
        servers: [
          serverJson(
            's1',
            values: {
              'my_role': 'viewer',
              'capabilities': [capability],
            },
          ),
        ],
      );
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        http: http,
      );
      await app.go(AppRoutes.server('s1'));
      expect(rows(tester), [
        if (capability == 'server.manage') Strings.editServer,
        label,
        if (capability == 'service.view') Strings.titleConsole,
      ]);

      // Without it an owner sees nothing.
      http.servers = [
        serverJson(
          's1',
          values: {'my_role': 'owner', 'capabilities': <String>[]},
        ),
      ];
      await tester.pump(const Duration(seconds: 30));
      await app.settle();
      expect(rows(tester), isEmpty);
      expect(find.byType(SectionHeader), findsNothing);
      expect(find.bySemanticsLabel(Strings.more), findsNothing);
    });
  }

  testWidgets('a permission lost in the meantime takes its button away', (
    tester,
  ) async {
    final http = ServerHttp(servers: [serverJson('s1')]);
    http.on['POST /servers/s1/agent/revoke'] = (_) {
      http.servers = [
        serverJson(
          's1',
          values: {
            'capabilities': ['server.view'],
          },
        ),
      ];
      return errorAnswer(403, 'forbidden', message: 'İznin yok.');
    };
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
    );
    await app.go(AppRoutes.server('s1'));
    await tester.tap(find.bySemanticsLabel(Strings.more));
    await app.settle();
    await app.tap(Strings.revokeAgent);
    await app.tap(Strings.revoke);
    expect(find.text('İznin yok.'), findsOneWidget);
    expect(find.bySemanticsLabel(Strings.more), findsNothing);
    expect(rows(tester), [Strings.titleMetrics]);
  });
}
