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

/// A fact about such an appointment, read on a day at its official source.
@immutable
class CheckedFact {
  const CheckedFact(this.text, {required this.source, required this.read});

  final Both text;
  final String source;
  final DateTime read;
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
    required this.phrases,
    this.letter = false,
  });

  factory OfficePlace.fromJson(Map<String, dynamic> json) => OfficePlace(
    id: json['id'] as String,
    name: _both(json['name']),
    matters: _all(json['matters']),
    facts: [
      for (final f in (json['facts'] as List).cast<Map<String, dynamic>>())
        CheckedFact(
          _both(f),
          source: f['source'] as String,
          read: DateTime.parse(f['read'] as String),
        ),
    ],
    scene: _both(json['situation']),
    phrases: _all(json['phrases']),
    letter: json['letter'] == true,
  );

  /// All of an answer's, the letters last; one this app can't read is left out.
  static List<OfficePlace> listFrom(Map<String, dynamic>? json) => [
    ..._readable(json?['situations'], OfficePlace.fromJson),
    ..._readable(json?['letters'], OfficePlace.fromJson),
  ];

  final String id;
  final Both name;

  /// What it is often about, to pick from.
  final List<Both> matters;
  final List<CheckedFact> facts;

  /// Its own wording: there also without a connection.
  final Both scene;
  final List<Both> phrases;
  final bool letter;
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
    required this.phrases,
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
    phrases: _all(json['phrases']),
    letter: json['letter'] == true,
    waiting: json['waiting'] == true,
  );

  static List<Appointment> listFrom(Map<String, dynamic>? json) => [
    ..._readable(json?['appointments'], Appointment.fromJson),
    ..._readable(json?['letters'], Appointment.fromJson),
  ]..sort((a, b) => a.at.compareTo(b.at));

  /// As the phone made it, before the backend has it: with the place's own
  /// wording.
  factory Appointment.here({
    required String id,
    required OfficePlace place,
    required DateTime at,
    required bool dayOnly,
  }) => Appointment(
    id: id,
    place: place.id,
    at: at,
    dayOnly: dayOnly,
    // (As the backend counts it: app/appointments/models.py.)
    overAt: at.add(Duration(hours: dayOnly ? 6 : 1)),
    asked: false,
    personal: false,
    kept: false,
    scene: place.scene,
    phrases: place.phrases,
    letter: place.letter,
    waiting: true,
  );

  final String id;

  /// Which [OfficePlace].
  final String place;

  /// With [dayOnly]: noon of that day.
  final DateTime at, overAt;
  final bool dayOnly;

  /// The tutor has asked how it was.
  final bool asked;

  /// In the learner's own words; and whether the backend keeps them ([kept]:
  /// not where the reason is private, then only this phone does).
  final bool personal, kept;
  final Both scene;
  final List<Both> phrases;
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
    phrases: from.phrases,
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
    'phrases': [for (final p in phrases) _json(p)],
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
