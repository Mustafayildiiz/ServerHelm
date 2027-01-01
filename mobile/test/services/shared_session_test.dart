import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/models/json.dart';
import 'package:serverhelm/models/models.dart';
import 'package:serverhelm/services/api_client.dart';
import 'package:serverhelm/services/api_exception.dart';
import 'package:serverhelm/services/secure_store.dart';
import 'package:serverhelm/services/session.dart';
import 'package:serverhelm/services/session_lock.dart';

import '../support/fake_http.dart';

AuthResponse _auth(String name, {String userId = 'user-1'}) =>
    AuthResponse.fromJson(Json(authJson(name, userId: userId)));

/// The app and the job of the widgets: two managers on one storage.
void main() {
  late MemorySecureStore store;
  late MemorySessionLock lock;
  late SessionManager app;
  late FakeHttp http;

  /// The only refresh token that the backend still takes. An older one ends the session,
  /// like the real backend does.
  late int pair;
  late bool isRevoked;
  Completer<void>? hold;

  ApiClient clientOf(SessionManager session) => ApiClient(
    baseUrl: Uri.parse('https://api.serverhelm.test'),
    session: session,
    adapter: http,
  );

  Future<User> getMe(SessionManager session) =>
      clientOf(session).request('GET', '/me', User.fromJson);

  Future<SessionManager> startJob() async {
    final job = SessionManager(store, lock: lock);
    await job.restore();
    return job;
  }

  Map<String, Object?> stored() =>
      jsonDecode(store.values['session']!) as Map<String, Object?>;

  int refreshes() =>
      http.calls.where((call) => call == 'POST /auth/refresh').length;

  setUp(() async {
    store = MemorySecureStore();
    lock = MemorySessionLock();
    pair = 1;
    isRevoked = false;
    hold = null;
    http = FakeHttp((request) async {
      await Future<void>.delayed(Duration.zero);
      if (request.path == '/auth/refresh') {
        final sent = (request.data as Map)['refresh_token'];
        if (isRevoked || sent != 'test-refresh-$pair') {
          isRevoked = true;
          return errorAnswer(401, 'refresh_invalid');
        }
        pair++;
        await hold?.future;
        return jsonAnswer(200, authJson('$pair'));
      }
      return !isRevoked &&
              pair > 1 &&
              request.headers['authorization'] == 'Bearer test-access-$pair'
          ? jsonAnswer(200, userJson())
          : errorAnswer(401, 'token_expired');
    });
    app = SessionManager(store, lock: lock);
    await app.open(_auth('1'));
  });

  test('renewals at the same time send one request', () async {
    final job = await startJob();

    await Future.wait([getMe(app), getMe(job), getMe(app), getMe(job)]);

    expect(refreshes(), 1);
    expect(isRevoked, isFalse);
    expect(stored()['refresh_token'], 'test-refresh-2');
    expect(app.credentials!.accessToken, 'test-access-2');
    expect(job.credentials!.accessToken, 'test-access-2');
  });

  test('a manager with an older pair takes the stored one', () async {
    final job = await startJob();
    await getMe(job);

    await getMe(app);

    expect(refreshes(), 1);
    expect(app.state.value, isA<SignedIn>());
  });

  test('a new name does not bring back the older pair', () async {
    final job = await startJob();
    await getMe(job);

    final id = app.credentials!.sessionId;
    final user = (app.state.value as SignedIn).user;
    await app.updateUser(id, user.withEmailVerified(!user.emailVerified));

    expect(stored()['refresh_token'], 'test-refresh-2');
    expect((stored()['user']! as Map)['email_verified'], !user.emailVerified);
    expect(app.credentials!.accessToken, 'test-access-2');
    await getMe(app);
    expect(isRevoked, isFalse);
  });

  test('a sign-out during the renewal of the job stays', () async {
    final job = await startJob();
    hold = Completer();
    final request = getMe(job);
    await pumpEventQueue();
    app.close();
    await app.stored;
    hold!.complete();

    await expectLater(request, throwsA(isA<ApiException>()));
    await job.stored;
    expect(store.values, isEmpty);
    expect(job.state.value, isA<SignedOut>());
    expect(await job.isStored(), isFalse);
  });

  test('a job of the last sign-in leaves the new one alone', () async {
    final job = await startJob();
    hold = Completer();
    final request = getMe(job);
    await pumpEventQueue();
    app.close();
    await app.open(_auth('new', userId: 'user-2'));
    hold!.complete();

    await expectLater(request, throwsA(isA<ApiException>()));
    job.handleError(job.credentials?.sessionId ?? 1, ApiErrorCode.unauthorized);
    await job.stored;
    expect(stored()['refresh_token'], 'test-refresh-new');
    expect(await app.isStored(), isTrue);
  });

  test('an ended session of the job ends the one of the app', () async {
    final job = await startJob();
    isRevoked = true;
    await expectLater(getMe(job), throwsA(isA<ApiException>()));
    await job.stored;

    await expectLater(getMe(app), throwsA(isA<ApiException>()));

    expect(refreshes(), 1);
    expect(
      app.state.value,
      isA<SignedOut>().having(
        (state) => state.reason,
        'reason',
        SessionEndReason.expired,
      ),
    );
  });

  test('a session of version 1.1.0 goes on', () async {
    store.values['session'] = jsonEncode(stored()..remove('sign_in_id'));
    app = await startJob();
    final job = await startJob();

    await Future.wait([getMe(app), getMe(job)]);

    expect(refreshes(), 1);
    expect(stored()['refresh_token'], 'test-refresh-2');
  });
}
