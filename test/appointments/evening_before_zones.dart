import 'dart:io';

import 'package:german_tutor_mobile/appointments/evening_before.dart';

/// Run by evening_before_test.dart in a process of its own, with another `TZ`: a
/// running Dart can't change its time zone. Each argument is `at>now`, in UTC. What
/// it says for each: the reminder by the clock there, and in UTC; or `none`.
void main(List<String> cases) {
  for (final one in cases) {
    final [at, now] = [for (final t in one.split('>')) DateTime.parse(t)];
    final comes = EveningBefore.of(at, now: now);
    stdout.writeln(
      comes == null
          ? 'none'
          : '${comes.toString().substring(0, 16)} '
                '${comes.toUtc().toIso8601String().substring(0, 16)}Z',
    );
  }
}
