import '../models/models.dart';
import '../services/api_client.dart';

/// Endpoints without a token (docs/11, Kimlik uçları). Screens use `AuthService`,
/// which also keeps the session up to date.
abstract interface class AuthRepository {
  Future<AuthResponse> register({
    required String displayName,
    required String email,
    required String password,
  });

  Future<AuthResponse> login({required String email, required String password});

  /// Ends the session of [refreshToken] at the backend, and push messages for
  /// [fcmToken].
  Future<void> logout({required String refreshToken, String? fcmToken});

  /// Succeeds whether the account exists or not.
  Future<void> forgotPassword(String email);

  Future<void> resetPassword({required String token, required String password});
}

class ApiAuthRepository implements AuthRepository {
  const ApiAuthRepository(this._client);

  final ApiClient _client;

  @override
  Future<AuthResponse> register({
    required String displayName,
    required String email,
    required String password,
  }) => _client.request(
    'POST',
    '/auth/register',
    AuthResponse.fromJson,
    body: {'display_name': displayName, 'email': email, 'password': password},
    public: true,
  );

  @override
  Future<AuthResponse> login({
    required String email,
    required String password,
  }) => _client.request(
    'POST',
    '/auth/login',
    AuthResponse.fromJson,
    body: {'email': email, 'password': password},
    public: true,
  );

  @override
  Future<void> logout({required String refreshToken, String? fcmToken}) =>
      _client.send(
        'POST',
        '/auth/logout',
        body: {'refresh_token': refreshToken, 'fcm_token': ?fcmToken},
        public: true,
      );

  @override
  Future<void> forgotPassword(String email) => _client.send(
    'POST',
    '/auth/forgot-password',
    body: {'email': email},
    public: true,
  );

  @override
  Future<void> resetPassword({
    required String token,
    required String password,
  }) => _client.send(
    'POST',
    '/auth/reset-password',
    body: {'token': token, 'password': password},
    public: true,
  );
}
