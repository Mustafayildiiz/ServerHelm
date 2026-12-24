import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/widgets/field_error.dart';
import 'package:serverhelm/widgets/widgets.dart';

import '../support/api_docs.dart';
import '../support/auth_steps.dart';
import '../support/fake_api.dart';
import '../support/fake_http.dart';
import '../support/test_app.dart';

/// A form of the identity screens and the endpoint it calls.
class _Form {
  const _Form(
    this.endpoint, {
    this.session = TestSession.signedOut,
    this.link = '/',
    this.open,
    required this.send,
    required this.button,
    this.field,
    this.below = const {},
    this.instead = const {},
    this.inline = false,
  });

  final String endpoint;
  final TestSession session;
  final String link;

  /// Leads from the first screen to the form.
  final Future<void> Function(TestApp app)? open;

  /// Fills the form in with valid values and sends it.
  final Future<void> Function(TestApp app) send;

  /// Label of the button that a 429 closes.
  final String button;

  /// A field with this name in docs/11.
  final String? field;

  /// Codes that are shown below a field and not in a snackbar.
  final Set<String> below;

  /// Codes with another text than in docs/18.
  final Map<String, String> instead;

  /// Every message is below the field, because a sheet would cover a snackbar.
  final bool inline;
}

final _forms = [
  _Form(
    'POST /auth/login',
    send: (app) => app.logIn(),
    button: Strings.login,
    field: 'email',
    below: {'invalid_credentials'},
  ),
  _Form(
    'POST /auth/register',
    open: (app) => app.tap(Strings.toRegister),
    send: (app) => app.register(),
    button: Strings.register,
    field: 'display_name',
    below: {'email_taken'},
  ),
  _Form(
    'POST /auth/forgot-password',
    open: (app) => app.tap(Strings.forgotPassword),
    send: (app) async {
      await app.enter(Strings.email, ownerEmail);
      await app.tap(Strings.sendLink);
    },
    button: Strings.sendLink,
    field: 'email',
  ),
  _Form(
    'POST /auth/reset-password',
    link: resetLink,
    send: (app) => app.resetPassword(),
    button: Strings.updatePassword,
    field: 'password',
    instead: {'reset_link_invalid': Strings.resetLinkInvalidText},
  ),
  _Form(
    'POST /auth/verify-email',
    session: TestSession.unverified,
    send: (app) async {
      await app.enterCode('48190');
      await app.enterCode('481903');
    },
    button: Strings.verify,
    field: 'code',
    below: {'code_incorrect', 'code_expired'},
    instead: {'code_expired': Strings.codeExpired},
  ),
  _Form(
    'POST /auth/resend-verification',
    session: TestSession.unverified,
    send: (app) => app.tap(Strings.resendCode),
    button: Strings.resendCode,
  ),
  _Form(
    'PATCH /me/email',
    session: TestSession.unverified,
    open: (app) => app.tap(Strings.changeEmail),
    send: (app) async {
      await app.enter(Strings.email, 'yeni@serverhelm.test');
      await app.tap(Strings.save);
    },
    button: Strings.save,
    field: 'email',
    inline: true,
  ),
];

void main() {
  final messages = documentedErrorMessages();
  final statuses = documentedErrorCodes();

  /// Opens the form and sends it. Only its endpoint gives [answer].
  Future<TestApp> send(WidgetTester tester, _Form form, Answer answer) async {
    final app = await TestApp.start(
      tester,
      session: form.session,
      link: form.link,
      http: FakeHttp(
        (request) => '${request.method} ${request.path}' == form.endpoint
            ? answer(request)
            : jsonAnswer(200, userJson(verified: false)),
      ),
    );
    await form.open?.call(app);
    await form.send(app);
    return app;
  }

  void expectMessage(_Form form, String text, {required bool below}) {
    expect(find.text(text), findsOneWidget);
    expect(
      find.ancestor(of: find.text(text), matching: find.byType(FieldError)),
      below ? findsOneWidget : findsNothing,
    );
  }

  for (final form in _forms) {
    group(form.endpoint, () {
      final signedIn = form.session != TestSession.signedOut;
      final codes = {
        ...documentedErrorsOf(form.endpoint),
        // Any endpoint can answer these.
        'bad_request',
        'validation_failed',
        'internal',
        if (form.endpoint == 'POST /auth/login') 'account_disabled',
        if (signedIn) 'email_not_verified',
      };

      for (final code in codes) {
        testWidgets('$code has its message', (tester) async {
          // Its own screen, without any message.
          final ownScreen = code == 'reset_link_invalid';
          await send(
            tester,
            form,
            (_) => errorAnswer(statuses[code]!, code, message: messages[code]!),
          );
          final text = form.instead[code] ?? messages[code]!;
          if (ownScreen) {
            expect(find.text(text), findsOneWidget);
            expect(find.text(messages[code]!), findsNothing);
          } else {
            expectMessage(
              form,
              text,
              below: form.inline || form.below.contains(code),
            );
          }
        });
      }

      testWidgets('rate_limited closes the button for Retry-After', (
        tester,
      ) async {
        await send(
          tester,
          form,
          (_) => errorAnswer(
            429,
            'rate_limited',
            message: messages['rate_limited']!,
            headers: {'retry-after': '125'},
          ),
        );
        expectMessage(form, messages['rate_limited']!, below: form.inline);
        final closed = find.textContaining('${form.button} · 02:0');
        expect(closed, findsOneWidget);

        await tester.pump(const Duration(seconds: 125));
        expect(closed, findsNothing);
        expect(find.text(form.button), findsWidgets);
      });

      testWidgets('no connection and a broken answer have a message', (
        tester,
      ) async {
        var answer = noConnection as Answer;
        final app = await send(tester, form, (request) => answer(request));
        expectMessage(form, Strings.errorNetwork, below: form.inline);

        // The form is open again.
        answer = (_) => htmlAnswer(502);
        await form.send(app);
        expectMessage(form, Strings.errorInternal, below: form.inline);
      });

      if (form.field case final field?) {
        testWidgets('fields are shown at their field', (tester) async {
          await send(
            tester,
            form,
            (_) => errorAnswer(
              422,
              'validation_failed',
              message: messages['validation_failed']!,
              fields: {field: 'Geçersiz değer.'},
            ),
          );
          expectMessage(form, 'Geçersiz değer.', below: true);
          expect(find.text(messages['validation_failed']!), findsNothing);
        });
      }

      if (signedIn) {
        for (final (code, text) in [
          ('unauthorized', Strings.sessionExpired),
          ('refresh_invalid', Strings.sessionExpired),
          ('account_disabled', Strings.accountDisabled),
        ]) {
          testWidgets('$code leads to the login and says why', (tester) async {
            final app = await send(
              tester,
              form,
              (_) => errorAnswer(401, code, message: messages[code]!),
            );
            expect(app.path, AppRoutes.login);
            expect(find.text(text), findsOneWidget);
            expect(find.byType(GlassSnackbar), findsOneWidget);
          });
        }
      }
    });
  }

  testWidgets('screen 19 shows the errors of a repeated request', (
    tester,
  ) async {
    var answer = (RequestOptions _) => jsonAnswer(202, null);
    final app = await TestApp.start(
      tester,
      http: FakeHttp((request) => answer(request)),
    );
    await app.enter(Strings.email, ownerEmail);
    await app.tap(Strings.forgotPassword);
    await app.tap(Strings.sendLink);
    await tester.pump(const Duration(seconds: 60));

    answer = noConnection;
    await app.tap(Strings.sendAgain);
    expect(find.text(Strings.errorNetwork), findsOneWidget);

    answer = (_) => errorAnswer(
      429,
      'rate_limited',
      message: messages['rate_limited']!,
      headers: {'retry-after': '125'},
    );
    await app.tap(Strings.sendAgain);
    expect(find.text(messages['rate_limited']!), findsOneWidget);
    expect(find.textContaining('${Strings.sendAgain} · 02:0'), findsOneWidget);
  });

  testWidgets('messages of the login do not tell which value is wrong', (
    tester,
  ) async {
    final app = await TestApp.start(tester);
    await app.logIn(email: 'yok@serverhelm.test');
    expect(find.text(messages['invalid_credentials']!), findsOneWidget);

    // It is about both fields, so a change of either one removes it.
    await app.enter(Strings.email, ownerEmail);
    expect(find.text(messages['invalid_credentials']!), findsNothing);
  });
}
