import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/strings.dart';
import '../core/wait.dart';
import '../services/api_exception.dart';
import '../services/email_app.dart';
import 'app_providers.dart';
import 'form_notifier.dart';

/// Names of the form fields in docs/11.
abstract final class AuthFields {
  static const displayName = 'display_name';
  static const email = 'email';
  static const password = 'password';
  static const code = 'code';
}

/// The backend sends one mail per minute.
const _mailWait = Duration(seconds: 60);

// Checks of docs/18, Alan doğrulama. Lengths are counted like in the backend.

final _email = RegExp(r'^[^\s@]+@[^\s@.]+(\.[^\s@.]+)+$');

String? validateEmail(String value) =>
    value.length <= 254 && _email.hasMatch(value) ? null : Strings.errorEmail;

bool isPasswordLongEnough(String value) => value.runes.length >= 10;

String? validatePassword(String value) {
  if (!isPasswordLongEnough(value)) return Strings.errorPasswordShort;
  return value.runes.length > 128 ? Strings.errorPasswordLong : null;
}

String? validateDisplayName(String value) =>
    value.isEmpty || value.runes.length > 80 ? Strings.errorDisplayName : null;

// 1. Login.

typedef LoginValues = ({String email, String password});

final loginProvider = NotifierProvider.autoDispose<LoginNotifier, FormStatus>(
  LoginNotifier.new,
);

class LoginNotifier extends FormNotifier<LoginValues> {
  @override
  Set<String> get fields => const {AuthFields.email, AuthFields.password};

  @override
  Map<String, String> validate(LoginValues values) => {
    AuthFields.email: ?validateEmail(values.email),
    AuthFields.password: ?validatePassword(values.password),
  };

  @override
  Future<void> send(LoginValues values) => ref
      .read(authServiceProvider)
      .login(email: values.email, password: values.password);

  @override
  Map<String, String> fieldErrors(ApiException error) =>
      error.code == ApiErrorCode.invalidCredentials
      ? {AuthFields.password: error.message}
      : super.fieldErrors(error);

  /// "E-posta veya parola hatalı." is about both fields.
  @override
  void change(LoginValues values, String field) =>
      super.change(values, AuthFields.password);
}

// 2. Register.

typedef RegisterValues = ({String displayName, String email, String password});

final registerProvider =
    NotifierProvider.autoDispose<RegisterNotifier, FormStatus>(
      RegisterNotifier.new,
    );

class RegisterNotifier extends FormNotifier<RegisterValues> {
  @override
  Set<String> get fields => const {
    AuthFields.displayName,
    AuthFields.email,
    AuthFields.password,
  };

  @override
  Map<String, String> validate(RegisterValues values) => {
    AuthFields.displayName: ?validateDisplayName(values.displayName),
    AuthFields.email: ?validateEmail(values.email),
    AuthFields.password: ?validatePassword(values.password),
  };

  @override
  Future<void> send(RegisterValues values) async {
    // The new session closes this screen, maybe before the call below returns.
    final codeWait = ref.read(_codeWaitProvider.notifier);
    await ref
        .read(authServiceProvider)
        .register(
          displayName: values.displayName,
          email: values.email,
          password: values.password,
        );
    codeWait.start(_mailWait);
  }

  @override
  Map<String, String> fieldErrors(ApiException error) =>
      error.code == ApiErrorCode.emailTaken
      ? {AuthFields.email: error.message}
      : super.fieldErrors(error);
}

// 18 and 19. Reset link.

/// Address for the reset link. Login, 18 and 19 hand it over here, because a route must
/// not hold it.
final resetEmailProvider = NotifierProvider<ResetEmail, String>(ResetEmail.new);

class ResetEmail extends Notifier<String> {
  @override
  String build() => '';

  void set(String email) => state = email;
}

final forgotPasswordProvider =
    NotifierProvider.autoDispose<ForgotPasswordNotifier, FormStatus>(
      ForgotPasswordNotifier.new,
    );

class ForgotPasswordNotifier extends FormNotifier<String> {
  @override
  Set<String> get fields => const {AuthFields.email};

  @override
  Map<String, String> validate(String values) => {
    AuthFields.email: ?validateEmail(values),
  };

  @override
  Future<void> send(String values) async {
    await ref.read(repositoriesProvider).auth.forgotPassword(values);
    if (ref.mounted) ref.read(resetEmailProvider.notifier).set(values);
  }

  /// The user can come back from 19 to correct the address.
  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

/// "Tekrar gönder" on 19, which opens right after a mail was sent.
final resendLinkProvider =
    NotifierProvider.autoDispose<ResendLinkNotifier, FormStatus>(
      ResendLinkNotifier.new,
    );

class ResendLinkNotifier extends FormNotifier<void> {
  @override
  FormStatus build() => statusAfterSuccess;

  @override
  Set<String> get fields => const {};

  @override
  Future<void> send(void values) => ref
      .read(repositoriesProvider)
      .auth
      .forgotPassword(ref.read(resetEmailProvider));

  @override
  FormStatus get statusAfterSuccess =>
      FormStatus(wait: Wait(ref.read(clockProvider)(), _mailWait));
}

final emailAppProvider = Provider((_) => const EmailApp());

/// Whether the phone has an app that 19 can open.
final hasEmailAppProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(emailAppProvider).isAvailable(),
);

// 20. New password.

final resetPasswordProvider =
    NotifierProvider.autoDispose<ResetPasswordNotifier, FormStatus>(
      ResetPasswordNotifier.new,
    );

class ResetPasswordNotifier extends FormNotifier<String> {
  @override
  Set<String> get fields => const {AuthFields.password};

  @override
  Map<String, String> validate(String values) => {
    AuthFields.password: ?validatePassword(values),
  };

  @override
  Future<void> send(String values) async {
    final auth = ref.read(authServiceProvider);
    final links = ref.read(appLinksProvider);
    final token = links.resetToken.value;
    // Without a token the screen shows no form.
    if (token == null) return;

    // A second link may arrive in the meantime. Its token stays.
    void forgetToken() {
      if (links.resetToken.value == token) links.clearResetToken();
    }

    try {
      await auth.resetPassword(token: token, password: values);
    } on ApiException catch (error) {
      if (error.code == ApiErrorCode.resetLinkInvalid) forgetToken();
      rethrow;
    }
    forgetToken();
  }

  /// Without a token the screen shows "Bağlantının süresi doldu".
  @override
  bool explains(ApiException error) =>
      error.code == ApiErrorCode.resetLinkInvalid &&
      ref.read(resetTokenProvider) == null;
}

// 17 and 22. Delete the account.

final deleteAccountProvider =
    NotifierProvider.autoDispose<AccountDeleter, FormStatus>(
      AccountDeleter.new,
    );

class AccountDeleter extends FormNotifier<String> {
  /// Not a field: the sheet shows a box with a way to the servers instead.
  static const ownedServers = 'owned_servers';

  @override
  Set<String> get fields => const {AuthFields.password};

  @override
  Future<void> send(String values) =>
      ref.read(authServiceProvider).deleteAccount(values);

  /// Every message stays in the sheet: a snackbar would be behind it.
  @override
  Map<String, String> fieldErrors(ApiException error) => {
    error.code == ApiErrorCode.ownedServersExist
            ? ownedServers
            : AuthFields.password:
        error.message,
  };
}

// 22. Verify the address.

final verifyEmailProvider =
    NotifierProvider.autoDispose<VerifyEmailNotifier, FormStatus>(
      VerifyEmailNotifier.new,
    );

class VerifyEmailNotifier extends FormNotifier<String> {
  @override
  Set<String> get fields => const {AuthFields.code};

  @override
  Future<void> send(String values) =>
      ref.read(authServiceProvider).verifyEmail(values);

  @override
  Map<String, String> fieldErrors(ApiException error) => switch (error.code) {
    ApiErrorCode.codeIncorrect => {AuthFields.code: error.message},
    // The rest of the documented message is the button "Yeni kod iste".
    ApiErrorCode.codeExpired => {AuthFields.code: Strings.codeExpired},
    _ => super.fieldErrors(error),
  };
}

/// When the next verification code can be sent. It lives outside of 22, because
/// registration sends the first one. The user is kept with it: another account on this
/// phone does not have to wait.
final _codeWaitProvider =
    NotifierProvider<_CodeWait, ({String? userId, Wait wait})?>(_CodeWait.new);

class _CodeWait extends Notifier<({String? userId, Wait wait})?> {
  @override
  ({String? userId, Wait wait})? build() => null;

  void start(Duration time) => state = (
    userId: ref.read(currentUserProvider)?.id,
    wait: Wait(ref.read(clockProvider)(), time),
  );
}

final codeWaitProvider = Provider<Wait?>((ref) {
  final last = ref.watch(_codeWaitProvider);
  final userId = ref.watch(currentUserProvider.select((user) => user?.id));
  return last?.userId == userId ? last?.wait : null;
});

/// The backend counts both ways to get a code together, so they share one wait.
abstract class _CodeSender<T> extends FormNotifier<T> {
  @override
  Wait? get wait => ref.read(codeWaitProvider);

  @override
  void startWait(Duration time) =>
      ref.read(_codeWaitProvider.notifier).start(time);

  Future<void> request(T values);

  @override
  Future<void> send(T values) async {
    final codeWait = ref.read(_codeWaitProvider.notifier);
    final auth = ref.read(authServiceProvider);
    try {
      await request(values);
    } on ApiException catch (error) {
      // Verified on another device. The new state of the user leads on to 23.
      if (error.code == ApiErrorCode.emailAlreadyVerified) {
        unawaited(auth.syncUser());
      }
      rethrow;
    }
    codeWait.start(_mailWait);
  }
}

/// "Kodu tekrar gönder" and "Yeni kod iste".
final resendCodeProvider =
    NotifierProvider.autoDispose<ResendCodeNotifier, FormStatus>(
      ResendCodeNotifier.new,
    );

class ResendCodeNotifier extends _CodeSender<void> {
  @override
  Set<String> get fields => const {};

  @override
  Future<void> request(void values) =>
      ref.read(repositoriesProvider).account.resendVerification();

  @override
  FormStatus get statusAfterSuccess => const FormStatus();
}

/// Sheet "E-posta adresini değiştir".
final changeEmailProvider =
    NotifierProvider.autoDispose<ChangeEmailNotifier, FormStatus>(
      ChangeEmailNotifier.new,
    );

class ChangeEmailNotifier extends _CodeSender<String> {
  @override
  Set<String> get fields => const {AuthFields.email};

  @override
  Map<String, String> validate(String values) => {
    AuthFields.email: ?validateEmail(values),
  };

  @override
  Future<void> request(String values) =>
      ref.read(authServiceProvider).changeEmail(values);

  /// Every message goes below the only field: a snackbar would be behind the sheet.
  @override
  Map<String, String> fieldErrors(ApiException error) {
    final own = super.fieldErrors(error);
    return own.isEmpty ? {AuthFields.email: error.message} : own;
  }
}
