import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/alert_scenes.dart';
import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/sharing_scenes.dart';
import '../support/test_app.dart';

const _post = 'POST /servers/s1/alert-rules';
const _patch = 'PATCH /alert-rules/r1';

/// 10. Alert rules.
void main() {
  /// One server with the rule `r1`: CPU above 90 % for 5 minutes, unless given.
  Future<(TestApp, ServerHttp)> open(
    WidgetTester tester, {
    Map<String, Object?> values = const {},
    List<Map<String, Object?>>? rules,
    List<Map<String, Object?>>? servers,
    Map<String, Answer> on = const {},
  }) async {
    final http = ServerHttp(
      servers: servers ?? [managedServerJson('s1')],
      services: [
        serviceJson('v1'),
        serviceJson('v2', name: 'nginx'),
      ],
    );
    http.rules =
        rules ??
        [
          ruleJson(
            'r1',
            values: {
              'metric': 'cpu',
              'operator': 'gt',
              'threshold': 90,
              'duration_s': 300,
              'severity': 'warning',
              'enabled': true,
              ...values,
            },
          ),
        ];
    http.on.addAll({
      // The backend answers with the whole rule.
      _patch: (request) => jsonAnswer(200, {
        ...http.rules.first,
        ...request.data as Map<String, Object?>,
      }),
      _post: (request) => jsonAnswer(201, {
        ...request.data as Map<String, Object?>,
        'id': 'r9',
        'server_id': 's1',
      }),
      ...on,
    });
    final app = await openWith(tester, portrait, http, AppRoutes.alertRules);
    return (app, http);
  }

  Finder sheet(String title) =>
      find.descendant(of: find.byType(GlassSheet), matching: find.text(title));

  String fieldText(TestApp app, String label) => app.tester
      .widget<AppTextField>(
        find.byWidgetPredicate(
          (widget) => widget is AppTextField && widget.label == label,
        ),
      )
      .controller!
      .text;

  testWidgets('shows the rules of the servers that the user manages', (
    tester,
  ) async {
    final (app, http) = await open(
      tester,
      servers: [
        managedServerJson('s1'),
        serverJson(
          's2',
          name: 'Başkasının',
          values: {
            'capabilities': ['server.view'],
          },
        ),
      ],
    );
    expect(find.text('Ev Sunucusu'), findsOneWidget);
    expect(find.text('Başkasının'), findsNothing);
    expect(http.count('GET /servers/s2/alert-rules'), 0);
    expect(app.rule('CPU > %90 · 5 dk'), findsOneWidget);
    expect(find.text(Strings.rulesNote), findsOneWidget);
  });

  testWidgets('a user without the permission is told so', (tester) async {
    await openAs(tester, portrait, AppRoutes.alertRules, userId: viewerId);
    expect(find.text(Strings.errorForbidden), findsOneWidget);
    expect(find.bySemanticsLabel(Strings.addRule), findsNothing);
  });

  group('the switch', () {
    testWidgets('sends only itself', (tester) async {
      final (app, http) = await open(tester);
      final answer = Completer<ResponseBody>();
      http.on[_patch] = (_) => answer.future;
      await app.toggleRule('CPU > %90 · 5 dk');
      // It shows at once what the user wants.
      expect(app.ruleRow('CPU > %90 · 5 dk').value, isFalse);
      await app.toggleRule('CPU > %90 · 5 dk');
      expect(http.bodies(_patch), [
        {'enabled': false},
      ]);
      answer.complete(
        jsonAnswer(200, {...http.rules.single, 'enabled': false}),
      );
      await app.settle();
      expect(app.ruleRow('CPU > %90 · 5 dk').value, isFalse);
      expect(app.ruleRow('CPU > %90 · 5 dk').stateText, Strings.ruleOff);
    });

    testWidgets('goes back after an error', (tester) async {
      final (app, http) = await open(tester);
      http.on[_patch] = noConnection;
      await app.toggleRule('CPU > %90 · 5 dk');
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      expect(app.ruleRow('CPU > %90 · 5 dk').value, isTrue);
    });

    testWidgets('says that the rule is gone and loads the list', (
      tester,
    ) async {
      final (app, http) = await open(tester);
      http.on[_patch] = (_) {
        http.rules = [];
        return errorAnswer(404, 'not_found', message: 'Kayıt bulunamadı.');
      };
      await app.toggleRule('CPU > %90 · 5 dk');
      expect(find.text('Kayıt bulunamadı.'), findsOneWidget);
      expect(find.text(Strings.noRules), findsOneWidget);
      expect(app.path, AppRoutes.alertRules);
    });
  });

  group('editing', () {
    Future<List<Map<String, Object?>>> save(
      WidgetTester tester, {
      Map<String, Object?> values = const {},
      required String row,
      required Future<void> Function(TestApp app) change,
    }) async {
      final (app, http) = await open(tester, values: values);
      await app.tapRule(row);
      expect(find.text(Strings.editRule), findsOneWidget);
      await change(app);
      await app.tapButton(Strings.save);
      expect(find.text(Strings.editRule), findsNothing);
      expect(find.text(Strings.ruleSaved), findsOneWidget);
      return http.bodies(_patch);
    }

    testWidgets('sends only what has changed', (tester) async {
      final sent = await save(
        tester,
        row: 'CPU > %90 · 5 dk',
        change: (app) => app.enter(Strings.ruleThreshold('%'), '82,5'),
      );
      expect(sent, [
        {'threshold': 82.5},
      ]);
      expect(find.text('CPU > %82,5 · 5 dk'), findsOneWidget);
    });

    testWidgets('minutes may have decimals', (tester) async {
      final sent = await save(
        tester,
        row: 'CPU > %90 · 5 dk',
        change: (app) async {
          await app.enter(Strings.ruleMinutes, '1.5');
          await app.tap(Strings.ruleBelow);
        },
      );
      expect(sent, [
        {'duration_s': 90, 'operator': 'lt'},
      ]);
      expect(find.text('CPU < %90 · 90 sn'), findsOneWidget);
    });

    testWidgets('a length that the field cannot show exactly stays', (
      tester,
    ) async {
      final sent = await save(
        tester,
        values: {'duration_s': 100},
        row: 'CPU > %90 · 100 sn',
        change: (app) async {
          expect(fieldText(app, Strings.ruleMinutes), '1,67');
          await app.tap(Strings.severityCritical);
        },
      );
      expect(sent, [
        {'severity': 'critical'},
      ]);
    });

    testWidgets('the kind and the server are fixed', (tester) async {
      final (app, _) = await open(tester);
      await app.tapRule('CPU > %90 · 5 dk');
      expect(find.byType(AppFilterChip), findsNothing);
      // Nothing was changed, so nothing is asked.
      await app.back();
      expect(find.text(Strings.discardTitle), findsNothing);
      expect(find.text(Strings.editRule), findsNothing);
    });

    testWidgets('asks before changes are lost', (tester) async {
      final (app, http) = await open(tester);
      await app.tapRule('CPU > %90 · 5 dk');
      await app.enter(Strings.ruleThreshold('%'), '50');
      await app.back();
      expect(find.text(Strings.discardTitle), findsOneWidget);
      await app.tapButton(Strings.delete);
      expect(find.text(Strings.editRule), findsNothing);
      expect(http.count(_patch), 0);

      // The next time it starts with what is saved.
      await app.tapRule('CPU > %90 · 5 dk');
      expect(fieldText(app, Strings.ruleThreshold('%')), '90');
    });

    testWidgets('without the permission the sheet closes', (tester) async {
      final (app, http) = await open(tester);
      http.on[_patch] = (_) =>
          errorAnswer(403, 'forbidden', message: Strings.errorForbidden);
      await app.tapRule('CPU > %90 · 5 dk');
      await app.enter(Strings.ruleThreshold('%'), '50');
      await app.tapButton(Strings.save);
      expect(find.text(Strings.editRule), findsNothing);
      expect(find.text(Strings.errorForbidden), findsOneWidget);
    });

    testWidgets('another error stays in the sheet', (tester) async {
      final (app, http) = await open(tester);
      http.on[_patch] = noConnection;
      await app.tapRule('CPU > %90 · 5 dk');
      await app.enter(Strings.ruleThreshold('%'), '50');
      await app.tapButton(Strings.save);
      expect(find.text(Strings.editRule), findsOneWidget);
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      await app.enter(Strings.ruleThreshold('%'), '51');
      expect(find.text(Strings.errorNetwork), findsNothing);
    });
  });

  group('limits', () {
    for (final (kind, field, bad, error) in [
      ('CPU', Strings.ruleThreshold('%'), '0', 'Eşik 1-100 arasında olmalı.'),
      ('CPU', Strings.ruleThreshold('%'), '101', 'Eşik 1-100 arasında olmalı.'),
      ('CPU', Strings.ruleThreshold('%'), '', 'Eşik 1-100 arasında olmalı.'),
      (
        'CPU',
        Strings.ruleThreshold('%'),
        '1,2,3',
        'Eşik 1-100 arasında olmalı.',
      ),
      (
        'Sıcaklık',
        Strings.ruleThreshold('°C'),
        '121',
        'Eşik 1-120 arasında olmalı.',
      ),
      ('CPU', Strings.ruleMinutes, '0,9', 'Süre 1-60 dakika arasında olmalı.'),
      ('CPU', Strings.ruleMinutes, '61', 'Süre 1-60 dakika arasında olmalı.'),
      (
        'Ajan çevrimdışı',
        Strings.ruleMinutes,
        '1',
        'Süre 1,5-60 dakika arasında olmalı.',
      ),
      (
        'Servis durdu',
        Strings.ruleSeconds,
        '9',
        'Süre 10-3600 saniye arasında olmalı.',
      ),
    ]) {
      testWidgets('$kind, $field "$bad"', (tester) async {
        final (app, http) = await open(tester);
        await app.addRule();
        await app.tapChip(kind);
        await app.enter(field, bad);
        await app.tapButton(Strings.save);
        expect(find.text(error), findsOneWidget);
        expect(http.count(_post), 0);
      });
    }

    testWidgets('the wrong field comes into view', (tester) async {
      final (app, _) = await open(tester);
      setScreen(tester, landscape);
      await app.settle();
      await app.addRule();
      await app.enter(Strings.ruleMinutes, '0');
      // The button is at the top, far from the field.
      await app.tapButton(Strings.save);
      final error = find.byType(FieldError);
      expect(tester.getRect(error).bottom, lessThan(landscape.height));
      expect(error.hitTestable(), findsOneWidget);
    });

    testWidgets('the backend can refuse a field too', (tester) async {
      final (app, http) = await open(tester);
      http.on[_post] = (_) => errorAnswer(
        422,
        'validation_failed',
        fields: {'duration_s': 'Süre geçersiz.'},
      );
      await app.addRule();
      await app.tapButton(Strings.save);
      expect(find.text('Süre geçersiz.'), findsOneWidget);
      expect(sheet(Strings.addRule), findsOneWidget);
    });
  });

  group('adding', () {
    testWidgets('sends every value of a metric', (tester) async {
      final (app, http) = await open(tester, rules: []);
      expect(find.text(Strings.noRulesText), findsOneWidget);
      await app.addRule();
      await app.tapChip('RAM');
      await app.tapButton(Strings.save);
      expect(http.bodies(_post), [
        {
          'metric': 'mem',
          'service_id': null,
          'operator': 'gt',
          'threshold': 85,
          'duration_s': 300,
          'severity': 'warning',
          'enabled': true,
        },
      ]);
      expect(app.rule('RAM > %85 · 5 dk'), findsOneWidget);
      expect(http.count('GET /servers/s1/alert-rules'), 1);
    });

    testWidgets('another kind brings its own values', (tester) async {
      final (app, http) = await open(tester);
      await app.addRule();
      await app.enter(Strings.ruleThreshold('%'), '12');
      await app.tapChip('Servis durdu');
      expect(fieldText(app, Strings.ruleSeconds), '10');
      expect(app.field(Strings.ruleThreshold('%')), findsNothing);
      await app.tapChip('minecraft');
      // The same kind again changes nothing.
      await app.enter(Strings.ruleSeconds, '30');
      await app.tapChip('Servis durdu');
      expect(fieldText(app, Strings.ruleSeconds), '30');
      await app.tapButton(Strings.save);
      expect(http.bodies(_post), [
        {
          'metric': 'service_down',
          'service_id': 'v1',
          'operator': null,
          'threshold': null,
          'duration_s': 30,
          'severity': 'critical',
          'enabled': true,
        },
      ]);
      expect(app.rule('Servis durdu · minecraft'), findsOneWidget);
    });

    testWidgets('a service does not follow to another kind or server', (
      tester,
    ) async {
      final (app, http) = await open(
        tester,
        servers: [
          managedServerJson('s1'),
          managedServerJson('s2', name: 'Atölye'),
        ],
        rules: [],
      );
      await app.addRule();
      await app.tapChip('Servis durdu');
      await app.tapChip('minecraft');
      await app.tapChip('Atölye');
      http.on['POST /servers/s2/alert-rules'] = (_) => jsonAnswer(
        201,
        ruleJson(
          'r9',
          server: 's2',
          values: {'metric': 'service_down', 'service_id': null},
        ),
      );
      await app.tapButton(Strings.save);
      expect(
        http.bodies('POST /servers/s2/alert-rules').single['service_id'],
        isNull,
      );
      expect(http.count(_post), 0);
    });
  });

  group('deleting', () {
    testWidgets('asks first', (tester) async {
      final (app, http) = await open(tester);
      http.on['DELETE /alert-rules/r1'] = (_) => jsonAnswer(204, null);
      await app.tapRule('CPU > %90 · 5 dk');
      await app.tapButton(Strings.deleteRule);
      expect(find.text(Strings.deleteRuleTitle), findsOneWidget);
      expect(find.text(Strings.deleteRuleText), findsOneWidget);
      await app.tapButton(Strings.cancel);
      expect(http.count('DELETE /alert-rules/r1'), 0);
      expect(app.rule('CPU > %90 · 5 dk'), findsOneWidget);

      await app.tapRule('CPU > %90 · 5 dk');
      await app.tapButton(Strings.deleteRule);
      await app.tapButton(Strings.delete);
      expect(http.count('DELETE /alert-rules/r1'), 1);
      expect(find.text(Strings.ruleDeleted), findsOneWidget);
      expect(find.text(Strings.noRules), findsOneWidget);
    });

    testWidgets('an error keeps the rule', (tester) async {
      final (app, http) = await open(tester);
      http.on['DELETE /alert-rules/r1'] = noConnection;
      await app.tapRule('CPU > %90 · 5 dk');
      await app.tapButton(Strings.deleteRule);
      await app.tapButton(Strings.delete);
      expect(find.text(Strings.errorNetwork), findsOneWidget);
      expect(find.text(Strings.ruleDeleted), findsNothing);
      expect(app.rule('CPU > %90 · 5 dk'), findsOneWidget);
    });
  });

  testWidgets('one server that fails does not hide the others', (tester) async {
    final (app, http) = await open(
      tester,
      servers: [
        managedServerJson('s1'),
        managedServerJson('s2', name: 'Atölye'),
      ],
      on: {'GET /servers/s2/alert-rules': noConnection},
    );
    expect(app.rule('CPU > %90 · 5 dk'), findsOneWidget);
    expect(find.text(Strings.rulesFailed), findsOneWidget);
    http.on.remove('GET /servers/s2/alert-rules');
    await app.tap(Strings.retry);
    expect(find.text(Strings.rulesFailed), findsNothing);
    expect(app.rule('CPU > %90 · 5 dk'), findsNWidgets(2));
    // The other server was not asked again.
    expect(http.count('GET /servers/s1/alert-rules'), 1);
  });
}
