import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/bootstrap.dart';
import 'package:serverhelm/core/config.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/providers/app_providers.dart';
import 'package:serverhelm/services/api_exception.dart';
import 'package:serverhelm/services/auth_service.dart';
import 'package:serverhelm/services/secure_store.dart';
import 'package:serverhelm/services/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_http.dart';

void main() {
  late MemorySecureStore store;
  late FakeHttp http;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = MemorySecureStore();
    http = FakeHttp((_) => jsonAnswer(200, authJson('1')));
    container = await createAppContainer(
      AppConfig(apiBaseUrl: Uri.parse('https://api.serverhelm.test')),
      store: store,
      adapter: http,
    );
    addTearDown(container.dispose);
  });

  AuthService auth() => container.read(authServiceProvider);
  User? user() => container.read(currentUserProvider);

  Future<void> login() =>
      auth().login(email: 'a@serverhelm.test', password: 'test-password');

  test('login and register open a session', () async {
    await login();
    expect(user()!.id, 'user-1');
    expect(store.values, hasLength(1));

    http.answer = (_) =>
        jsonAnswer(201, authJson('2', userId: 'user-2', verified: false));
    await auth().register(
      displayName: 'Mert',
      email: 'b@serverhelm.test',
      password: 'test-password',
    );
    expect(user()!.id, 'user-2');
    expect(user()!.emailVerified, isFalse);
  });

  test('a failed login opens none', () async {
    http.answer = (_) => errorAnswer(401, 'invalid_credentials');
    await expectLater(login(), throwsA(isA<ApiException>()));
    expect(user(), isNull);
    expect(store.values, isEmpty);
  });

  test('sign-out works without a connection', () async {
    await login();
    http.answer = noConnection;
    container.read(deviceTokenProvider.notifier).set('test-fcm');
    await auth().signOut();

    expect(user(), isNull);
    expect(store.values, isEmpty);
    expect(http.requests.last.call, 'POST /auth/logout');
    expect(http.requests.last.token, isNull);
    expect(http.requests.last.body, {
      'refresh_token': 'test-refresh-1',
      'fcm_token': 'test-fcm',
    });
  });

  test('a new password ends the session on this device', () async {
    await login();
    http.answer = (_) => jsonAnswer(204, null);
    await auth().resetPassword(
      token: 'test-reset-token',
      password: 'test-password-2',
    );
    expect(user(), isNull);
    expect(http.calls, containsAllInOrder(['POST /auth/reset-password']));
  });

  test('a refused reset token keeps the session', () async {
    await login();
    http.answer = (_) => errorAnswer(410, 'reset_link_invalid');
    await expectLater(
      auth().resetPassword(token: 'x', password: 'test-password-2'),
      throwsA(isA<ApiException>()),
    );
    expect(user(), isNotNull);
  });

  test('changes of the user reach session and storage', () async {
    http.answer = (_) => jsonAnswer(200, authJson('1', verified: false));
    await login();
    http.answer = (_) => jsonAnswer(200, userJson());
    await auth().verifyEmail('123456');
    expect(user()!.emailVerified, isTrue);

    http.answer = (_) => jsonAnswer(200, userJson(name: 'Yeni Ad'));
    await auth().updateDisplayName('Yeni Ad');
    expect(user()!.displayName, 'Yeni Ad');
    final stored = jsonDecode(store.values.values.single) as Map;
    expect((stored['user'] as Map)['display_name'], 'Yeni Ad');
    expect(stored['refresh_token'], 'test-refresh-1');
  });

  test('the user is synchronised at the start', () async {
    await auth().syncUser();
    expect(http.requests, isEmpty);

    await login();
    http.answer = noConnection;
    await auth().syncUser();
    expect(user()!.displayName, 'Derya Aksoy');

    http.answer = (_) => jsonAnswer(200, userJson(name: 'Yeni Ad'));
    await auth().syncUser();
    expect(user()!.displayName, 'Yeni Ad');

    http.answer = (_) => errorAnswer(401, 'account_disabled');
    await auth().syncUser();
    expect(
      container.read(sessionProvider),
      isA<SignedOut>().having(
        (state) => state.reason,
        'reason',
        SessionEndReason.accountDisabled,
      ),
    );
  });

  test('data of one user is never shown to the next one', () async {
    final servers = FutureProvider(
      (ref) => ref.watch(repositoriesProvider).servers.servers(),
    );
    Answer answers(String token, List<Object?> items) =>
        (request) => request.path == '/servers'
        ? jsonAnswer(200, {'items': items})
        : jsonAnswer(200, authJson(token, userId: 'user-$token'));

    http.answer = answers('1', []);
    await login();
    container.listen(servers, (_, _) {});
    await container.read(servers.future);
    expect(container.read(servers).hasValue, isTrue);

    http.answer = answers('2', []);
    await login();
    expect(user()!.id, 'user-2');
    await container.read(servers.future);
    expect(http.requests.last.call, 'GET /servers');
    expect(http.requests.last.token, 'Bearer test-access-2');
  });

  test('a failed provider is not repeated by itself', () async {
    http.answer = (_) => htmlAnswer(502);
    var calls = 0;
    final failing = FutureProvider<void>((ref) async {
      calls++;
      await ref
          .watch(repositoriesProvider)
          .auth
          .forgotPassword('a@serverhelm.test');
    });
    container.listen(failing, (_, _) {}, onError: (_, _) {});
    await expectLater(
      container.read(failing.future),
      throwsA(isA<ApiException>()),
    );
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(calls, 1);
  });

  test('every failure of the network layer is an ApiException', () async {
    for (final answer in <Answer>[
      noConnection,
      (_) => htmlAnswer(500),
      (request) => throw DioException(requestOptions: request),
      (_) => throw StateError('test'),
    ]) {
      http.answer = answer;
      await expectLater(login(), throwsA(isA<ApiException>()));
    }
  });
}
