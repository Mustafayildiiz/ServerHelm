import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../services/session.dart';
import 'home_widgets.dart';
import 'widget_updater.dart';

/// Tests replace it.
final homeWidgetsProvider = Provider((_) => const HomeWidgets());

final widgetUpdaterProvider = Provider(
  (ref) => WidgetUpdater(
    session: ref.watch(sessionManagerProvider),
    repositories: () => ref.read(repositoriesProvider),
    widgets: ref.watch(homeWidgetsProvider),
    now: ref.watch(clockProvider),
  ),
);

/// Does the work of the widgets in this engine: that of the app or of the job.
class WidgetWorker implements HomeWidgetWork {
  WidgetWorker(this._container, {this._onOpen});

  final ProviderContainer _container;
  final VoidCallback? _onOpen;
  late final SessionManager _session = _container.read(sessionManagerProvider);

  /// The sign-in that the widgets show.
  String? _signInId;

  HomeWidgets get _widgets => _container.read(homeWidgetsProvider);
  WidgetUpdater get _updater => _container.read(widgetUpdaterProvider);

  Future<void> serve() {
    _signInId = _session.signInId;
    _session.state.addListener(_followSession);
    return _widgets.serve(this);
  }

  void dispose() => _session.state.removeListener(_followSession);

  /// Nothing of an ended session stays on the home screen, whatever ended it.
  void _followSession() {
    final signInId = _session.signInId;
    if (signInId == _signInId) return;
    final ended = _signInId;
    _signInId = signInId;
    if (ended != null) unawaited(_widgets.clear(ended));
    if (signInId != null) unawaited(update());
  }

  @override
  Future<void> update() => _updater.update();

  @override
  Future<void> start({
    required String serverId,
    required String serviceId,
    required String key,
  }) => _updater.start(serviceId: serviceId, key: key);

  @override
  void open() => _onOpen?.call();
}
