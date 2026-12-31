import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/strings.dart';
import '../../providers/info_providers.dart';
import '../../widgets/widgets.dart';

/// Opens [link] in another app. If there is none, a message shows [address], or the link
/// itself.
Future<void> openOutside(
  BuildContext context,
  WidgetRef ref,
  String link, {
  String? address,
}) async {
  if (await ref.read(outsideProvider).open(link) || !context.mounted) return;
  showGlassSnackbar(
    context,
    Strings.openFailed(address ?? link),
    kind: SnackbarKind.error,
  );
}

/// Starts a mail to the support. It names the versions and nothing about the user or the
/// servers; the user sees all of it before sending.
Future<void> writeToSupport(
  BuildContext context,
  WidgetRef ref,
  String address,
) async {
  final android = await ref.read(outsideProvider).androidVersion();
  if (!context.mounted) return;
  final body = [
    '\n\n',
    Strings.version(appVersion),
    if (android != null) 'Android $android',
  ].join('\n');
  await openOutside(
    context,
    ref,
    'mailto:$address'
    '?subject=${Uri.encodeComponent(Strings.supportSubject)}'
    '&body=${Uri.encodeComponent(body)}',
    address: address,
  );
}
