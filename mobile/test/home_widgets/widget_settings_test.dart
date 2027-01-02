import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/bootstrap.dart';
import 'package:serverhelm/core/config.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/home_widgets/home_widgets.dart';
import 'package:serverhelm/main.dart';
import 'package:serverhelm/models/json.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/services/secure_store.dart';
import 'package:serverhelm/services/session.dart';
import 'package:serverhelm/widgets/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/app.dart';
import '../support/fake_home_widgets.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';

void main() {
  late FakeHomeWidgets phone;

  Map<String, Object?> chosen() =>
      (phone.calls.singleWhere((call) => call.$1 == 'choose').$2!
              as Map<Object?, Object?>)
          .cast();

  List<Object?> chosenIds() => [
    for (final service in chosen()['services']! as List<Object?>)
      (service! as Map<Object?, Object?>)['id'],
  ];

  /// Servers by id, with the number of their services.
  Future<void> open(
    WidgetTester tester,
    Map<String, int> servers, {
    HomeWidget widget = const HomeWidget(id: 7, kind: HomeWidgetKind.services),
    bool isSignedIn = true,
    bool failsOnce = false,
  }) async {
    phone = FakeHomeWidgets();
    setScreen(tester, portrait);
    SharedPreferences.setMockInitialValues({});
    final store = MemorySecureStore();
    if (isSignedIn) {
      await SessionManager(store)
          .open(AuthResponse.fromJson(Json(authJson('1'))));
    }
    var fails = failsOnce;
    final container = await createAppContainer(
      AppConfig(apiBaseUrl: Uri.parse('https://api.serverhelm.test')),
      store: store,
      adapter: FakeHttp((request) {
        if (request.path == '/servers') {
          return jsonAnswer(200, {
            'items': [
              for (final id in servers.keys) serverJson(id, name: 'Sunucu $id'),
            ],
          });
        }
        if (fails) {
          fails = false;
          return errorAnswer(500, 'internal');
        }
        final id = request.path.split('/')[2];
        return jsonAnswer(200, {
          'items': [
            for (var i = 1; i <= servers[id]!; i++)
              serviceJson('$id-$i', name: 'servis $i'),
          ],
        });
      }),
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: WidgetSettingsApp(widget: widget),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    if (find.text(text).evaluate().isEmpty) {
      // Above the visible part of the list.
      await tester.drag(find.byType(ListGroup).last, const Offset(0, 600));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text(text).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).first);
    await tester.pumpAndSettle();
  }

  bool canSubmit(WidgetTester tester) =>
      tester.widget<SaveBar>(find.byType(SaveBar)).onSave != null;

  testWidgets('one server with few services needs one tap', (tester) async {
    await open(tester, {'a': 3});
    expect(find.text('3/4 seçili'), findsOneWidget);
    await tap(tester, Strings.add);
    expect(chosen()['server_id'], 'a');
    expect(chosenIds(), ['a-1', 'a-2', 'a-3']);
  });

  testWidgets('at most four services can be chosen', (tester) async {
    await open(tester, {'a': 6});
    expect(canSubmit(tester), isFalse);
    expect(find.text(Strings.mostServices(4)), findsOneWidget);
    for (var i = 1; i <= 5; i++) {
      await tap(tester, 'servis $i');
    }
    expect(find.text(Strings.mostServicesReached), findsOneWidget);
    expect(find.text('4/4 seçili'), findsOneWidget);
    await tap(tester, 'servis 2');
    await tap(tester, 'servis 6');
    await tap(tester, Strings.add);
    expect(chosenIds(), ['a-1', 'a-3', 'a-4', 'a-6']);
  });

  testWidgets('another server starts the choice again', (tester) async {
    await open(tester, {'a': 2, 'b': 1});
    expect(canSubmit(tester), isFalse);
    await tap(tester, 'Sunucu a');
    await tap(tester, 'servis 1');
    await tap(tester, 'Sunucu b');
    expect(find.text('1/4 seçili'), findsOneWidget);
    await tap(tester, Strings.add);
    expect(chosen()['server_id'], 'b');
    expect(chosenIds(), ['b-1']);
  });

  testWidgets('a widget on the home screen keeps its choice', (tester) async {
    await open(
      tester,
      {'a': 3, 'b': 1},
      widget: const HomeWidget(
        id: 7,
        kind: HomeWidgetKind.services,
        serverId: 'a',
        services: [(id: 'a-2', name: 'servis 2'), (id: 'gone', name: 'eski')],
      ),
    );
    expect(find.text('1/4 seçili'), findsOneWidget);
    await tap(tester, Strings.save);
    expect(chosenIds(), ['a-2']);
  });

  testWidgets('a server widget has no services', (tester) async {
    await open(tester, {
      'a': 2,
      'b': 2,
    }, widget: const HomeWidget(id: 7, kind: HomeWidgetKind.server));
    expect(find.text(Strings.titleServerWidget), findsOneWidget);
    expect(find.text(Strings.serverWidgetNote), findsOneWidget);
    expect(find.text(Strings.titleServices), findsNothing);
    await tap(tester, 'Sunucu b');
    await tap(tester, Strings.add);
    expect(chosen(), {'server_id': 'b', 'services': <Object?>[]});
  });

  testWidgets('services that failed can be loaded again', (tester) async {
    await open(tester, {'a': 2}, failsOnce: true);
    expect(find.text(Strings.servicesFailed), findsOneWidget);
    expect(canSubmit(tester), isFalse);
    await tap(tester, Strings.retry);
    expect(canSubmit(tester), isTrue);
  });

  testWidgets('without services there is nothing to add', (tester) async {
    await open(tester, {'a': 0});
    expect(find.text(Strings.noServices), findsOneWidget);
    expect(canSubmit(tester), isFalse);
  });

  testWidgets('without a server or a session the app is the way', (
    tester,
  ) async {
    await open(tester, const {});
    expect(find.text(Strings.widgetNoServersText), findsOneWidget);
    await tap(tester, Strings.openApp);
    expect(phone.names, ['openApp']);

    await open(tester, const {'a': 1}, isSignedIn: false);
    expect(find.text(Strings.widgetSignInText), findsOneWidget);
    expect(find.byType(SaveBar), findsNothing);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, {'a': 6, 'b': 1});
    for (final size in const [Size(320, 640), Size(640, 320)]) {
      setScreen(tester, size);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
