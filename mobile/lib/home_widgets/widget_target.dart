import '../core/routes.dart';

/// Where a tap on a widget leads to. Any app can open this one with such a text, so it
/// only names pages of docs/17, and [routeOf] takes nothing else.
abstract final class WidgetTarget {
  static const servers = 'servers';
  static const alerts = 'alerts';
  static String server(String id) => 'server:$id';
  static String services(String id) => 'services:$id';
  static String service(String id) => 'service:$id';
  static String alert(String id) => 'alert:$id';

  static final _pattern = RegExp(r'^([a-z]+):([\w-]{1,64})$');

  static String? routeOf(String target) => switch (target) {
    servers => AppRoutes.servers,
    alerts => AppRoutes.alerts,
    _ => switch (_pattern.firstMatch(target)) {
      final match? => switch ((match[1]!, match[2]!)) {
        ('server', final id) => AppRoutes.server(id),
        ('services', final id) => AppRoutes.services(id),
        ('service', final id) => AppRoutes.service(id),
        ('alert', final id) => AppRoutes.alert(id),
        _ => null,
      },
      null => null,
    },
  };
}
