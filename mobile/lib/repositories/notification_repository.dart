import '../models/models.dart';
import '../services/api_client.dart';

/// The user's notifications, and how they want to receive them.
abstract interface class NotificationRepository {
  /// Newest first.
  Future<NotificationPage> notifications({String? cursor, int? limit});
  Future<void> markRead(String id);
  Future<void> markAllRead();

  Future<NotificationPreferences> preferences();
  Future<NotificationPreference> updateGeneralPreference(
    NotificationPreference preference,
  );
  Future<NotificationPreference> updateServerPreference(
    String serverId,
    NotificationPreference preference,
  );

  /// The server follows the general preference again.
  Future<void> deleteServerPreference(String serverId);

  /// Sends push messages for the user to this device.
  Future<void> registerDevice(String fcmToken);
}

class ApiNotificationRepository implements NotificationRepository {
  const ApiNotificationRepository(this._client);

  static const _preferences = '/me/notification-preferences';

  final ApiClient _client;

  @override
  Future<NotificationPage> notifications({String? cursor, int? limit}) =>
      _client.request(
        'GET',
        '/notifications',
        NotificationPage.fromJson,
        query: {'cursor': cursor, 'limit': limit},
      );

  @override
  Future<void> markRead(String id) =>
      _client.send('POST', '/notifications/$id/read');

  @override
  Future<void> markAllRead() => _client.send('POST', '/notifications/read-all');

  @override
  Future<NotificationPreferences> preferences() =>
      _client.request('GET', _preferences, NotificationPreferences.fromJson);

  @override
  Future<NotificationPreference> updateGeneralPreference(
    NotificationPreference preference,
  ) => _client.request(
    'PUT',
    _preferences,
    NotificationPreference.fromJson,
    body: preference.toJson(),
  );

  @override
  Future<NotificationPreference> updateServerPreference(
    String serverId,
    NotificationPreference preference,
  ) => _client.request(
    'PUT',
    '$_preferences/servers/$serverId',
    NotificationPreference.fromJson,
    body: preference.toJson(),
  );

  @override
  Future<void> deleteServerPreference(String serverId) =>
      _client.send('DELETE', '$_preferences/servers/$serverId');

  @override
  Future<void> registerDevice(String fcmToken) => _client.send(
    'POST',
    '/devices',
    body: {'fcm_token': fcmToken, 'platform': 'android'},
  );
}
