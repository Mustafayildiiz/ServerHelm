import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/bundled_licenses.dart';
import 'core/strings.dart';
import 'core/theme/theme.dart';
import 'screens/debug/component_gallery_screen.dart';

void main() {
  registerBundledLicenses();
  runApp(const ServerHelmApp());
}

/// Root widget. Routing arrives with M-2.
class ServerHelmApp extends StatelessWidget {
  const ServerHelmApp({super.key, this.reduceTransparency = false});

  /// The user's "Saydamlığı azalt" setting.
  final bool reduceTransparency;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: Strings.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) =>
          AppFrame(reduceTransparency: reduceTransparency, child: child!),
      home: const _PlaceholderScreen(),
      routes: {
        // `kDebugMode` is a constant, so the compiler drops the gallery from
        // profile and release builds.
        if (kDebugMode)
          ComponentGalleryScreen.route: (_) => const ComponentGalleryScreen(),
      },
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

/// Stands in until M-2 adds the real start screen.
class _PlaceholderScreen extends StatelessWidget {
  const _PlaceholderScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.s16,
          children: [
            const Text(Strings.appName, style: AppText.largeTitle),
            if (kDebugMode)
              TextButton(
                onPressed: () =>
                    Navigator.of(context)
                        .pushNamed(ComponentGalleryScreen.route),
                child: const Text(ComponentGalleryScreen.title),
              ),
          ],
        ),
      ),
    );
  }
}
