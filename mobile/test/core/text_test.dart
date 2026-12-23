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
}
