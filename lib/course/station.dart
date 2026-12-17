/// A topic's stations (the course, 2026-12-17): what a learner has done of
/// it, apart from their score.
///
/// A training (A0–A2), as a unit of the course: [words], [listen] (Hören),
/// [dialogue], [exercises], [grammar] (where a card fits), then [probe] (the
/// dialogue spoken with the tutor's recordings) and [sprechzeit] (the live
/// call). A preparation (B1–C2): [reading], [expressions], [exercises],
/// [argue].
///
/// A station is done once all its steps were done in one go; the app says so
/// to the backend, station by station (`POST /v1/topics/{id}/stations`).
/// [sprechzeit] is the backend's own to mark.
enum Station {
  words('words', 'Wörter', 'Words'),
  listen('listen', 'Hören', 'Listening'),
  dialogue('dialogue', 'Dialog', 'Dialogue'),
  exercises('exercises', 'Übungen', 'Exercises'),
  grammar('grammar', 'Grammatik', 'Grammar'),
  probe('probe', 'Probe', 'Rehearsal'),
  sprechzeit('sprechzeit', 'Sprechzeit', 'Speaking time'),
  reading('reading', 'Lesen', 'Reading'),
  expressions('expressions', 'Ausdrücke', 'Expressions'),
  argue('argue', 'Argumente', 'Arguments');

  const Station(this.wire, this.label, this.labelEn);

  /// As the backend names it.
  final String wire;

  /// Its name, as the page says it; in English for A0–A1.
  final String label, labelEn;

  static Station? fromWire(Object? wire) {
    for (final station in values) {
      if (station.wire == wire) return station;
    }
    return null;
  }

  /// The station a step of [kind] belongs to; null for a kind that is no
  /// station's (one this app doesn't know).
  static Station? ofKind(Object? kind) => switch (kind) {
    'words' => words,
    'listen' => listen,
    'dialogue' => dialogue,
    'gap' ||
    'build' ||
    'article' ||
    'match' ||
    'choice' ||
    'hear_pick' ||
    'hear_build' ||
    'hear_word' => exercises,
    'grammar' => grammar,
    'reading' => reading,
    'expressions' => expressions,
    'argue' => argue,
    _ => null,
  };

  /// What a training's result from before the course stands for: a topic
  /// with a result counts these as done.
  static const carried = {words, dialogue, exercises};

  /// A topic without its steps at hand (an older backend's list): what its
  /// format always has.
  static const ofTraining = [words, dialogue, exercises];
  static const ofPreparation = [reading, expressions, exercises, argue];
}
