import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/bootstrap.dart';
import 'core/bundled_licenses.dart';
import 'core/config.dart';
import 'core/router.dart';
import 'core/routes.dart';
import 'core/strings.dart';
import 'core/theme/theme.dart';
import 'home_widgets/home_widget_provider.dart';
import 'home_widgets/home_widgets.dart';
import 'home_widgets/widget_settings_screen.dart';
import 'home_widgets/widget_target.dart';
import 'providers/app_providers.dart';
import 'providers/appearance_provider.dart';
import 'providers/info_providers.dart';
import 'providers/push_provider.dart';
import 'providers/update_provider.dart';
import 'screens/opening_screen.dart';
import 'screens/update_row.dart';
import 'services/app_links.dart';
import 'services/firebase_push_service.dart';
import 'services/releases.dart';
import 'services/session.dart';
import 'widgets/glass/glass_snackbar.dart';
import 'widgets/glass/layer_scope.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledLicenses();
  final config = AppConfig.fromEnvironment();
  final container = await createAppContainer(
    config,
    overrides: [
      if (!config.useFakeApi) ...[
        pushServiceProvider.overrideWithValue(const FirebasePushService()),
        releasesProvider.overrideWithValue(GitHubReleases()),
      ],
    ],
  );
  unawaited(container.read(authServiceProvider).syncUser());
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const ServerHelmApp(opening: true),
    ),
  );
}

/// Work of the home screen widgets while the app is not running, see `WidgetWork.kt`.
@pragma('vm:entry-point')
Future<void> widgetJob() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final container = await createAppContainer(AppConfig.fromEnvironment());
  await WidgetWorker(container).serve();
}

/// Settings of one home screen widget, see `WidgetSettingsActivity.kt`.
@pragma('vm:entry-point')
Future<void> widgetSettings() async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = await createAppContainer(AppConfig.fromEnvironment());
  const widgets = HomeWidgets();
  final edited = await widgets.edited();
  if (edited == null) return widgets.cancel();
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: WidgetSettingsApp(widget: edited),
    ),
  );
}

/// The settings of a home screen widget look like the app, but have no other pages.
class WidgetSettingsApp extends ConsumerWidget {
  const WidgetSettingsApp({super.key, required this.widget});

  final HomeWidget widget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(appearanceProvider);
    return MaterialApp(
      title: Strings.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.of(Brightness.light, appearance.accent),
      darkTheme: AppTheme.of(
        Brightness.dark,
        appearance.accent,
        appearance.darkBase,
      ),
      themeMode: appearance.theme,
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => AppFrame(
        glass: appearance.glass,
        motion: appearance.motion,
        child: child!,
      ),
      home: WidgetSettingsScreen(widget: widget),
    );
  }
}

/// Root widget: theme, routes and the links that open the app.
class ServerHelmApp extends ConsumerStatefulWidget {
  const ServerHelmApp({super.key, this.opening = false});

  /// Whether the opening covers the start of the app.
  final bool opening;

  @override
  ConsumerState<ServerHelmApp> createState() => _ServerHelmAppState();
}

class _ServerHelmAppState extends ConsumerState<ServerHelmApp>
    with WidgetsBindingObserver {
  late final AppLinks _links = ref.read(appLinksProvider);
  late final GoRouter _router;
  late final StreamSubscription<PushEvent> _pushes;
  late final WidgetWorker _widgets;

  @override
  void initState() {
    super.initState();
    // Before the router registers its own observer: the first one that handles a link
    // keeps it from the others.
    WidgetsBinding.instance.addObserver(this);
    final link = Uri.tryParse(
      WidgetsBinding.instance.platformDispatcher.defaultRouteName,
    );
    _router = createRouter(
      session: ref.read(sessionManagerProvider).state,
      links: _links,
      initialLocation: switch (link == null ? null : _links.open(link)) {
        AppLink.passwordReset => AppRoutes.resetPassword,
        // Somebody with an invite wants to get to the server.
        null when _links.inviteCode.value == null && _needsIntro =>
          AppRoutes.welcome,
        _ => AppRoutes.start,
      },
    );
    // Keeps it alive.
    ref.listenManual(pushProvider, (_, _) {});
    _pushes = ref.read(pushProvider.notifier).events.listen(_showPush);
    _checkUpdate();
    _widgets = WidgetWorker(
      ProviderScope.containerOf(context, listen: false),
      onOpen: _openFromWidget,
    );
    unawaited(_widgets.serve());
    _openFromWidget();
  }

  bool get _needsIntro =>
      ref.read(sessionManagerProvider).state.value is SignedOut &&
      !ref.read(introStoreProvider).seen;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pushes.cancel().ignore();
    _widgets.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(pushProvider.notifier).resumed();
      _checkUpdate();
    } else if (state == AppLifecycleState.hidden) {
      // The user may be on the way to the home screen.
      unawaited(ref.read(homeWidgetsProvider).request());
    }
  }

  /// A tap on a home screen widget opened the app.
  Future<void> _openFromWidget() async {
    final target = await ref.read(homeWidgetsProvider).takeTarget();
    final location = target == null ? null : WidgetTarget.routeOf(target);
    if (location == null || !mounted) return;
    // Signed out, the login screen is the right one.
    if (!(ref.read(currentUserProvider)?.emailVerified ?? false)) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        final navigator = _router.routerDelegate.navigatorKey.currentState;
        if (!mounted || navigator == null) return;
        _closeLayer(navigator);
        if (_router.state.uri.path == location) return;
        if (const {AppRoutes.servers, AppRoutes.alerts}.contains(location)) {
          _router.go(location);
        } else {
          _open(location);
        }
      })
      ..scheduleFrame();
  }

  void _checkUpdate() => ref.read(updateProvider.notifier).check().ignore();

  /// A push arrived while the app is open, or one was tapped (docs/11, FCM iletisi).
  void _showPush(PushEvent event) {
    // After the frame: the router may be about to follow a sign-in.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        final navigator = _router.routerDelegate.navigatorKey.currentState;
        if (!mounted || navigator == null) return;
        switch (event) {
          case PushReceived(:final message):
            showGlassSnackbar(
              navigator.context,
              '${message.title}\n${message.body}',
              kind: SnackbarKind.info,
            );
          case UpdateOpened(:final isSignedIn):
            if (isSignedIn) {
              _closeLayer(navigator);
              _router.go(AppRoutes.home);
            }
            unawaited(
              openDownload(navigator.context, ref.read(downloadPageProvider)),
            );
          case PushOpened(:final message, :final startedApp):
            final alert = AppRoutes.alert(message.alertId);
            // Back leads to the list (docs/17, 24).
            if (startedApp) return _router.go(alert);
            _closeLayer(navigator);
            if (_router.state.uri.path != alert) {
              _open(alert);
            }
        }
      })
      ..scheduleFrame();
  }

  /// Opens a page with navigation on top of the current one.
  ///
  /// The pages 27 to 30 cover the navigation. They close first, because it cannot be
  /// open twice.
  void _open(String location) {
    if (AppRoutes.information.contains(_router.state.uri.path)) {
      _router.routerDelegate.navigatorKey.currentState?.popUntil(
        (route) => route.isFirst,
      );
    }
    unawaited(_router.push(location));
  }

  /// A sheet or dialog would cover the alert. One with unsaved changes asks first.
  void _closeLayer(NavigatorState navigator) {
    Route<Object?>? top;
    navigator.popUntil((route) {
      top = route;
      return true;
    });
    if (top is PopupRoute) unawaited(navigator.maybePop());
  }

  /// A link arrived while the app is running. Only the links of docs/05 lead anywhere.
  @override
  Future<bool> didPushRouteInformation(RouteInformation information) async {
    switch (_links.open(information.uri)) {
      case AppLink.passwordReset:
        _router.go(AppRoutes.resetPassword);
      case AppLink.invite:
        final user = ref.read(currentUserProvider);
        // Without a verified user the code waits, and the router opens it later. An
        // open invite screen notices the new code by itself.
        if (user != null &&
            user.emailVerified &&
            _router.state.uri.path != AppRoutes.acceptInvite) {
          _open(AppRoutes.acceptInvite);
        }
      case null:
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final appearance = ref.watch(appearanceProvider);
    return MaterialApp.router(
      title: Strings.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.of(Brightness.light, appearance.accent),
      darkTheme: AppTheme.of(
        Brightness.dark,
        appearance.accent,
        appearance.darkBase,
      ),
      themeMode: appearance.theme,
      // The palettes do not blend, see `AppColors.lerp`.
      themeAnimationStyle: AnimationStyle.noAnimation,
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => AppFrame(
        glass: appearance.glass,
        motion: appearance.motion,
        child: widget.opening ? OpeningScreen(child: child!) : child!,
      ),
      routerConfig: _router,
    );
  }
}

/// Settings that apply to every route, including dialogs and sheets: glass effect,
/// animations, system bar colours and the supported range of the text scale.
class AppFrame extends StatelessWidget {
  const AppFrame({
    super.key,
    required this.glass,
    required this.motion,
    required this.child,
  });

  /// The user's "Cam efekti" setting.
  final bool glass;

  /// The user's "Animasyonlar" setting. The system can switch animations off too.
  final bool motion;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final still = media.disableAnimations || !motion;
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.overlayStyle(theme.brightness),
      child: MediaQuery(
        data: media.copyWith(
          disableAnimations: still,
          textScaler: media.textScaler.clamp(maxScaleFactor: AppText.maxScale),
        ),
        // Always there, so that a change of the setting keeps the open pages.
        child: Theme(
          data: still ? AppTheme.withoutPageTransitions(theme) : theme,
          child: AppEffects(
            glass: glass,
            child: LayerScope(child: child),
          ),
        ),
      ),
    );
  }
}
