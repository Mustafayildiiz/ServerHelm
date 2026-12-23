import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../screens/debug/component_gallery_screen.dart';
import '../screens/placeholder_screen.dart';
import '../services/app_links.dart';
import '../services/session.dart';
import '../widgets/widgets.dart';
import 'routes.dart';
import 'strings.dart';

/// Where to go instead of [path], or `null` to stay (docs/05, Açılış yönlendirmesi).
String? redirectFor(
  SessionState session, {
  required String path,
  required bool hasInvite,
}) {
  // A reset link works with and without a session.
  const always = {
    AppRoutes.forgotPassword,
    AppRoutes.forgotPasswordSent,
    AppRoutes.resetPassword,
    AppRoutes.resetPasswordDone,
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
    _page(
      AppRoutes.login,
      (_) => const PlaceholderScreen.identity(
        title: Strings.titleLogin,
        links: {
          Strings.titleRegister: AppRoutes.register,
          Strings.titleForgotPassword: AppRoutes.forgotPassword,
          if (kDebugMode)
            ComponentGalleryScreen.title: ComponentGalleryScreen.route,
        },
      ),
    ),
    _page(
      AppRoutes.register,
      (_) => const PlaceholderScreen.identity(title: Strings.titleRegister),
    ),
    _page(
      AppRoutes.forgotPassword,
      (_) =>
          const PlaceholderScreen.identity(title: Strings.titleForgotPassword),
      routes: [
        _page(
          'sent',
          (_) => const PlaceholderScreen.identity(
            title: Strings.titleForgotPasswordSent,
          ),
        ),
      ],
    ),
    _page(
      AppRoutes.resetPassword,
      (_) =>
          const PlaceholderScreen.identity(title: Strings.titleResetPassword),
    ),
    // Next to its form, not below it: the back button must not show the form again.
    _page(
      AppRoutes.resetPasswordDone,
      (_) => const PlaceholderScreen.identity(
        title: Strings.titleResetPasswordDone,
      ),
    ),
    _page(
      AppRoutes.verifyEmail,
      (_) => const PlaceholderScreen.identity(title: Strings.titleVerifyEmail),
    ),
    _page(
      AppRoutes.verifyEmailDone,
      (_) => const PlaceholderScreen.identity(
        title: Strings.titleVerifyEmailDone,
        links: {Strings.continueAction: AppRoutes.start},
      ),
    ),
    if (kDebugMode)
      _page(
        ComponentGalleryScreen.route,
        (_) => const ComponentGalleryScreen(),
      ),

    StatefulShellRoute.indexedStack(
      pageBuilder: (_, state, shell) => MaterialPage(
        key: state.pageKey,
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
      // In the order of `AppDestination`.
      branches: [
        StatefulShellBranch(
          routes: [
            _page(
              AppRoutes.home,
              (_) => const PlaceholderScreen.root(title: Strings.navHome),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            _page(
              AppRoutes.servers,
              (_) => const PlaceholderScreen.root(
                title: Strings.navServers,
                links: {
                  Strings.titleAddServer: AppRoutes.addServer,
                  Strings.titleAcceptInvite: AppRoutes.acceptInvite,
                },
              ),
              routes: [
                // Before `:id`, which would match it too.
                _detail('add', Strings.titleAddServer),
                _detail(
                  ':id',
                  Strings.titleServer,
                  routes: [
                    _detail('pair', Strings.titlePairServer),
                    _detail('metrics', Strings.titleMetrics),
                    _detail('services', Strings.titleServices),
                    _detail(
                      'members',
                      Strings.titleMembers,
                      routes: [
                        _detail(
                          ':uid/permissions',
                          Strings.titleServicePermissions,
                        ),
                      ],
                    ),
                    _detail('invite', Strings.titleCreateInvite),
                    _detail('reports', Strings.titleReports),
                    _detail('audit', Strings.titleAudit),
                  ],
                ),
              ],
            ),
            _detail('/services/:sid', Strings.titleService),
            _page(
              AppRoutes.acceptInvite,
              (_) => const InvitePlaceholderScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            _page(
              AppRoutes.alerts,
              (_) => const PlaceholderScreen.root(
                title: Strings.navAlerts,
                links: {Strings.titleAlertRules: AppRoutes.alertRules},
              ),
              routes: [
                _detail(':id', Strings.titleAlert, parent: AppRoutes.alerts),
              ],
            ),
            _detail(
              AppRoutes.alertRules,
              Strings.titleAlertRules,
              parent: AppRoutes.alerts,
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            _page(
              AppRoutes.settings,
              (_) => const PlaceholderScreen.root(title: Strings.navSettings),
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

GoRoute _detail(
  String path,
  String title, {
  String parent = AppRoutes.servers,
  List<RouteBase> routes = const [],
}) => _page(
  path,
  (_) => PlaceholderScreen.detail(title: title, parent: parent),
  routes: routes,
);
