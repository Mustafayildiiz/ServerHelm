/// Value formats of docs/18. Unknown values are shown as `-`.
library;

import 'dart:math' as math;

const noValue = '-';

/// Whole percentage with a leading sign: `%34`.
String formatPercent(num? value) =>
    value == null ? noValue : '%${value.round()}';

/// Share of time that a server was reachable, always with one decimal: `%99,8`.
String formatAvailability(num? value) =>
    value == null ? noValue : '%${_withDecimal(value)}';

String _withDecimal(num value) =>
    value.toStringAsFixed(1).replaceFirst('.', ',');

/// A number as it is written in Turkish, with at most two decimals: `90`, `87,5`.
String formatNumber(num value) {
  final text = value.toStringAsFixed(2);
  return text.replaceFirst(RegExp(r'\.?0+$'), '').replaceFirst('.', ',');
}

/// Reads what [formatNumber] writes; a point works too. `null` for anything else.
double? parseNumber(String text) {
  final value = double.tryParse(text.trim().replaceFirst(',', '.'));
  return value != null && value.isFinite ? value : null;
}

/// How long a condition has to last: `5 dk`, or `90 sn` for what are no whole minutes.
String formatDuration(int seconds) =>
    seconds >= 60 && seconds % 60 == 0 ? '${seconds ~/ 60} dk' : '$seconds sn';

/// Total length in a report: `42 dk`, `1,2 sa`, `3 gün`. The unit is the one of the
/// rounded value, so that `60 dk` never shows. Less than a minute is not nothing.
String formatTotalTime(Duration time) {
  final seconds = time.inSeconds;
  if (seconds <= 0) return '0 dk';
  final minutes = math.max(1, (seconds / 60).round());
  if (minutes < 60) return '$minutes dk';
  final tenths = (seconds / 360).round();
  return tenths < 480
      ? '${_withDecimal(tenths / 10)} sa'
      : '${(seconds / 86400).round()} gün';
}

/// Whole degrees: `54 °C`.
String formatTemperature(num? celsius) =>
    celsius == null ? noValue : '${celsius.round()} °C';

/// Memory limit in GB, with one decimal where needed: `2 GB`, `1,5 GB`. A very small one
/// is not rounded down to nothing.
String formatMemory(int bytes) {
  final tenths = math.max(1, (bytes / (1 << 30) * 10).round());
  final rest = tenths % 10;
  return '${tenths ~/ 10}${rest == 0 ? '' : ',$rest'} GB';
}

/// How long a connection takes: `42 ms`.
String formatPing(int ms) => '${math.max(1, ms)} ms';

/// Network speed, given in bits per second: `1,2 MB/sn`.
String formatSpeed(int bitsPerSecond) =>
    '${_withDecimal(bitsPerSecond / 8e6)} MB/sn';

/// Part of a memory or disk in use: `4,2 / 13,5 GB`, `1,4 / 4 TB`. The unit is the one
/// of the total.
String formatAmount(int used, int total) {
  const gigabyte = 1 << 30;
  final inTerabytes = (total / gigabyte).round() >= 1000;
  final unit = inTerabytes ? gigabyte * 1024 : gigabyte;
  String number(int bytes) {
    final value = bytes / unit;
    if (value >= 99.95) return '${value.round()}';
    return _withDecimal(value).replaceFirst(',0', '');
  }

  return '${number(used)} / ${number(total)} ${inTerabytes ? 'TB' : 'GB'}';
}

/// Time of day on the phone: `14:32`.
String formatClock(DateTime time) {
  final local = time.toLocal();
  return '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';
}

/// Day on the phone: `12 Ara`.
String formatDay(DateTime time) {
  final day = time.toLocal();
  return '${day.day} ${_months[day.month - 1]}';
}

String _twoDigits(int value) => '$value'.padLeft(2, '0');

/// Time left as `dd:ss`, for example `00:42`. Started seconds count as whole ones, so
/// that `00:00` never shows. An hour is `60:00`.
String formatCountdown(Duration left) {
  final seconds = (left.inMilliseconds / Duration.millisecondsPerSecond).ceil();
  return '${_twoDigits(seconds ~/ 60)}:${_twoDigits(seconds % 60)}';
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

/// Day on the phone, with the year when it is not the one of [now]: `12 Ara`,
/// `12 Ara 2025`.
String formatDate(DateTime time, DateTime now) {
  final year = time.toLocal().year;
  return year == now.toLocal().year
      ? formatDay(time)
      : '${formatDay(time)} $year';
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
  return formatDate(time, now);
}

/// Heading of a day in a list: `Bugün`, `Dün`, `12 Aralık`, and `12 Aralık 2025` for
/// another year. The day is the one of the phone.
String formatDayHeading(DateTime time, DateTime now) {
  final day = time.toLocal();
  final today = now.toLocal();
  final date = DateTime(day.year, day.month, day.day);
  if (date == DateTime(today.year, today.month, today.day)) return 'Bugün';
  if (date == DateTime(today.year, today.month, today.day - 1)) return 'Dün';
  final text = '${day.day} ${_fullMonths[day.month - 1]}';
  return day.year == today.year ? text : '$text ${day.year}';
}

const _fullMonths = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık',
];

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
