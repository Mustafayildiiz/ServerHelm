import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/json.dart';
import '../models/models.dart';
import 'api_exception.dart';
import 'secure_store.dart';
import 'session_lock.dart';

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

enum SessionEndReason { expired, accountDisabled, accountDeleted }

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
///
/// The background job of the home screen widgets has a manager of its own on the same
/// storage. The storage is the truth for both: a manager reads it again before it renews
/// or changes anything. The lock of a renewal is taken before the one of the storage,
/// never the other way round.
class SessionManager {
  SessionManager(this._store, {SessionLock? lock})
    : _lock = lock ?? MemorySessionLock();

  static const _storageKey = 'session';
  static const _storageLock = 'storage';

  final SecureStore _store;
  final SessionLock _lock;
  final _state = ValueNotifier<SessionState>(const SignedOut());
  _Session? _current;
  int _lastId = 0;
  ({int sessionId, Future<Credentials?> result})? _renewal;

  /// The storage does not hold the current session, because writing it failed.
  bool _isUnstored = false;
  bool _isUnreadable = false;

  /// Tail of the storage queue. Writes and deletes run one after the other, so that the
  /// storage always ends up like the last change in memory.
  Future<void> _storage = Future.value();

  ValueListenable<SessionState> get state => _state;

  /// Whether the session of the last start could not be read. Somebody may be signed in.
  bool get isUnreadable => _isUnreadable && _current == null;

  /// Identifies the sign-in on this device, also in another manager. `null` when signed
  /// out.
  String? get signInId => _current?.signInId;

  /// Whether the storage still holds the sign-in of this manager. Another manager may have
  /// ended it or begun a new one.
  Future<bool> isStored() => _enqueue(() async {
    final current = _current;
    if (current == null) return false;
    return switch (await _read()) {
      _Stored(:final session) => session.signInId == current.signInId,
      _Nothing() => _isUnstored,
      _Unreadable() => true,
    };
  });

  /// For the next request, `null` when signed out.
  Credentials? get credentials => _current?.credentials;

  /// Completes when every change so far is in the storage.
  Future<void> get stored => _storage;

  /// Loads the session of the last start. Call it once, before the first frame.
  Future<void> restore() => _enqueue(() async {
    switch (await _read()) {
      case _Stored(:final session):
        _setCurrent(session.withId(++_lastId));
      // An unreadable value stays: it may be readable at the next start.
      case _Unreadable():
        _isUnreadable = true;
      case _Nothing():
    }
  });

  /// Starts a session after a successful register or login.
  Future<void> open(AuthResponse response) {
    final opened = _Session(++_lastId, _newSignInId(), response);
    _setCurrent(opened);
    // A later change is written at once; a later sign-out has queued its delete.
    return _enqueue(() => _write(_current ?? opened));
  }

  /// Ends the session on this device. Returns its refresh token, which the caller needs
  /// to end it at the backend too.
  String? close([SessionEndReason? reason]) {
    final closed = _current;
    if (closed == null) return null;
    _current = null;
    _state.value = SignedOut(reason);
    unawaited(_enqueue(() => _delete(closed)));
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
    await _enqueue(_saveUser);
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
    final result = _lock.run(
      'renewal ${current.signInId}',
      () => _renew(current, refresh),
    );
    _renewal = (sessionId: current.id, result: result);
    return result;
  }

  Future<Credentials?> _renew(_Session old, RefreshCall refresh) async {
    try {
      if (await _enqueue(() => _adopt(old)) case (final credentials,)) {
        return credentials;
      }
      final AuthResponse response;
      try {
        response = await refresh(old.refreshToken);
      } on ApiException catch (error) {
        handleError(old.id, error.code);
        rethrow;
      }
      return await _enqueue(() async {
        if (_current?.id != old.id) return null;
        // Signed out by another manager while the request was on its way.
        if (!await _isSignedIn(old)) {
          close();
          return null;
        }
        final renewed = _Session(old.id, old.signInId, response);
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

  /// What another manager has made of the session [old] since it was read. `null` when it
  /// is still the same and has to be renewed.
  Future<(Credentials?,)?> _adopt(_Session old) async {
    final current = _current;
    if (current == null || current.id != old.id) return (null,);
    switch (await _read()) {
      case _Stored(:final session) when session.signInId == old.signInId:
        if (session.refreshToken == old.refreshToken) return null;
        final renewed = session.withId(old.id).withUser(_current!.user);
        _setCurrent(renewed);
        return (renewed.credentials,);
      case _Nothing() when _isUnstored:
      case _Unreadable():
        return null;
      case _Stored() || _Nothing():
        close(SessionEndReason.expired);
        return (null,);
    }
  }

  Future<bool> _isSignedIn(_Session session) async => switch (await _read()) {
    _Stored(session: final stored) => stored.signInId == session.signInId,
    _Nothing() => _isUnstored,
    _Unreadable() => true,
  };

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = _storage.then((_) => _lock.run(_storageLock, action));
    _storage = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<_Read> _read() async {
    final String? text;
    try {
      text = await _store.read(_storageKey);
    } on Exception {
      return const _Unreadable();
    }
    if (text == null) return const _Nothing();
    try {
      final json = Json(jsonDecode(text));
      return _Stored(
        _Session(
          0,
          // Sessions of version 1.1.0 and older have none.
          json.stringOrNull('sign_in_id') ?? '',
          AuthResponse.fromJson(json),
        ),
      );
    } on FormatException {
      await _deleteValue();
      return const _Nothing();
    }
  }

  /// Writes the user of the current session next to the tokens that are stored: another
  /// manager may have renewed them.
  Future<void> _saveUser() async {
    final current = _current;
    if (current == null) return;
    switch (await _read()) {
      case _Stored(:final session) when session.signInId == current.signInId:
        final merged = session.withId(current.id).withUser(current.user);
        if (session.refreshToken != current.refreshToken) _setCurrent(merged);
        return _write(merged);
      case _Nothing() when _isUnstored:
      case _Unreadable():
        return _write(current);
      case _Stored() || _Nothing():
        close(SessionEndReason.expired);
    }
  }

  /// Leaves a newer sign-in of another manager alone.
  Future<void> _delete(_Session closed) async {
    if (await _read() case _Stored(:final session)
        when session.signInId != closed.signInId) {
      return;
    }
    await _deleteValue();
  }

  Future<void> _deleteValue() async {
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
      _isUnstored = false;
    } on Exception {
      _isUnstored = true;
      await _deleteValue();
    }
  }

  static String _newSignInId() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 4; i++)
        random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0'),
    ].join();
  }
}

/// What the storage holds.
sealed class _Read {
  const _Read();
}

final class _Stored extends _Read {
  const _Stored(this.session);

  final _Session session;
}

final class _Nothing extends _Read {
  const _Nothing();
}

final class _Unreadable extends _Read {
  const _Unreadable();
}

class _Session {
  _Session(this.id, this.signInId, AuthResponse response)
    : accessToken = response.accessToken,
      refreshToken = response.refreshToken,
      user = response.user;

  final int id;

  /// Random, made when the user signs in. Stays the same when the tokens are renewed.
  final String signInId;
  final String accessToken;
  final String refreshToken;
  final User user;

  Credentials get credentials =>
      Credentials(sessionId: id, accessToken: accessToken);

  _Session withId(int id) => _copy(id, user);

  _Session withUser(User user) => _copy(id, user);

  _Session _copy(int id, User user) => _Session(
    id,
    signInId,
    AuthResponse(
      accessToken: accessToken,
      refreshToken: refreshToken,
      user: user,
    ),
  );

  /// The keys of `AuthResponse` and the sign-in in one value, so that it can only change as a whole.
  Map<String, Object?> toJson() => {
    'sign_in_id': signInId,
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'user': user.toJson(),
  };
}
