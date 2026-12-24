import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;

import '../core/routes.dart';
import '../core/strings.dart';
import '../services/api_exception.dart';
import 'glass/glass_snackbar.dart';

/// Shows why an action failed, the same way on every screen (docs/05, Durumlar).
///
/// - 403: shows the message and calls [reload], so that the button of the lost
///   permission disappears.
/// - 404: the server is gone for this user, see [leaveToList].
///
/// Handle codes that belong to a form field, such as `pairing_code_invalid`, before
/// calling this. [context] has to be inside an `AppPage`.
void showApiError(
  BuildContext context,
  ApiException error, {
  VoidCallback? reload,
  String list = AppRoutes.servers,
}) {
  switch (error.code) {
    case ApiErrorCode.notFound:
      leaveToList(context, list);
    case ApiErrorCode.forbidden || ApiErrorCode.roleCeiling:
      showGlassSnackbar(context, error.message, kind: SnackbarKind.error);
      reload?.call();
    default:
      showGlassSnackbar(context, error.message, kind: SnackbarKind.error);
  }
}

/// Waits for `FormNotifier.submit` and returns whether the form was sent. An error that
/// belongs to no field is shown with [showApiError].
Future<bool> showFormResult(
  BuildContext context,
  Future<bool> result, {
  VoidCallback? reload,
}) async {
  try {
    return await result;
  } on ApiException catch (error) {
    if (context.mounted) showApiError(context, error, reload: reload);
    return false;
  }
}

/// Says that the user has no access any more and opens [list].
void leaveToList(BuildContext context, String list) {
  // Before the change of page: afterwards this context is gone. The message stays,
  // because the messenger is above all pages.
  showGlassSnackbar(context, Strings.errorNoAccess, kind: SnackbarKind.error);
  leaveFor(context, list);
}

/// The [ApiException] behind the error of a provider, or `null` when the error is a
/// mistake in the app.
ApiException? findApiException(Object error) => switch (error) {
  final ApiException known => known,
  // Riverpod wraps the error of a provider that another provider watches.
  ProviderException(:final exception) => findApiException(exception),
  _ => null,
};
