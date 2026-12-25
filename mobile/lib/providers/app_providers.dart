import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/repositories.dart';
import '../services/app_links.dart';
import '../services/auth_service.dart';
import '../services/session.dart';

/// The parts that live as long as the app. `createAppContainer` supplies them.
final sessionManagerProvider = Provider<SessionManager>(_notSupplied);
final appLinksProvider = Provider<AppLinks>(_notSupplied);
final repositoryFactoryProvider = Provider<Repositories Function()>(
  _notSupplied,
);

/// The current time. Tests replace it.
final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// Whether somebody is signed in, and who.
final sessionProvider = Provider<SessionState>(
  (ref) => _listen(ref, ref.watch(sessionManagerProvider).state),
);

/// The signed-in user, `null` when signed out.
final currentUserProvider = Provider(
  (ref) => switch (ref.watch(sessionProvider)) {
    SignedIn(:final user) => user,
    SignedOut() => null,
  },
);

final _sessionIdProvider = Provider(
  (ref) => switch (ref.watch(sessionProvider)) {
    SignedIn(:final id) => id,
    SignedOut() => null,
  },
);

/// Access to the data. Every sign-in and sign-out creates new repositories, so a
/// provider that watches this one can never show data of another user.
final repositoriesProvider = Provider<Repositories>((ref) {
  ref.watch(_sessionIdProvider);
  return ref.watch(repositoryFactoryProvider)();
});

final authServiceProvider = Provider(
  (ref) => AuthService(
    ref.watch(sessionManagerProvider),
    ref.watch(repositoriesProvider),
    deviceToken: () => ref.read(deviceTokenProvider),
  ),
);

/// The token that the backend sends push messages for the signed-in user to. Signing out
/// takes it back. Never log it.
final deviceTokenProvider = NotifierProvider<DeviceToken, String?>(
  DeviceToken.new,
);

class DeviceToken extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String token) => state = token;
  void clear() => state = null;
}

/// See [AppLinks.inviteCode].
final inviteCodeProvider = Provider<String?>(
  (ref) => _listen(ref, ref.watch(appLinksProvider).inviteCode),
);

/// See [AppLinks.resetToken].
final resetTokenProvider = Provider<String?>(
  (ref) => _listen(ref, ref.watch(appLinksProvider).resetToken),
);

Never _notSupplied(Ref ref) =>
    throw StateError('Create the container with createAppContainer');

T _listen<T>(Ref ref, ValueListenable<T> source) {
  source.addListener(ref.invalidateSelf);
  ref.onDispose(() => source.removeListener(ref.invalidateSelf));
  return source.value;
}
