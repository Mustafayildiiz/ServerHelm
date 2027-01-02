import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/core/theme/theme.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/providers/terminal_provider.dart';
import 'package:serverhelm/screens/terminal/terminal_keys.dart';
import 'package:serverhelm/services/session.dart';
import 'package:xterm2/xterm.dart' show TerminalView;

import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/terminal_scenes.dart';
import '../support/test_app.dart';

void main() {
  Future<TestApp> start(WidgetTester tester, {String user = ownerId}) =>
      TestApp.start(tester, session: TestSession.verified, userId: user);

  /// Records what is asked of Android.
  List<MethodCall> calls(WidgetTester tester, MethodChannel channel) {
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'Clipboard.getData' ? {'text': 'ls\npwd'} : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    return calls;
  }

  group('who sees it', () {
    testWidgets('the owner, with its state', (tester) async {
      final app = await start(tester);
      for (final (server, value) in [
        (homeServer, Strings.fullAccess),
        (workshopServer, Strings.terminalOff),
        (nasServer, Strings.notConnected),
      ]) {
        await app.go(AppRoutes.server(server));
        await tester.scrollUntilVisible(
          find.text(Strings.titleTerminal),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text(value), findsOneWidget);
      }
    });

    testWidgets('nobody without the permission', (tester) async {
      final app = await start(tester, user: adminId);
      await app.go(AppRoutes.server(homeServer));
      expect(
        find.text(Strings.titleConsole, skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.text(Strings.titleTerminal, skipOffstage: false),
        findsNothing,
      );

      await app.openTerminal();
      expect(find.text(Strings.errorForbidden), findsOneWidget);
      expect(find.text(Strings.connect), findsNothing);
    });
  });

  group('password', () {
    testWidgets('a wrong one signs nobody out', (tester) async {
      final app = await start(tester);
      await app.openTerminal();
      await app.enterPassword('short');

      expect(find.text('Parola hatalı.'), findsOneWidget);
      expect(app.session.state.value, isA<SignedIn>());
      expect(app.backend!.terminals, isEmpty);
    });

    testWidgets('leaving the sheet leaves the screen', (tester) async {
      final app = await start(tester);
      await app.openTerminal();
      await app.back();

      expect(app.path, AppRoutes.server(homeServer));
      expect(find.text(Strings.openTerminal), findsNothing);
    });

    testWidgets('neither it nor the output is stored', (tester) async {
      final app = await start(tester);
      final before = {...app.store.values};
      await app.connectTerminal();
      await app.typeText('gizli-metin');

      expect(app.output, contains('gizli-metin'));
      expect(app.store.values, before);
      for (final value in app.store.values.values) {
        expect(value, isNot(contains(testPassword)));
        expect(value, isNot(contains('gizli-metin')));
      }

      await app.back();
      await app.tap(Strings.closeSheet);
      expect(app.connection.isClosed, isTrue);
      // Begins anew: the last one is gone.
      expect(app.container.read(terminalProvider(homeServer)).terminal, isNull);
    });
  });

  group('typing', () {
    testWidgets('letters, also Turkish ones, and deleting', (tester) async {
      final app = await start(tester);
      await app.connectTerminal();
      await app.typeText('ğüşıöç');
      expect(app.connection.sent, 'ğüşıöç');
      expect(app.output, endsWith('ğüşıöç'));

      // One of the two spaces is gone.
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: ' ',
          selection: TextSelection.collapsed(offset: 1),
        ),
      );
      await app.settle();
      expect(app.connection.sent, endsWith('\x7f'));
      expect(app.output, endsWith('ğüşıö'));

      await tester.testTextInput.receiveAction(TextInputAction.newline);
      await app.settle();
      expect(app.connection.sent, endsWith('\r'));
    });

    testWidgets('a letter in two pieces', (tester) async {
      final app = await start(tester);
      await app.connectTerminal();
      app.connection
        ..writeBytes([0xc4])
        ..writeBytes([0x9f, 0xff]);
      await app.settle();

      expect(app.output, endsWith('ğ\u{fffd}'));
    });

    testWidgets('keys', (tester) async {
      final app = await start(tester);
      await app.connectTerminal();
      for (final label in [
        'Escape',
        'Tab',
        'Control C',
        Strings.keySlash,
        Strings.keyDash,
        Strings.keyPipe,
        Strings.keyTilde,
        Strings.keyUp,
        Strings.keyDown,
        Strings.keyRight,
        Strings.keyLeft,
      ]) {
        await app.key(label);
      }
      expect(app.connection.sent, '\x1b\t\x03/-|~\x1b[A\x1b[B\x1b[C\x1b[D');
      // They do not close the keyboard.
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets('Ctrl goes with the next key only', (tester) async {
      final app = await start(tester);
      await app.connectTerminal();
      bool ctrl() =>
          tester.widget<TerminalKeys>(find.byType(TerminalKeys)).ctrl;

      await app.key('Control');
      expect(ctrl(), isTrue);
      await app.typeText('d');
      expect(ctrl(), isFalse);
      await app.typeText('d');
      await app.key('Control');
      await app.key(Strings.keyLeft);
      await app.key('Control');
      await app.key('Control');
      expect(ctrl(), isFalse);

      expect(app.connection.sent, '\x04d\x1b[1;5D');
    });

    test('control characters', () {
      expect(TerminalSession.withCtrl('c'), '\x03');
      expect(TerminalSession.withCtrl('C'), '\x03');
      expect(TerminalSession.withCtrl('['), '\x1b');
      expect(TerminalSession.withCtrl(' '), '\x00');
      // Not the same as Enter.
      expect(TerminalSession.withCtrl('-'), '\x1f');
      for (final none in ['1', 'ğ', 'ab', '\x1b[0n', '\x1b', '']) {
        expect(TerminalSession.withCtrl(none), isNull, reason: none);
      }
    });

    testWidgets('paste', (tester) async {
      final app = await start(tester);
      await app.connectTerminal();
      calls(tester, SystemChannels.platform);
      await tester.tap(find.bySemanticsLabel(Strings.paste));
      await app.settle();
      expect(app.connection.sent, 'ls\rpwd');
    });

    testWidgets('copy what is selected, but nothing that the server wants', (
      tester,
    ) async {
      final app = await start(tester);
      await app.connectTerminal();
      final platform = calls(tester, SystemChannels.platform);
      Iterable<Object?> copied() => platform
          .where((call) => call.method == 'Clipboard.setData')
          .map((call) => (call.arguments as Map)['text']);

      app.connection.write('\x1b]52;c;a290dQ==\x07');
      await app.settle();
      expect(copied(), isEmpty);
      expect(find.text(Strings.copy), findsNothing);

      final view = tester.getTopLeft(find.byType(TerminalView));
      await tester.longPressAt(view + const Offset(30, 16));
      await app.settle();
      await app.tap(Strings.copy);
      expect(copied(), ['Örnek']);
      expect(find.text(Strings.copy), findsNothing);
    });
  });

  testWidgets('two fingers change the size of the text', (tester) async {
    final app = await start(tester);
    await app.connectTerminal();
    final before = app.connection.size!;
    expect(before.columns, greaterThan(40));

    final center = tester.getCenter(find.byType(TerminalView));
    final one = await tester.startGesture(center - const Offset(40, 0));
    final two = await tester.startGesture(
      center + const Offset(40, 0),
      pointer: 9,
    );
    await one.moveBy(const Offset(-40, 0));
    await two.moveBy(const Offset(40, 0));
    await one.up();
    await two.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await app.settle();

    expect(
      tester.widget<TerminalView>(find.byType(TerminalView)).textStyle.fontSize,
      24,
    );
    expect(app.connection.size!.columns, closeTo(before.columns / 2, 1));
  });

  group('end', () {
    for (final (reason, text) in [
      (TerminalEndReason.exit, 'Oturum kapandı.'),
      (TerminalEndReason.closedByUser, 'Oturum kapandı.'),
      (TerminalEndReason.unknown, 'Oturum kapandı.'),
      (TerminalEndReason.idle, '10 dakika işlem yapılmadığı için kapandı.'),
      (TerminalEndReason.maxDuration, '4 saatlik süre doldu.'),
      (TerminalEndReason.accessRevoked, 'Terminal yetkin kaldırıldı.'),
      (TerminalEndReason.serverOffline, 'Sunucuya ulaşılamadı.'),
      (TerminalEndReason.notConnected, 'Sunucuya ulaşılamadı.'),
      (TerminalEndReason.connectionLost, 'Bağlantı koptu.'),
      (TerminalEndReason.replaced, 'Terminal başka bir yerde açıldı.'),
      (TerminalEndReason.serverError, 'Terminal açılamadı.'),
    ]) {
      testWidgets('$reason', (tester) async {
        final app = await start(tester);
        await app.connectTerminal();
        await app.endTerminal(reason);
        expect(find.text(text), findsOneWidget);
        expect(app.output, contains('Örnek terminal'));
        expect(find.byType(TerminalKeys), findsNothing);
      });
    }

    testWidgets('connecting again asks again and begins empty', (tester) async {
      final app = await start(tester);
      await app.connectTerminal();
      await app.typeText('eski');
      await app.endTerminal(TerminalEndReason.idle);

      await app.tap(Strings.connectAgain);
      expect(
        tester.widget<TextField>(app.field(Strings.password)).controller!.text,
        isEmpty,
      );
      await app.back();
      expect(app.output, contains('eski'));

      await app.tap(Strings.connectAgain);
      await app.enterPassword();
      expect(app.output, isNot(contains('eski')));
      expect(app.backend!.terminals, hasLength(2));
    });

    testWidgets('going back asks first', (tester) async {
      final app = await start(tester);
      await app.connectTerminal();
      await app.back();
      expect(find.text(Strings.closeTerminalText), findsOneWidget);
      await app.tap(Strings.cancel);
      expect(app.connection.isClosed, isFalse);

      await app.back();
      await app.tap(Strings.closeSheet);
      expect(app.connection.isClosed, isTrue);
      expect(app.path, AppRoutes.server(homeServer));
    });

    testWidgets('two minutes in the background', (tester) async {
      final app = await start(tester);
      await app.connectTerminal();
      await app.sleep(const Duration(seconds: 119));
      await app.settle();
      expect(app.connection.isClosed, isFalse);

      await app.sleep(const Duration(minutes: 2));
      await app.settle();
      expect(app.connection.isClosed, isTrue);
      expect(find.text(Strings.terminalEnded), findsOneWidget);
    });

    testWidgets('also while the phone is awake', (tester) async {
      final background = calls(
        tester,
        const MethodChannel('serverhelm/background_connection'),
      );
      final app = await start(tester);
      await app.connectTerminal();
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      expect(background.map((call) => call.arguments), [true]);
      await tester.pump(const Duration(seconds: 121));
      expect(background.map((call) => call.arguments), [true, false]);
      expect(app.connection.isClosed, isTrue);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await app.settle();
    });
  });

  testWidgets('a terminal that is enabled meanwhile asks for the password', (
    tester,
  ) async {
    final app = await start(tester);
    await app.openTerminal(workshopServer);
    expect(find.text(Strings.enableTerminalCommand), findsOneWidget);

    app.backend!.servers.firstWhere(
      (server) => server['id'] == workshopServer,
    )['terminal'] = 'ready';
    await tester.pump(const Duration(seconds: 10));
    await app.settle();
    expect(find.text(Strings.connect), findsOneWidget);
  });

  testWidgets('no screenshots while it is open', (tester) async {
    final secure = calls(
      tester,
      const MethodChannel('serverhelm/secure_screen'),
    );
    final app = await start(tester);
    await app.openTerminal();
    expect(secure.map((call) => call.arguments), [true]);
    await app.back();
    expect(secure.map((call) => call.arguments), [true, false]);
  });

  test('every colour is readable', () {
    for (final (brightness, colors) in [
      (Brightness.dark, AppColors.dark),
      (Brightness.light, AppColors.light),
    ]) {
      final ansi = AnsiColors.of(brightness);
      for (final color in [
        ansi.red,
        ansi.green,
        ansi.yellow,
        ansi.blue,
        ansi.magenta,
        ansi.cyan,
        colors.textTertiary,
      ]) {
        final a = color.computeLuminance() + 0.05;
        final b = colors.canvas.computeLuminance() + 0.05;
        expect(a > b ? a / b : b / a, greaterThan(4.5), reason: '$color');
      }
    }
  });
}
