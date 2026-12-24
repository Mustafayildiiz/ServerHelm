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
}
