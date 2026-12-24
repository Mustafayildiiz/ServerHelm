/// Value formats of docs/18. Unknown values are shown as `-`.
library;

const noValue = '-';

/// Whole percentage with a leading sign: `%34`.
String formatPercent(num? value) =>
    value == null ? noValue : '%${value.round()}';

/// Time left as `dd:ss`, for example `00:42`. Started seconds count as whole ones, so
/// that `00:00` never shows. An hour is `60:00`.
String formatCountdown(Duration left) {
  final seconds = (left.inMilliseconds / Duration.millisecondsPerSecond).ceil();
  String twoDigits(int value) => '$value'.padLeft(2, '0');
  return '${twoDigits(seconds ~/ 60)}:${twoDigits(seconds % 60)}';
}
