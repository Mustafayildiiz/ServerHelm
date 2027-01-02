import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../screens/alerts/alert_detail_screen.dart';
import '../screens/alerts/alert_list_screen.dart';
import '../screens/alerts/alert_rules_screen.dart';
import '../screens/auth/forgot_password_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/register_screen.dart';
import '../screens/auth/reset_password_screen.dart';
import '../screens/auth/verify_email_screen.dart';
import '../screens/console/console_screen.dart';
import '../screens/debug/component_gallery_screen.dart';
import '../screens/home_screen.dart';
import '../screens/info/about_screen.dart';
import '../screens/info/help_screen.dart';
import '../screens/info/intro_screen.dart';
import '../screens/info/legal_screen.dart';
import '../screens/servers/add_server_screen.dart';
import '../screens/servers/audit_screen.dart';
import '../screens/servers/metrics_screen.dart';
import '../screens/servers/pair_server_screen.dart';
import '../screens/servers/reports_screen.dart';
import '../screens/servers/server_detail_screen.dart';
import '../screens/servers/server_list_screen.dart';
import '../screens/services/service_detail_screen.dart';
import '../screens/services/service_list_screen.dart';
import '../screens/settings/home_settings_screen.dart';
import '../screens/settings/pinned_services_screen.dart';
import '../screens/settings/server_order_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/settings/terminal_settings_screen.dart';
import '../screens/sharing/accept_invite_screen.dart';
import '../screens/sharing/create_invite_screen.dart';
import '../screens/sharing/members_screen.dart';
import '../screens/sharing/member_permissions_screen.dart';
import '../screens/terminal/terminal_screen.dart';
import '../services/app_links.dart';
import '../services/session.dart';
import '../widgets/widgets.dart';
import 'routes.dart';

/// Where to go instead of [path], or `null` to stay (docs/05, Açılış yönlendirmesi).
String? redirectFor(
  SessionState session, {
  required String path,
  required bool hasInvite,
}) {
  // A reset link and what explains the app work with and without a session.
  const always = {
    AppRoutes.forgotPassword,
    AppRoutes.forgotPasswordSent,
    AppRoutes.resetPassword,
    AppRoutes.resetPasswordDone,
    ...AppRoutes.information,
    if (kDebugMode) ComponentGalleryScreen.route,
  };
  if (always.contains(path)) return null;

  final entrance = path == AppRoutes.login || path == AppRoutes.register;
  switch (session) {
    case SignedOut():
      return entrance ? null : AppRoutes.login;
    case SignedIn(:final user) when !user.emailVerified:
      return path == AppRoutes.verifyEmail ? null : AppRoutes.verifyEmail;
    case SignedIn():
      if (path == AppRoutes.verifyEmail) return AppRoutes.verifyEmailDone;
      if (path != AppRoutes.start && !entrance) return null;
      return hasInvite ? AppRoutes.acceptInvite : AppRoutes.home;
  }
}

/// The routes of the app. Create it once: it holds the navigation state.
///
/// Diagnostics and state restoration stay off, because both would write routes down.
GoRouter createRouter({
  required ValueListenable<SessionState> session,
  required AppLinks links,
  required String initialLocation,
}) => GoRouter(
  initialLocation: initialLocation,
  // The platform's first route may be a link with a secret, see `AppLinks`.
  overridePlatformDefaultLocation: true,
  refreshListenable: session,
  redirect: (_, state) => redirectFor(
    session.value,
    path: state.uri.path,
    hasInvite: links.inviteCode.value != null,
  ),
  onException: (_, _, router) => router.go(AppRoutes.start),
  routes: [
    _page(AppRoutes.start, (_) => const SizedBox.shrink()),

    // Without navigation (docs/05).
    _page(AppRoutes.login, (_) => const LoginScreen()),
    _page(AppRoutes.register, (_) => const RegisterScreen()),
    _page(
      AppRoutes.forgotPassword,
      (_) => const ForgotPasswordScreen(),
      routes: [_page('sent', (_) => const ForgotPasswordSentScreen())],
    ),
    _page(AppRoutes.resetPassword, (_) => const ResetPasswordScreen()),
    // Next to its form, not below it: the back button must not show the form again.
    _page(AppRoutes.resetPasswordDone, (_) => const ResetPasswordDoneScreen()),
    _page(AppRoutes.verifyEmail, (_) => const VerifyEmailScreen()),
    _page(AppRoutes.verifyEmailDone, (_) => const VerifyEmailDoneScreen()),
    _page(AppRoutes.welcome, (_) => const IntroScreen()),
    _page(AppRoutes.help, (_) => const HelpScreen()),
    _page(AppRoutes.about, (_) => const AboutScreen()),
    _page(AppRoutes.privacy, (_) => const LegalScreen.privacy()),
    _page(AppRoutes.terms, (_) => const LegalScreen.terms()),
    if (kDebugMode)
      _page(
        ComponentGalleryScreen.route,
        (_) => const ComponentGalleryScreen(),
      ),

    // Covers the menu, and comes before `/servers/:id` below.
    _page(
      AppRoutes.terminal(':id'),
      (state) => TerminalScreen(serverId: state.pathParameters['id']!),
    ),

    StatefulShellRoute.indexedStack(
      pageBuilder: (_, state, shell) => MaterialPage(
        key: state.pageKey,
        // A message is on the page of every branch, and Flutter takes it for a hero.
        // Leaving the shell must not find the same hero twice.
        child: HeroMode(
          enabled: false,
          child: AppShell(
            selectedIndex: shell.currentIndex,
            // A second tap on the current destination returns to its first page.
            onDestinationSelected: (index) => shell.goBranch(
              index,
              initialLocation: index == shell.currentIndex,
            ),
            child: shell,
          ),
        ),
      ),
      // In the order of `AppDestination`.
      branches: [
        StatefulShellBranch(
          routes: [_page(AppRoutes.home, (_) => const HomeScreen())],
        ),
        StatefulShellBranch(
          routes: [
            _page(
              AppRoutes.servers,
              (state) => ServerListScreen(
                request: switch (state.extra) {
                  final SearchRequest request => request,
                  _ => null,
                },
              ),
              routes: [
                // Before `:id`, which would match it too.
                _page('add', (_) => const AddServerScreen()),
                _page(
                  ':id',
                  (state) =>
                      ServerDetailScreen(serverId: state.pathParameters['id']!),
                  routes: [
                    _page(
                      'pair',
                      (state) => PairServerScreen(
                        serverId: state.pathParameters['id']!,
                      ),
                    ),
                    _page(
                      'metrics',
                      (state) =>
                          MetricsScreen(serverId: state.pathParameters['id']!),
                    ),
                    _page(
                      'services',
                      (state) => ServiceListScreen(
                        serverId: state.pathParameters['id']!,
                      ),
                    ),
                    _page(
                      'console',
                      (state) =>
                          ConsoleScreen(serverId: state.pathParameters['id']!),
                    ),
                    _page(
                      'members',
                      (state) =>
                          MembersScreen(serverId: state.pathParameters['id']!),
                      routes: [
                        _page(
                          ':uid/permissions',
                          (state) => MemberPermissionsScreen(
                            serverId: state.pathParameters['id']!,
                            userId: state.pathParameters['uid']!,
                          ),
                        ),
                      ],
                    ),
                    _page(
                      'invite',
                      (state) => CreateInviteScreen(
                        serverId: state.pathParameters['id']!,
                      ),
                    ),
                    _page(
                      'reports',
                      (state) =>
                          ReportsScreen(serverId: state.pathParameters['id']!),
                    ),
                    _page(
                      'audit',
                      (state) =>
                          AuditScreen(serverId: state.pathParameters['id']!),
                    ),
                  ],
                ),
              ],
            ),
            _page(
              '/services/:sid',
              (state) => ServiceDetailScreen(
                serviceId: state.pathParameters['sid']!,
                request: switch (state.extra) {
                  final ServiceDetailRequest request => request,
                  _ => null,
                },
              ),
            ),
            _page(AppRoutes.acceptInvite, (_) => const AcceptInviteScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            _page(
              AppRoutes.alerts,
              (state) => AlertListScreen(
                request: switch (state.extra) {
                  final NotificationsRequest request => request,
                  _ => null,
                },
              ),
              routes: [
                _page(
                  ':id',
                  (state) =>
                      AlertDetailScreen(alertId: state.pathParameters['id']!),
                ),
              ],
            ),
            _page(AppRoutes.alertRules, (_) => const AlertRulesScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            _page(
              AppRoutes.settings,
              (_) => const SettingsScreen(),
              routes: [
                _page(
                  'home',
                  (_) => const HomeSettingsScreen(),
                  routes: [
                    _page(
                      'services/:id',
                      (state) => PinnedServicesScreen(
                        serverId: state.pathParameters['id']!,
                      ),
                    ),
                  ],
                ),
                _page('servers', (_) => const ServerOrderScreen()),
                _page('terminal', (_) => const TerminalSettingsScreen()),
              ],
            ),
          ],
        ),
      ],
    ),
  ],
);

/// go_router picks page transitions only for the `MaterialApp` of the `material_ui`
/// package. This app uses the one of Flutter, so every page names its own.
GoRoute _page(
  String path,
  Widget Function(GoRouterState state) build, {
  List<RouteBase> routes = const [],
}) => GoRoute(
  path: path,
  pageBuilder: (_, state) =>
      MaterialPage<Object?>(key: state.pageKey, child: build(state)),
  routes: routes,
);
