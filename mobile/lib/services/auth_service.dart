import '../models/models.dart';
import '../repositories/repositories.dart';
import 'api_exception.dart';
import 'session.dart';

/// Account actions that change the session. The router follows the session, so a screen
/// only has to call one of these and show an [ApiException].
class AuthService {
  const AuthService(
    this._session,
    this._repositories, {
    required this._deviceToken,
  });

  final SessionManager _session;
  final Repositories _repositories;

  /// Where push messages for the user go, `null` without push.
  final String? Function() _deviceToken;

  /// Signs the new user in, still with an unverified address.
  Future<void> register({
    required String displayName,
    required String email,
    required String password,
  }) async => _session.open(
    await _repositories.auth.register(
      displayName: displayName,
      email: email,
      password: password,
    ),
  );

  Future<void> login({required String email, required String password}) async =>
      _session.open(
        await _repositories.auth.login(email: email, password: password),
      );

  /// Signs out on this device at once, also without a connection. The backend is told
  /// afterwards; the device token stops push messages to this device.
  Future<void> signOut() async {
    // Forgotten as soon as the session is closed.
    final fcmToken = _deviceToken();
    final refreshToken = _session.close();
    if (refreshToken == null) return;
    try {
      await _repositories.auth.logout(
        refreshToken: refreshToken,
        fcmToken: fcmToken,
      );
    } on ApiException {
      // The user is signed out here. The token ends by itself after 30 days.
    }
  }

  /// Sets a new password with the token of a reset link. All sessions of that account
  /// end; whoever is signed in on this device has to sign in again (docs/05, 20).
  Future<void> resetPassword({
    required String token,
    required String password,
  }) async {
    await _repositories.auth.resetPassword(token: token, password: password);
    await signOut();
  }

  Future<void> verifyEmail(String code) =>
      _changeUser((account) => account.verifyEmail(code));

  /// Corrects the address of an unverified account and sends a new code to it.
  Future<void> changeEmail(String email) =>
      _changeUser((account) => account.changeEmail(email));

  Future<void> updateDisplayName(String displayName) =>
      _changeUser((account) => account.updateDisplayName(displayName));

  /// Fetches changes made on another device. An error does not matter: the stored user
  /// stays, or the session has ended.
  Future<void> syncUser() async {
    if (_session.credentials == null) return;
    try {
      await _changeUser((account) => account.me());
    } on ApiException {
      // See above.
    }
  }

  /// Deletes the account for good and signs out on this device. The backend has ended the
  /// session and forgotten the device already.
  Future<void> deleteAccount(String password) async {
    await _repositories.account.delete(password);
    _session.close(SessionEndReason.accountDeleted);
  }

  Future<void> _changeUser(
    Future<User> Function(AccountRepository account) call,
  ) async {
    final session = _session.credentials;
    final user = await call(_repositories.account);
    if (session != null) await _session.updateUser(session.sessionId, user);
  }
}
