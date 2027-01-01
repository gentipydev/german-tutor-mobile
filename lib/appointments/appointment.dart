import 'dart:math';

import 'package:flutter/foundation.dart';

import 'appointments_words.dart';

/// The learner's own appointment and the places there are for one, as the
/// backend sends them (`/v1/appointments`, app/api/routes/appointments.py) and
/// the phone keeps them.

Both _both(Object? json) =>
    (de: (json! as Map)['de'] as String, en: (json as Map)['en'] as String);
List<Both> _all(Object? json) => [for (final b in json! as List) _both(b)];
Map<String, Object?> _json(Both b) => {'de': b.de, 'en': b.en};

extension SameInBoth on Both {
  /// "Bank" is "Bank": a help line would only say it twice.
  bool get same => de == en;
}

/// A sentence that is said, and what its recording is called
/// (`AppointmentClips`); null: it can't have one.
@immutable
class Said {
  const Said(this.text, {this.sound});

  Said.fromJson(Map<String, dynamic> json)
    : this(_both(json), sound: json['sound'] as String?);

  static List<Said> listFrom(Object? json) => [
    for (final s in json! as List) Said.fromJson(s as Map<String, dynamic>),
  ];

  final Both text;
  final String? sound;

  Map<String, Object?> toJson() => {..._json(text), 'sound': ?sound};
}

/// A question people there ask, with two good answers to it: a short one and a
/// full one.
@immutable
class OfficeQuestion {
  const OfficeQuestion(this.said, {this.answers = const []});

  factory OfficeQuestion.fromJson(Map<String, dynamic> json) => OfficeQuestion(
    Said.fromJson(json),
    answers: [
      for (final key in const ['short', 'full'])
        if (json[key] case final answer?) _both(answer),
    ],
  );

  final Said said;
  final List<Both> answers;
}

/// A fact about such an appointment, read on a day at its official source.
@immutable
class CheckedFact {
  const CheckedFact(this.text, {required this.source, required this.read});

  CheckedFact.fromJson(Map<String, dynamic> json)
    : this(
        _both(json),
        source: json['source'] as String,
        read: DateTime.parse(json['read'] as String),
      );

  final Both text;
  final String source;
  final DateTime read;
}

/// A number worth having there: 112 at the doctor's.
@immutable
class OfficeNumber {
  const OfficeNumber(this.number, {required this.dial, required this.what});

  factory OfficeNumber.fromJson(Map<String, dynamic> json) => OfficeNumber(
    json['number'] as String,
    dial: json['dial'] as String,
    what: CheckedFact.fromJson(json),
  );

  /// As it is written ("116 116"), and as it is dialled.
  final String number, dial;
  final CheckedFact what;
}

/// One of the reasons people go to a place for, with a rehearsal that is ready:
/// nobody has to write its sentences, also without a connection. Or what is true
/// of any other reason there ([OfficePlace.general]).
@immutable
class OfficeReason {
  const OfficeReason({
    required this.id,
    required this.matter,
    required this.scene,
    required this.said,
    required this.facts,
    this.questions = const [],
    this.papers = const [],
    this.askFirst,
    this.numbers = const [],
  });

  factory OfficeReason.fromJson(Map<String, dynamic> json) => OfficeReason(
    id: json['id'] as String,
    matter: switch (json['matter']) {
      null => null,
      final matter => _both(matter),
    },
    scene: _both(json['scene']),
    said: Said.listFrom(json['phrases']),
    facts: _readable(json['facts'], CheckedFact.fromJson),
    questions: _readable(json['questions'], OfficeQuestion.fromJson),
    papers: _readable(json['papers'], CheckedFact.fromJson),
    askFirst: _readable([?json['ask_first']], CheckedFact.fromJson).firstOrNull,
    numbers: _readable(json['numbers'], OfficeNumber.fromJson),
  );

  final String id;

  /// What it is about, to pick; null: any other reason.
  final Both? matter;
  final Both scene;

  /// The three sentences.
  final List<Said> said;
  final List<CheckedFact> facts;
  final List<OfficeQuestion> questions;

  /// What one brings along, or has ready for a call.
  final List<CheckedFact> papers;

  /// That it isn't the same everywhere, and to ask before; null: nothing to ask.
  final CheckedFact? askFirst;
  final List<OfficeNumber> numbers;
}

/// What helps on the day itself, wherever it is.
@immutable
class DayWords {
  const DayWords({
    required this.show,
    this.notUnderstood = const [],
    this.notUnderstoodPhone = const [],
    this.phoneHello,
  });

  /// As the backend's answer has it; the app's own line alone for one from
  /// before the day's words.
  factory DayWords.from(Map<String, dynamic>? json) {
    final day = json?['day'];
    Said? one(Object? said) => _readable([said], Said.fromJson).firstOrNull;
    return day is! Map
        ? const DayWords(show: Said(AppointmentWords.show))
        : DayWords(
            show: one(day['show']) ?? const Said(AppointmentWords.show),
            notUnderstood: _readable(day['not_understood'], Said.fromJson),
            notUnderstoodPhone: _readable(
              day['not_understood_phone'],
              Said.fromJson,
            ),
            phoneHello: one(day['phone_hello']),
          );
  }

  /// The line to show at a counter, or to say on the phone.
  final Said show;

  /// What to say when one doesn't understand, there and on the phone.
  final List<Said> notUnderstood, notUnderstoodPhone;

  /// What one says first on the phone.
  final Said? phoneHello;
}

/// A place one has an appointment at: the Bürgeramt, the doctor. Or a kind of
/// [letter] from an office: then the appointment is the phone call about it.
@immutable
class OfficePlace {
  const OfficePlace({
    required this.id,
    required this.name,
    required this.matters,
    required this.facts,
    required this.scene,
    required this.said,
    this.otherNames = const [],
    this.reasons = const [],
    this.general,
    this.private = false,
    this.letter = false,
  });

  factory OfficePlace.fromJson(Map<String, dynamic> json) => OfficePlace(
    id: json['id'] as String,
    name: _both(json['name']),
    matters: _all(json['matters']),
    facts: _readable(json['facts'], CheckedFact.fromJson),
    scene: _both(json['situation']),
    said: Said.listFrom(json['phrases']),
    otherNames: [
      if (json['other_names'] case final List<Object?> names)
        ...names.whereType<String>(),
    ],
    reasons: _readable(json['reasons'], OfficeReason.fromJson),
    general: _readable([?json['general']], OfficeReason.fromJson).firstOrNull,
    private: json['private'] == true,
    letter: json['letter'] == true,
  );

  /// All of an answer's, the letters last; one this app can't read is left out.
  static List<OfficePlace> listFrom(Map<String, dynamic>? json) => [
    ..._readable(json?['situations'], OfficePlace.fromJson),
    ..._readable(json?['letters'], OfficePlace.fromJson),
  ];

  final String id;
  final Both name;

  /// What the same office is called elsewhere: "Bürgerbüro".
  final List<String> otherNames;

  /// What it is often about, to pick from.
  final List<Both> matters;

  /// For any reason there; [factsOf] has those of one.
  final List<CheckedFact> facts;

  /// Its own wording: there also without a connection.
  final Both scene;
  final List<Said> said;

  /// Those of [matters] with a rehearsal of their own; none from a backend from
  /// before them (2026-12-31).
  final List<OfficeReason> reasons;

  /// What fits any other reason there.
  final OfficeReason? general;

  /// What brings people there is private: the tutor is told nothing of it.
  final bool private;
  final bool letter;

  /// The offered reason that was picked as [matter]; null: words of their own.
  OfficeReason? offered(String matter) =>
      reasons.where((r) => r.matter?.de == matter).firstOrNull;

  /// What there is for [reason] ([Appointment.reason]): its questions, its papers.
  OfficeReason? of(String? reason) =>
      reasons.where((r) => r.id == reason).firstOrNull ?? general;

  /// The facts for [reason].
  List<CheckedFact> factsOf(String? reason) => of(reason)?.facts ?? facts;
}

/// The learner's own appointment, or the phone call they want to make about a
/// [letter] (its day is the day of the call).
@immutable
class Appointment {
  const Appointment({
    required this.id,
    required this.place,
    required this.at,
    required this.dayOnly,
    required this.overAt,
    required this.asked,
    required this.personal,
    required this.kept,
    required this.scene,
    required this.said,
    this.reason,
    this.letter = false,
    this.waiting = false,
  });

  factory Appointment.fromJson(Map<String, dynamic> json) => Appointment(
    id: json['id'] as String,
    place: json['situation'] as String,
    at: DateTime.parse(json['at'] as String),
    dayOnly: json['day_only'] as bool,
    overAt: DateTime.parse(json['over_at'] as String),
    asked: json['asked'] as bool,
    personal: json['personal'] as bool,
    kept: json['kept'] as bool,
    scene: _both(json['scene']),
    said: Said.listFrom(json['phrases']),
    reason: json['reason'] as String?,
    letter: json['letter'] == true,
    waiting: json['waiting'] == true,
  );

  static List<Appointment> listFrom(Map<String, dynamic>? json) => [
    ..._readable(json?['appointments'], Appointment.fromJson),
    ..._readable(json?['letters'], Appointment.fromJson),
  ]..sort((a, b) => a.at.compareTo(b.at));

  /// As the phone made it, before the backend has it: with the wording of the
  /// offered reason that was picked as [matter], else the place's own.
  factory Appointment.here({
    required String id,
    required OfficePlace place,
    required DateTime at,
    required bool dayOnly,
    String matter = '',
  }) {
    final reason = place.offered(matter);
    return Appointment(
      id: id,
      place: place.id,
      at: at,
      dayOnly: dayOnly,
      // (As the backend counts it: app/appointments/models.py.)
      overAt: at.add(Duration(hours: dayOnly ? 6 : 1)),
      asked: false,
      personal: reason != null,
      kept: false,
      scene: reason?.scene ?? place.scene,
      said: reason?.said ?? place.said,
      reason: reason?.id,
      letter: place.letter,
      waiting: true,
    );
  }

  final String id;

  /// Which [OfficePlace].
  final String place;

  /// With [dayOnly]: noon of that day.
  final DateTime at, overAt;
  final bool dayOnly;

  /// The tutor has asked how it was.
  final bool asked;

  /// With a wording of its own, the learner's or an offered reason's; and
  /// whether the backend keeps it ([kept]: not where the reason is private, then
  /// only this phone does).
  final bool personal, kept;
  final Both scene;

  /// The three sentences, with their recordings' names.
  final List<Said> said;
  List<Both> get phrases => [for (final s in said) s.text];

  /// Which of the place's reasons the wording was made from
  /// ([OfficeReason.id]); null: a backend that doesn't know them.
  final String? reason;
  final bool letter;

  /// Not at the backend yet.
  final bool waiting;

  bool overBy(DateTime now) => !now.isBefore(overAt);

  /// The same, with the wording [from] has.
  Appointment worded(Appointment from) => Appointment(
    id: id,
    place: place,
    at: at,
    dayOnly: dayOnly,
    overAt: overAt,
    asked: asked,
    personal: from.personal,
    kept: kept,
    scene: from.scene,
    said: from.said,
    reason: from.reason,
    letter: letter,
    waiting: waiting,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'situation': place,
    'at': at.toUtc().toIso8601String(),
    'day_only': dayOnly,
    'over_at': overAt.toUtc().toIso8601String(),
    'asked': asked,
    'personal': personal,
    'kept': kept,
    'scene': _json(scene),
    'phrases': [for (final s in said) s.toJson()],
    'reason': ?reason,
    'letter': letter,
    'waiting': waiting,
  };

  /// What makes or changes it (`PUT /v1/appointments/{id}`). [matter]: what
  /// they wrote about it; null leaves the wording as it is. [wording]: the one
  /// it has comes along, so that it stays.
  Map<String, Object?> request({String? matter, bool wording = false}) => {
    'situation': place,
    'at': at.toUtc().toIso8601String(),
    'day_only': dayOnly,
    'matter': matter,
    if (wording)
      'wording': {
        'scene': _json(scene),
        'phrases': [for (final p in phrases) _json(p)],
        'reason': ?reason,
      },
  };

  static final _random = Random.secure();

  /// A new one's id: the phone chooses it, so that sent twice it is still one.
  static String newId() {
    final b = List<int>.generate(16, (_) => _random.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final hex = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
    return [
      for (final (from, to) in const [(0, 8), (8, 12), (12, 16), (16, 20)])
        hex.substring(from, to),
      hex.substring(20),
    ].join('-');
  }
}

/// Each of [list] that can be read: one from a newer backend that can't
/// doesn't take the others with it.
List<T> _readable<T>(Object? list, T Function(Map<String, dynamic>) read) {
  final all = <T>[];
  for (final item in list is List ? list : const <Object?>[]) {
    try {
      all.add(read(item as Map<String, dynamic>));
    } catch (e) {
      debugPrint('Appointments: one that cannot be read: ${e.runtimeType}');
    }
  }
  return all;
}
