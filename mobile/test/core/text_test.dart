import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/core/format.dart';
import 'package:serverhelm/core/turkish_text.dart';

void main() {
  test('upper case follows Turkish rules', () {
    expect(toUpperTurkish('Bildirimler'), 'BİLDİRİMLER');
    expect(toUpperTurkish('Açık uyarılar (2)'), 'AÇIK UYARILAR (2)');
    expect(toUpperTurkish('Sunucu sağlığı'), 'SUNUCU SAĞLIĞI');
  });

  test('initials use the first and the last word', () {
    expect(initialsOf('Deniz Korkmaz'), 'DK');
    expect(initialsOf('ipek su yılmaz'), 'İY');
    expect(initialsOf('  Umut '), 'U');
    expect(initialsOf(''), '');
  });

  test('percentages are whole numbers with a leading sign', () {
    expect(formatPercent(34.4), '%34');
    expect(formatPercent(0), '%0');
    expect(formatPercent(null), '-');
  });

  test('the uptime uses the largest unit that fits', () {
    final now = DateTime(2030, 5, 6, 12);
    String after(Duration time) => formatUptime(now.subtract(time), now);

    expect(after(const Duration(days: 12, hours: 3)), '12 gün çalışıyor');
    expect(after(const Duration(hours: 24)), '1 gün çalışıyor');
    expect(after(const Duration(hours: 23, minutes: 59)), '23 sa çalışıyor');
    expect(after(const Duration(minutes: 60)), '1 sa çalışıyor');
    expect(after(const Duration(minutes: 59)), '59 dk çalışıyor');
    expect(after(const Duration(seconds: 5)), '1 dk çalışıyor');
    expect(after(const Duration(seconds: -5)), '1 dk çalışıyor');
    expect(formatUptime(null, now), '-');
  });

  test('the time that has passed is short', () {
    final now = DateTime(2030, 5, 6, 12);
    String at(DateTime time) => formatElapsed(time.toUtc(), now.toUtc());

    expect(at(DateTime(2030, 5, 6, 12, 0, 20)), 'şimdi');
    expect(at(DateTime(2030, 5, 6, 11, 59, 1)), 'şimdi');
    expect(at(DateTime(2030, 5, 6, 11, 56)), '4 dk önce');
    expect(at(DateTime(2030, 5, 6, 9)), '3 sa önce');
    expect(at(DateTime(2030, 5, 5, 12, 1)), '23 sa önce');
    expect(at(DateTime(2030, 5, 5, 12)), 'dün');
    expect(at(DateTime(2030, 5, 5)), 'dün');
    expect(at(DateTime(2030, 5, 4, 23, 59)), '4 May');
    expect(at(DateTime(2030, 1, 31)), '31 Oca');
    expect(at(DateTime(2029, 12, 12)), '12 Ara 2029');
  });

  test('degrees are whole numbers', () {
    expect(formatTemperature(53.6), '54 °C');
    expect(formatTemperature(0), '0 °C');
    expect(formatTemperature(null), '-');
  });

  test('memory is in GB, with a decimal where needed', () {
    const mb = 1 << 20;
    expect(formatMemory(2048 * mb), '2 GB');
    expect(formatMemory(1536 * mb), '1,5 GB');
    expect(formatMemory(512 * mb), '0,5 GB');
    expect(formatMemory(2047 * mb), '2 GB');
    expect(formatMemory(16 * mb), '0,1 GB');
  });

  test('ping, speed and amounts of a server', () {
    const gb = 1 << 30;
    expect(formatPing(42), '42 ms');
    expect(formatPing(0), '1 ms');
    expect(formatSpeed(9600000), '1,2 MB/sn');
    expect(formatSpeed(0), '0,0 MB/sn');
    expect(
      formatAmount((4.2 * gb).round(), (13.5 * gb).round()),
      '4,2 / 13,5 GB',
    );
    expect(formatAmount((99.96 * gb).round(), 466 * gb), '100 / 466 GB');
    expect(formatAmount((334.6 * gb).round(), 999 * gb), '335 / 999 GB');
    expect(formatAmount(1434 * gb, 4096 * gb), '1,4 / 4 TB');
    expect(formatAmount(500 * gb, 1000 * gb), '0,5 / 1 TB');
  });

  test('chart times are in the zone of the phone', () {
    final time = DateTime(2030, 12, 6, 4, 5);
    expect(formatClock(time.toUtc()), '04:05');
    expect(formatDay(time.toUtc()), '6 Ara');
  });

  test('a date has its year when that is not this one', () {
    final now = DateTime(2026, 12, 15);
    expect(formatDate(DateTime(2026, 12, 31, 12), now), '31 Ara');
    expect(formatDate(DateTime(2027, 1, 14, 12), now), '14 Oca 2027');
  });

  test('numbers have at most two decimals and a comma', () {
    expect(formatNumber(90), '90');
    expect(formatNumber(100.0), '100');
    expect(formatNumber(1.5), '1,5');
    expect(formatNumber(100 / 60), '1,67');
    expect(parseNumber('82,5'), 82.5);
    expect(parseNumber(' 82.5 '), 82.5);
    for (final text in ['', ',', '1,2,3', 'x', 'NaN', 'Infinity']) {
      expect(parseNumber(text), isNull, reason: text);
    }
  });

  test('a duration is in minutes where they are whole', () {
    expect(formatDuration(300), '5 dk');
    expect(formatDuration(60), '1 dk');
    expect(formatDuration(3600), '60 dk');
    expect(formatDuration(90), '90 sn');
    expect(formatDuration(10), '10 sn');
  });

  test('a share of time has one decimal and a comma', () {
    expect(formatAvailability(99.8), '%99,8');
    expect(formatAvailability(100), '%100,0');
    expect(formatAvailability(0), '%0,0');
    expect(formatAvailability(null), '-');
  });

  test('the total time of a report changes its unit', () {
    for (final (seconds, text) in [
      (0, '0 dk'),
      (-5, '0 dk'),
      (20, '1 dk'),
      (89, '1 dk'),
      (59 * 60, '59 dk'),
      // Rounded first: never "60 dk" and never "48,0 sa".
      (3599, '1,0 sa'),
      (4320, '1,2 sa'),
      (47 * 3600, '47,0 sa'),
      (48 * 3600 - 1, '2 gün'),
      (60 * 3600 + 1, '3 gün'),
      (90 * 86400, '90 gün'),
    ]) {
      expect(
        formatTotalTime(Duration(seconds: seconds)),
        text,
        reason: '$seconds',
      );
    }
  });

  test('a day heading is the day of the phone', () {
    final now = DateTime(2026, 3, 1, 0, 10);
    for (final (time, text) in [
      (DateTime(2026, 3, 1, 23, 59), 'Bugün'),
      (DateTime(2026, 3), 'Bugün'),
      (DateTime(2026, 2, 28, 23, 59), 'Dün'),
      (DateTime(2026, 2, 27, 23, 59), '27 Şubat'),
      (DateTime(2025, 12, 12, 12), '12 Aralık 2025'),
    ]) {
      expect(formatDayHeading(time.toUtc(), now.toUtc()), text);
    }
  });
}
