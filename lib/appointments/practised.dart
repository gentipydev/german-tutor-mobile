import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../course/allowance.dart';

/// What has worked so far in the rehearsals of an appointment, for the ticks on
/// its page. It belongs to the sentences they were practised with ([said]): an
/// appointment that is about something else now has none yet.
@immutable
class Practised {
  const Practised({
    required this.said,
    this.sentences = const {},
    this.rounds = const {},
    this.calls = const [],
  });

  /// As the phone keeps it; null for anything it can't read.
  static Practised? fromJson(Object? json) {
    if (json is! Map) return null;
    List<T> list<T>(String key) => [
      if (json[key] case final List<Object?> all) ...all.whereType<T>(),
    ];
    return Practised(
      said: list('said'),
      sentences: {...list<int>('sentences')},
      rounds: {...list<int>('rounds')},
      calls: list('calls'),
    );
  }

  /// The three sentences, in German.
  final List<String> said;

  /// Those that have worked, by their places from 0, and the rounds that are
  /// done.
  final Set<int> sentences, rounds;

  /// The calls whose result the phone hasn't got yet.
  final List<String> calls;

  /// No more than these are asked for: a call the backend never wrote the end of
  /// has no result.
  static const _most = 3;

  Practised waitingFor(String call) {
    final all = [...calls.where((c) => c != call), call];
    return Practised(
      said: said,
      sentences: sentences,
      rounds: rounds,
      calls: all.sublist(math.max(0, all.length - _most)),
    );
  }

  /// [call] is over; [result]: how it went, null: it has none. (A call that
  /// isn't waited for was about other sentences: these have come since.)
  Practised heard(String call, MissionResult? result) => !calls.contains(call)
      ? this
      : Practised(
          said: said,
          sentences: {
            ...sentences,
            for (final at in result?.usedAt ?? const <int>[])
              if (at >= 0 && at < said.length) at,
          },
          rounds: {
            ...rounds,
            if (result case MissionResult(done: true, :final round?)) round,
          },
          calls: [
            for (final c in calls)
              if (c != call) c,
          ],
        );

  Map<String, dynamic> toJson() => {
    'said': said,
    'sentences': [...sentences],
    'rounds': [...rounds],
    'calls': calls,
  };
}
