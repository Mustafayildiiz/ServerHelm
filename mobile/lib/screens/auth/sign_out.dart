import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/strings.dart';
import '../../providers/app_providers.dart';
import '../../widgets/widgets.dart';

/// Asks first, then signs out (17 and 22). The router goes on to the login screen.
Future<void> confirmSignOut(BuildContext context, WidgetRef ref) async {
  final confirmed = await showGlassDialog(
    context,
    title: Strings.signOutTitle,
    message: Strings.signOutText,
    confirmLabel: Strings.signOut,
  );
  if (confirmed && context.mounted) {
    await ref.read(authServiceProvider).signOut();
  }
}
