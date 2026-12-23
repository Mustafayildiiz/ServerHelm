import 'dart:async';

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
import 'providers/app_providers.dart';
import 'services/app_links.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerBundledLicenses();
  final container = await createAppContainer(AppConfig.fromEnvironment());
  unawaited(container.read(authServiceProvider).syncUser());
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const ServerHelmApp(),
    ),
  );
}

/// Root widget: theme, routes and the links that open the app.
class ServerHelmApp extends ConsumerStatefulWidget {
  const ServerHelmApp({super.key, this.reduceTransparency = false});

  /// The user's "Saydamlığı azalt" setting.
  final bool reduceTransparency;

  @override
  ConsumerState<ServerHelmApp> createState() => _ServerHelmAppState();
}

class _ServerHelmAppState extends ConsumerState<ServerHelmApp>
    with WidgetsBindingObserver {
  late final AppLinks _links = ref.read(appLinksProvider);
  late final GoRouter _router;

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
      initialLocation:
          link != null && _links.open(link) == AppLink.passwordReset
          ? AppRoutes.resetPassword
          : AppRoutes.start,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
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
          unawaited(_router.push(AppRoutes.acceptInvite));
        }
      case null:
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: Strings.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => AppFrame(
        reduceTransparency: widget.reduceTransparency,
        child: child!,
      ),
      routerConfig: _router,
    );
  }
}

/// Settings that apply to every route, including dialogs and sheets: glass
/// effect, system bar colours and the supported range of the text scale.
class AppFrame extends StatelessWidget {
  const AppFrame({
    super.key,
    required this.reduceTransparency,
    required this.child,
  });

  final bool reduceTransparency;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.overlayStyle(Theme.of(context).brightness),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: AppText.maxScale,
        child: AppEffects(reduceTransparency: reduceTransparency, child: child),
      ),
    );
  }
}
