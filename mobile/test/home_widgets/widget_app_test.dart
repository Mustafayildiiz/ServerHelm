import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/routes.dart';

import '../support/fake_home_widgets.dart';
import '../support/test_app.dart';

/// The running app and the widgets.
void main() {
  const alerts = {'id': 1, 'kind': 'alerts'};

  testWidgets('a tap on a widget opens its page', (tester) async {
    final phone = FakeHomeWidgets()..target = 'alerts';
    final app = await TestApp.start(tester, session: TestSession.verified);
    expect(app.path, AppRoutes.alerts);

    final id = app.backend!.servers.first['id']! as String;
    phone.target = 'services:$id';
    phone.ask('open').ignore();
    await app.settle();
    expect(app.path, AppRoutes.services(id));
  });

  testWidgets('signed out it leads to the login', (tester) async {
    FakeHomeWidgets().target = 'alerts';
    final app = await TestApp.start(tester);
    expect(app.path, AppRoutes.login);
  });

  testWidgets('leaving the app asks for a job, signing out clears', (
    tester,
  ) async {
    final phone = FakeHomeWidgets(widgets: const [alerts]);
    final app = await TestApp.start(tester, session: TestSession.verified);
    phone.calls.clear();
    await app.sleep(const Duration(minutes: 1));
    await app.settle();
    expect(phone.names, contains('request'));

    phone.calls.clear();
    final ended = app.session.signInId;
    app.session.close();
    await app.settle();
    expect(phone.calls, contains(('clear', ended)));
    expect(phone.names, isNot(contains('save')));
  });

  testWidgets('does the work of the job', (tester) async {
    final phone = FakeHomeWidgets(widgets: const [alerts]);
    final app = await TestApp.start(tester, session: TestSession.verified);
    phone.calls.clear();
    phone.ask('update').ignore();
    await app.settle();
    expect(phone.names, contains('save'));
  });
}
