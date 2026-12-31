import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'push_service.dart';

/// Push messages of Firebase Cloud Messaging.
///
/// Its settings come from `google-services.json` at build time (docs/12). A build without
/// that file has no push and no error.
///
/// Android shows a message by itself while the app is not open, in the channel that
/// `MainActivity.kt` creates. That is why there is no handler for the background.
class FirebasePushService implements PushService {
  const FirebasePushService();

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  @override
  Future<bool> start() async {
    try {
      await Firebase.initializeApp();
      return true;
    } on Object {
      // Without the settings this is a PlatformException or a FirebaseException, and the
      // app works without push in any case.
      return false;
    }
  }

  // The backend sends to tokens (docs/11, `fcm_token`). The installation ids that replace
  // them in this package would need another field there.

  @override
  // ignore: deprecated_member_use
  Future<String?> token() => _messaging.getToken();

  @override
  // ignore: deprecated_member_use
  Stream<String> get newTokens => _messaging.onTokenRefresh;

  @override
  // ignore: deprecated_member_use
  Future<void> deleteToken() => _messaging.deleteToken();

  @override
  Future<void> subscribe(String topic) => _messaging.subscribeToTopic(topic);

  @override
  Future<void> unsubscribe(String topic) =>
      _messaging.unsubscribeFromTopic(topic);

  @override
  Stream<PushMessage> get received => _known(FirebaseMessaging.onMessage);

  @override
  Stream<PushMessage> get opened =>
      _known(FirebaseMessaging.onMessageOpenedApp);

  @override
  Future<PushMessage?> launchMessage() async {
    final message = await _messaging.getInitialMessage();
    return message == null ? null : _parse(message);
  }

  static Stream<PushMessage> _known(Stream<RemoteMessage> messages) =>
      messages.map(_parse).where((message) => message != null).cast();

  static PushMessage? _parse(RemoteMessage message) => parsePush(
    title: message.notification?.title,
    body: message.notification?.body,
    data: message.data,
  );
}
