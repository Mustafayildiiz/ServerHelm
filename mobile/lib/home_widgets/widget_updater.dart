import 'dart:async';

import '../models/models.dart';
import '../repositories/repositories.dart';
import '../services/api_exception.dart';
import '../services/session.dart';
import 'home_widgets.dart';
import 'widget_views.dart';

/// Loads what the widgets show, and runs "Başlat" (docs/17, Ana ekran widget'ları).
///
/// It works the same in the app and in the background job. A failed update changes
/// nothing: the widgets keep their values with the time of those.
class WidgetUpdater {
  WidgetUpdater({
    required this._session,
    required this._repositories,
    this._widgets = const HomeWidgets(),
    this._now = DateTime.now,
    this._pause = _wait,
  });

  /// How long a start is followed, and how often it is asked for.
  static const _followed = Duration(seconds: 60);
  static const _interval = Duration(seconds: 2);

  final SessionManager _session;
  final Repositories Function() _repositories;
  final HomeWidgets _widgets;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _pause;

  /// Updates run one after the other, so that an older answer never comes last.
  Future<void> _last = Future.value();

  static Future<void> _wait(Duration time) => Future.delayed(time);

  Future<void> update({String? failed}) {
    final result = _last.then((_) => _update(failed));
    _last = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _update(String? failed) async {
    final widgets = await _widgets.list();
    if (widgets.isEmpty) return;
    final signInId = _session.signInId;
    if (signInId == null) {
      // It may be readable the next time.
      if (!_session.isUnreadable) await _widgets.clear();
      return;
    }
    final Map<int, WidgetView> views;
    try {
      views = await _load(widgets, failed);
    } on ApiException catch (error) {
      if (_session.signInId == null ||
          error.code == ApiErrorCode.emailNotVerified) {
        await _widgets.clear(_session.signInId == null ? signInId : null);
      }
      return;
    }
    // Signed out in the meantime, maybe in the app while this is the job.
    if (_session.signInId != signInId || !await _session.isStored()) {
      await _widgets.clear(signInId);
      return;
    }
    await _widgets.save(signInId, views);
  }

  Future<Map<int, WidgetView>> _load(
    List<HomeWidget> widgets,
    String? failed,
  ) async {
    final repositories = _repositories();
    final hasAlerts = widgets.any(
      (widget) => widget.kind == HomeWidgetKind.alerts,
    );
    final (servers, alerts) =
        await (
          repositories.servers.servers(),
          hasAlerts
              ? repositories.alerts.alerts(
                  statuses: {AlertStatus.open, AlertStatus.acknowledged},
                  limit: 1,
                )
              : Future<Paged<Alert>?>.value(),
        ).wait.onError<ParallelWaitError<Object?, Object?>>(
          (error, _) => throw _first(error),
        );
    final byId = {for (final server in servers) server.id: server};
    final services = <String, List<Service>>{};
    for (final widget in widgets) {
      final server = byId[widget.serverId];
      if (widget.kind != HomeWidgetKind.services ||
          server == null ||
          !server.can(Capability.serviceView) ||
          services.containsKey(server.id)) {
        continue;
      }
      try {
        services[server.id] = await repositories.services.services(server.id);
      } on ApiException {
        // The widgets of the other servers can still be right.
        if (_session.signInId == null) rethrow;
      }
    }
    final now = _now();
    return {
      for (final widget in widgets)
        // ignore: use_null_aware_elements, `?` would hide which widgets are left out.
        if (switch (widget.kind) {
              HomeWidgetKind.alerts => alertsView(
                servers,
                alerts?.items ?? const [],
                now,
              ),
              // Not chosen yet.
              _ when widget.serverId == null => null,
              HomeWidgetKind.server => switch (byId[widget.serverId]) {
                final server? => serverView(server, now),
                null => noAccessView(),
              },
              HomeWidgetKind.services => switch (byId[widget.serverId]) {
                final server? when server.can(Capability.serviceView) =>
                  switch (services[server.id]) {
                    final services? => servicesView(
                      server,
                      widget.services,
                      services,
                      failed: failed,
                    ),
                    null => null,
                  },
                _ => noAccessView(),
              },
            }
            case final view?)
          widget.id: view,
    };
  }

  static Object _first(ParallelWaitError<Object?, Object?> error) =>
      switch (error.errors) {
        (final AsyncError first?, _) => first.error,
        (_, final AsyncError second?) => second.error,
        _ => error,
      };

  /// Starts a service and follows the command for a minute. Repeating the request with the
  /// same [key] cannot start it twice.
  Future<void> start({required String serviceId, required String key}) async {
    var hasFailed = false;
    if (_session.signInId != null) {
      try {
        hasFailed = await _start(serviceId, key);
      } on ApiException catch (error) {
        // Not allowed any more, gone, or already running: the update shows it.
        hasFailed = !const {403, 404, 409}.contains(error.statusCode);
      }
    }
    await _widgets.endStart(serviceId);
    await update(failed: hasFailed ? serviceId : null);
  }

  Future<bool> _start(String serviceId, String key) async {
    final services = _repositories().services;
    Future<Command> request() =>
        services.run(serviceId, CommandAction.start, idempotencyKey: key);
    Command command;
    try {
      command = await request();
    } on ApiException catch (error) {
      if (error.code != ApiErrorCode.network) rethrow;
      // It may have arrived without an answer.
      command = await request();
    }
    final end = _now().add(_followed);
    while (!command.status.isFinal && _now().isBefore(end)) {
      await _pause(_interval);
      try {
        command = await services.command(command.id);
      } on ApiException catch (error) {
        if (error.code == ApiErrorCode.network) continue;
        return false;
      }
    }
    return command.status.isFinal && command.status != CommandStatus.succeeded;
  }
}
