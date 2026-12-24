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

/// How long the server has been running, as on the server cards: `12 gün çalışıyor`.
String formatUptime(DateTime? bootedAt, DateTime now) {
  if (bootedAt == null) return noValue;
  final time = now.difference(bootedAt);
  final amount = switch (time) {
    _ when time.inHours >= 24 => '${time.inDays} gün',
    _ when time.inHours >= 1 => '${time.inHours} sa',
    _ when time.inMinutes >= 1 => '${time.inMinutes} dk',
    // The clock of the server may be a little ahead.
    _ => '1 dk',
  };
  return '$amount çalışıyor';
}

/// How long ago something happened: `şimdi`, `4 dk önce`, `3 sa önce`, `dün`, `12 Ara`,
/// and `12 Ara 2025` for another year. The day is the one of the phone.
String formatElapsed(DateTime time, DateTime now) {
  final passed = now.difference(time);
  if (passed.inMinutes < 1) return 'şimdi';
  if (passed.inHours < 1) return '${passed.inMinutes} dk önce';
  if (passed.inHours < 24) return '${passed.inHours} sa önce';

  final day = time.toLocal();
  final today = now.toLocal();
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  if (DateTime(day.year, day.month, day.day) == yesterday) return 'dün';
  final date = '${day.day} ${_months[day.month - 1]}';
  return day.year == today.year ? date : '$date ${day.year}';
}

const _months = [
  'Oca',
  'Şub',
  'Mar',
  'Nis',
  'May',
  'Haz',
  'Tem',
  'Ağu',
  'Eyl',
  'Eki',
  'Kas',
  'Ara',
];
