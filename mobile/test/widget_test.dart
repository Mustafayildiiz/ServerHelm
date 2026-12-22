import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/main.dart';

void main() {
  testWidgets('app shell renders', (WidgetTester tester) async {
    await tester.pumpWidget(const ServerHelmApp());

    expect(find.text('ServerHelm'), findsOneWidget);
  });
}
