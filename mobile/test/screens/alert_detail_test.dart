import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/screens/servers/metric_chart_card.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/alert_scenes.dart';
import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

/// 24. Alert detail.
void main() {
  Finder button(String label) => find.widgetWithText(AppButton, label);

  String? info(WidgetTester tester, String label) =>
      switch (find.widgetWithText(SettingRow, label).evaluate()) {
        final rows when rows.isEmpty => null,
        final rows => (rows.single.widget as SettingRow).value,
      };

  /// Opens the alert `a1`, which started [age] ago.
  Future<(TestApp, ServerHttp)> open(
    WidgetTester tester, {
    Map<String, Object?> values = const {},
    Duration age = const Duration(minutes: 5),
    Map<String, Answer> on = const {},
  }) async {
    final now = tester.binding.clock.now();
    final http = ServerHttp(
      servers: [serverJson('s1')],
      services: [serviceJson('v1')],
      alerts: [
        alertJson(
          'a1',
          values: {
            'server_id': 's1',
            'opened_at': now.subtract(age).toUtc().toIso8601String(),
            ...values,
          },
        ),
      ],
    );
    http
      ..metrics = metricsJson([
        pointJson(now.subtract(const Duration(minutes: 20)), temperature: null),
        pointJson(now.subtract(const Duration(minutes: 2)), temperature: null),
      ])
      ..on.addAll(on);
    final app = await openWith(tester, portrait, http, AppRoutes.alert('a1'));
    return (app, http);
  }

  Iterable<String?> ranges(ServerHttp http) => http.requests
      .where((it) => it.call == 'GET /servers/s1/metrics')
      .map((it) => it.uri.queryParameters['range']);

  testWidgets('a viewer sees everything and no button', (tester) async {
    final app = await openAs(
      tester,
      portrait,
      AppRoutes.alert(cpuAlert),
      userId: viewerId,
    );
    expect(info(tester, Strings.alertServer), 'Atölye Mini PC');
    expect(find.byType(MetricChartCard), findsOneWidget);
    expect(button(Strings.acknowledge), findsNothing);
    expect(button(Strings.resolve), findsNothing);
    expect(app.path, AppRoutes.alert(cpuAlert));
  });

  testWidgets('acknowledging and resolving change the page', (tester) async {
    final app = await openAs(tester, portrait, AppRoutes.alert(cpuAlert));
    expect(info(tester, Strings.alertAcknowledgedBy), isNull);
    expect(
      tester.widget<AppButton>(button(Strings.resolve)).variant,
      AppButtonVariant.primary,
    );

    await app.tapButton(Strings.acknowledge);
    expect(find.text(Strings.alertAcknowledged), findsOneWidget);
    expect(button(Strings.acknowledge), findsNothing);
    expect(info(tester, Strings.alertAcknowledgedBy), 'Mustafa Yıldız · şimdi');

    await app.tapButton(Strings.resolve);
    expect(find.text(Strings.alertResolvedNow), findsOneWidget);
    expect(button(Strings.resolve), findsNothing);
    expect(info(tester, Strings.alertResolvedBy), 'Mustafa Yıldız · şimdi');
    expect(app.path, AppRoutes.alert(cpuAlert));
  });

  testWidgets('the list behind the page knows about it', (tester) async {
    final app = await openAs(tester, portrait, AppRoutes.alerts);
    await app.tapCentered(find.text('CPU %92'));
    await app.tapButton(Strings.resolve);
    await app.back();
    expect(app.path, AppRoutes.alerts);
    expect(find.text('CPU %92'), findsNothing);
  });

  testWidgets('somebody else was faster', (tester) async {
    final (app, http) = await open(tester);
    http.on['POST /alerts/a1/resolve'] = (_) {
      http.alerts = [
        {
          ...http.alerts.single,
          'status': 'resolved',
          'resolved_at': '2026-01-31T14:32:00Z',
          'resolved_by': {'id': 'user-2', 'display_name': 'Levent Yıldız'},
        },
      ];
      return errorAnswer(
        409,
        'alert_already_resolved',
        message: 'Bu uyarı zaten çözülmüş.',
      );
    };
    await app.tapButton(Strings.resolve);
    expect(find.text('Bu uyarı zaten çözülmüş.'), findsOneWidget);
    expect(button(Strings.resolve), findsNothing);
    expect(info(tester, Strings.alertResolvedBy), startsWith('Levent Yıldız'));
  });

  testWidgets('nobody resolved it, and the account of a person is gone', (
    tester,
  ) async {
    await open(
      tester,
      values: {
        'status': 'resolved',
        'acknowledged_at': '2026-01-31T14:32:00Z',
        'acknowledged_by': null,
        'resolved_at': '2026-01-31T14:42:00Z',
        'resolved_by': null,
      },
    );
    expect(info(tester, Strings.alertAcknowledgedBy), startsWith('- · '));
    expect(
      info(tester, Strings.alertResolvedBy),
      startsWith('${Strings.bySystem} · '),
    );
  });

  testWidgets('leads to the server and to the service', (tester) async {
    final (app, _) = await open(
      tester,
      values: {
        'metric': 'service_down',
        'title': 'minecraft durdu',
        'service_id': 'v1',
        'service_name': 'minecraft',
        'threshold': null,
        'value': null,
      },
    );
    // Nothing was measured.
    expect(info(tester, Strings.alertValue), isNull);
    expect(find.byType(MetricChartCard), findsNothing);
    await app.tapCentered(find.widgetWithText(SettingRow, 'minecraft'));
    expect(app.path, AppRoutes.service('v1'));
    await app.back();
    await app.tapCentered(find.widgetWithText(SettingRow, 'Ev Sunucusu'));
    expect(app.path, AppRoutes.server('s1'));
  });

  group('the chart', () {
    for (final (age, range) in const [
      (Duration(minutes: 59), '1h'),
      (Duration(hours: 1), '24h'),
      (Duration(hours: 23, minutes: 59), '24h'),
      (Duration(hours: 24), '7d'),
      (Duration(days: 6, hours: 23), '7d'),
    ]) {
      testWidgets('shows $range for an alert from $age ago', (tester) async {
        final (_, http) = await open(tester, age: age);
        expect(ranges(http), [range]);
        expect(find.byType(MetricChartCard), findsOneWidget);
      });
    }

    testWidgets('is missing for an older alert', (tester) async {
      final (_, http) = await open(tester, age: const Duration(days: 7));
      expect(ranges(http), isEmpty);
      expect(find.byType(MetricChartCard), findsNothing);
    });

    testWidgets('is missing without a sensor', (tester) async {
      final (_, http) = await open(tester, values: {'metric': 'temp'});
      expect(ranges(http), hasLength(1));
      expect(find.byType(MetricChartCard), findsNothing);
      expect(info(tester, Strings.alertValue), contains('°C'));
    });

    testWidgets('fails alone', (tester) async {
      final (app, http) = await open(
        tester,
        on: {'GET /servers/s1/metrics': noConnection},
      );
      expect(find.text(Strings.metricsFailed), findsOneWidget);
      expect(info(tester, Strings.alertServer), 'Ev Sunucusu');
      expect(button(Strings.acknowledge), findsOneWidget);
      http.on.clear();
      await app.tap(Strings.retry);
      expect(find.byType(MetricChartCard), findsOneWidget);
    });
  });

  testWidgets('an alert that is gone leads to the list', (tester) async {
    final (app, _) = await open(
      tester,
      on: {'GET /alerts/a1': (_) => errorAnswer(404, 'not_found')},
    );
    expect(app.path, AppRoutes.alerts);
    expect(find.text(Strings.errorNoAccess), findsOneWidget);
  });

  testWidgets('back from a link leads to the list', (tester) async {
    final app = await openAs(tester, portrait, AppRoutes.alert(cpuAlert));
    await tester.tap(find.bySemanticsLabel(Strings.back));
    await app.settle();
    expect(app.path, AppRoutes.alerts);
  });
}
