import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/field_error.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/api_docs.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/server_http.dart';
import '../support/sharing_scenes.dart';
import '../support/test_app.dart';

const _post = 'POST /servers/s1/invites';

void main() {
  Future<TestApp> open(
    WidgetTester tester, {
    String userId = ownerId,
    String server = homeServer,
  }) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      userId: userId,
    );
    await app.go(AppRoutes.createInvite(server));
    return app;
  }

  Future<TestApp> openWith(WidgetTester tester, ServerHttp http) async {
    final app = await TestApp.start(
      tester,
      session: TestSession.verified,
      http: http,
    );
    await app.go(AppRoutes.createInvite('s1'));
    return app;
  }

  group('roles', () {
    testWidgets('the owner may invite an admin', (tester) async {
      final app = await open(tester);
      expect(app.chips, ['İzleyici', 'Operatör', 'Yönetici']);
      expect(app.selectedChip, Strings.roleViewer);
      expect(find.text('Sahip rolü davetle verilemez.'), findsOneWidget);
    });

    testWidgets('an admin may not', (tester) async {
      final app = await open(tester, userId: adminId);
      expect(app.chips, ['İzleyici', 'Operatör']);
      expect(
        find.text(
          'Sahip rolü davetle verilemez. '
          'Yönetici rolünü yalnızca sahip verebilir.',
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('the form sends what is chosen and stays open', (tester) async {
    final http = ServerHttp(servers: [serverJson('s1')]);
    http.on[_post] = (request) => jsonAnswer(201, {
      ...inviteJson('i1', role: 'operator', values: {'max_uses': 3}),
      'code': 'TEST-TEST-TEST',
      'url': 'https://serverhelm.invalid/davet/TEST-TEST-TEST',
    });
    final app = await openWith(tester, http);
    await app.createInvite();
    await app.tapChip(Strings.roleOperator);
    await app.tap(Strings.days(30));
    await app.enter(Strings.maxUses, '3');
    await app.createInvite();
    expect(http.bodies(_post), [
      {'role': 'viewer', 'expires_in_days': 7, 'max_uses': 1},
      {'role': 'operator', 'expires_in_days': 30, 'max_uses': 3},
    ]);
    const summary = '30 gün geçerli · en fazla 3 kullanım · rol: Operatör';
    expect(find.text(summary), findsOneWidget);

    // The card tells what was sent, not what is chosen now.
    await app.tapChip(Strings.roleViewer);
    await app.tap(Strings.days(1));
    expect(find.text(summary), findsOneWidget);
  });

  testWidgets('the number of uses is checked', (tester) async {
    final http = ServerHttp(servers: [serverJson('s1')]);
    final app = await openWith(tester, http);
    for (final text in ['', '0', '51']) {
      await app.enter(Strings.maxUses, text);
      await app.createInvite();
      expect(
        find.widgetWithText(FieldError, Strings.errorMaxUses),
        findsOneWidget,
        reason: text,
      );
    }
    expect(http.count(_post), 0);
    await app.enter(Strings.maxUses, '50');
    expect(find.byType(FieldError), findsNothing);
  });

  group('the link', () {
    testWidgets('can be copied and shared', (tester) async {
      final copied = watchClipboard(tester);
      final shared = installShareSheet(tester);
      final app = await open(tester);
      await app.tapChip(Strings.roleOperator);
      await app.createInvite();

      final code = app.backend!.invites.first.code;
      final url = 'https://serverhelm.invalid/davet/$code';
      expect(find.text(url), findsOneWidget);
      expect(find.text('Kod: $code'), findsOneWidget);
      expect(find.text(Strings.inviteOnce), findsOneWidget);
      expect(find.text(Strings.inviteOperatorNote), findsOneWidget);

      await app.tap(Strings.copy);
      expect(copied, [url]);
      expect(app.button(Strings.copy).icon, isNotNull);

      await app.tap(Strings.share);
      expect(shared, [
        "Ev Sunucusu sunucusuna davet edildin. ServerHelm'de aç: $url\n"
            'Açılmazsa uygulamada bu kodu gir: $code',
      ]);
    });

    testWidgets('a share sheet that does not open has a message', (
      tester,
    ) async {
      installShareSheet(tester, opens: false);
      final app = await open(tester);
      await app.createInvite();
      expect(find.text(Strings.inviteOperatorNote), findsNothing);
      await app.tap(Strings.share);
      expect(find.text(Strings.errorInternal), findsOneWidget);
    });

    testWidgets('is shown once', (tester) async {
      final app = await open(tester);
      await app.createInvite();
      final code = app.backend!.invites.first.code;
      expect(find.textContaining(code), findsNWidgets(2));
      expect(app.router.state.uri.toString(), isNot(contains(code)));
      expect(app.store.values.values.join(), isNot(contains(code)));

      await app.back();
      await app.go(AppRoutes.createInvite(homeServer));
      expect(find.textContaining(code), findsNothing);
      expect(find.text('İzleyici · 0/1 kullanım'), findsWidgets);
    });
  });

  group('active invites', () {
    testWidgets('are listed and can be revoked', (tester) async {
      final app = await open(tester);
      expect(find.text('Operatör · 1/3 kullanım'), findsOneWidget);
      expect(find.textContaining('$adminName · '), findsOneWidget);

      await app.tapTrash();
      expect(find.text(Strings.revokeInviteTitle), findsOneWidget);
      expect(find.text(Strings.revokeInviteText), findsOneWidget);
      await app.tap(Strings.cancel);
      expect(find.text('Operatör · 1/3 kullanım'), findsOneWidget);

      await app.tapTrash();
      await app.tap(Strings.revoke);
      expect(find.text('Operatör · 1/3 kullanım'), findsNothing);
      expect(find.text(Strings.inviteRevoked), findsOneWidget);
      expect(app.backend!.invites.first.revoked, isTrue);
    });

    testWidgets('have no section when there are none', (tester) async {
      await open(tester, server: nasServer);
      expect(find.text(Strings.activeInvites), findsNothing);
    });

    testWidgets('a revoked invite takes its link along', (tester) async {
      final app = await open(tester);
      await app.createInvite();
      expect(find.text(Strings.inviteOnce), findsOneWidget);
      // Another one leaves it.
      await app.tapTrash(1);
      await app.tap(Strings.revoke);
      expect(find.text(Strings.inviteOnce), findsOneWidget);

      await app.tapTrash();
      await app.tap(Strings.revoke);
      expect(find.text(Strings.inviteOnce), findsNothing);
    });

    testWidgets('one that is gone already is taken off the list', (
      tester,
    ) async {
      final http = ServerHttp(
        servers: [serverJson('s1')],
        invites: [inviteJson('i1')],
      );
      http.on['DELETE /servers/s1/invites/i1'] = (_) {
        http.invites = [];
        return errorAnswer(404, 'not_found', message: 'Kayıt bulunamadı.');
      };
      final app = await openWith(tester, http);
      await app.tapTrash();
      await app.tap(Strings.revoke);
      expect(find.text('Kayıt bulunamadı.'), findsOneWidget);
      expect(find.text(Strings.activeInvites), findsNothing);
      expect(app.path, AppRoutes.createInvite('s1'));
    });
  });

  group('errors', () {
    final messages = documentedErrorMessages();
    final statuses = documentedErrorCodes();

    for (final code in {
      ...documentedErrorsOf('POST /servers/{id}/invites'),
      'forbidden',
      'validation_failed',
      'internal',
    }) {
      testWidgets('$code has its message', (tester) async {
        final http = ServerHttp(servers: [serverJson('s1')])
          ..on[_post] = (_) =>
              errorAnswer(statuses[code]!, code, message: messages[code]!);
        final app = await openWith(tester, http);
        await app.createInvite();
        expect(find.text(messages[code]!), findsOneWidget);
        expect(find.text(Strings.inviteOnce), findsNothing);
      });
    }

    testWidgets('a field error is shown at its field', (tester) async {
      final http = ServerHttp(servers: [serverJson('s1')])
        ..on[_post] = (_) => errorAnswer(
          422,
          'validation_failed',
          fields: {'max_uses': 'Geçersiz değer.'},
        );
      final app = await openWith(tester, http);
      await app.createInvite();
      expect(
        find.widgetWithText(FieldError, 'Geçersiz değer.'),
        findsOneWidget,
      );
    });

    testWidgets('an operator is told that it is not allowed', (tester) async {
      await open(tester, userId: operatorId);
      expect(find.text(Strings.invitesFailed), findsOneWidget);
      expect(find.byType(AppFilterChip), findsNothing);
    });
  });
}
