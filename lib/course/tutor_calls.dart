import 'dart:async';

import 'allowance.dart';
import 'invitation.dart';
import 'minutes_reminder.dart';

/// The next call, as the learner and the tutor agreed on it in a
/// conversation ("Ruf mich morgen um sechs an"): when, who calls, and the
/// question they open with, once the backend has written it.
class AgreedCall {
  const AgreedCall({
    required this.at,
    required this.tutor,
    this.question,
    this.questionEn,
  });

  static AgreedCall? fromJson(Object? json) {
    if (json is! Map) return null;
    final at = DateTime.tryParse('${json['at']}');
    final tutor = json['tutor'];
    if (at == null || tutor is! String) return null;
    return AgreedCall(
      at: at,
      tutor: tutor,
      question: json['question'] as String?,
      questionEn: json['question_en'] as String?,
    );
  }

  final DateTime at;

  /// The tutor's name: the notification is from them.
  final String tutor;
  final String? question, questionEn;

  AgreedCall movedTo(DateTime at) => AgreedCall(
    at: at,
    tutor: tutor,
    question: question,
    questionEn: questionEn,
  );

  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'tutor': tutor,
    'question': question,
    'question_en': questionEn,
  };
}

/// Where the phone keeps the agreed call: with the learner's own documents
/// (wiped with them).
abstract interface class CallMarks {
  AgreedCall? get agreed;
  Future<void> setAgreed(AgreedCall? call);
}

/// The same for one run of the app (tests, and a phone without its store).
class MemoryCallMarks implements CallMarks {
  MemoryCallMarks([this.agreed]);

  @override
  AgreedCall? agreed;

  @override
  Future<void> setAgreed(AgreedCall? call) async => agreed = call;
}

/// The calls the learner agrees on with the tutor: there is one at a time,
/// and at its time a notification comes, set on the phone itself.
class TutorCalls {
  TutorCalls({required this.alerts, required this.marks, this.invitation});

  final CallAlerts alerts;
  final CallMarks marks;

  /// After a long break; null: none.
  final Invitation? invitation;

  /// A conversation this long before the agreed time is the agreed one (as
  /// the backend counts it).
  static const early = Duration(minutes: 30);

  AgreedCall? _wanted;

  /// What the phone answered for the time [_askedFor]: its question comes
  /// once for each call, not again when the tutor's question follows.
  DateTime? _askedFor;
  Future<bool>? _allowed;

  /// The [call] was agreed on, or has its question now: the phone may be
  /// asked whether the app may notify. False if it may not: nothing is set.
  /// [help]: English under the German (A0–A1).
  Future<bool> agree(AgreedCall call, {bool help = false}) async {
    _wanted = call;
    if (_askedFor != call.at) {
      _askedFor = call.at;
      _allowed = alerts.ask();
    }
    final allowed = await _allowed!;
    // A later word (another time, its question, or none) counts instead.
    if (!identical(_wanted, call)) return allowed;
    if (!allowed) {
      await _drop(); // the time agreed on before doesn't hold any more
      return false;
    }
    await _set(call, help);
    return true;
  }

  Future<void> _set(AgreedCall call, bool help) async {
    await marks.setAgreed(call);
    final question = call.question;
    final (de, en) = question == null
        ? (CallWords.body, CallWords.bodyEn)
        : (question, call.questionEn);
    await alerts.set(
      at: call.at,
      title: call.tutor,
      body: help && en != null ? '$de\n$en' : de,
    );
  }

  /// There is no agreed call any more.
  Future<void> cancel() {
    _wanted = null;
    return _drop();
  }

  Future<void> _drop() async {
    _askedFor = null;
    await alerts.cancel();
    await marks.setAgreed(null);
  }

  /// The agreed call, if it is still to come.
  AgreedCall? pending(DateTime now) => switch (marks.agreed) {
    final call? when call.at.isAfter(now) => call,
    _ => null,
  };

  /// A conversation is starting: if it is the agreed one, its notification
  /// isn't needed any more.
  Future<void> callStarts(DateTime now) async {
    unawaited(alerts.talkBegins(now));
    unawaited(invitation?.here(now));
    final call = marks.agreed;
    if (call == null || now.isBefore(call.at.subtract(early))) return;
    await cancel();
  }

  /// The learner's [minutes] are used up, and only come back after the agreed
  /// time: the call moves to the same time of day once they're back. The
  /// moved call, or null if it stays.
  Future<AgreedCall?> fit(
    LiveAllowance minutes,
    DateTime now, {
    bool help = false,
  }) async {
    final call = pending(now);
    if (call == null ||
        !minutes.usedUpAt(now) ||
        !call.at.isBefore(minutes.renewsAt)) {
      return null;
    }
    final at = call.at.toLocal(), back = minutes.renewsAt.toLocal();
    DateTime on(int day) =>
        DateTime(back.year, back.month, day, at.hour, at.minute);
    final same = on(back.day);
    final moved = call.movedTo(same.isBefore(back) ? on(back.day + 1) : same);
    _wanted = moved;
    _askedFor = moved.at;
    _allowed = Future.value(true);
    await _set(moved, help);
    return moved;
  }
}

/// The agreed call in words. The tutor page avoids du and Sie; the
/// notification's question is the tutor's own.
abstract final class CallWords {
  /// The notification while there is no question for it.
  static const body = 'Zeit für unser Gespräch!';
  static const bodyEn = "It's time for our conversation!";

  static String agreed(String tutor, DateTime at, DateTime now) =>
      '$tutor meldet sich ${when(at, now)}.';
  static String agreedEn(String tutor, DateTime at, DateTime now) =>
      '$tutor will be in touch ${whenEn(at, now)}.';

  static const moved = 'Neue Zeit fürs Gespräch';
  static String movedTo(String tutor, DateTime at, DateTime now) =>
      '${agreed(tutor, at, now)} Dann sind wieder Minuten da.';
  static String movedToEn(String tutor, DateTime at, DateTime now) =>
      '${agreedEn(tutor, at, now)} There are minutes again then.';

  static const cancelled = 'Das Gespräch ist abgesagt.';
  static const cancelledEn = 'The conversation is cancelled.';

  /// "morgen um 18:00".
  static String when(DateTime at, DateTime now) {
    final local = at.toLocal(), clock = MinutesWords.clock(at);
    return switch (_daysTo(at, now)) {
      0 => 'heute um $clock',
      1 => 'morgen um $clock',
      < 7 => 'am ${_days[local.weekday - 1].$1} um $clock',
      _ =>
        'am ${_days[local.weekday - 1].$1}, ${local.day}.${local.month}., '
            'um $clock',
    };
  }

  static String whenEn(DateTime at, DateTime now) {
    final local = at.toLocal(), clock = MinutesWords.clock(at);
    return switch (_daysTo(at, now)) {
      0 => 'today at $clock',
      1 => 'tomorrow at $clock',
      < 7 => 'on ${_days[local.weekday - 1].$2} at $clock',
      _ =>
        'on ${_days[local.weekday - 1].$2}, ${local.day}/${local.month}, '
            'at $clock',
    };
  }

  /// Whole days on the calendar (in UTC, where every day has 24 hours).
  static int _daysTo(DateTime at, DateTime now) {
    DateTime day(DateTime t) => DateTime.utc(t.year, t.month, t.day);
    return day(at.toLocal()).difference(day(now.toLocal())).inDays;
  }

  static const _days = [
    ('Montag', 'Monday'),
    ('Dienstag', 'Tuesday'),
    ('Mittwoch', 'Wednesday'),
    ('Donnerstag', 'Thursday'),
    ('Freitag', 'Friday'),
    ('Samstag', 'Saturday'),
    ('Sonntag', 'Sunday'),
  ];
}
