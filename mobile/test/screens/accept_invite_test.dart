import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/repositories/fake/fake_backend.dart';
import 'package:serverhelm/widgets/field_error.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/api_docs.dart';
import '../support/app.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/sharing_scenes.dart';
import '../support/test_app.dart';

const _preview = 'POST /invites/preview';
const _accept = 'POST /invites/accept';
const _code = 'AAAA-BBBB-CCCC';

void main() {
  Future<TestApp> openWith(WidgetTester tester, ServerHttp http) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
    );
    await app.go(AppRoutes.acceptInvite);
    return app;
  }

  ServerHttp http() => ServerHttp(servers: [serverJson('s1')])
    ..on[_preview] = ((_) => jsonAnswer(200, previewJson()))
    ..on[_accept] = ((_) => jsonAnswer(200, serverJson('s1')));

  testWidgets('a typed code shows the invite and joins', (tester) async {
    final app = await startAsStranger(tester, size: portrait);
    await app.go(AppRoutes.home);
    await app.push(AppRoutes.acceptInvite);
    expect(app.button(Strings.continueAction).onPressed, isNull);

    await app.enter(Strings.inviteCode, 'aaaabbbbccc');
    expect(find.text('AAAA-BBBB-CCC'), findsOneWidget);
    expect(app.button(Strings.continueAction).onPressed, isNull);
    await app.enter(Strings.inviteCode, 'aaaabbbbcccc');
    await app.tap(Strings.continueAction);

    for (final text in [
      'Ev Sunucusu',
      Strings.roleOperator,
      ownerName,
      Strings.roleOperatorText,
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.textContaining('tarihine kadar'), findsOneWidget);
    expect(find.text(Strings.continueAction), findsNothing);

    await app.tap(Strings.join);
    expect(app.path, AppRoutes.server(homeServer));
    expect(find.text('Ev Sunucusu sunucusuna katıldın'), findsOneWidget);
    expect(app.backend!.memberOf(homeServer, viewerId)!['role'], 'operator');

    // The code is gone with its page.
    await app.back();
    expect(app.path, AppRoutes.servers);
    expect(find.text('Ev Sunucusu'), findsOneWidget);
    await app.openTab(AppDestination.home);
    expect(app.path, AppRoutes.home);
  });

  testWidgets('the whole message can be pasted', (tester) async {
    final api = http();
    final app = await openWith(tester, api);
    await app.enter(
      Strings.inviteCode,
      Strings.inviteMessage('Ev Sunucusu', inviteLink(_code), _code),
    );
    expect(find.text(_code), findsOneWidget);
    await app.tap(Strings.continueAction);
    expect(api.bodies(_preview).single['code'], 'AAAABBBBCCCC');
  });

  testWidgets('another code drops the answer to the first', (tester) async {
    final app = await openWith(tester, http());
    await app.enter(Strings.inviteCode, _code);
    await app.tap(Strings.continueAction);
    expect(find.text(Strings.join), findsOneWidget);
    await app.enter(Strings.inviteCode, 'AAAA-BBBB-CCC');
    expect(find.text(Strings.join), findsNothing);
    expect(find.text(Strings.continueAction), findsOneWidget);
  });

  testWidgets('"Vazgeç" leads home and forgets the code', (tester) async {
    final app = await startAsStranger(tester, size: portrait);
    await app.openLink(inviteLink(FakeBackend.inviteCode));
    await app.tap(Strings.cancel);
    expect(app.path, AppRoutes.home);
    expect(app.backend!.memberOf(homeServer, viewerId), isNull);
    await app.go(AppRoutes.acceptInvite);
    expect(find.text(_code), findsNothing);
  });

  testWidgets('the arrow forgets a code that came before the login', (
    tester,
  ) async {
    final app = await TestApp.start(tester, link: inviteLink(_code));
    await app.logIn();
    expect(app.path, AppRoutes.acceptInvite);
    await tester.tap(find.bySemanticsLabel(Strings.back));
    await app.settle();
    expect(app.path, AppRoutes.home);
    await app.openTab(AppDestination.servers);
    expect(app.path, AppRoutes.servers);
    expect(find.text(_code), findsNothing);
  });

  group('a link', () {
    /// The button spins, so the app never settles.
    Future<void> openWhileBusy(TestApp app, String link) async {
      await app.tester.pump();
      await app.tester.binding.handlePushRoute(link);
      for (var i = 0; i < 5; i++) {
        await app.tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('asks by itself', (tester) async {
      final app = await startAsStranger(tester, size: portrait);
      await app.openLink(inviteLink(FakeBackend.inviteCode));
      expect(find.text(_code), findsOneWidget);
      expect(find.text(Strings.join), findsOneWidget);
      expect(app.links.inviteCode.value, isNull);
    });

    testWidgets('that is cut off waits for the rest', (tester) async {
      final api = http();
      final app = await openWith(tester, api);
      await app.openLink(inviteLink('AAAA-BB'));
      expect(find.text('AAAA-BB'), findsOneWidget);
      expect(api.count(_preview), 0);
    });

    testWidgets('that comes while the first is asked wins', (tester) async {
      final api = http();
      final first = Completer<ResponseBody>();
      api.on[_preview] = (request) =>
          (request.data as Map)['code'] == 'AAAABBBBCCCC'
          ? first.future
          : jsonAnswer(200, previewJson(server: 'Atölye'));
      final app = await openWith(tester, api);
      await openWhileBusy(app, inviteLink(_code));
      await openWhileBusy(app, inviteLink('DDDD-DDDD-DDDD'));
      expect(api.count(_preview), 1);

      first.complete(jsonAnswer(200, previewJson()));
      await app.settle();
      expect(api.count(_preview), 2);
      expect(find.text('DDDD-DDDD-DDDD'), findsOneWidget);
      expect(find.text('Atölye'), findsOneWidget);
      expect(find.text('Ev Sunucusu'), findsNothing);
    });

    testWidgets('that comes while joining is asked afterwards', (tester) async {
      final api = http();
      final joined = Completer<ResponseBody>();
      api.on[_accept] = (_) => joined.future;
      final app = await openWith(tester, api);
      await app.openLink(inviteLink(_code));
      await tester.tap(find.widgetWithText(AppButton, Strings.join));
      await openWhileBusy(app, inviteLink('DDDD-DDDD-DDDD'));

      joined.complete(jsonAnswer(200, serverJson('s1')));
      await app.settle();
      expect(app.path, AppRoutes.acceptInvite);
      expect(api.count(_preview), 2);
      expect(find.text('DDDD-DDDD-DDDD'), findsOneWidget);
    });
  });

  group('already a member', () {
    Future<void> expectBox(TestApp app) async {
      expect(
        find.widgetWithText(InfoBanner, Strings.alreadyMember),
        findsOneWidget,
      );
      expect(find.text(Strings.join), findsNothing);
      expect(find.byType(FieldError), findsNothing);
      await app.tap(Strings.goToServers);
      expect(app.path, AppRoutes.servers);
    }

    testWidgets('is said by the preview', (tester) async {
      final app = await TestApp.start(tester, session: TestSession.verified);
      await app.openLink(inviteLink(FakeBackend.inviteCode));
      await expectBox(app);
    });

    testWidgets('is said when joining', (tester) async {
      final app = await openWith(
        tester,
        http()..on[_accept] = (_) => errorAnswer(409, 'already_member'),
      );
      await app.openLink(inviteLink(_code));
      await app.tap(Strings.join);
      await expectBox(app);
    });
  });

  group('the sample codes of the fake API', () {
    for (final (code, error) in [
      ('ZZZZ-ZZZZ-ZZZZ', 'invite_not_found'),
      (FakeBackend.expiredInviteCode, 'invite_expired'),
      (FakeBackend.revokedInviteCode, 'invite_revoked'),
      (FakeBackend.usedInviteCode, 'invite_exhausted'),
    ]) {
      testWidgets('$code shows $error', (tester) async {
        final app = await TestApp.start(tester, session: TestSession.verified);
        await app.openLink(inviteLink(code));
        expect(
          find.widgetWithText(FieldError, documentedErrorMessages()[error]!),
          findsOneWidget,
        );
      });
    }
  });

  final messages = documentedErrorMessages();
  final statuses = documentedErrorCodes();
  const belowField = [
    'invite_not_found',
    'invite_expired',
    'invite_revoked',
    'invite_exhausted',
  ];

  for (final call in [_preview, _accept]) {
    group('errors of $call', () {
      Future<(TestApp, ServerHttp)> send(
        WidgetTester tester,
        Answer answer,
      ) async {
        final api = http()..on[call] = answer;
        final app = await openWith(tester, api);
        await app.openLink(inviteLink(_code));
        if (call == _accept) await app.tap(Strings.join);
        return (app, api);
      }

      for (final code in [
        ...belowField,
        'bad_request',
        'validation_failed',
        'internal',
      ]) {
        testWidgets('$code has its message', (tester) async {
          final (app, _) = await send(
            tester,
            (_) => errorAnswer(statuses[code]!, code, message: messages[code]!),
          );
          final isBelow = belowField.contains(code);
          expect(find.text(messages[code]!), findsOneWidget);
          expect(
            find.widgetWithText(FieldError, messages[code]!),
            isBelow ? findsOneWidget : findsNothing,
          );
          expect(find.text(_code), findsOneWidget);
          // An invite that ended cannot be joined any more.
          expect(
            find.text(Strings.join),
            call == _accept && !isBelow ? findsOneWidget : findsNothing,
          );

          // The message goes with its code.
          await app.enter(Strings.inviteCode, 'AAAA');
          expect(find.byType(FieldError), findsNothing);
        });
      }

      testWidgets('rate_limited closes the button', (tester) async {
        final (_, api) = await send(
          tester,
          (_) => errorAnswer(
            429,
            'rate_limited',
            message: messages['rate_limited']!,
            headers: {'retry-after': '60'},
          ),
        );
        final button = call == _preview ? Strings.continueAction : Strings.join;
        expect(find.textContaining('$button · 0'), findsOneWidget);
        expect(find.text(messages['rate_limited']!), findsOneWidget);
        expect(api.count(call), 1);
      });

      testWidgets('no connection has a message', (tester) async {
        final (_, _) = await send(tester, noConnection);
        expect(find.text(Strings.errorNetwork), findsOneWidget);
      });
    });
  }

  testWidgets('an error of joining goes when the code is asked again', (
    tester,
  ) async {
    final api = http()..on[_accept] = (_) => errorAnswer(410, 'invite_expired');
    final app = await openWith(tester, api);
    await app.openLink(inviteLink(_code));
    await app.tap(Strings.join);
    expect(find.byType(FieldError), findsOneWidget);
    await app.tap(Strings.continueAction);
    expect(find.byType(FieldError), findsNothing);
    expect(find.text(Strings.join), findsOneWidget);
  });
}
