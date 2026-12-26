/// Walks the screens of docs/05 with every role, against a running backend with the
/// seed data and a paired agent (docs/12). Each `SCREEN` line marks a moment for a
/// screenshot.
///
///     flutter test integration_test/screens_test.dart -d <emulator> \
///       --dart-define=API_BASE_URL=http://10.0.2.2:8080 --dart-define=SEED_PASSWORD=...
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:serverhelm/core/routes.dart';
import 'package:serverhelm/main.dart' as app;
import 'package:serverhelm/providers/app_providers.dart';
import 'package:serverhelm/widgets/widgets.dart';

const _password = String.fromEnvironment('SEED_PASSWORD');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('every screen opens for every role', (tester) async {
    final problems = <String>[];

    Future<void> wait([int seconds = 3]) async {
      for (var i = 0; i < seconds * 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await app.main();
    await wait();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(app.ServerHelmApp)),
    );
    final auth = container.read(authServiceProvider);

    Future<void> open(String name, String path) async {
      GoRouter.of(tester.element(find.byType(Scaffold).last)).go(path);
      await wait();
      final error = tester.takeException();
      if (error != null) problems.add('$name: $error');
      final states = find
          .descendant(
            of: find.byType(FeedbackState),
            matching: find.byType(Text),
          )
          .evaluate()
          .map((e) => (e.widget as Text).data)
          .join(' | ');
      debugPrint('SCREEN $name ${states.isEmpty ? 'ok' : states}');
      // Time for the host to take a screenshot.
      await wait(1);
    }

    await auth.signOut();
    await wait();
    await open('out-login', AppRoutes.login);
    await open('out-register', AppRoutes.register);
    await open('out-forgot', AppRoutes.forgotPassword);
    await open('out-forgot-sent', AppRoutes.forgotPasswordSent);
    await open('out-reset', AppRoutes.resetPassword);
    await open('out-reset-done', AppRoutes.resetPasswordDone);

    await auth.register(
      displayName: 'Ekran Testi',
      email: 'ekran-${DateTime.now().millisecondsSinceEpoch}@serverhelm.test',
      password: _password,
    );
    await wait();
    await open('new-verify', AppRoutes.verifyEmail);
    await auth.signOut();
    await wait();

    const roles = {
      'owner': 'sahip',
      'admin': 'yonetici',
      'operator': 'operator',
      'viewer': 'izleyici',
    };
    for (final MapEntry(key: role, value: user) in roles.entries) {
      await auth.login(email: '$user@serverhelm.test', password: _password);
      await wait();
      final repositories = container.read(repositoriesProvider);
      final server = (await repositories.servers.servers()).first.id;
      final services = await repositories.services.services(server);
      final service = services.firstWhere((s) => s.name == 'minecraft').id;
      final alerts = (await repositories.alerts.alerts()).items;
      final members = role == 'owner' || role == 'admin'
          ? await repositories.members.members(server)
          : null;

      final paths = {
        'home': AppRoutes.home,
        'servers': AppRoutes.servers,
        'add-server': AppRoutes.addServer,
        'server': AppRoutes.server(server),
        'pair': AppRoutes.pairServer(server),
        'metrics': AppRoutes.metrics(server),
        'services': AppRoutes.services(server),
        'service': AppRoutes.service(service),
        'members': AppRoutes.members(server),
        if (members != null)
          'permissions': AppRoutes.servicePermissions(
            server,
            members.firstWhere((m) => m.role.name == 'operator').userId,
          ),
        'invite': AppRoutes.createInvite(server),
        'accept-invite': AppRoutes.acceptInvite,
        'reports': AppRoutes.reports(server),
        'audit': AppRoutes.audit(server),
        'alerts': AppRoutes.alerts,
        if (alerts.isNotEmpty) 'alert': AppRoutes.alert(alerts.first.id),
        'alert-rules': AppRoutes.alertRules,
        'settings': AppRoutes.settings,
      };
      for (final MapEntry(key: name, value: path) in paths.entries) {
        await open('$role-$name', path);
      }
      if (role == 'owner') {
        // The host turns airplane mode on and off again (docs/09, Elle test).
        debugPrint('AIRPLANE on');
        await wait(20);
        await open('offline-home', AppRoutes.home);
        await open('offline-servers', AppRoutes.servers);
        await open('offline-metrics', AppRoutes.metrics(server));
        debugPrint('AIRPLANE off');
        await wait(25);
        await open('online-again', AppRoutes.server(server));
      }
      await open('$role-done', AppRoutes.settings);
      await auth.signOut();
      await wait();
    }

    expect(problems, isEmpty, reason: problems.join('\n'));
  });
}
