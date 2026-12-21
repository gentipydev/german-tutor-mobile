import 'package:flutter/foundation.dart';

/// What a learner has practised of one rule, wherever they met it: a round on
/// its card, an exercise of a unit, a card of the review (2026-12-21). A few
/// numbers for each rule, never a row for each answer, kept with the course's
/// state as the card `rule:<pattern>`.
///
/// It is apart from what the tutor heard in conversations (the brain's
/// patterns): mastering a rule takes both, and only this says anything of a
/// beginner's rules or of those the tutor doesn't listen for.
@immutable
class RulePractice {
  const RulePractice({
    this.right = 0,
    this.wrong = 0,
    this.days = 0,
    this.day,
    this.lately = '',
  });

  /// From the state a card keeps; [none] for anything that can't be read.
  factory RulePractice.fromState(Map<String, dynamic>? state) =>
      switch (state?['p']) {
        final Map<dynamic, dynamic> p => RulePractice(
          right: _count(p['r']),
          wrong: _count(p['w']),
          days: _count(p['d']),
          day: switch (p['on']) {
            final String day when day.isNotEmpty => day,
            _ => null,
          },
          lately: switch (p['l']) {
            final String l when RegExp(r'^[01]*$').hasMatch(l) =>
              l.length <= keep ? l : l.substring(l.length - keep),
            _ => '',
          },
        ),
        _ => none,
      };

  static const none = RulePractice();

  static int _count(Object? value) => switch (value) {
    final num n when n > 0 => n.toInt(),
    _ => 0,
  };

  /// Answers so far, at the first try.
  final int right, wrong;

  /// On how many different days one was right, and the last such day
  /// ("2026-12-21", the learner's calendar).
  final int days;
  final String? day;

  /// The last [keep] answers, the newest at the end: "1101".
  final String lately;

  static const keep = 10;

  int get answers => right + wrong;
  bool get any => answers > 0;

  /// Whether it isn't going well: the last answer was wrong, or two of the
  /// last five.
  bool get trouble =>
      lately.endsWith('0') || '0'.allMatches(_last(5)).length >= 2;

  /// How many of the last five were wrong.
  int get slips => '0'.allMatches(_last(5)).length;

  String _last(int n) =>
      lately.length <= n ? lately : lately.substring(lately.length - n);

  /// One more answer, on [today].
  RulePractice answered({required bool right, required String today}) {
    final all = '$lately${right ? 1 : 0}';
    return RulePractice(
      right: this.right + (right ? 1 : 0),
      wrong: wrong + (right ? 0 : 1),
      days: days + (right && day != today ? 1 : 0),
      day: right ? today : day,
      lately: all.length <= keep ? all : all.substring(all.length - keep),
    );
  }

  /// [state] with this practice in it: whatever else the card keeps stays.
  Map<String, dynamic> into(Map<String, dynamic>? state) => {
    ...?state,
    'p': {
      'r': right,
      'w': wrong,
      'd': days,
      'on': ?day,
      if (lately.isNotEmpty) 'l': lately,
    },
  };

  @override
  bool operator ==(Object other) =>
      other is RulePractice &&
      other.right == right &&
      other.wrong == wrong &&
      other.days == days &&
      other.day == day &&
      other.lately == lately;

  @override
  int get hashCode => Object.hash(right, wrong, days, day, lately);

  @override
  String toString() => 'RulePractice(${into(null)['p']})';
}
