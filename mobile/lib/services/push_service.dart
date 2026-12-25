/// A push message about an alert (docs/11, FCM iletisi).
class PushMessage {
  const PushMessage({
    required this.title,
    required this.body,
    required this.alertId,
  });

  final String title;
  final String body;
  final String alertId;
}

/// Receives push messages. Tests replace it.
///
/// A device token lets others send messages to this phone. Never log one.
abstract interface class PushService {
  /// Connects to the push service. False when this build has none; then nothing else may
  /// be called.
  Future<bool> start();

  /// The token of this device. Creates one if needed.
  Future<String?> token();

  /// A new token of this device, which replaces the old one.
  Stream<String> get newTokens;

  /// Makes the token useless, so that nothing is sent to this device any more.
  Future<void> deleteToken();

  /// Messages that arrive while the app is open. Android does not show them.
  Stream<PushMessage> get received;

  /// Messages that were tapped while the app was in the background.
  Stream<PushMessage> get opened;

  /// The message whose tap started the app.
  Future<PushMessage?> launchMessage();
}

/// For the fake API and tests: there is no push.
class NoPushService implements PushService {
  const NoPushService();

  @override
  Future<bool> start() async => false;

  @override
  Future<String?> token() async => null;

  @override
  Stream<String> get newTokens => const Stream.empty();

  @override
  Future<void> deleteToken() async {}

  @override
  Stream<PushMessage> get received => const Stream.empty();

  @override
  Stream<PushMessage> get opened => const Stream.empty();

  @override
  Future<PushMessage?> launchMessage() async => null;
}

/// Reads the parts of a message, `null` when it is not about an alert.
PushMessage? parsePush({
  required String? title,
  required String? body,
  required Map<String, Object?> data,
}) {
  // It becomes a part of a path.
  final alertId = data['alert_id'];
  if (data['type'] != 'alert' ||
      alertId is! String ||
      !_uuid.hasMatch(alertId)) {
    return null;
  }
  return PushMessage(title: title ?? '', body: body ?? '', alertId: alertId);
}

final _uuid = RegExp(
  r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
  caseSensitive: false,
);
