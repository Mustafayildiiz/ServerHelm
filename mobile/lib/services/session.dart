import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/json.dart';
import '../models/models.dart';
import 'api_exception.dart';
import 'secure_store.dart';

/// Whether somebody is signed in. It holds no token.
sealed class SessionState {
  const SessionState();
}

final class SignedOut extends SessionState {
  const SignedOut([this.reason]);

  /// Set when the backend ended the session. The login screen explains it.
  final SessionEndReason? reason;
}

final class SignedIn extends SessionState {
  const SignedIn({required this.id, required this.user});

  /// Differs for every sign-in on this device. Data of one session must not be used
  /// in another one.
  final int id;
  final User user;
}

enum SessionEndReason { expired, accountDisabled }

/// The access token a request is sent with, and the session it belongs to.
class Credentials {
  const Credentials({required this.sessionId, required this.accessToken});

  final int sessionId;
  final String accessToken;
}

typedef RefreshCall = Future<AuthResponse> Function(String refreshToken);

/// Owns the tokens of the signed-in user.
///
/// The backend replaces the refresh token on every use and closes the whole session
/// when an old one is used again. That is why at most one renewal runs at a time, and
/// why the new pair is stored before any request can use it.
class SessionManager {
  SessionManager(this._store);

  static const _storageKey = 'session';

  final SecureStore _store;
  final _state = ValueNotifier<SessionState>(const SignedOut());
  _Session? _current;
  int _lastId = 0;
  ({int sessionId, Future<Credentials?> result})? _renewal;

  /// Tail of the storage queue. Writes and deletes run one after the other, so that the
  /// storage always ends up like the last change in memory.
  Future<void> _storage = Future.value();

  ValueListenable<SessionState> get state => _state;

  /// For the next request, `null` when signed out.
  Credentials? get credentials => _current?.credentials;

  /// Completes when every change so far is in the storage.
  Future<void> get stored => _storage;

  /// Loads the session of the last start. Call it once, before the first frame.
  Future<void> restore() async {
    final String? text;
    try {
      text = await _store.read(_storageKey);
    } on Exception {
      // The value stays: it may be readable at the next start.
      return;
    }
    if (text == null) return;
    try {
      _setCurrent(
        _Session(++_lastId, AuthResponse.fromJson(Json(jsonDecode(text)))),
      );
    } on FormatException {
      await _enqueue(_save);
    }
  }

  /// Starts a session after a successful register or login.
  Future<void> open(AuthResponse response) {
    _setCurrent(_Session(++_lastId, response));
    return _enqueue(_save);
  }

  /// Ends the session on this device. Returns its refresh token, which the caller needs
  /// to end it at the backend too.
  String? close([SessionEndReason? reason]) {
    final closed = _current;
    if (closed == null) return null;
    _current = null;
    _state.value = SignedOut(reason);
    unawaited(_enqueue(_save));
    return closed.refreshToken;
  }

  /// Forgets why the last session ended, after the user has seen it.
  void clearEndReason() {
    if (_state.value case SignedOut(reason: _?)) {
      _state.value = const SignedOut();
    }
  }

  /// Replaces the user of session [sessionId], unless another one has begun.
  Future<void> updateUser(int sessionId, User user) async {
    final current = _current;
    if (current == null || current.id != sessionId) return;
    _setCurrent(current.withUser(user));
    await _enqueue(_save);
  }

  /// Handles an error code that says something about the session itself (docs/11,
  /// Mobilin 401 davranışı). Other codes, and answers to requests of an older session,
  /// change nothing.
  void handleError(int sessionId, ApiErrorCode code) {
    final current = _current;
    if (current == null || current.id != sessionId) return;
    switch (code) {
      case ApiErrorCode.unauthorized || ApiErrorCode.refreshInvalid:
        close(SessionEndReason.expired);
      case ApiErrorCode.accountDisabled:
        close(SessionEndReason.accountDisabled);
      case ApiErrorCode.emailNotVerified when current.user.emailVerified:
        unawaited(updateUser(sessionId, current.user.withEmailVerified(false)));
      default:
    }
  }

  /// Returns credentials to repeat a request with, after the backend called the access
  /// token of [rejected] expired. Requests that fail together share one [refresh] call.
  ///
  /// Returns `null` when the session of the request is over. Throws the [ApiException]
  /// of [refresh]; the session survives it unless the backend refused the token, so a
  /// lost connection signs nobody out.
  Future<Credentials?> renew(Credentials rejected, RefreshCall refresh) {
    final current = _current;
    if (current == null || current.id != rejected.sessionId) {
      return Future.value();
    }
    // Another request has renewed it while this one was on its way.
    if (current.accessToken != rejected.accessToken) {
      return Future.value(current.credentials);
    }
    final running = _renewal;
    if (running != null && running.sessionId == current.id) {
      return running.result;
    }
    final result = _renew(current, refresh);
    _renewal = (sessionId: current.id, result: result);
    return result;
  }

  Future<Credentials?> _renew(_Session old, RefreshCall refresh) async {
    try {
      final AuthResponse response;
      try {
        response = await refresh(old.refreshToken);
      } on ApiException catch (error) {
        handleError(old.id, error.code);
        rethrow;
      }
      return await _enqueue(() async {
        if (_current?.id != old.id) return null;
        final renewed = _Session(old.id, response);
        await _write(renewed);
        final current = _current;
        // Signed out during the write: `close` has queued a delete behind it.
        if (current == null || current.id != old.id) return null;
        // A change of the user made in the meantime is newer than this answer.
        _setCurrent(
          identical(current.user, old.user)
              ? renewed
              : renewed.withUser(current.user),
        );
        return renewed.credentials;
      });
    } finally {
      if (_renewal?.sessionId == old.id) _renewal = null;
    }
  }

  void _setCurrent(_Session session) {
    _current = session;
    _state.value = SignedIn(id: session.id, user: session.user);
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = _storage.then((_) => action());
    _storage = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _save() async {
    final current = _current;
    if (current != null) return _write(current);
    try {
      await _store.delete(_storageKey);
    } on Exception {
      // Nothing left to try. The backend decides about the token at the next start.
    }
  }

  /// A failed write keeps the session in memory only. The older pair must not stay
  /// behind, because using its refresh token would look like theft.
  Future<void> _write(_Session session) async {
    try {
      await _store.write(_storageKey, jsonEncode(session.toJson()));
    } on Exception {
      try {
        await _store.delete(_storageKey);
      } on Exception {
        // See _save.
      }
    }
  }
}

class _Session {
  _Session(this.id, AuthResponse response)
    : accessToken = response.accessToken,
      refreshToken = response.refreshToken,
      user = response.user;

  final int id;
  final String accessToken;
  final String refreshToken;
  final User user;

  Credentials get credentials =>
      Credentials(sessionId: id, accessToken: accessToken);

  _Session withUser(User user) => _Session(
    id,
    AuthResponse(
      accessToken: accessToken,
      refreshToken: refreshToken,
      user: user,
    ),
  );

  /// Same keys as `AuthResponse`, one value, so that it can only change as a whole.
  Map<String, Object?> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'user': user.toJson(),
  };
}
