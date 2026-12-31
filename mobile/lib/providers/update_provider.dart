import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_version.dart';
import '../core/config.dart';
import '../services/download_page.dart';
import '../services/releases.dart';
import '../services/update_store.dart';
import 'app_providers.dart';

/// `main` supplies the one of GitHub. The fake API and tests have no releases.
final releasesProvider = Provider<Releases>((_) => const NoReleases());

/// `createAppContainer` supplies it, already open.
final updateStoreProvider = Provider<UpdateStore>(
  (_) => const UpdateStore(null),
);

final downloadPageProvider = Provider((_) => const DownloadPage());

/// The newest version of the app when it is newer than this one, otherwise `null`
/// (docs/12, Yeni sürüm bildirimi).
final updateProvider = NotifierProvider<UpdateController, AppVersion?>(
  UpdateController.new,
);

class UpdateController extends Notifier<AppVersion?> {
  static const _interval = Duration(days: 1);

  Future<void>? _running;

  UpdateStore get _store => ref.read(updateStoreProvider);

  @override
  AppVersion? build() {
    final latest = ref.watch(updateStoreProvider).latest;
    return latest == null ? null : _newer(AppVersion.parse(latest));
  }

  static AppVersion? _newer(AppVersion? latest) =>
      latest != null && latest > AppVersion.parse(appVersion)! ? latest : null;

  /// Looks at most once a day, whether it works or not. [now] is for a push about a new
  /// version.
  Future<void> check({bool now = false}) async {
    if (!now && !_isDue) return;
    await (_running ??= _check().whenComplete(() => _running = null));
  }

  bool get _isDue {
    final checked = _store.checked;
    if (checked == null) return true;
    final passed = ref.read(clockProvider)().difference(checked);
    // The clock of the phone may have been wrong.
    return passed.isNegative || passed >= _interval;
  }

  Future<void> _check() async {
    await _store.setChecked(ref.read(clockProvider)());
    final title = await ref.read(releasesProvider).latestTitle();
    if (title == null || !ref.mounted) return;
    final latest = AppVersion.ofRelease(title);
    state = _newer(latest);
    await _store.setLatest(latest?.toString());
  }
}
