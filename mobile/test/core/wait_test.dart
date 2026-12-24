import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/format.dart';
import 'package:serverhelm/core/wait.dart';

void main() {
  final start = DateTime.utc(2030, 5, 6, 7, 8, 9);
  final wait = Wait(start, const Duration(seconds: 60));
  Duration left(Duration passed) => wait.left(start.add(passed));

  test('a wait counts from its start', () {
    expect(left(Duration.zero), const Duration(seconds: 60));
    expect(left(const Duration(seconds: 18)), const Duration(seconds: 42));
    expect(left(const Duration(seconds: 60)), Duration.zero);
    expect(left(const Duration(hours: 9)), Duration.zero);
    expect(wait.isOver(start.add(const Duration(seconds: 59))), isFalse);
    expect(wait.isOver(start.add(const Duration(seconds: 60))), isTrue);
  });

  test('a clock that was set back does not make it longer', () {
    expect(left(const Duration(hours: -1)), Duration.zero);
  });

  test('a countdown shows started seconds as dd:ss', () {
    expect(formatCountdown(const Duration(seconds: 60)), '01:00');
    expect(formatCountdown(const Duration(seconds: 59)), '00:59');
    expect(formatCountdown(const Duration(milliseconds: 41001)), '00:42');
    expect(formatCountdown(const Duration(milliseconds: 1)), '00:01');
    expect(formatCountdown(const Duration(minutes: 14, seconds: 5)), '14:05');
    expect(formatCountdown(const Duration(hours: 1)), '60:00');
  });
}
