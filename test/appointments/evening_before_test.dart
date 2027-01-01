import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/evening_before.dart';

/// When the reminder of an appointment comes: at 18:00 on the evening before.
void main() {
  DateTime? comes(DateTime at, DateTime now) => EveningBefore.of(at, now: now);

  test('at 18:00 on the evening before', () {
    final at = DateTime(2027, 1, 14, 9, 30);
    expect(comes(at, DateTime(2027, 1, 10, 12)), DateTime(2027, 1, 13, 18));
    // (Early or late in the day, it is the same evening.)
    for (final hour in [0, 7, 23]) {
      expect(
        comes(DateTime(2027, 1, 14, hour), DateTime(2027, 1, 10)),
        DateTime(2027, 1, 13, 18),
      );
    }
    expect(
      comes(DateTime(2027, 1, 1, 9), DateTime(2026, 12, 20)),
      DateTime(2026, 12, 31, 18),
    );
  });

  test('made on that evening already: none comes', () {
    final tomorrow = DateTime(2027, 1, 14, 9, 30);
    expect(comes(tomorrow, DateTime(2027, 1, 13, 19)), isNull);
    expect(comes(tomorrow, DateTime(2027, 1, 13, 18)), isNull);
    expect(
      comes(tomorrow, DateTime(2027, 1, 13, 17, 59)),
      DateTime(2027, 1, 13, 18),
    );
    // On the day itself, and when it is over.
    expect(comes(tomorrow, DateTime(2027, 1, 14, 8)), isNull);
    expect(comes(tomorrow, DateTime(2027, 1, 15, 8)), isNull);
  });

  group('by the phone\'s clock:', () {
    /// What [cases] come to on a phone in [zone].
    Future<List<String>> there(String zone, List<String> cases) async {
      final flutter = Platform.environment['FLUTTER_ROOT'];
      final run = await Process.run(
        flutter == null ? 'dart' : '$flutter/bin/cache/dart-sdk/bin/dart',
        ['test/appointments/evening_before_zones.dart', ...cases],
        environment: {'TZ': zone},
      );
      expect(run.exitCode, 0, reason: '${run.stderr}');
      return const LineSplitter().convert('${run.stdout}');
    }

    test('the nights the clocks change', () async {
      expect(
        await there('Europe/Berlin', [
          // Summer time begins on Sunday, 28 March 2027, at two in the morning.
          // Sunday at 9:30: on Saturday, still winter time.
          '2027-03-28T07:30Z>2027-03-20T10:00Z',
          // Monday at 9:30: on Sunday, already summer time.
          '2027-03-29T07:30Z>2027-03-20T10:00Z',
          // It ends on Sunday, 31 October 2027. Sunday at 9:30, Monday at 9:30.
          '2027-10-31T08:30Z>2027-10-20T10:00Z',
          '2027-11-01T08:30Z>2027-10-20T10:00Z',
          // At 17:59 on the Saturday, and at 18:00.
          '2027-03-28T07:30Z>2027-03-27T16:59Z',
          '2027-03-28T07:30Z>2027-03-27T17:00Z',
        ]),
        [
          '2027-03-27 18:00 2027-03-27T17:00Z',
          '2027-03-28 18:00 2027-03-28T16:00Z',
          '2027-10-30 18:00 2027-10-30T16:00Z',
          '2027-10-31 18:00 2027-10-31T17:00Z',
          '2027-03-27 18:00 2027-03-27T17:00Z',
          'none',
        ],
      );
    });

    test('another time zone', () async {
      // Thursday, 14 January 2027, 9:30 in Berlin.
      const one = '2027-01-14T08:30Z>2027-01-10T10:00Z';
      expect(
        {
          for (final zone in [
            'Europe/Berlin',
            'Europe/Istanbul',
            'America/New_York',
            'Pacific/Auckland',
            'UTC',
          ])
            zone: (await there(zone, [one])).single,
        },
        {
          'Europe/Berlin': '2027-01-13 18:00 2027-01-13T17:00Z',
          'Europe/Istanbul': '2027-01-13 18:00 2027-01-13T15:00Z',
          // (There it is 3:30 in the night, and 21:30 in the evening.)
          'America/New_York': '2027-01-13 18:00 2027-01-13T23:00Z',
          'Pacific/Auckland': '2027-01-13 18:00 2027-01-13T05:00Z',
          'UTC': '2027-01-13 18:00 2027-01-13T18:00Z',
        },
      );
    });
  });
}
