import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/api_exception.dart';
import '../services/push_service.dart';
import '../services/session.dart';
import 'alert_providers.dart';
import 'app_providers.dart';
import 'notification_providers.dart';
import 'server_providers.dart';
import 'update_provider.dart';

/// `main` supplies the one of Firebase. The fake API and tests have no push.
final pushServiceProvider = Provider<PushService>((_) => const NoPushService());

/// A push message for the screen: one to show, or one that was tapped.
sealed class PushEvent {
  const PushEvent();
}

final class PushReceived extends PushEvent {
  const PushReceived(this.message);

  final AlertPush message;
}

/// The new version has to be downloaded.
final class UpdateOpened extends PushEvent {
  const UpdateOpened({required this.isSignedIn});

  /// Without a verified user there is no overview to show behind the browser.
  final bool isSignedIn;
}

/// The alert has to be opened.
final class PushOpened extends PushEvent {
  const PushOpened(this.message, {required this.startedApp});

  final AlertPush message;

  /// The tap started the app, or the user had to sign in first: there is no page to go
  /// back to.
  final bool startedApp;
}

/// Whether this build has push messages.
///
/// Registers this device for the signed-in user (docs/11, `POST /devices`): when the app
/// starts, after every sign-in and whenever the token changes. Without push, or without a
/// connection, nothing happens and nobody is told.
final pushProvider = NotifierProvider<PushController, bool>(PushController.new);

class PushController extends Notifier<bool> {
  final _events = StreamController<PushEvent>.broadcast();

  PushService get _push => ref.read(pushServiceProvider);

  /// The session that messages are meant for. An unverified user has none yet: the
  /// backend refuses the device.
  int? _session;

  /// The session that [_register] has finished for.
  int? _registered;

  /// The session that [_subscribe] has finished for.
  int? _subscribed;

  /// The session that the user was asked for the permission in. The question itself takes
  /// the app out of the front, so [resumed] must not lead to the next one.
  int? _asked;

  /// A tap from before the user was signed in.
  AlertPush? _waiting;

  /// Creating and deleting the token must not overtake each other.
  Future<void> _tokenWork = Future.value();

  /// For the frame of the app, which knows the navigation.
  Stream<PushEvent> get events => _events.stream;

  @override
  bool build() {
    // Not with `ref.listen`, which waits for the next frame: between two users the token
    // has to be deleted in time.
    final session = ref.watch(sessionManagerProvider).state;
    void follow() => _follow(session.value);
    session.addListener(follow);
    final subscriptions = <StreamSubscription<Object?>>[];
    ref.onDispose(() {
      session.removeListener(follow);
      for (final subscription in subscriptions) {
        subscription.cancel().ignore();
      }
    });
    _session = _idOf(session.value);
    _start(subscriptions).ignore();
    return false;
  }

  Future<void> _start(List<StreamSubscription<Object?>> subscriptions) async {
    if (!await _push.start() || !ref.mounted) return;
    state = true;
    subscriptions.addAll([
      _push.newTokens.listen((token) {
        _send(token).ignore();
        // The subscription may have ended with the old one.
        _subscribe();
      }),
      _push.received.listen(_received),
      _push.opened.listen((message) => _opened(message, startedApp: false)),
    ]);
    if (_session == null) {
      // The last sign-out may have had no connection.
      _unsubscribe();
      _deleteToken();
    } else {
      _register();
      _subscribe();
    }
    try {
      final message = await _push.launchMessage();
      if (message != null && ref.mounted) _opened(message, startedApp: true);
    } on Exception {
      // The alert is in the list of the app too.
    }
  }

  static int? _idOf(SessionState session) => switch (session) {
    SignedIn(:final id, :final user) when user.emailVerified => id,
    _ => null,
  };

  void _follow(SessionState session) {
    final before = _session;
    _session = _idOf(session);
    if (session is SignedOut) {
      _waiting = null;
      _registered = null;
      _subscribed = null;
      ref.read(deviceTokenProvider.notifier).clear();
      if (state && before != null) {
        _unsubscribe();
        _deleteToken();
      }
    } else if (_session != null && _session != before) {
      _register();
      _subscribe();
      if (_waiting case final message?) {
        _waiting = null;
        _events.add(PushOpened(message, startedApp: true));
      }
    }
  }

  /// The app is in front again: tries once more what did not work before.
  void resumed() {
    // The user may come from the settings of the phone.
    ref.invalidate(notificationsAllowedProvider);
    if (_session != _registered) _register();
    if (_session != _subscribed) _subscribe();
  }

  void _register() {
    if (!state) return;
    final session = _session;
    _queue(() async {
      if (session == null || session != _session) return;
      final token = await _push.token();
      if (token == null || session != _session) return;
      await _send(token);
    });
    if (session != _asked) {
      _asked = session;
      _askPermission().ignore();
    }
  }

  /// Where Android still shows the question. The token works without the permission, and
  /// the user can allow it later.
  Future<void> _askPermission() async {
    final permission = ref.read(notificationPermissionProvider);
    if (await permission.isAllowed()) return;
    await permission.ask();
    if (ref.mounted) ref.invalidate(notificationsAllowedProvider);
  }

  Future<void> _send(String token) async {
    final session = _session;
    if (session == null) return;
    // Before the answer: signing out in the meantime has to name this token too.
    ref.read(deviceTokenProvider.notifier).set(token);
    // The backend does not know this one yet, so an error leads to another try.
    _registered = null;
    try {
      await ref.read(repositoriesProvider).notifications.registerDevice(token);
      if (session == _session) _registered = session;
    } on ApiException {
      // Tried again when the app comes to the front, and at the next start.
    }
  }

  /// Tells this device about new versions of the app.
  void _subscribe() {
    if (!state) return;
    final session = _session;
    _subscribed = null;
    _queue(() async {
      if (session == null || session != _session) return;
      await _push.subscribe(updateTopic);
      if (session == _session) _subscribed = session;
    });
  }

  /// Deleting the token should be enough. Firebase repeats a subscription that had no
  /// connection though, and would do so for the next token.
  void _unsubscribe() => _queue(() async {
    if (_session == null) await _push.unsubscribe(updateTopic);
  });

  void _deleteToken() => _queue(() async {
    // Somebody has signed in again: the token moves to that user.
    if (_session == null) await _push.deleteToken();
  });

  void _queue(Future<void> Function() work) {
    _tokenWork = _tokenWork.then((_) async {
      try {
        await work().timeout(const Duration(seconds: 30));
      } on Exception {
        // No connection, or no Google services on this phone.
      }
    });
  }

  void _received(PushMessage message) {
    switch (message) {
      case UpdatePush():
        // The row that appears is enough.
        _checkUpdate();
      case AlertPush():
        _receivedAlert(message);
    }
  }

  void _checkUpdate() =>
      ref.read(updateProvider.notifier).check(now: true).ignore();

  void _receivedAlert(AlertPush message) {
    if (_session == null) return;
    ref
      ..invalidate(unreadCountProvider)
      ..invalidate(latestAlertsProvider)
      ..invalidate(serversProvider);
    final open = alertsProvider(AlertStatus.open);
    if (ref.read(open.exists)) ref.read(open.notifier).refresh().ignore();
    if (ref.read(notificationsProvider.exists)) {
      ref.read(notificationsProvider.notifier).refresh().ignore();
    }
    _events.add(PushReceived(message));
  }

  void _opened(PushMessage message, {required bool startedApp}) {
    switch (message) {
      case UpdatePush():
        _checkUpdate();
        _events.add(UpdateOpened(isSignedIn: _session != null));
      case AlertPush():
        _openedAlert(message, startedApp: startedApp);
    }
  }

  void _openedAlert(AlertPush message, {required bool startedApp}) {
    if (_session == null) {
      _waiting = message;
      return;
    }
    // An alert that is open already would show what it was.
    ref.invalidate(alertProvider(message.alertId));
    _events.add(PushOpened(message, startedApp: startedApp));
  }
}
