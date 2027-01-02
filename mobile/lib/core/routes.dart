import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Paths of the 35 screens (docs/05).
abstract final class AppRoutes {
  /// Not a screen: leads to the right one for the session.
  static const start = '/';

  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const forgotPasswordSent = '/forgot-password/sent';
  static const resetPassword = '/reset-password';
  static const resetPasswordDone = '/reset-password/done';
  static const verifyEmail = '/verify-email';
  static const verifyEmailDone = '/verify-email/done';

  static const home = '/home';

  static const servers = '/servers';
  static const addServer = '/servers/add';
  static String server(String id) => '/servers/$id';
  static String pairServer(String id) => '/servers/$id/pair';
  static String metrics(String id) => '/servers/$id/metrics';
  static String services(String id) => '/servers/$id/services';
  static String members(String id) => '/servers/$id/members';
  static String memberPermissions(String id, String userId) =>
      '/servers/$id/members/$userId/permissions';
  static String createInvite(String id) => '/servers/$id/invite';
  static String reports(String id) => '/servers/$id/reports';
  static String audit(String id) => '/servers/$id/audit';
  static String console(String id) => '/servers/$id/console';
  static String terminal(String id) => '/servers/$id/terminal';
  static String service(String id) => '/services/$id';

  /// Accept an invite. The code is not part of the path, see `AppLinks`.
  static const acceptInvite = '/invite';

  static const alerts = '/alerts';
  static String alert(String id) => '/alerts/$id';
  static const alertRules = '/alert-rules';

  static const settings = '/settings';
  static const homeSettings = '/settings/home';
  static String pinnedServices(String serverId) =>
      '/settings/home/services/$serverId';
  static const serverOrder = '/settings/servers';
  static const terminalSettings = '/settings/terminal';

  // With and without a session.
  static const welcome = '/welcome';
  static const help = '/help';
  static const about = '/about';
  static const privacy = '/legal/privacy';
  static const terms = '/legal/terms';
  static const information = {welcome, help, about, privacy, terms};
}

/// Goes back, or to [fallback] when this is the first page, as after a deep link.
void goBack(BuildContext context, {required String fallback}) =>
    context.canPop() ? context.pop() : context.go(fallback);

/// Opens [location] and closes the current page for good, for example after its server
/// was deleted.
///
/// `go` alone leaves a page open that was pushed on top of another destination: every
/// destination keeps its pages, and would show this one again.
void leaveFor(BuildContext context, String location) {
  final router = GoRouter.of(context);
  final shell = StatefulNavigationShell.maybeOf(context);
  if (shell == null) return router.go(location);
  shell.goBranch(shell.currentIndex, initialLocation: true);
  // The destination takes over its new pages with the next frame.
  WidgetsBinding.instance
    ..addPostFrameCallback((_) => router.go(location))
    ..scheduleFrame();
}
