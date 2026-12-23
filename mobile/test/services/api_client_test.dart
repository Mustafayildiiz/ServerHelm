import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/strings.dart';
import 'package:serverhelm/models/json.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/services/api_client.dart';
import 'package:serverhelm/services/api_exception.dart';
import 'package:serverhelm/services/secure_store.dart';
import 'package:serverhelm/services/session.dart';

import '../support/fake_http.dart';

AuthResponse _auth(String name, {String userId = 'user-1'}) =>
    AuthResponse.fromJson(Json(authJson(name, userId: userId)));

String _bearer(String name) => 'Bearer test-access-$name';

/// Holds writes back until [release] completes.
class _SlowStore extends MemorySecureStore {
  Completer<void>? release;

  @override
  Future<void> write(String key, String value) async {
    await release?.future;
    await super.write(key, value);
  }
}

class _BrokenStore implements SecureStore {
  @override
  Future<String?> read(String key) => throw Exception('test');

  @override
  Future<void> write(String key, String value) => throw Exception('test');

  @override
  Future<void> delete(String key) => throw Exception('test');
}

void main() {
  late _SlowStore store;
  late SessionManager session;
  late FakeHttp http;
  late ApiClient client;

  setUp(() {
    store = _SlowStore();
    session = SessionManager(store);
    http = FakeHttp((_) => jsonAnswer(200, userJson()));
    client = ApiClient(
      baseUrl: Uri.parse('https://api.serverhelm.test'),
      session: session,
      adapter: http,
    );
  });

  Future<User> getMe() => client.request('GET', '/me', User.fromJson);

  String? storedRefreshToken() {
    final text = store.values['session'];
    if (text == null) return null;
    return (jsonDecode(text) as Map<String, Object?>)['refresh_token']
        as String?;
  }

  /// A backend that only accepts the access token [valid] and renews with the refresh
  /// token [refreshable], once.
  Answer backend({required String valid, String? refreshable = '1'}) {
    var token = refreshable;
    return (request) async {
      await Future<void>.delayed(Duration.zero);
      if (request.path == '/auth/refresh') {
        final sent = (request.data as Map)['refresh_token'];
        if (token == null || sent != 'test-refresh-$token') {
          return errorAnswer(401, 'refresh_invalid');
        }
        token = null;
        return jsonAnswer(200, authJson(valid));
      }
      return request.headers['authorization'] == _bearer(valid)
          ? jsonAnswer(200, userJson())
          : errorAnswer(401, 'token_expired');
    };
  }

  Matcher throwsCode(ApiErrorCode code) =>
      throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

  Matcher signedOut(SessionEndReason? reason) =>
      isA<SignedOut>().having((state) => state.reason, 'reason', reason);

  group('requests', () {
    test('carry the access token under the API prefix', () async {
      await session.open(_auth('1'));
      await getMe();

      final request = http.requests.single;
      expect(request.uri, Uri.parse('https://api.serverhelm.test/api/v1/me'));
      expect(request.token, _bearer('1'));
    });

    test('of public endpoints carry none', () async {
      await session.open(_auth('1'));
      await client.send('POST', '/auth/forgot-password', public: true);

      expect(http.requests.single.token, isNull);
    });

    test('without a session are not sent', () async {
      await expectLater(getMe(), throwsCode(ApiErrorCode.unauthorized));

      expect(http.requests, isEmpty);
    });

    test('leave empty filters out and send times in UTC', () async {
      await session.open(_auth('1'));
      await client.request(
        'GET',
        '/alerts',
        (_) {},
        query: {
          'status': 'open,acknowledged',
          'server_id': null,
          'from': DateTime.utc(2026, 1, 31),
        },
      );

      expect(http.requests.single.uri.queryParameters, {
        'status': 'open,acknowledged',
        'from': '2026-01-31T00:00:00.000Z',
      });
    });
  });

  group('expired access token', () {
    test('three requests at once cause exactly one renewal', () async {
      await session.open(_auth('1'));
      http.answer = backend(valid: '2');

      final users = await Future.wait([getMe(), getMe(), getMe()]);

      expect(users, hasLength(3));
      expect(http.calls.where((call) => call == 'POST /auth/refresh'), [
        'POST /auth/refresh',
      ]);
      expect(http.calls.where((call) => call == 'GET /me'), hasLength(6));
      expect(storedRefreshToken(), 'test-refresh-2');
      expect(session.credentials!.accessToken, 'test-access-2');
    });

    test('a late 401 uses the pair that is already there', () async {
      await session.open(_auth('1'));
      final answer = backend(valid: '2');
      final late = Completer<void>();
      var first = true;
      http.answer = (request) async {
        if (request.path == '/me' && first) {
          first = false;
          await late.future;
        }
        return answer(request);
      };

      final slow = getMe();
      await getMe();
      late.complete();
      await slow;

      expect(
        http.calls.where((call) => call == 'POST /auth/refresh'),
        hasLength(1),
      );
    });

    test('the new pair is stored before a request uses it', () async {
      await session.open(_auth('1'));
      http.answer = backend(valid: '2');
      store.release = Completer();

      final request = getMe();
      await pumpEventQueue();
      expect(http.calls, ['GET /me', 'POST /auth/refresh']);
      expect(session.credentials!.accessToken, 'test-access-1');

      store.release!.complete();
      await request;
      expect(http.requests.last.token, _bearer('2'));
    });

    test('is renewed only once per request', () async {
      await session.open(_auth('1'));
      var round = 1;
      http.answer = (request) => request.path == '/auth/refresh'
          ? jsonAnswer(200, authJson('${++round}'))
          : errorAnswer(401, 'token_expired');

      await expectLater(getMe(), throwsCode(ApiErrorCode.tokenExpired));

      expect(http.calls, ['GET /me', 'POST /auth/refresh', 'GET /me']);
      expect(session.state.value, isA<SignedIn>());
    });

    test('a later expiry renews again', () async {
      await session.open(_auth('1'));
      http.answer = backend(valid: '2');
      await getMe();
      http.answer = backend(valid: '3', refreshable: '2');
      await getMe();

      expect(storedRefreshToken(), 'test-refresh-3');
    });

    test('a refused refresh token ends the session', () async {
      await session.open(_auth('1'));
      http.answer = backend(valid: '2', refreshable: null);

      await expectLater(
        Future.wait([getMe(), getMe()]),
        throwsCode(ApiErrorCode.refreshInvalid),
      );
      await session.stored;

      expect(session.state.value, signedOut(SessionEndReason.expired));
      expect(store.values, isEmpty);
    });

    for (final (name, answer, code) in <(String, Answer, ApiErrorCode)>[
      ('no connection', noConnection, ApiErrorCode.network),
      ('a proxy error', (_) => htmlAnswer(502), ApiErrorCode.internal),
      ('a 401 page of a proxy', (_) => htmlAnswer(401), ApiErrorCode.internal),
      (
        'a rate limit',
        (_) => errorAnswer(429, 'rate_limited'),
        ApiErrorCode.rateLimited,
      ),
      (
        'an incomplete answer',
        (_) => jsonAnswer(200, {'access_token': 'test-access-2'}),
        ApiErrorCode.internal,
      ),
    ]) {
      test('$name during the renewal keeps the session', () async {
        await session.open(_auth('1'));
        http.answer = (request) => request.path == '/auth/refresh'
            ? answer(request)
            : errorAnswer(401, 'token_expired');

        await expectLater(getMe(), throwsCode(code));
        expect(session.state.value, isA<SignedIn>());
        expect(storedRefreshToken(), 'test-refresh-1');

        http.answer = backend(valid: '2');
        await getMe();
        expect(storedRefreshToken(), 'test-refresh-2');
      });
    }
  });

  group('other codes', () {
    for (final (status, code, reason) in [
      (401, 'unauthorized', SessionEndReason.expired),
      (401, 'account_disabled', SessionEndReason.accountDisabled),
    ]) {
      test('$code ends the session without a renewal', () async {
        await session.open(_auth('1'));
        http.answer = (_) => errorAnswer(status, code);

        await expectLater(getMe(), throwsA(isA<ApiException>()));
        await session.stored;

        expect(http.calls, ['GET /me']);
        expect(session.state.value, signedOut(reason));
        expect(store.values, isEmpty);
      });
    }

    for (final (status, code) in [
      (401, 'invalid_credentials'),
      (403, 'forbidden'),
      (404, 'not_found'),
      (401, 'something_new'),
      (500, 'internal'),
    ]) {
      test('$code keeps the session', () async {
        await session.open(_auth('1'));
        http.answer = (_) => errorAnswer(status, code);

        await expectLater(getMe(), throwsA(isA<ApiException>()));

        expect(http.calls, ['GET /me']);
        expect(session.state.value, isA<SignedIn>());
      });
    }

    test('a 401 without the error format keeps the session', () async {
      await session.open(_auth('1'));
      http.answer = (_) => htmlAnswer(401);

      await expectLater(getMe(), throwsCode(ApiErrorCode.internal));

      expect(http.calls, ['GET /me']);
      expect(session.state.value, isA<SignedIn>());
    });

    test('a public endpoint never ends the session', () async {
      await session.open(_auth('1'));
      http.answer = (_) => errorAnswer(401, 'unauthorized');

      await expectLater(
        client.send('POST', '/auth/login', public: true),
        throwsCode(ApiErrorCode.unauthorized),
      );
      expect(session.state.value, isA<SignedIn>());
    });

    test('email_not_verified marks the user as unverified', () async {
      await session.open(_auth('1'));
      http.answer = (_) => errorAnswer(403, 'email_not_verified');

      await expectLater(getMe(), throwsCode(ApiErrorCode.emailNotVerified));

      final state = session.state.value as SignedIn;
      expect(state.user.emailVerified, isFalse);
    });
  });

  group('requests of an older session', () {
    test('do not renew, repeat or end the new one', () async {
      await session.open(_auth('1'));
      for (final code in ['token_expired', 'unauthorized']) {
        final hold = Completer<void>();
        http.requests.clear();
        http.answer = (_) async {
          await hold.future;
          return errorAnswer(401, code);
        };
        final old = getMe();
        await pumpEventQueue();
        session.close();
        await session.open(_auth('new-$code', userId: 'user-2'));
        hold.complete();

        await expectLater(old, throwsA(isA<ApiException>()));
        expect(http.calls, ['GET /me']);
        expect((session.state.value as SignedIn).user.id, 'user-2');
        expect(storedRefreshToken(), 'test-refresh-new-$code');
      }
    });

    test('drop a renewal that ends after the sign-out', () async {
      await session.open(_auth('1'));
      final hold = Completer<void>();
      final answer = backend(valid: '2');
      http.answer = (request) async {
        if (request.path == '/auth/refresh') await hold.future;
        return answer(request);
      };
      final old = getMe();
      await pumpEventQueue();
      session.close();
      hold.complete();

      await expectLater(old, throwsCode(ApiErrorCode.tokenExpired));
      await session.stored;
      expect(session.state.value, signedOut(null));
      expect(store.values, isEmpty);
    });

    test('drop a renewal that is being stored during the sign-out', () async {
      await session.open(_auth('1'));
      http.answer = backend(valid: '2');
      store.release = Completer();
      final old = getMe();
      await pumpEventQueue();
      session.close();
      final opened = session.open(_auth('new', userId: 'user-2'));
      store.release!.complete();

      await expectLater(old, throwsCode(ApiErrorCode.tokenExpired));
      await opened;
      expect(storedRefreshToken(), 'test-refresh-new');
      expect(session.credentials!.accessToken, 'test-access-new');
    });

    test('do not stand in the way of a renewal of the new one', () async {
      await session.open(_auth('1'));
      final hold = Completer<void>();
      http.answer = (request) async {
        final sent = request.data;
        if (request.path == '/auth/refresh' && sent is Map) {
          if (sent['refresh_token'] == 'test-refresh-1') await hold.future;
          return sent['refresh_token'] == 'test-refresh-1'
              ? errorAnswer(401, 'refresh_invalid')
              : jsonAnswer(200, authJson('new-2', userId: 'user-2'));
        }
        return request.headers['authorization'] == _bearer('new-2')
            ? jsonAnswer(200, userJson())
            : errorAnswer(401, 'token_expired');
      };
      final old = getMe();
      await pumpEventQueue();
      session.close();
      await session.open(_auth('new', userId: 'user-2'));

      await getMe();
      expect(storedRefreshToken(), 'test-refresh-new-2');

      hold.complete();
      await expectLater(old, throwsCode(ApiErrorCode.refreshInvalid));
      expect((session.state.value as SignedIn).user.id, 'user-2');
    });
  });

  group('errors', () {
    test('carry code, message, fields, wait time and request id', () async {
      http.answer = (_) => errorAnswer(
        422,
        'validation_failed',
        message: 'Bilgileri kontrol et.',
        fields: {'email': 'Geçerli bir e-posta gir.'},
      );
      ApiException? error;
      Future<void> login() async {
        try {
          await client.send('POST', '/auth/login', public: true);
        } on ApiException catch (e) {
          error = e;
        }
      }

      await login();
      expect(error!.code, ApiErrorCode.validationFailed);
      expect(error!.message, 'Bilgileri kontrol et.');
      expect(error!.fields, {'email': 'Geçerli bir e-posta gir.'});
      expect(error!.statusCode, 422);
      expect(error!.requestId, 'test-request');
      expect(error!.retryAfter, isNull);

      http.answer = (_) =>
          errorAnswer(429, 'rate_limited', headers: {'retry-after': '42'});
      await login();
      expect(error!.code, ApiErrorCode.rateLimited);
      expect(error!.retryAfter, const Duration(seconds: 42));
    });

    test('of an unknown code keep the message of the backend', () async {
      http.answer = (_) => errorAnswer(409, 'new_code', message: 'Yeni.');

      await expectLater(
        client.send('POST', '/auth/login', public: true),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', ApiErrorCode.unknown)
              .having((e) => e.message, 'message', 'Yeni.'),
        ),
      );
    });

    test('without a connection have the text of docs/18', () async {
      for (final type in [
        DioExceptionType.connectionError,
        DioExceptionType.connectionTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.badCertificate,
      ]) {
        http.answer = (request) =>
            throw DioException(requestOptions: request, type: type);
        await expectLater(
          client.send('POST', '/auth/login', public: true),
          throwsA(
            isA<ApiException>()
                .having((e) => e.code, 'code', ApiErrorCode.network)
                .having((e) => e.message, 'message', Strings.errorNetwork),
          ),
        );
      }
    });

    test('an answer of another shape is an unexpected error', () async {
      await session.open(_auth('1'));
      for (final answer in <Answer>[
        (_) => jsonAnswer(200, {'id': 1}),
        (_) => jsonAnswer(200, []),
        (_) => htmlAnswer(200),
        (_) => ResponseBody.fromString(
          '{"id": ',
          200,
          headers: {
            'content-type': ['application/json'],
          },
        ),
      ]) {
        http.answer = answer;
        await expectLater(
          getMe(),
          throwsA(
            isA<ApiException>()
                .having((e) => e.code, 'code', ApiErrorCode.internal)
                .having((e) => e.message, 'message', Strings.errorInternal),
          ),
        );
      }
    });

    test('never repeat what was sent', () async {
      await session.open(_auth('1'));
      const password = 'test-password';
      for (final answer in <Answer>[
        noConnection,
        (_) => htmlAnswer(500),
        (_) => errorAnswer(401, 'token_expired'),
        (_) => errorAnswer(401, 'invalid_credentials'),
      ]) {
        http.answer = answer;
        try {
          await client.send(
            'POST',
            '/me/password',
            body: {'current_password': password},
          );
          fail('No error');
        } on ApiException catch (error) {
          expect('$error', isNot(contains(password)));
          expect('$error', isNot(contains('test-access')));
          expect('$error', isNot(contains('test-refresh')));
        }
      }
    });
  });

  group('session', () {
    test('survives a restart', () async {
      await session.open(_auth('1'));

      final restarted = SessionManager(store);
      await restarted.restore();

      expect((restarted.state.value as SignedIn).user.id, 'user-1');
      expect(restarted.credentials!.accessToken, 'test-access-1');
    });

    test('is empty after a sign-out and a restart', () async {
      await session.open(_auth('1'));
      expect(session.close(), 'test-refresh-1');
      await session.stored;
      expect(session.close(), isNull);

      final restarted = SessionManager(store);
      await restarted.restore();
      expect(restarted.state.value, signedOut(null));
    });

    test('starts signed out when the stored value is damaged', () async {
      for (final value in ['', '{}', '[]', 'x', '{"access_token": 1}']) {
        store.values['session'] = value;
        final restarted = SessionManager(store);
        await restarted.restore();

        expect(restarted.state.value, signedOut(null));
        expect(store.values, isEmpty);
      }
    });

    test('works without a readable storage', () async {
      final session = SessionManager(_BrokenStore());
      await session.restore();
      expect(session.state.value, signedOut(null));

      await session.open(_auth('1'));
      expect(session.credentials!.accessToken, 'test-access-1');
      session.close();
      await session.stored;
    });

    test('keeps the reason of its end until it was shown', () async {
      await session.open(_auth('1'));
      session.handleError(session.credentials!.sessionId, .refreshInvalid);
      expect(session.state.value, signedOut(SessionEndReason.expired));

      session.clearEndReason();
      expect(session.state.value, signedOut(null));
    });

    test('ignores a user of an older session', () async {
      await session.open(_auth('1'));
      final old = session.credentials!.sessionId;
      await session.open(_auth('2', userId: 'user-2'));
      await session.updateUser(old, _auth('1').user);

      expect((session.state.value as SignedIn).user.id, 'user-2');
    });
  });
}
