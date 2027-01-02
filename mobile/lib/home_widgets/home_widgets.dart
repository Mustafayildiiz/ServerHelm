import 'dart:convert';

import 'package:flutter/services.dart';

/// The kinds of widgets for the home screen of the phone (docs/17, Ana ekran widget'ları).
enum HomeWidgetKind { alerts, services, server }

/// A service that was chosen for a widget. The name is for when it does not exist any more.
typedef ChosenService = ({String id, String name});

/// A widget that is on the home screen, or is about to be.
class HomeWidget {
  const HomeWidget({
    required this.id,
    required this.kind,
    this.serverId,
    this.services = const [],
  });

  factory HomeWidget.fromMap(Map<Object?, Object?> map) => HomeWidget(
    id: map['id']! as int,
    kind: HomeWidgetKind.values.byName(map['kind']! as String),
    serverId: map['server_id'] as String?,
    services: [
      for (final service in map['services'] as List<Object?>? ?? const [])
        if (service case {'id': final String id, 'name': final String name})
          (id: id, name: name),
    ],
  );

  final int id;
  final HomeWidgetKind kind;

  /// `null` for [HomeWidgetKind.alerts], and before the user has chosen one.
  final String? serverId;
  final List<ChosenService> services;
}

/// What the Android side of the widgets asks for.
abstract interface class HomeWidgetWork {
  Future<void> update();

  /// "Başlat" on a widget. [key] was made for the tap.
  Future<void> start({
    required String serverId,
    required String serviceId,
    required String key,
  });

  /// The app was opened with a tap on a widget, see [HomeWidgets.takeTarget].
  void open();
}

/// The Android side: `HomeWidgets.kt` draws what is saved here. On a phone without it, as
/// in tests, there are no widgets.
class HomeWidgets {
  const HomeWidgets();

  static const _channel = MethodChannel('serverhelm/widgets');

  /// From now on [work] does what the widgets need.
  Future<void> serve(HomeWidgetWork work) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'update':
          await work.update();
        case 'start':
          final arguments = call.arguments as Map<Object?, Object?>;
          await work.start(
            serverId: arguments['server_id']! as String,
            serviceId: arguments['service_id']! as String,
            key: arguments['key']! as String,
          );
        case 'open':
          work.open();
        default:
          throw MissingPluginException();
      }
    });
    return _call<void>('ready');
  }

  /// Asks for an update in a job, which goes on when the app is closed.
  Future<void> request() => _call<void>('request');

  Future<List<HomeWidget>> list() async => [
    for (final widget in await _call<List<Object?>>('list') ?? const [])
      HomeWidget.fromMap(widget! as Map<Object?, Object?>),
  ];

  /// Shows [views] by the id of the widget. Nothing happens after [clear] for the same
  /// [signInId].
  Future<void> save(String signInId, Map<int, Map<String, Object?>> views) =>
      _call<void>('save', {
        'sign_in_id': signInId,
        'views': {
          for (final MapEntry(:key, :value) in views.entries)
            key: jsonEncode(value),
        },
      });

  /// Removes what the widgets show and asks to sign in.
  Future<void> clear([String? signInId]) => _call<void>('clear', signInId);

  /// The command of a tap on "Başlat" is over. A failed one is shown until the next [save].
  Future<void> endStart(String serviceId, {required bool failed}) =>
      _call<void>('endStart', {'service_id': serviceId, 'failed': failed});

  /// Where the tap that opened the app leads to, once.
  Future<String?> takeTarget() => _call<String>('takeTarget');

  // Only for the settings of one widget.

  Future<HomeWidget?> edited() async =>
      switch (await _call<Map<Object?, Object?>>('edited')) {
        final map? => HomeWidget.fromMap(map),
        null => null,
      };

  /// Keeps the choice and closes the settings.
  Future<void> choose(String serverId, List<ChosenService> services) =>
      _call<void>('choose', {
        'server_id': serverId,
        'services': [
          for (final (:id, :name) in services) {'id': id, 'name': name},
        ],
      });

  /// Closes the settings without a choice.
  Future<void> cancel() => _call<void>('cancel');
  Future<void> openApp() => _call<void>('openApp');

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    }
  }
}
