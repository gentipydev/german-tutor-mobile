import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/notebook/german_dates.dart';

void main() {
  final now = DateTime(2026, 12, 9, 10, 30);

  test('recent days by name, then the date', () {
    String de(DateTime d) => germanDay(d, now: now);
    String en(DateTime d) => englishDay(d, now: now);
    expect(de(DateTime(2026, 12, 9, 0, 5)), 'heute');
    expect(de(DateTime(2026, 12, 8, 23, 59)), 'gestern');
    expect(de(DateTime(2026, 12, 7, 8)), 'vorgestern');
    expect(de(DateTime(2026, 12, 5)), 'vor 4 Tagen');
    expect(de(DateTime(2026, 12, 3)), 'vor 6 Tagen');
    expect(de(DateTime(2026, 12, 2)), 'am 2. Dezember');
    expect(de(DateTime(2026, 3, 8)), 'am 8. März');
    expect(de(DateTime(2025, 12, 8)), 'am 8. Dezember 2025');
    expect(en(DateTime(2026, 12, 9, 0, 5)), 'today');
    expect(en(DateTime(2026, 12, 8)), 'yesterday');
    expect(en(DateTime(2026, 12, 7)), '2 days ago');
    expect(en(DateTime(2026, 12, 2)), 'on 2 December');
    expect(en(DateTime(2025, 12, 8)), 'on 8 December 2025');
    expect(capitalized('gestern'), 'Gestern');
  });

  test('across the year and a clock a little ahead', () {
    final newYear = DateTime(2027, 1, 1, 9);
    expect(germanDay(DateTime(2026, 12, 31, 22), now: newYear), 'gestern');
    expect(
      germanDay(DateTime(2026, 12, 20), now: newYear),
      'am 20. Dezember 2026',
    );
    expect(germanDay(DateTime(2026, 12, 9, 10, 31), now: now), 'heute');
    expect(germanDay(DateTime(2026, 12, 10), now: now), 'heute');
  });

  test(
    'calendar days, whatever the hours: a daylight-saving night is one day',
    () {
      // 29 March 2026: clocks went forward in Europe, so that day had 23 hours.
      expect(
        daysAgo(DateTime(2026, 3, 29, 0, 30), DateTime(2026, 3, 30, 0, 10)),
        1,
      );
      expect(
        daysAgo(DateTime(2026, 10, 24, 23, 50), DateTime(2026, 10, 25, 23, 40)),
        1,
      );
    },
  );

  test('a UTC time from the backend is read in local time', () {
    final utc = DateTime.utc(2026, 12, 8, 23, 30);
    final local = utc.toLocal();
    final expected = local.day == 8 ? 'gestern' : 'heute';
    expect(germanDay(utc, now: DateTime(2026, 12, 9, 12)), expected);
  });
}
