import 'dart:async';

import 'package:flutter/services.dart';

/// Lets only one part of the app at a time work on the stored session.
///
/// The app, the background job of the home screen widgets and their settings run in the
/// same process, but each has its own memory (docs/17, Ana ekran widget'ları).
abstract interface class SessionLock {
  /// Runs [action] while nobody else holds the lock [name].
  Future<T> run<T>(String name, Future<T> Function() action);
}

/// For one process memory: tests and the fake API.
class MemorySessionLock implements SessionLock {
  final _tails = <String, Future<void>>{};

  @override
  Future<T> run<T>(String name, Future<T> Function() action) {
    final result = (_tails[name] ?? Future<void>.value()).then((_) => action());
    _tails[name] = result.then<void>((_) {}, onError: (_) {});
    return result;
  }
}

/// The lock of the whole process, see `SessionLocks.kt`.
class DeviceSessionLock implements SessionLock {
  const DeviceSessionLock();

  static const _channel = MethodChannel('serverhelm/session_lock');

  @override
  Future<T> run<T>(String name, Future<T> Function() action) async {
    await _channel.invokeMethod<void>('acquire', name);
    try {
      return await action();
    } finally {
      await _channel.invokeMethod<void>('release', name);
    }
  }
}
