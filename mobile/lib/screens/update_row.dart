import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_version.dart';
import '../core/strings.dart';
import '../core/theme/theme.dart';
import '../providers/update_provider.dart';
import '../services/download_page.dart';
import '../widgets/widgets.dart';

/// Opens the APK of the newest version in the browser, or says that it did not work.
Future<void> openDownload(BuildContext context, DownloadPage page) async {
  if (await page.open() || !context.mounted) return;
  showGlassSnackbar(context, Strings.downloadFailed, kind: SnackbarKind.error);
}

/// There is a newer version of the app. Shown on the overview and in the settings.
class UpdateRow extends ConsumerWidget {
  const UpdateRow.overview(this.version, {super.key}) : _isOverview = true;
  const UpdateRow.settings(this.version, {super.key}) : _isOverview = false;

  final AppVersion version;
  final bool _isOverview;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListGroup(
    children: [
      SettingRow(
        icon: AppIcons.download,
        label: _isOverview
            ? Strings.newVersion('$version')
            : Strings.newVersionSetting('$version'),
        description: _isOverview ? Strings.newVersionText : null,
        onTap: () =>
            unawaited(openDownload(context, ref.read(downloadPageProvider))),
      ),
    ],
  );
}
