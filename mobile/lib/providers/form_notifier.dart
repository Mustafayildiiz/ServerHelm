import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/wait.dart';
import '../services/api_exception.dart';
import '../services/session.dart';
import 'app_providers.dart';

/// What a form shows besides the typed values.
@immutable
class FormStatus {
  const FormStatus({this.busy = false, this.errors = const {}, this.wait});

  /// The request runs. The button spins and the fields are locked.
  final bool busy;

  /// Messages per field. The keys are the names of docs/11.
  final Map<String, String> errors;

  /// Keeps the button closed after a 429.
  final Wait? wait;
}

/// Rules of every form (docs/17, Form). [T] holds the typed values; they stay in the
/// text controllers of the screen.
///
/// Use `ref.read` in a subclass, never `ref.watch`: a rebuild would replace the
/// notifier while its request runs.
abstract class FormNotifier<T> extends Notifier<FormStatus> {
  bool _submitted = false;

  /// Messages of the backend. They stay until their field changes.
  Map<String, String> _refused = const {};

  @override
  FormStatus build() => const FormStatus();

  /// Names of the fields the form shows. A message for another one goes to a snackbar.
  Set<String> get fields;

  /// Messages for values that the backend would refuse, per field.
  Map<String, String> validate(T values) => const {};

  Future<void> send(T values);

  /// Messages of [error] that belong to a field.
  Map<String, String> fieldErrors(ApiException error) => {
    for (final MapEntry(key: field, value: message) in error.fields.entries)
      if (fields.contains(field)) field: message,
  };

  /// Whether the screen explains [error] in its own way, without a message.
  bool explains(ApiException error) => false;

  /// A sent form stays locked, because most screens close now. One that stays open
  /// returns another status.
  FormStatus get statusAfterSuccess => const FormStatus(busy: true);

  /// The running wait, if any.
  Wait? get wait => state.wait;

  /// Keeps the button closed for [time].
  void startWait(Duration time) => state = FormStatus(
    busy: state.busy,
    errors: state.errors,
    wait: Wait(_now, time),
  );

  DateTime get _now => ref.read(clockProvider)();

  /// Call it when the user changes [field]. Errors appear with the first [submit].
  void change(T values, String field) {
    if (!_submitted || state.busy) return;
    _refused = {..._refused}..remove(field);
    state = FormStatus(
      errors: {..._refused, ...validate(values)},
      wait: state.wait,
    );
  }

  /// Sends the form once and returns whether that worked. Throws an [ApiException] that
  /// the screen has to show in a snackbar.
  Future<bool> submit(T values) async {
    if (state.busy || !(wait?.isOver(_now) ?? true)) return false;
    _submitted = true;
    _refused = const {};
    final errors = validate(values);
    state = FormStatus(busy: errors.isEmpty, errors: errors);
    if (errors.isNotEmpty) return false;

    final wasSignedIn = ref.read(sessionProvider) is SignedIn;
    try {
      await send(values);
      if (ref.mounted) state = statusAfterSuccess;
      return true;
    } on ApiException catch (error) {
      if (!ref.mounted) return false;
      // The session is over: the login screen says why.
      if (wasSignedIn && ref.read(sessionProvider) is SignedOut) return false;

      _refused = fieldErrors(error);
      state = FormStatus(errors: _refused);
      if (error.retryAfter case final time?) startWait(time);
      if (_refused.isNotEmpty || explains(error)) return false;
      rethrow;
    }
  }
}
