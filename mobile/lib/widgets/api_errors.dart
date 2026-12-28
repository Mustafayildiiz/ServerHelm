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

/// Waits for a change of something that belongs to a server, such as a member, an invite
/// or an alert, and returns whether it worked. [reload] is called when the error says
/// that the screen shows something old.
///
/// A `not_found` may mean that only that one thing is gone. So the screen loads again
/// and leaves by itself if it is the server.
Future<bool> showChangeResult(
  BuildContext context,
  Future<bool> result, {
  required VoidCallback reload,
}) async {
  try {
    return await result;
  } on ApiException catch (error) {
    if (context.mounted) showChangeError(context, error, reload: reload);
    return false;
  }
}

/// Shows why a change failed, see [showChangeResult].
void showChangeError(
  BuildContext context,
  ApiException error, {
  required VoidCallback reload,
}) {
  showGlassSnackbar(context, error.message, kind: SnackbarKind.error);
  if (const {
    ApiErrorCode.notFound,
    ApiErrorCode.forbidden,
    ApiErrorCode.roleCeiling,
    ApiErrorCode.permissionCeiling,
    ApiErrorCode.ownerProtected,
    ApiErrorCode.alertAlreadyResolved,
  }.contains(error.code)) {
    reload();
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
