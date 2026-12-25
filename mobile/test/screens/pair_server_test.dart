import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/screens/servers/qr_viewfinder.dart';
import 'package:serverhelm/services/qr_scanner.dart';
import 'package:serverhelm/widgets/field_error.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_http.dart';
import '../support/fake_scanner.dart';
import '../support/server_http.dart';
import '../support/test_app.dart';

const _qr = 'serverhelm://pair?code=K7F29QXM';
const _pairCall = 'POST /servers/s1/pair';

/// Calls to the platform with this name, such as `HapticFeedback.vibrate`.
List<Object?> _platformCalls(WidgetTester tester, String method) {
  final calls = <Object?>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == method) calls.add(call.arguments);
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return calls;
}

void main() {
  group('step 1', () {
    Future<(TestApp, ServerHttp)> open(WidgetTester tester) async {
      final http = ServerHttp()
        ..on['POST /servers'] = (_) =>
            jsonAnswer(201, serverJson('s1', health: 'pending'));
      final app = await TestApp.start(
        tester,
        session: TestSession.verified,
        http: http,
      );
      await app.tap(Strings.titleAddServer);
      return (app, http);
    }

    testWidgets('sends the trimmed values once', (tester) async {
      final (app, http) = await open(tester);
      final answer = Completer<void>();
      http.servers = [serverJson('s1', health: 'pending')];
      http.on['POST /servers'] = (_) async {
        await answer.future;
        return jsonAnswer(201, http.servers.single);
      };
      await app.enter(Strings.serverName, '  Depo ');
      await app.enter(Strings.serverDescription, ' Raftaki kutu ');
      await tester.tap(find.text(Strings.continueAction));
      await tester.pump();
      await tester.tap(find.byType(SubmitButton));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      answer.complete();
      await app.settle();

      expect(http.count('POST /servers'), 1);
      expect(
        http.requests
            .firstWhere((request) => request.call == 'POST /servers')
            .body,
        {'name': 'Depo', 'description': 'Raftaki kutu'},
      );
      expect(app.path, AppRoutes.pairServer('s1'));
    });

    testWidgets('needs a name and sends no empty description', (tester) async {
      final (app, http) = await open(tester);
      await app.enter(Strings.serverName, '   ');
      await app.enter(Strings.serverDescription, 'a' * 201);
      await app.tap(Strings.continueAction);
      expect(find.text(Strings.errorServerName), findsOneWidget);
      expect(find.text(Strings.errorServerDescription), findsOneWidget);
      expect(http.count('POST /servers'), 0);

      // Messages follow the typing now.
      await app.enter(Strings.serverName, 'a' * 61);
      expect(find.text(Strings.errorServerName), findsOneWidget);
      await app.enter(Strings.serverName, 'a' * 60);
      expect(find.text(Strings.errorServerName), findsNothing);
      await app.enter(Strings.serverDescription, '');

      http.servers = [serverJson('s1', health: 'pending')];
      await app.tap(Strings.continueAction);
      expect(
        http.requests
            .firstWhere((request) => request.call == 'POST /servers')
            .body,
        {'name': 'a' * 60},
      );
    });

    testWidgets('the back button does not return to the form', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.push(AppRoutes.addServer);
      await app.enter(Strings.serverName, 'Depo');
      await app.tap(Strings.continueAction);
      expect(app.path, endsWith('/pair'));
      final server = app.path.replaceFirst('/pair', '');

      await app.back();
      expect(app.path, server);
      expect(find.text(Strings.pairingUnfinished), findsOneWidget);
      await app.back();
      expect(app.path, AppRoutes.servers);
      expect(find.text('Depo'), findsOneWidget);
      expect(app.backend!.servers, hasLength(4));

      // Neither does the home screen, where the form was opened.
      await app.openTab(AppDestination.home);
      expect(app.path, AppRoutes.home);
      expect(find.byType(GaugeCard), findsOneWidget);
    });
  });

  /// Screen 5, step 2 of a server without an agent.
  Future<(TestApp, ServerHttp, FakeScanner)> open(
    WidgetTester tester, {
    FakeScanner? scanner,
    Size size = portrait,
  }) async {
    scanner ??= FakeScanner();
    final http = ServerHttp(servers: [serverJson('s1', health: 'pending')])
      ..on[_pairCall] = (_) =>
          jsonAnswer(200, serverJson('s1', health: 'pending'));
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
      scanner: scanner,
      size: size,
    );
    await app.go(AppRoutes.pairServer('s1'));
    return (app, http, scanner);
  }

  Object? sentCode(ServerHttp http) =>
      http.requests.lastWhere((request) => request.call == _pairCall).body;

  AppButton pairButton(WidgetTester tester) =>
      tester.widget<AppButton>(find.widgetWithText(AppButton, Strings.pair));

  group('typed code', () {
    for (final (text, shown) in [
      ('K7F2-9QXM', 'K7F2-9QXM'),
      ('k7f29qxm', 'K7F2-9QXM'),
      (' k7f2 9qxm ', 'K7F2-9QXM'),
      ('k7f2-0o1il9qxm', 'K7F2-9QXM'),
    ]) {
      testWidgets('"$text" is sent without the dash', (tester) async {
        final (app, http, _) = await open(tester);
        expect(pairButton(tester).onPressed, isNull);
        await app.enter(Strings.pairingCode, text);
        expect(find.text(shown), findsOneWidget);
        await app.tap(Strings.pair);
        expect(sentCode(http), {'code': 'K7F29QXM'});
        expect(app.path, AppRoutes.server('s1'));
        expect(find.text(Strings.paired), findsWidgets);
      });
    }

    testWidgets('needs eight characters', (tester) async {
      final (app, http, _) = await open(tester);
      await app.enter(Strings.pairingCode, 'K7F2-9QX');
      expect(pairButton(tester).onPressed, isNull);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await app.settle();
      expect(http.count(_pairCall), 0);
      await app.enter(Strings.pairingCode, 'K7F2-9QXM');
      expect(pairButton(tester).onPressed, isNotNull);
    });

    testWidgets('two taps send one request', (tester) async {
      final (app, http, _) = await open(tester);
      final answer = Completer<void>();
      http.on[_pairCall] = (_) async {
        await answer.future;
        return jsonAnswer(200, http.servers.single);
      };
      await app.enter(Strings.pairingCode, 'K7F2-9QXM');
      final button = find.widgetWithText(AppButton, Strings.pair);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.tap(button);
      await tester.pump();
      await tester.tap(button);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      answer.complete();
      await app.settle();
      expect(http.count(_pairCall), 1);
    });

    testWidgets('a refused one stays, with the message at the field', (
      tester,
    ) async {
      final (app, http, _) = await open(tester);
      http.on[_pairCall] = (_) =>
          errorAnswer(404, 'pairing_code_invalid', message: 'Kod geçersiz.');
      await app.enter(Strings.pairingCode, 'K7F2-9QXM');
      await app.tap(Strings.pair);
      expect(app.path, AppRoutes.pairServer('s1'));
      expect(
        find.descendant(
          of: find.byType(FieldError),
          matching: find.text('Kod geçersiz.'),
        ),
        findsOneWidget,
      );
      expect(find.text('K7F2-9QXM'), findsOneWidget);

      await app.enter(Strings.pairingCode, 'K7F2-9QX');
      expect(find.byType(FieldError), findsNothing);
    });

    testWidgets('of a server that is gone leads to the list', (tester) async {
      final (app, http, _) = await open(tester);
      http.servers = [];
      http.on[_pairCall] = (_) => errorAnswer(404, 'not_found');
      await app.enter(Strings.pairingCode, 'K7F2-9QXM');
      await app.tap(Strings.pair);
      expect(app.path, AppRoutes.servers);
      expect(find.text(Strings.errorNoAccess), findsOneWidget);
    });
  });

  testWidgets('the command can be copied', (tester) async {
    final copied = _platformCalls(tester, 'Clipboard.setData');
    final (app, _, _) = await open(tester);
    expect(find.text('sudo serverhelm-agent pair'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(Strings.copy));
    await app.settle();
    expect(copied, [
      {'text': 'sudo serverhelm-agent pair'},
    ]);
    expect(find.byIcon(AppIcons.check), findsOneWidget);
  });

  group('camera', () {
    testWidgets('starts only when the user opens it', (tester) async {
      final (app, _, scanner) = await open(
        tester,
        scanner: FakeScanner(allowed: true),
      );
      expect(scanner.starts, 0);
      expect(scanner.questions, 0);
      await app.sleep(const Duration(minutes: 1));
      await app.settle();
      expect(scanner.starts, 0);

      await app.tap(Strings.openCamera);
      expect(scanner.isRunning, isTrue);
      expect(find.text(Strings.openCamera), findsNothing);
      expect(find.text(Strings.qrHint), findsOneWidget);
    });

    testWidgets('stops when the screen closes', (tester) async {
      final (app, _, scanner) = await open(tester);
      await app.tap(Strings.openCamera);
      expect(scanner.isRunning, isTrue);
      await app.back();
      expect(app.path, AppRoutes.server('s1'));
      expect(scanner.isRunning, isFalse);
    });

    testWidgets('stops while the screen is covered', (tester) async {
      final (app, _, scanner) = await open(tester);
      await app.tap(Strings.openCamera);
      await app.push(AppRoutes.metrics('s1'));
      expect(scanner.isRunning, isFalse);
      await app.back();
      expect(scanner.isRunning, isTrue);
      expect(scanner.starts, 2);
      expect(scanner.questions, 1);

      await app.openTab(AppDestination.settings);
      expect(scanner.isRunning, isFalse);
    });

    testWidgets('stops in the background and starts again', (tester) async {
      final (app, _, scanner) = await open(tester);
      await app.tap(Strings.openCamera);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(scanner.isRunning, isFalse);
      await app.sleep(const Duration(minutes: 1));
      await app.settle();
      expect(scanner.isRunning, isTrue);
      expect(scanner.questions, 1);
    });

    testWidgets('keeps running when the phone is turned', (tester) async {
      final (app, _, scanner) = await open(tester);
      await app.tap(Strings.openCamera);
      setScreen(tester, landscape);
      await app.settle();
      expect(scanner.isRunning, isTrue);
      expect(scanner.starts, 1);
    });

    testWidgets('refused: says so and offers the settings', (tester) async {
      final (app, http, scanner) = await open(
        tester,
        scanner: FakeScanner(grants: false),
      );
      await app.tap(Strings.openCamera);
      expect(scanner.starts, 0);
      expect(find.text(Strings.cameraDenied), findsOneWidget);
      await app.tap(Strings.openSettings);
      expect(scanner.settingsOpened, 1);

      // Back without a change.
      await app.sleep(const Duration(seconds: 10));
      await app.settle();
      expect(find.text(Strings.cameraDenied), findsOneWidget);
      expect(scanner.questions, 1);

      // The code can be typed all the same.
      await app.enter(Strings.pairingCode, 'K7F2-9QXM');
      await app.tap(Strings.pair);
      expect(http.count(_pairCall), 1);
    });

    testWidgets('allowed later in the settings: starts at once', (
      tester,
    ) async {
      final (app, _, scanner) = await open(
        tester,
        scanner: FakeScanner(grants: false),
      );
      await app.tap(Strings.openCamera);
      scanner.allowed = true;
      await app.sleep(const Duration(seconds: 10));
      await app.settle();
      expect(scanner.isRunning, isTrue);
      expect(find.text(Strings.cameraDenied), findsNothing);
      expect(scanner.questions, 1);
    });
  });

  group('QR code', () {
    testWidgets('is sent once, with a vibration', (tester) async {
      final vibrations = _platformCalls(tester, 'HapticFeedback.vibrate');
      final (app, http, scanner) = await open(tester);
      final answer = Completer<void>();
      http.on[_pairCall] = (_) async {
        await answer.future;
        return jsonAnswer(200, http.servers.single);
      };
      await app.tap(Strings.openCamera);
      for (var i = 0; i < 5; i++) {
        scanner.see(_qr);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('K7F2-9QXM'), findsOneWidget);
      answer.complete();
      await app.settle();
      expect(http.count(_pairCall), 1);
      expect(sentCode(http), {'code': 'K7F29QXM'});
      expect(vibrations, hasLength(1));
      expect(app.path, AppRoutes.server('s1'));
      expect(scanner.isRunning, isFalse);
    });

    testWidgets('a refused one is not sent again by itself', (tester) async {
      final (app, http, scanner) = await open(tester);
      http.on[_pairCall] = (_) => errorAnswer(404, 'pairing_code_invalid');
      await app.tap(Strings.openCamera);
      for (var i = 0; i < 3; i++) {
        scanner.see(_qr);
        await app.settle();
      }
      expect(http.count(_pairCall), 1);

      await app.tap(Strings.pair);
      expect(http.count(_pairCall), 2);

      // The agent shows a new code.
      scanner.see('serverhelm://pair?code=ABCD2345');
      await app.settle();
      expect(http.count(_pairCall), 3);
      expect(sentCode(http), {'code': 'ABCD2345'});
    });

    testWidgets('waits for the end of a 429', (tester) async {
      final (app, http, scanner) = await open(tester);
      http.on[_pairCall] = (_) =>
          errorAnswer(429, 'rate_limited', headers: {'retry-after': '30'});
      await app.tap(Strings.openCamera);
      scanner.see(_qr);
      await app.settle();
      scanner.see('serverhelm://pair?code=ABCD2345');
      await app.settle();
      expect(http.count(_pairCall), 1);
      expect(find.textContaining('Eşleştir · 00:'), findsOneWidget);

      await tester.pump(const Duration(seconds: 30));
      scanner.see('serverhelm://pair?code=ABCD2345');
      await app.settle();
      expect(http.count(_pairCall), 2);
    });

    testWidgets('a foreign one gets one message in three seconds', (
      tester,
    ) async {
      final (app, http, scanner) = await open(tester);
      await app.tap(Strings.openCamera);
      final message = find.text(Strings.foreignQr);

      /// Whether a new message appears for [content].
      Future<bool> speaks(String content) async {
        ScaffoldMessenger.of(tester.element(find.byType(QrViewfinder)))
            .removeCurrentSnackBar();
        await tester.pump();
        expect(message, findsNothing);
        scanner.see(content);
        await tester.pump();
        return message.evaluate().isNotEmpty;
      }

      expect(await speaks('https://example.invalid'), isTrue);
      expect(await speaks('https://example.invalid'), isFalse);
      expect(await speaks('WIFI:S:ev;;'), isTrue);
      expect(await speaks('https://example.invalid'), isFalse);
      await tester.pump(const Duration(milliseconds: 2900));
      expect(await speaks('https://example.invalid'), isFalse);
      await tester.pump(const Duration(milliseconds: 100));
      expect(await speaks('https://example.invalid'), isTrue);

      expect(http.count(_pairCall), 0);
      expect(find.widgetWithText(TextField, 'K7F2-9QXM'), findsNothing);
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('Android channel', () {
    const channel = MethodChannel('serverhelm/camera');
    const scanner = CameraQrScanner();

    testWidgets('passes the answers on', (tester) async {
      final calls = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      expect(await scanner.isAllowed(), isTrue);
      expect(await scanner.askPermission(), isTrue);
      await scanner.openSettings();
      expect(calls, ['isAllowed', 'askPermission', 'openSettings']);
    });

    testWidgets('says so when the camera does not start, and tries again', (
      tester,
    ) async {
      // The view of the package, with an Android side that has no camera.
      final messenger = tester.binding.defaultBinaryMessenger;
      const views = SystemChannels.platform_views;
      messenger.setMockMethodCallHandler(views, (call) async => 0);
      addTearDown(() => messenger.setMockMethodCallHandler(views, null));
      var starts = 0;
      for (var id = 0; id < 10; id++) {
        final camera = MethodChannel(
          'net.touchcapture.qr.flutterqrplus/qrview_$id',
        );
        messenger.setMockMethodCallHandler(camera, (call) async {
          if (call.method != 'startScan') return null;
          starts++;
          throw PlatformException(code: 'cameraError');
        });
        addTearDown(() => messenger.setMockMethodCallHandler(camera, null));
      }

      await tester.pumpWidget(
        testComponent(
          SizedBox(
            width: AppSizes.viewfinderWidth,
            height: AppSizes.viewfinderHeight,
            child: scanner.preview(onRead: (_) {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Kamera açılamadı. Kodu elle gir veya yeniden dene.'),
        findsOneWidget,
      );
      expect(starts, 1);
      await tester.tap(find.text(Strings.retry));
      await tester.pumpAndSettle();
      expect(starts, 2);
    });

    testWidgets('without Android the camera is not allowed', (tester) async {
      // The engine answers, outside the time of the test.
      await tester.runAsync(() async {
        expect(await scanner.isAllowed(), isFalse);
        expect(await scanner.askPermission(), isFalse);
      });
    });
  });
}
