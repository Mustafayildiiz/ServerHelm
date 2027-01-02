import '../models/models.dart';
import '../services/api_client.dart';

/// The signed-in user's own account. Calls that change the user go through
/// `AuthService`, which also updates the session.
abstract interface class AccountRepository {
  Future<User> me();
  Future<User> verifyEmail(String code);
  Future<void> resendVerification();

  /// Changes the address of an unverified account and sends a new code.
  Future<User> changeEmail(String email);
  Future<User> updateDisplayName(String displayName);

  /// Ends all other sessions of the user.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  /// Deletes the account for good, and with it every session.
  Future<void> delete(String password);
}

class ApiAccountRepository implements AccountRepository {
  const ApiAccountRepository(this._client);

  final ApiClient _client;

  @override
  Future<User> me() => _client.request('GET', '/me', User.fromJson);

  @override
  Future<User> verifyEmail(String code) => _client.request(
    'POST',
    '/auth/verify-email',
    User.fromJson,
    body: {'code': code},
  );

  @override
  Future<void> resendVerification() =>
      _client.send('POST', '/auth/resend-verification');

  @override
  Future<User> changeEmail(String email) => _client.request(
    'PATCH',
    '/me/email',
    User.fromJson,
    body: {'email': email},
  );

  @override
  Future<User> updateDisplayName(String displayName) => _client.request(
    'PATCH',
    '/me',
    User.fromJson,
    body: {'display_name': displayName},
  );

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) => _client.send(
    'POST',
    '/me/password',
    body: {'current_password': currentPassword, 'new_password': newPassword},
  );

  @override
  Future<void> delete(String password) =>
      _client.send('POST', '/me/delete', body: {'password': password});
}
