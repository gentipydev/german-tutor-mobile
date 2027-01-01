/// What the backend's topic routes return (`/v1/topics…`, the content set
/// `topics.v3`): the topics, one topic's steps, a learner's results and the
/// stations they have done. Immutable values; every `fromJson` ignores keys
/// it doesn't know.
///
/// A topic is one of two formats ([TopicFormat]): a training (A0–A2: its
/// words, a dialogue, exercises; as a unit of the course it has [TopicCourse]
/// too) or the preparation of a conversation ("Gespräch vorbereiten", B1–C2:
/// a text, expressions, exercises, the arguments for both sides).
///
/// A step of a kind the app doesn't know is left out (the course, 2026-12-17:
/// a unit gains stations as the app learns them, and a go scores the
/// questions it showed; the backend takes any total from the classic count
/// to the whole one). A step that is only heard (Hören, the listening
/// exercises: 2026-12-17) is left out too while its recording isn't on the
/// phone ([UnitClips.current]): hidden, not broken. A step of a kind it
/// knows that is incomplete still
/// makes the whole topic unreadable ([FormatException]). A drawing the app
/// doesn't know is simply not drawn.
library;

import 'package:flutter/foundation.dart' show listEquals;

import '../course/station.dart';
import '../course/unit_clips.dart';
import '../grammar/grammar.dart';
import '../grammar/path.dart';
import '../grammar/place.dart';
import '../grammar/scene.dart';
import '../learner/learner_profile.dart';
import '../pieces/pieces.dart';
import '../tutors/tutors.dart';

typedef Json = Map<String, dynamic>;

/// A topic's level, A0 to C2 (a learner's own level stops at "C1+").
enum TopicLevel {
  a0('A0'),
  a1('A1'),
  a2('A2'),
  b1('B1'),
  b2('B2'),
  c1('C1'),
  c2('C2');

  const TopicLevel(this.code);

  /// As the backend sends it, and as the page shows it.
  final String code;

  static TopicLevel? fromWire(Object? wire) {
    for (final level in values) {
      if (level.code == wire) return level;
    }
    return null;
  }

  /// The topics' level for a learner at [level]: "C1+" is C1; A1 while
  /// their level isn't known.
  static TopicLevel ofLearner(CefrLevel? level) => switch (level) {
    CefrLevel.a0 => a0,
    CefrLevel.a1 || null => a1,
    CefrLevel.a2 => a2,
    CefrLevel.b1 => b1,
    CefrLevel.b2 => b2,
    CefrLevel.c1 => c1,
  };

  /// The level after this one; null after C2.
  TopicLevel? get next => index + 1 < values.length ? values[index + 1] : null;
}

/// How a topic is practised.
enum TopicFormat {
  /// A0–A2, and B1's units: its words, a dialogue, then exercises.
  training,

  /// B1–C2, "Gespräch vorbereiten": a text, expressions, exercises, then the
  /// arguments for both sides.
  prepare;

  /// A format this app knows; null for one it doesn't (a later one: left
  /// out of the list). An older backend sends none: a training.
  static TopicFormat? parse(Object? value) => switch (value) {
    'prepare' => prepare,
    'training' || null => training,
    _ => null,
  };
}

/// What a preparation's exercise practises, as its heading names it.
enum TopicSkill {
  connector('Konnektoren'),
  opinion('Meinung sagen'),
  register('Formell oder locker'),
  order('Satzbau'),
  expression('Der passende Ausdruck'),
  synonym('Ähnliche Wörter'),
  idiom('Redewendungen'),
  style('Stil');

  const TopicSkill(this.heading);

  /// The exercise's heading.
  final String heading;

  static TopicSkill? parse(Object? value) {
    for (final skill in values) {
      if (skill.name == value) return skill;
    }
    return null;
  }
}

String _text(Json json, String key) => switch (json[key]) {
  final String s => s,
  _ => '',
};

String? _maybe(Json json, String key) => switch (json[key]) {
  final String s when s.trim().isNotEmpty => s,
  _ => null,
};

int _int(Json json, String key) => switch (json[key]) {
  final int n => n,
  final num n => n.round(),
  _ => 0,
};

DateTime? _time(Json json, String key) => switch (json[key]) {
  final String s => DateTime.tryParse(s),
  _ => null,
};

String _need(Json json, String key) {
  final value = _maybe(json, key);
  if (value == null) throw FormatException('missing "$key"', json);
  return value;
}

List<Json> _list(Json json, String key) => switch (json[key]) {
  final List<dynamic> l => [for (final e in l) e as Json],
  _ => throw FormatException('missing "$key"', json),
};

/// A list of texts (options, tiles): each one a text that says something,
/// as every type's schema requires (an empty one can't be shown, or read
/// out).
List<String> _strings(Json json, String key, {int least = 2}) {
  final list = switch (json[key]) {
    final List<dynamic> l => [
      for (final e in l)
        if (e is String && e.trim().isNotEmpty)
          e
        else
          throw FormatException('an empty "$key"', json),
    ],
    _ => const <String>[],
  };
  if (list.length < least) throw FormatException('too few "$key"', json);
  return list;
}

/// A learner's results in one topic: their best (the larger share right),
/// their last, how often they finished it.
class TopicProgress {
  const TopicProgress({
    required this.bestCorrect,
    required this.bestTotal,
    required this.lastCorrect,
    required this.lastTotal,
    required this.timesDone,
    this.lastDoneAt,
  });

  factory TopicProgress.fromJson(Json json) => TopicProgress(
    bestCorrect: _int(json, 'best_correct'),
    bestTotal: _int(json, 'best_total'),
    lastCorrect: _int(json, 'last_correct'),
    lastTotal: _int(json, 'last_total'),
    timesDone: _int(json, 'times_done'),
    lastDoneAt: _time(json, 'last_done_at'),
  );

  final int bestCorrect, bestTotal, lastCorrect, lastTotal, timesDone;
  final DateTime? lastDoneAt;

  /// Whether their last go was as good as their best.
  bool get lastIsBest =>
      !better(bestCorrect, bestTotal, lastCorrect, lastTotal);

  /// Their best as a share right (0–1).
  double get bestShare => bestTotal == 0 ? 0 : bestCorrect / bestTotal;

  /// Whether [correct] of [total] is a larger share than [thanCorrect] of
  /// [thanTotal] (compared exactly, as the backend does).
  static bool better(int correct, int total, int thanCorrect, int thanTotal) =>
      correct * thanTotal > thanCorrect * total;

  /// Their results after finishing once more with [correct] of [total], as
  /// the backend folds them (app/topics/rules.py): shown at once, before the
  /// backend has answered.
  static TopicProgress fold(
    TopicProgress? old,
    int correct,
    int total,
    DateTime at,
  ) {
    if (old == null) {
      return TopicProgress(
        bestCorrect: correct,
        bestTotal: total,
        lastCorrect: correct,
        lastTotal: total,
        timesDone: 1,
        lastDoneAt: at,
      );
    }
    final up = better(correct, total, old.bestCorrect, old.bestTotal);
    return TopicProgress(
      bestCorrect: up ? correct : old.bestCorrect,
      bestTotal: up ? total : old.bestTotal,
      lastCorrect: correct,
      lastTotal: total,
      timesDone: old.timesDone + 1,
      lastDoneAt: at,
    );
  }
}

/// One thing a mission asks the learner to say, and its English.
typedef MissionPhrase = ({String de, String en});

/// A unit's Sprechzeit: who the tutor plays, the situation as the learner
/// reads it, three things to try, and the sentence the tutor sets the scene
/// with. The role and the scene come in the form a masculine and a feminine
/// tutor says them.
class TopicMission {
  const TopicMission({
    required this.roleM,
    required this.roleF,
    required this.roleEn,
    required this.situationDe,
    required this.situationEn,
    required this.phrases,
    required this.openingM,
    required this.openingF,
  });

  factory TopicMission.fromJson(Json json) {
    final role = json['role'], situation = json['situation'];
    final opening = json['opening'];
    if (role is! Json || situation is! Json || opening is! Json) {
      throw FormatException('a mission without its parts', json);
    }
    return TopicMission(
      roleM: _need(role, 'm'),
      roleF: _need(role, 'f'),
      roleEn: _text(role, 'en'),
      situationDe: _need(situation, 'de'),
      situationEn: _text(situation, 'en'),
      phrases: [
        for (final p in _list(json, 'phrases'))
          (de: _need(p, 'de'), en: _text(p, 'en')),
      ],
      openingM: _need(opening, 'm'),
      openingF: _need(opening, 'f'),
    );
  }

  final String roleM, roleF, roleEn;
  final String situationDe, situationEn;
  final List<MissionPhrase> phrases;
  final String openingM, openingF;

  /// Who the tutor plays ("Kellnerin"), for a [feminine] tutor or not.
  String role({required bool feminine}) => feminine ? roleF : roleM;

  /// The dialogue's [partner] as heard in a [feminine] voice or not: the
  /// role's form that fits it ("Kellner" in Emma's voice is the
  /// "Kellnerin"); anyone who isn't that role (a friend's name, a salon)
  /// as they are.
  String partnerHeard(String partner, {required bool feminine}) {
    final name = partner.toLowerCase();
    final same =
        roleF.toLowerCase() == name || roleM.toLowerCase().endsWith(name);
    return same ? role(feminine: feminine) : partner;
  }
}

/// A topic as a unit of the course: its place in its level (1 is the
/// first), and its mission.
class TopicCourse {
  const TopicCourse({required this.unit, required this.mission});

  /// Null for a topic outside the course (or a `course` this app can't
  /// read: the topic is then simply no unit).
  static TopicCourse? maybe(Object? json) {
    if (json is! Json) return null;
    try {
      return TopicCourse(
        unit: _int(json, 'unit'),
        mission: TopicMission.fromJson(json['mission'] as Json),
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  final int unit;
  final TopicMission mission;
}

/// A topic as the list shows it.
class Topic {
  const Topic({
    required this.id,
    required this.level,
    required this.titleDe,
    required this.titleEn,
    required this.blurbDe,
    required this.blurbEn,
    required this.drawing,
    required this.minutes,
    required this.stepCount,
    required this.questions,
    this.format = TopicFormat.training,
    this.progress,
    this.course,
    this.stations = const [],
    List<Station>? classicStations,
    this.reported = const {},
    this.probeVoices = const {},
    this.rev,
  }) : _classic = classicStations;

  /// [FormatException] for a format this app doesn't know.
  factory Topic.fromJson(Json json) {
    final format =
        TopicFormat.parse(json['format']) ??
        (throw FormatException('a format the app can\'t show', json));
    return Topic(
      id: _need(json, 'id'),
      level: TopicLevel.fromWire(json['level']) ?? TopicLevel.a1,
      format: format,
      titleDe: _need(json, 'title_de'),
      titleEn: _text(json, 'title_en'),
      blurbDe: _text(json, 'blurb_de'),
      blurbEn: _text(json, 'blurb_en'),
      drawing: _text(json, 'drawing'),
      minutes: _int(json, 'minutes'),
      stepCount: _int(json, 'step_count'),
      questions: _int(json, 'questions'),
      progress: switch (json['progress']) {
        final Json p => TopicProgress.fromJson(p),
        _ => null,
      },
      course: TopicCourse.maybe(json['course']),
      stations: _stationsOf(json, format),
      classicStations: _stationsOf(json, format, classic: true),
      reported: _reported(json['stations']),
      probeVoices: json['course'] is Map ? _probeVoices(json) : const {},
      rev: switch (json['rev']) {
        final int rev => rev,
        _ => null,
      },
    );
  }

  /// The tutors who have recorded every line of the unit's dialogue (its
  /// partner's and the learner's): Probe can be done with them on the stage.
  static Set<String> _probeVoices(Json json) {
    final id = json['id'];
    final lines = [
      for (final line in TopicStep._dialogueOf(json)?['lines'] ?? const [])
        if (line is Json) _maybe(line, 'id'),
    ];
    if (id is! String || lines.isEmpty || lines.contains(null)) return const {};
    final clips = UnitClips.current;
    return {
      for (final tutor in Tutors.all)
        if (lines.every(
          (line) => clips.of(tutor.id, UnitClips.lineKey(id, line!)) != null,
        ))
          tutor.id,
    };
  }

  /// The stations of the steps this app shows, in order (with [classic],
  /// those of its classic kinds alone: the topic outside the course);
  /// without the steps at hand (an older backend's list), what the format
  /// always has.
  static List<Station> _stationsOf(
    Json json,
    TopicFormat format, {
    bool classic = false,
  }) {
    final steps = json['steps'];
    if (steps is! List) {
      return format == TopicFormat.prepare
          ? Station.ofPreparation
          : Station.ofTraining;
    }
    final out = <Station>[];
    for (final step in steps) {
      if (step is! Json || !TopicStep.showsStep(step, json)) continue;
      if (classic && TopicStep.ofCourse.contains(step['kind'])) continue;
      final station = Station.ofKind(step['kind']);
      if (station != null && !out.contains(station)) out.add(station);
    }
    return List.unmodifiable(out);
  }

  /// The stations the backend lists as done (`stations`: each with when).
  static Set<Station> _reported(Object? json) => {
    if (json is Map)
      for (final key in json.keys) ?Station.fromWire(key),
  };

  final String id;
  final TopicLevel level;
  final TopicFormat format;
  final String titleDe, titleEn, blurbDe, blurbEn;

  /// Its drawing's id (`TopicDrawings`); one the app doesn't know draws
  /// nothing.
  final String drawing;

  /// [stepCount] and [questions] are the backend's counts of the whole
  /// topic; a go counts the steps this app shows (`TopicDetail.questions`).
  final int minutes, stepCount, questions;

  /// About how long its steps take as a unit of the course: the topic's own
  /// minutes, and what the course added to them (Hören with the listening
  /// exercises, the grammar card).
  int get unitMinutes =>
      minutes +
      (stations.contains(Station.listen) ? 2 : 0) +
      (stations.contains(Station.grammar) ? 2 : 0);

  /// The learner's; null until they finish it once.
  final TopicProgress? progress;

  /// As a unit of the course (A0–B1); null for a topic outside it.
  final TopicCourse? course;

  /// Whether it is learnt as a unit: a training. A preparation is there to be
  /// discussed; B1 has both.
  bool get isUnit => format == TopicFormat.training;

  /// Whether only a learner with its level's course sees it. Every app and every
  /// learner had the trainings of A0 to A2 before there was a course; a unit after
  /// A2 never was there without one.
  bool get needsCourse => course != null && level.index > TopicLevel.a2.index;

  /// Its stations, in order: those its steps make up in this app.
  final List<Station> stations;

  /// Its stations outside the course: those of its classic steps alone.
  final List<Station>? _classic;

  /// The stations the learner has reported done (the backend's, and the
  /// phone's own still on their way).
  final Set<Station> reported;

  /// The tutors who have recorded every line of its dialogue (a unit of the
  /// course): Probe is a station for their learners ([forTutor]).
  final Set<String> probeVoices;

  /// Its revision in the piece catalog: raised whenever its fields, its
  /// pieces' order or one of its pieces changes. Null: content that names
  /// none (kept from before the catalog, or an older backend).
  final int? rev;

  /// Whether Probe is one of its stations (for this learner's tutor).
  bool get hasProbe => stations.contains(Station.probe);

  /// Whether it has a Sprechzeit (a unit of the course): a station with its
  /// own mark, outside [finished] (it needs the network and the day's
  /// minutes).
  bool get hasSprechzeit => course != null;

  /// Whether its Sprechzeit was done (the backend marks it).
  bool get sprechzeitDone => reported.contains(Station.sprechzeit);

  /// The stations done: those reported, and what a training's result
  /// stands for by itself ([Station.carried]: what a learner did before the
  /// course stays done).
  Set<Station> get done => {
    ...reported,
    if (format == TopicFormat.training && progress != null) ...Station.carried,
  };

  /// The first station still to do, in order; null once all are done.
  Station? get next {
    final done = this.done;
    for (final station in stations) {
      if (!done.contains(station)) return station;
    }
    return null;
  }

  /// Whether it is finished: every one of its stations done (a unit's
  /// Wörter to Grammatik; a preparation's every step, none skipped).
  bool get finished => stations.isNotEmpty && next == null;

  Topic _with({
    TopicProgress? Function()? progress,
    Set<Station>? reported,
    List<Station>? stations,
  }) => Topic(
    id: id,
    level: level,
    format: format,
    titleDe: titleDe,
    titleEn: titleEn,
    blurbDe: blurbDe,
    blurbEn: blurbEn,
    drawing: drawing,
    minutes: minutes,
    stepCount: stepCount,
    questions: questions,
    progress: progress == null ? this.progress : progress(),
    course: course,
    stations: stations ?? this.stations,
    classicStations: _classic,
    reported: reported ?? this.reported,
    probeVoices: probeVoices,
    rev: rev,
  );

  /// As a unit for a learner whose tutor is [tutor]: Probe joins its
  /// stations, after its steps', where that tutor has recorded every line
  /// of its dialogue (the tutor plays the partner on the stage, in their own
  /// voice). For anyone else's learner it isn't one, and the unit is done
  /// without it.
  Topic forTutor(String? tutor) =>
      course == null ||
          tutor == null ||
          !probeVoices.contains(tutor) ||
          stations.contains(Station.probe)
      ? this
      : _with(stations: [...stations, Station.probe]);

  /// As it is for a learner without the course (the backend's switch off
  /// for their level): the stations of its classic steps alone, as the app
  /// was before the course.
  Topic outsideCourse() => _classic == null || listEquals(_classic, stations)
      ? this
      : _with(stations: _classic);

  Topic withProgress(TopicProgress? progress) =>
      _with(progress: () => progress);

  Topic withReported(Set<Station> reported) => _with(reported: reported);

  /// Whether its English help lines show, when the learner's level gets
  /// them ([help], A0–A1): an A0 topic always has them; a preparation for a
  /// conversation (B1–C2) never.
  bool helpWith(bool help) =>
      level == TopicLevel.a0 || (help && format == TopicFormat.training);
}

class TopicList {
  const TopicList({required this.help, required this.topics});

  /// Topics of a format this app doesn't know are left out.
  factory TopicList.fromJson(Json json) => TopicList(
    help: json['help'] == true,
    topics: [
      for (final t in switch (json['topics']) {
        final List<dynamic> l => l,
        _ => const <dynamic>[],
      })
        if (TopicFormat.parse((t as Json)['format']) != null) Topic.fromJson(t),
    ],
  );

  /// English help lines, for A0 and A1.
  final bool help;
  final List<Topic> topics;

  /// The topics of [level], in their order.
  List<Topic> at(TopicLevel level) => [
    for (final t in topics)
      if (t.level == level) t,
  ];
}

/// Where a verb or phrase is used: a line of the topic's dialogue, and its
/// English.
typedef WordExample = ({String de, String en});

/// One key word: as written (a noun without its article), its article if
/// it's a noun, what it means, its drawing, and for a verb or phrase the
/// dialogue line that uses it.
class TopicWord {
  const TopicWord({
    required this.de,
    required this.pos,
    required this.en,
    this.id,
    this.article,
    this.plural,
    this.drawing,
    this.example,
  });

  factory TopicWord.fromJson(Json json) => TopicWord(
    id: _maybe(json, 'id'),
    de: _need(json, 'de'),
    pos: _text(json, 'pos'),
    en: _need(json, 'en'),
    article: switch (json['article']) {
      final String a when const {'der', 'die', 'das'}.contains(a) => a,
      _ => null,
    },
    plural: _maybe(json, 'plural'),
    drawing: _maybe(json, 'drawing'),
    example: switch (json['example']) {
      final Json e when _maybe(e, 'de') != null => (
        de: _need(e, 'de'),
        en: _text(e, 'en'),
      ),
      _ => null,
    },
  );

  final String de, pos, en;
  final String? article, plural;

  /// Its id within its topic: what its recording is named after; null for
  /// a word without one (content from before the course).
  final String? id;

  /// Its drawing's id (`WordDrawings`); null, or one the app doesn't know:
  /// no drawing.
  final String? drawing;
  final WordExample? example;

  bool get noun => article != null;

  /// With its article: "die Brezel".
  String get full => article == null ? de : '$article $de';
}

/// A key expression (B1–C2): as the notebook keeps it, what it means, and
/// a sentence that uses it.
class TopicExpression {
  const TopicExpression({
    required this.de,
    required this.en,
    required this.example,
  });

  factory TopicExpression.fromJson(Json json) => TopicExpression(
    de: _need(json, 'de'),
    en: _need(json, 'en'),
    example: _need(json, 'example'),
  );

  final String de, en, example;
}

/// A step of a topic, the right answer first wherever there is a choice
/// (the page shuffles).
sealed class TopicStep {
  const TopicStep();

  /// How many of the learner's answers it scores.
  int get questions;

  /// The kinds this app shows: the types of its piece registry
  /// ([Pieces]). A step of any other kind is left out ([maybe]).
  static Set<String> get shown => Pieces.types;

  /// The kinds only a learner with the course gets (they're left out of
  /// a topic outside it: [TopicDetail.outsideCourse]). Each is shown only
  /// with what it needs on the phone: a heard one with its recordings, the
  /// Grammatik with its card (the set `grammar`, [GrammarSet.current]).
  static Set<String> get ofCourse => Pieces.ofCourse;

  static bool shows(Object? kind) => shown.contains(kind);

  /// Whether this app shows [step] of the topic [topic] (its JSON): a type
  /// version of its registry, and for one that needs something on the
  /// phone (its recordings, its card), that.
  static bool showsStep(Json step, Json topic) => Pieces.shows(step, topic);

  static Json? _dialogueOf(Json topic) => switch (topic['steps']) {
    final List<dynamic> steps =>
      steps.whereType<Json>().where((s) => s['kind'] == 'dialogue').firstOrNull,
    _ => null,
  };

  static Json? _wordsOf(Json topic) => switch (topic['steps']) {
    final List<dynamic> steps =>
      steps.whereType<Json>().where((s) => s['kind'] == 'words').firstOrNull,
    _ => null,
  };

  /// The step of [topic] (its JSON), or null for one this app doesn't show
  /// ([showsStep]). [FormatException] for one it shows that is incomplete.
  static TopicStep? maybe(Json json, [Json topic = const {}]) =>
      showsStep(json, topic) ? fromJson(json, topic) : null;

  /// Whether only a learner with the course gets it ([ofCourse]).
  bool get ofTheCourse => false;

  /// The step of [json] in [topic], by the registry's parser for its type
  /// and version ([Pieces.parse]).
  static TopicStep fromJson(Json json, [Json topic = const {}]) =>
      Pieces.parse(json, topic);
}

/// The parsers of version 1 of the fifteen types, and what the heard ones
/// and the Grammatik need on the phone: what `lib/pieces/pieces.dart`
/// registers. Each reads what its type's schema requires and ignores keys
/// it doesn't know.
abstract final class StepsV1 {
  static TopicStep listen(Json json, Json topic) => ListenStep(
    topic: _need(topic, 'id'),
    dialogue: DialogueStep.fromJson(
      TopicStep._dialogueOf(topic) ??
          (throw FormatException('a scene without its dialogue', json)),
    ),
  );

  static TopicStep hearPick(Json json, Json topic) => HearPickStep(
    topic: _need(topic, 'id'),
    line: _lineOf(topic, _need(json, 'line')),
    options: _strings(json, 'options', least: 3),
    en: _text(json, 'en'),
  );

  static TopicStep hearBuild(Json json, Json topic) => HearBuildStep(
    topic: _need(topic, 'id'),
    line: _lineOf(topic, _need(json, 'line')),
    sentence: _need(json, 'sentence'),
    tiles: _strings(json, 'tiles'),
    en: _text(json, 'en'),
  );

  static TopicStep hearWord(Json json, Json topic) => HearWordStep(
    topic: _need(topic, 'id'),
    options: [
      for (final id in _strings(json, 'options', least: 3)) _wordOf(topic, id),
    ],
  );

  static TopicStep grammar(Json json, Json topic) =>
      GrammarStep(_ruleOf(json, topic) ?? _need(json, 'pattern'));

  /// The rule a unit's Grammatik shows: the path's for this unit
  /// ([GrammarPath.grammarOf]), once its card is on the phone; else the one
  /// the step names (content from before the path, an older backend).
  static String? _ruleOf(Json step, Json topic) {
    final onPath = GrammarPath.current.grammarOf(_maybe(topic, 'id'));
    return GrammarSet.current.has(onPath) ? onPath : _maybe(step, 'pattern');
  }

  static TopicStep words(Json json, Json topic) =>
      WordsStep([for (final w in _list(json, 'words')) TopicWord.fromJson(w)]);

  static TopicStep dialogue(Json json, Json topic) =>
      DialogueStep.fromJson(json);

  static TopicStep gap(Json json, Json topic) {
    final sentence = _need(json, 'sentence');
    final options = _strings(json, 'options');
    return GapStep(
      sentence: sentence,
      options: options,
      en: _text(json, 'en'),
      note: _maybe(json, 'note'),
      skill: TopicSkill.parse(json['skill']),
      show: RuleShow.maybe(json['show'], filled(sentence, options.take(1))),
    );
  }

  static TopicStep build(Json json, Json topic) {
    final sentence = _need(json, 'sentence');
    final tiles = _strings(json, 'tiles');
    return BuildStep(
      sentence: sentence,
      tiles: tiles,
      en: _text(json, 'en'),
      note: _maybe(json, 'note'),
      skill: TopicSkill.parse(json['skill']),
      show: RuleShow.maybe(json['show'], filled(sentence, tiles)),
    );
  }

  /// [sentence] with [words] in its slots (`___`), one after the other: the
  /// finished sentence a sign counts its words in.
  static String filled(String sentence, Iterable<String> words) =>
      words.fold(sentence, (s, word) => s.replaceFirst('___', word));

  static TopicStep article(Json json, Json topic) => ArticleStep(
    noun: _need(json, 'noun'),
    article: switch (json['article']) {
      final String a when const {'der', 'die', 'das'}.contains(a) => a,
      _ => throw FormatException('an article step without its article', json),
    },
    en: _text(json, 'en'),
  );

  static TopicStep match(Json json, Json topic) => MatchStep([
    for (final p in _list(json, 'pairs'))
      (de: _need(p, 'de'), en: _need(p, 'en'), drawing: _maybe(p, 'drawing')),
  ], pictures: json['pictures'] == true);

  static TopicStep reading(Json json, Json topic) => ReadingStep.fromJson(json);

  static TopicStep expressions(Json json, Json topic) => ExpressionsStep([
    for (final e in _list(json, 'items')) TopicExpression.fromJson(e),
  ]);

  static TopicStep choice(Json json, Json topic) {
    final options = _strings(json, 'options', least: 3);
    return ChoiceStep(
      prompt: _need(json, 'prompt'),
      sentence: _maybe(json, 'sentence'),
      options: options,
      note: _maybe(json, 'note'),
      en: _text(json, 'en'),
      skill: TopicSkill.parse(json['skill']),
      show: RuleShow.maybe(json['show'], options.first),
    );
  }

  static TopicStep argue(Json json, Json topic) => ArgueStep.fromJson(json);

  // (The grammar cards' own kinds, 2026-12-21.)
  static TopicStep sort(Json json, Json topic) => SortStep.fromJson(json);
  static TopicStep endings(Json json, Json topic) => EndingsStep.fromJson(json);
  static TopicStep change(Json json, Json topic) => ChangeStep.fromJson(json);
  static TopicStep place(Json json, Json topic) => PlaceStep.fromJson(json);

  // ---- What a heard step, or the Grammatik, needs on the phone ----

  /// Hören: the recording of every line of the topic's dialogue.
  static bool listenThere(Json step, Json topic) => switch (topic['id']) {
    final String id => UnitClips.current.hasLines(id, [
      for (final line in TopicStep._dialogueOf(topic)?['lines'] ?? const [])
        if (line is Json) _maybe(line, 'id'),
    ]),
    _ => false,
  };

  /// A listening exercise on a line: that line's recording.
  static bool lineThere(Json step, Json topic) => switch (topic['id']) {
    final String id => UnitClips.current.hasLines(id, [_maybe(step, 'line')]),
    _ => false,
  };

  /// "Welches Wort?": the word's recording.
  static bool wordThere(Json step, Json topic) => switch (topic['id']) {
    final String id => UnitClips.current.hasWord(id, _maybe(step, 'word')),
    _ => false,
  };

  /// Grammatik: its card, on the phone.
  static bool cardThere(Json step, Json topic) =>
      GrammarSet.current.has(_ruleOf(step, topic));
}

/// The line [id] of [topic]'s dialogue.
DialogueLine _lineOf(Json topic, String id) {
  for (final line in _list(
    TopicStep._dialogueOf(topic) ??
        (throw FormatException('a line without its dialogue', topic)),
    'lines',
  )) {
    if (line['id'] == id) return DialogueLine.fromJson(line);
  }
  throw FormatException('a line the dialogue doesn\'t have: $id', topic);
}

/// The word [id] of [topic]'s words.
TopicWord _wordOf(Json topic, String id) {
  for (final word in _list(
    TopicStep._wordsOf(topic) ??
        (throw FormatException('a word without its words', topic)),
    'words',
  )) {
    if (word['id'] == id) return TopicWord.fromJson(word);
  }
  throw FormatException('a word the topic doesn\'t have: $id', topic);
}

class WordsStep extends TopicStep {
  const WordsStep(this.words);

  final List<TopicWord> words;

  @override
  int get questions => 0;
}

/// One reply to choose: German, and its English.
typedef Reply = ({String de, String en});

/// A line of the dialogue: the partner's, the learner's own, or a point
/// where the learner picks a reply ([choices], the right one first).
class DialogueLine {
  const DialogueLine({
    required this.partner,
    this.id,
    this.de,
    this.en,
    this.choices,
  });

  factory DialogueLine.fromJson(Json json) {
    final partner = json['who'] == 'partner';
    final choices = switch (json['choices']) {
      final List<dynamic> l when l.isNotEmpty => [
        for (final c in l) (de: _need(c as Json, 'de'), en: _text(c, 'en')),
      ],
      _ => null,
    };
    if (choices == null && _maybe(json, 'de') == null) {
      throw FormatException('a line that says nothing', json);
    }
    return DialogueLine(
      id: _maybe(json, 'id'),
      partner: partner,
      de: _maybe(json, 'de'),
      en: _maybe(json, 'en'),
      choices: partner ? null : choices,
    );
  }

  final bool partner;

  /// Its id within its dialogue: what its recording is named after.
  final String? id;
  final String? de, en;
  final List<Reply>? choices;

  bool get asks => choices != null;

  /// What is said here: the line, or the right reply at a choice (what its
  /// recording says).
  String get said => de ?? choices!.first.de;
  String get saidEn => en ?? choices!.first.en;
}

class DialogueStep extends TopicStep {
  const DialogueStep({
    required this.partnerDe,
    required this.partnerEn,
    required this.lines,
  });

  factory DialogueStep.fromJson(Json json) {
    final partner = switch (json['partner']) {
      final Json p => p,
      _ => throw FormatException('a dialogue without its partner', json),
    };
    return DialogueStep(
      partnerDe: _need(partner, 'de'),
      partnerEn: _text(partner, 'en'),
      lines: [for (final l in _list(json, 'lines')) DialogueLine.fromJson(l)],
    );
  }

  final String partnerDe, partnerEn;

  /// Who the partner is, in English, where that says more than the German
  /// ("Lena" is Lena); null otherwise.
  String? get partnerHelp =>
      partnerEn.isEmpty || partnerEn == partnerDe ? null : partnerEn;
  final List<DialogueLine> lines;

  @override
  int get questions => lines.where((l) => l.asks).length;
}

/// A sentence with one gap (`___`) and words for it, the right one first.
class GapStep extends TopicStep {
  const GapStep({
    required this.sentence,
    required this.options,
    this.en = '',
    this.note,
    this.skill,
    this.show,
  });

  final String sentence;
  final List<String> options;
  final String en;

  /// Why, after the answer (B1–C2).
  final String? note;
  final TopicSkill? skill;

  /// What the rule does in the finished sentence, shown in it after the
  /// answer (a grammar card's exercises, 2026-12-21).
  final RuleShow? show;

  @override
  int get questions => 1;
}

/// A sentence with slots, and its tiles in the right order.
class BuildStep extends TopicStep {
  const BuildStep({
    required this.sentence,
    required this.tiles,
    this.others = const [],
    this.en = '',
    this.note,
    this.skill,
    this.show,
  });

  final String sentence;
  final List<String> tiles;

  /// Tiles that don't belong in it: the wrong form beside the right one (one
  /// made from a gap, `gap_build.dart`).
  final List<String> others;
  final String en;
  final String? note;
  final TopicSkill? skill;

  /// As a gap's ([GapStep.show]).
  final RuleShow? show;

  @override
  int get questions => 1;
}

/// der, die or das for a noun.
class ArticleStep extends TopicStep {
  const ArticleStep({required this.noun, required this.article, this.en = ''});

  final String noun, article;
  final String en;

  @override
  int get questions => 1;
}

/// A word and what it means; with [drawing], the meaning can be its
/// picture.
typedef MatchPair = ({String de, String en, String? drawing});

class MatchStep extends TopicStep {
  const MatchStep(this.pairs, {this.pictures = false});

  final List<MatchPair> pairs;

  /// A0: the meanings are the words' drawings (where the app has them all).
  final bool pictures;

  @override
  int get questions => pairs.length;
}

/// A question on the text, its three answers, the right one first.
typedef ReadingQuestion = ({String question, List<String> options});

/// Lesen (B1–C2): a short text in paragraphs, and two or three questions.
class ReadingStep extends TopicStep {
  const ReadingStep({
    required this.title,
    required this.text,
    required this.asked,
  });

  factory ReadingStep.fromJson(Json json) => ReadingStep(
    title: _need(json, 'title'),
    text: _need(json, 'text'),
    asked: [
      for (final q in _list(json, 'questions'))
        (
          question: _need(q, 'question'),
          options: _strings(q, 'options', least: 3),
        ),
    ],
  );

  final String title, text;

  /// The questions on the text.
  final List<ReadingQuestion> asked;

  /// Its paragraphs.
  List<String> get paragraphs => [
    for (final p in text.split('\n\n'))
      if (p.trim().isNotEmpty) p.trim(),
  ];

  @override
  int get questions => asked.length;
}

/// Ausdrücke (B1–C2): the key expressions, met (not scored).
class ExpressionsStep extends TopicStep {
  const ExpressionsStep(this.items);

  final List<TopicExpression> items;

  @override
  int get questions => 0;
}

/// The right sentence of three (B1–C2): the formal one, the fitting
/// opinion phrase, the near-synonym, the idiom, the style. [sentence] is
/// what [prompt] is about, if anything; [note] says why.
class ChoiceStep extends TopicStep {
  const ChoiceStep({
    required this.prompt,
    required this.options,
    this.sentence,
    this.note,
    this.en = '',
    this.skill,
    this.show,
  });

  final String prompt;
  final String? sentence, note;
  final List<String> options;
  final String en;
  final TopicSkill? skill;

  /// As a gap's ([GapStep.show]), in the right one of the [options].
  final RuleShow? show;

  @override
  int get questions => 1;
}

/// One point of an argument: as a sentence of its own, and as it goes on
/// after a connector that starts the sentence (verb second, no capital).
typedef ArguePoint = ({String id, String de, String after});

/// One view: its points, the one that follows from the others (it comes
/// last), and the connectors that start its sentences.
class ArgueSide {
  const ArgueSide({
    required this.view,
    required this.points,
    required this.conclusion,
    required this.connectors,
  });

  final String view, conclusion;
  final List<String> points, connectors;
}

/// Argumente (B1–C2): six points on [question], three for each view. The
/// learner picks the first view's three (3 answers), orders them into a
/// statement with its connectors (1), then the other view's (1).
class ArgueStep extends TopicStep {
  const ArgueStep({
    required this.question,
    required this.points,
    required this.sides,
  });

  factory ArgueStep.fromJson(Json json) {
    final points = [
      for (final p in _list(json, 'points'))
        (id: _need(p, 'id'), de: _need(p, 'de'), after: _need(p, 'after')),
    ];
    final sides = [
      for (final s in _list(json, 'sides'))
        ArgueSide(
          view: _need(s, 'view'),
          points: _strings(s, 'points', least: 3),
          conclusion: _need(s, 'conclusion'),
          connectors: _strings(s, 'connectors', least: 3),
        ),
    ];
    final ids = {for (final p in points) p.id};
    if (points.length != 6 ||
        sides.length != 2 ||
        sides.any(
          (s) =>
              s.points.length != 3 ||
              s.connectors.length != 3 ||
              !s.points.contains(s.conclusion) ||
              !ids.containsAll(s.points),
        )) {
      throw FormatException('arguments that don\'t add up', json);
    }
    return ArgueStep(
      question: _need(json, 'question'),
      points: points,
      sides: sides,
    );
  }

  final String question;
  final List<ArguePoint> points;
  final List<ArgueSide> sides;

  /// The answers it scores: the first view's three points picked, then
  /// each view's statement.
  static const scored = 5;

  ArguePoint point(String id) => points.firstWhere((p) => p.id == id);

  @override
  int get questions => scored;
}

/// Hören (the course): the unit's dialogue as a scene, every line heard in
/// its recording. Asks nothing; done once heard to the end.
class ListenStep extends TopicStep {
  const ListenStep({required this.topic, required this.dialogue});

  final String topic;
  final DialogueStep dialogue;

  /// What the learner says in it: the right reply where they pick one.
  static String saidIn(DialogueLine line) =>
      line.choices?.first.de ?? line.de ?? '';

  /// Its English, the same way.
  static String? englishOf(DialogueLine line) =>
      line.choices?.first.en ?? line.en;

  @override
  bool get ofTheCourse => true;

  @override
  int get questions => 0;
}

/// Was hörst du? (the course): a line of the dialogue plays; its text among
/// three ([options], the right one first). Heard again as often as wanted.
class HearPickStep extends TopicStep {
  const HearPickStep({
    required this.topic,
    required this.line,
    required this.options,
    this.en = '',
  });

  final String topic;
  final DialogueLine line;
  final List<String> options;
  final String en;

  @override
  bool get ofTheCourse => true;

  @override
  int get questions => 1;
}

/// Hör und bau (the course): a line of the dialogue plays; the learner
/// builds it from its tiles, as a build ([sentence] with its slots, [tiles]
/// in the right order).
class HearBuildStep extends TopicStep {
  const HearBuildStep({
    required this.topic,
    required this.line,
    required this.sentence,
    required this.tiles,
    this.en = '',
  });

  final String topic;
  final DialogueLine line;
  final String sentence;
  final List<String> tiles;
  final String en;

  @override
  bool get ofTheCourse => true;

  @override
  int get questions => 1;
}

/// Welches Wort? (the course, A0): a word plays; its drawing among three
/// words' ([options], the one heard first).
class HearWordStep extends TopicStep {
  const HearWordStep({required this.topic, required this.options});

  final String topic;
  final List<TopicWord> options;

  TopicWord get word => options.first;

  @override
  bool get ofTheCourse => true;

  @override
  int get questions => 1;
}

/// Grammatik (the course): the grammar card of the unit's pattern ([card],
/// from the set `grammar`). Its exercises count for the card, not for the
/// topic ([questions] 0); the station is done once they're answered.
class GrammarStep extends TopicStep {
  const GrammarStep(this.pattern);

  /// The brain's pattern key ("case.accusative").
  final String pattern;

  GrammarCard? get card => GrammarSet.current[pattern];

  @override
  bool get ofTheCourse => true;

  @override
  int get questions => 0;
}

/// Why it is so, in a few words: German, and English for A0–A1.
typedef RuleReason = ({String de, String en});

RuleReason? _why(Json json) => switch (json['why']) {
  {'de': final String de, 'en': final String en} when de.trim().isNotEmpty => (
    de: de,
    en: en,
  ),
  _ => null,
};

/// A column of a [SortStep]: what stands above it, and for der, die and das
/// whose colour it has.
typedef SortColumn = ({String de, String? article});

/// A word to sort: what it means, what it turns into once it stands in its
/// column ("Kind": "Kinder"), and which column that is.
typedef SortItem = ({String de, String en, String? then, int column});

/// Sortieren (a grammar card's own, 2026-12-21): words to put into two or
/// three columns, one at a time.
class SortStep extends TopicStep {
  const SortStep({
    required this.prompt,
    required this.en,
    required this.columns,
    required this.items,
    this.why,
  });

  factory SortStep.fromJson(Json json) {
    final columns = <SortColumn>[
      for (final c in _list(json, 'columns'))
        (
          de: _need(c, 'de'),
          article: switch (c['article']) {
            final String a when const {'der', 'die', 'das'}.contains(a) => a,
            _ => null,
          },
        ),
    ];
    final items = <SortItem>[
      for (final i in _list(json, 'items'))
        (
          de: _need(i, 'de'),
          en: _text(i, 'en'),
          then: _maybe(i, 'then'),
          column: switch (i['column']) {
            final int c when c >= 0 && c < columns.length => c,
            _ => throw FormatException('a word without its column', json),
          },
        ),
    ];
    if (columns.length < 2 || columns.length > 3 || items.length < 4) {
      throw FormatException('a sort needs its columns and words', json);
    }
    return SortStep(
      prompt: _need(json, 'prompt'),
      en: _text(json, 'en'),
      columns: columns,
      items: items,
      why: _why(json),
    );
  }

  final String prompt, en;
  final List<SortColumn> columns;
  final List<SortItem> items;

  /// What decides, shown at the end.
  final RuleReason? why;

  /// Right when every word was right at the first try.
  @override
  int get questions => 1;
}

/// A row of an [EndingsStep]: "du", then "lern", "st" and "".
typedef EndingRow = ({String who, String before, String ending, String after});

/// Endungen (a grammar card's own, 2026-12-21): one word in three to six
/// rows, its ending to choose in each ("ich lern-e, du lern-st").
class EndingsStep extends TopicStep {
  const EndingsStep({
    required this.word,
    required this.en,
    required this.rows,
    required this.offer,
    this.why,
  });

  factory EndingsStep.fromJson(Json json) {
    final offer = _strings(json, 'offer');
    final rows = <EndingRow>[
      for (final r in _list(json, 'rows'))
        switch (_form.firstMatch(_need(r, 'form'))) {
          final m? when offer.contains(m.group(2)) => (
            who: _need(r, 'who'),
            before: m.group(1)!,
            ending: m.group(2)!,
            after: m.group(3)!,
          ),
          _ => throw FormatException('a row without its ending', json),
        },
    ];
    if (rows.length < 3) throw FormatException('too few rows', json);
    return EndingsStep(
      word: _need(json, 'word'),
      en: _text(json, 'en'),
      rows: rows,
      offer: offer,
      why: _why(json),
    );
  }

  static final _form = RegExp(r'^([^\[\]]*)\[([^\[\]]+)\]([^\[\]]*)$');

  /// The word the table is about ("lernen"), and what it means.
  final String word, en;
  final List<EndingRow> rows;

  /// What there is to choose from in every row, in the order shown.
  final List<String> offer;
  final RuleReason? why;

  @override
  int get questions => 1;
}

/// Satz umbauen (a grammar card's own, 2026-12-21): a sentence to change
/// into another ([from], [to]). The learner taps the word that moves
/// ([tap], its id in both) among those [offered], and the sentence rearranges
/// itself.
class ChangeStep extends TopicStep {
  const ChangeStep({
    required this.prompt,
    required this.promptEn,
    required this.from,
    required this.to,
    required this.tap,
  });

  factory ChangeStep.fromJson(Json json) {
    final from = SceneFrame.fromJson({'words': json['from']});
    final to = SceneFrame.fromJson({
      'words': json['to'],
      'en': json['en'],
      'show': json['show'],
    });
    final tap = _need(json, 'tap');
    if (from.indexOf(tap) < 0 || to.indexOf(tap) < 0) {
      throw FormatException('the word to tap isn\'t there', json);
    }
    return ChangeStep(
      prompt: _need(json, 'prompt'),
      promptEn: _text(json, 'prompt_en'),
      from: from,
      to: to,
      tap: tap,
    );
  }

  final String prompt, promptEn;

  /// The sentence as it stands, and as it becomes: with what it means and
  /// what the rule does in it.
  final SceneFrame from, to;
  final String tap;

  /// The words to pick from: those of the sentence as it stands, but for what the task
  /// itself says of them already (2026-12-29). What comes after „Heute“ isn't "heute",
  /// and without „kann“ it isn't "kann" that goes to the end.
  List<SceneWord> get offered {
    String said(Iterable<SceneWord> words) =>
        [for (final word in words) bareWord(word.text)].join(' ').toLowerCase();
    final named = [
      for (final name in _named.allMatches(prompt)) name[1]!.toLowerCase(),
    ];
    bool open(SceneWord word) {
      if (word.id == tap) return true;
      final at = to.indexOf(word.id);
      if (at < 0) return !named.contains(said([word]));
      return !named.any((name) {
        final first = to.words.take(sentenceWords(name).length);
        return at < first.length && said(first) == name;
      });
    }

    final left = from.words.where(open).toList();
    return left.length < 2 ? from.words : left;
  }

  static final _named = RegExp('„([^“]+)“');

  @override
  int get questions => 1;
}

/// One of the two sentences of a [PlaceStep]: what it means, and what the case
/// does in it.
typedef PlaceSentence = ({String de, String en, RuleShow? show});

/// Wohin oder wo? (a grammar card's own, 2026-12-23): one verb and two
/// pictures. A thing goes over the edge of a place ([into]: Wohin? the
/// accusative), or moves there all the time ([inside]: Wo? the dative). The
/// learner picks the picture that fits the sentence, or the word that fits the
/// picture.
class PlaceStep extends TopicStep {
  const PlaceStep({
    required this.thing,
    required this.place,
    required this.relation,
    required this.into,
    required this.inside,
    required this.picture,
    required this.answer,
    required this.gap,
  });

  factory PlaceStep.fromJson(Json json) {
    final thing = PlaceThing.fromWire(json['thing']);
    final place = PlaceSite.fromWire(json['place']);
    final relation = PlaceRelation.fromWire(json['relation']);
    final answer = PlaceWay.fromWire(json['answer']);
    final ask = json['ask'];
    if (thing == null ||
        place == null ||
        relation == null ||
        answer == null ||
        (ask != 'picture' && ask != 'article')) {
      throw FormatException('a picture the app doesn\'t have', json);
    }
    if (!place.parts.contains(relation)) {
      throw FormatException('${place.name} has no part ${relation.wire}', json);
    }
    PlaceSentence read(String key) => switch (json[key]) {
      final Json sentence => (
        de: _need(sentence, 'de'),
        en: _text(sentence, 'en'),
        show: RuleShow.maybe(sentence['show'], _need(sentence, 'de')),
      ),
      _ => throw FormatException('a picture without its sentence', json),
    };
    final into = read('into'), inside = read('inside');
    return PlaceStep(
      thing: thing,
      place: place,
      relation: relation,
      into: into,
      inside: inside,
      picture: ask == 'picture',
      answer: answer,
      gap:
          PlaceGap.of(into.de, inside.de) ??
          (throw FormatException(
            'two sentences that differ in one place',
            json,
          )),
    );
  }

  final PlaceThing thing;
  final PlaceSite place;
  final PlaceRelation relation;
  final PlaceSentence into, inside;

  /// It shows a sentence and asks which picture fits; else it plays a picture
  /// and asks which word fits.
  final bool picture;

  /// The one that is right.
  final PlaceWay answer;

  /// Where the two sentences differ.
  final PlaceGap gap;

  PlaceSentence sentenceOf(PlaceWay way) =>
      way == PlaceWay.into ? into : inside;

  /// The sentence it is about.
  PlaceSentence get asked => sentenceOf(answer);

  /// The same as a gap to fill: the sentence of [answer] open where the two
  /// differ, and both words for it.
  GapStep get asGap => GapStep(
    sentence: gap.sentence,
    options: [gap.pillOf(answer), gap.pillOf(answer.other)],
    en: asked.en,
    show: asked.show,
  );

  @override
  int get questions => 1;
}

/// One topic with its steps, as the training needs it.
class TopicDetail {
  const TopicDetail({
    required this.topic,
    required this.help,
    required this.steps,
    this.saved = const {},
    this.pieces = const [],
  });

  factory TopicDetail.fromJson(Json json) {
    final steps = <TopicStep>[];
    final pieces = <PieceInfo?>[];
    for (final s in _list(json, 'steps')) {
      final step = TopicStep.maybe(s, json);
      if (step == null) continue;
      steps.add(step);
      pieces.add(PieceInfo.maybe(s));
    }
    final topic = Topic.fromJson(json);
    final detail = TopicDetail(
      topic: topic,
      help: json['help'] == true,
      steps: steps,
      pieces: pieces,
      saved: {
        for (final w in switch (json['saved']) {
          final List<dynamic> l => l,
          _ => const <dynamic>[],
        })
          '$w',
      },
    );
    // (Its questions are those of the steps shown: the backend's count is
    // the whole topic's, with the kinds this app leaves out.)
    if (steps.isEmpty) throw FormatException('a topic without steps', json);
    return detail;
  }

  final Topic topic;

  /// English help lines for the learner's level (A0–A1), as the backend
  /// says; [helps] decides for this topic.
  final bool help;
  final List<TopicStep> steps;

  /// The piece each step came from, step by step (the piece catalog); empty
  /// for content that names none. [pieceOf] reads it.
  final List<PieceInfo?> pieces;

  /// The piece step [step] came from; null when the content names none.
  PieceInfo? pieceOf(int step) =>
      step >= 0 && step < pieces.length ? pieces[step] : null;

  /// The same with [topic] in its place (a result, a station reported).
  TopicDetail withTopic(Topic topic) => TopicDetail(
    topic: topic,
    help: help,
    steps: steps,
    saved: saved,
    pieces: pieces,
  );

  /// Its dialogue (a training's); null for a topic without one.
  DialogueStep? get dialogue => steps.whereType<DialogueStep>().firstOrNull;

  /// Its words and expressions the learner has kept in their notebook
  /// (`de`).
  final Set<String> saved;

  /// Whether this topic shows its English help lines.
  bool get helps => topic.helpWith(help);

  int get questions => steps.fold(0, (n, s) => n + s.questions);

  /// The station each step belongs to, step by step.
  List<Station> get stationOfStep => [
    for (final s in steps) Station.ofKind(kindOf(s))!,
  ];

  /// The first step of [station]; null if the topic has none.
  int? firstStepOf(Station station) {
    final at = stationOfStep.indexOf(station);
    return at < 0 ? null : at;
  }

  /// A step's kind, as the backend names it: its type in the piece
  /// registry.
  static String kindOf(TopicStep step) => Pieces.ofStep(step).type;

  /// As it is for a learner without the course: its classic steps alone,
  /// as the app was before the course.
  TopicDetail outsideCourse() {
    final kept = [
      for (var i = 0; i < steps.length; i++)
        if (!steps[i].ofTheCourse) i,
    ];
    return TopicDetail(
      topic: topic.outsideCourse(),
      help: help,
      steps: [for (final i in kept) steps[i]],
      saved: saved,
      pieces: pieces.length == steps.length
          ? [for (final i in kept) pieces[i]]
          : const [],
    );
  }

  List<TopicWord> get words => [
    for (final s in steps)
      if (s case WordsStep(:final words)) ...words,
  ];

  List<TopicExpression> get expressions => [
    for (final s in steps)
      if (s case ExpressionsStep(:final items)) ...items,
  ];

  TopicDetail withSaved(Set<String> saved) => TopicDetail(
    topic: topic,
    help: help,
    steps: steps,
    saved: saved,
    pieces: pieces,
  );
}

/// What the backend says to a finished training.
class FinishResult {
  const FinishResult({
    required this.progress,
    required this.improved,
    required this.first,
  });

  factory FinishResult.fromJson(Json json) => FinishResult(
    progress: TopicProgress.fromJson(json['progress'] as Json),
    improved: json['improved'] == true,
    first: json['first'] == true,
  );

  final TopicProgress progress;
  final bool improved, first;
}
