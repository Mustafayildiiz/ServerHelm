import 'dart:async';

import 'package:serverhelm/services/notification_permission.dart';
import 'package:serverhelm/services/push_service.dart';

/// Firebase for tests. A deleted token is replaced by a new one when it is asked for.
class FakePush implements PushService {
  FakePush({this.available = true, this.launch});

  /// Whether the app was built with `google-services.json`.
  final bool available;

  /// The message whose tap starts the app.
  final PushMessage? launch;

  final _tokens = StreamController<String>.broadcast();
  final _received = StreamController<PushMessage>.broadcast();
  final _opened = StreamController<PushMessage>.broadcast();
  int _created = 0;

  /// The token that exists now, if any.
  String? current;

  /// The topics whose messages reach the current token.
  final topics = <String>{};

  /// Answers instead of [subscribe], for example with an error.
  Future<void> Function()? onSubscribe;

  /// Everything that was called, in order.
  final calls = <String>[];

  /// Answers instead of [token], for example with an error.
  Future<String?> Function()? onToken;

  /// Google gives the phone another token.
  void renew(String token) {
    topics.clear();
    _tokens.add(current = token);
  }

  void receive(PushMessage message) => _received.add(message);
  void open(PushMessage message) => _opened.add(message);

  @override
  Future<bool> start() async {
    calls.add('start');
    return available;
  }

  @override
  Future<String?> token() async {
    calls.add('token');
    if (onToken case final answer?) return answer();
    return current ??= 'test-device-${++_created}';
  }

  @override
  Stream<String> get newTokens => _tokens.stream;

  @override
  Future<void> deleteToken() async {
    calls.add('deleteToken');
    current = null;
    topics.clear();
  }

  @override
  Future<void> subscribe(String topic) async {
    calls.add('subscribe');
    await onSubscribe?.call();
    topics.add(topic);
  }

  @override
  Future<void> unsubscribe(String topic) async {
    calls.add('unsubscribe');
    topics.remove(topic);
  }

  @override
  Stream<PushMessage> get received => _received.stream;

  @override
  Stream<PushMessage> get opened => _opened.stream;

  @override
  Future<PushMessage?> launchMessage() async => launch;
}

/// The permission of Android to show notifications.
class FakePermission implements NotificationPermission {
  FakePermission({this.allowed = true, this.grants = true});

  /// Whether the app may show notifications now.
  bool allowed;

  /// What the user answers when asked.
  bool grants;

  int questions = 0;
  int settingsOpened = 0;

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Future<bool> ask() async {
    questions++;
    return allowed = allowed || grants;
  }

  @override
  Future<bool> openSettings() async {
    settingsOpened++;
    return true;
  }
}
