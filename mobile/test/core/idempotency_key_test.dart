import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/idempotency_key.dart';

void main() {
  test('keys are different version 4 UUIDs', () {
    final keys = {for (var i = 0; i < 100; i++) newIdempotencyKey()};
    expect(keys, hasLength(100));
    expect(
      keys,
      everyElement(
        matches(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
  });
}
