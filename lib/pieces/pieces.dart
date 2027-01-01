/// The piece registry: every type and version of the piece catalog this app
/// can draw (2026-12-18).
///
/// Everything a topic or a grammar card shows is a **piece**: a row of
/// content that names its type and the version it needs (the backend
/// repo's `catalog/`, copied read-only into this repo's `catalog/`). The
/// app draws the type versions listed here and no others:
///
/// - what it sends to the backend as `X-Pieces` ([Pieces.header]) comes
///   from this list and nowhere else, so the server never sends a piece the
///   app can't draw;
/// - a step is parsed by its entry's [PieceType.parse], counted by
///   [PieceType.count], belongs to [PieceType.station] and is drawn by the
///   builder of the same name in `piece_views.dart` (the two lists are held
///   together by `test/pieces/registry_test.dart`);
/// - a piece of a type or version that isn't here, or one that doesn't
///   parse, is left out without a crash, as an unknown kind always was.
///
/// A new kind of exercise is a new entry here and its builder, and an app
/// update (`catalog/ADDING_A_TYPE.md` in the backend repo). New content of a
/// type that is here never needs one.
library;

import 'package:flutter/foundation.dart';

import '../course/station.dart';
import '../grammar/grammar.dart';
import '../grammar/scene.dart';
import '../topics/topic_models.dart';

/// How a type's questions are counted for the score, as the catalog's
/// `meta.json` names it (`questions.count`).
enum PieceCount {
  /// Only met or heard: nothing is scored.
  none('none'),

  /// One answer.
  one('one'),

  /// Each pair put together.
  eachPair('each_pair'),

  /// Each reply the learner picks.
  eachChoice('each_choice'),

  /// Each question on a text.
  eachQuestion('each_question'),

  /// The arguments' five.
  five('five');

  const PieceCount(this.wire);

  final String wire;
}

/// What a type needs on the phone: `no`, `optional` or `required`, as the
/// catalog's `meta.json` says (`needs`).
typedef PieceNeeds = ({String drawings, String audio});

const PieceNeeds _nothing = (drawings: 'no', audio: 'no');

/// One type version the app can draw.
@immutable
class PieceType {
  const PieceType({
    required this.type,
    this.v = 1,
    this.parse,
    this.holds = _never,
    this.part,
    required this.station,
    required this.count,
    required this.says,
    this.needs = _nothing,
    this.ofCourse = false,
    this.onCards = false,
    this.available,
  }) : assert(
         (parse == null) != (part == null),
         'a step of a topic, or a part of another composition',
       );

  static bool _never(TopicStep step) => false;

  /// The catalog's name of the type (`gap`, `hear_pick`, `grammar.example`).
  final String type;

  /// The version of the type this entry draws.
  final int v;

  /// The step of a piece's data ([Json]: the data, with or without its
  /// `kind`) in its topic (its JSON: a bound piece reads the topic's id, its
  /// dialogue or its words there). [FormatException] for data that doesn't
  /// have what the type's schema requires; keys it doesn't know are ignored.
  /// Null for a type that is no step of a topic ([part] reads it).
  final TopicStep Function(Json data, Json topic)? parse;

  /// Whether [step] is one of this type.
  final bool Function(TopicStep step) holds;

  /// For a type that is no step of a topic but a part of another
  /// composition (a grammar card's example): what its data is, parsed.
  /// [FormatException] for data that is incomplete.
  final Object Function(Json data)? part;

  /// Whether it is a page of its own: a step of a topic, or an exercise of
  /// a grammar card.
  bool get isStep => parse != null;

  /// The station of a topic its steps belong to.
  final Station station;

  /// How its questions are counted; the number is the step's own
  /// ([TopicStep.questions]).
  final PieceCount count;

  /// What a screen reader is given, in a sentence (the catalog's
  /// `screen_reader`).
  final String says;

  /// What it needs on the phone.
  final PieceNeeds needs;

  /// Whether only a learner with the course gets it.
  final bool ofCourse;

  /// Whether only a grammar card asks it: no topic has it as a step.
  final bool onCards;

  /// For a type that needs something on the phone (a recording, a grammar
  /// card): whether it is there for this step of this topic. Null: always.
  final bool Function(Json step, Json topic)? available;

  /// As `X-Pieces` writes it: `gap@1`.
  String get name => '$type@$v';

  /// Whether a go scores anything of it.
  bool get scored => count != PieceCount.none;
}

/// Where a piece came from, when its licence asks for that to be shown (CC
/// BY, CC BY-SA): what the pieces gallery shows as "Quelle" (the learners'
/// pages don't, since 2026-12-22).
typedef PieceSource = ({String attribution, String licence});

/// The piece a step came from, as the backend names it for an app that
/// sends `X-Pieces`: its id, the type and version it was sent as, and its
/// `rev` (raised with every change of its data).
@immutable
class PieceInfo {
  const PieceInfo({
    required this.id,
    required this.type,
    required this.v,
    required this.rev,
    this.source,
  });

  /// Null for a step that names no piece (content kept from before the
  /// catalog, or an older backend).
  static PieceInfo? maybe(Json step) =>
      switch ((step['id'], step['type'], step['v'], step['rev'])) {
        (final String id, final String type, final int v, final int rev) =>
          PieceInfo(
            id: id,
            type: type,
            v: v,
            rev: rev,
            source: switch (step['source']) {
              {
                'attribution': final String attribution,
                'licence': final String licence,
              } =>
                (attribution: attribution, licence: licence),
              _ => null,
            },
          ),
        _ => null,
      };

  final String id;
  final String type;
  final int v;
  final int rev;
  final PieceSource? source;

  /// What the phone keeps a piece by: its id at its rev.
  String get key => '$id@$rev';

  @override
  bool operator ==(Object other) =>
      other is PieceInfo &&
      other.id == id &&
      other.type == type &&
      other.v == v &&
      other.rev == rev &&
      other.source == source;

  @override
  int get hashCode => Object.hash(id, type, v, rev, source);

  @override
  String toString() => 'PieceInfo($type@$v $id rev $rev)';
}

/// The registry.
abstract final class Pieces {
  /// The request header that tells the backend what this app draws.
  static const headerName = 'X-Pieces';

  /// Every type version this app draws: the steps of a topic and the
  /// exercises of a grammar card ([_steps]), and what else a grammar card is
  /// made of ([_parts]).
  static final List<PieceType> all = List.unmodifiable([..._steps, ..._parts]);

  /// Today's fifteen step kinds are version 1 of fifteen types, drawn by
  /// the widgets they always had.
  static final List<PieceType> _steps = [
    PieceType(
      type: 'words',
      parse: StepsV1.words,
      holds: (s) => s is WordsStep,
      station: Station.words,
      count: PieceCount.none,
      needs: (drawings: 'optional', audio: 'optional'),
      says: 'Each tile is a button that reads the word with its article, in German.',
    ),
    PieceType(
      type: 'dialogue',
      parse: StepsV1.dialogue,
      holds: (s) => s is DialogueStep,
      station: Station.dialogue,
      count: PieceCount.eachChoice,
      needs: (drawings: 'no', audio: 'optional'),
      says: 'The lines are read in German, in order; where the learner picks, the replies are buttons.',
    ),
    PieceType(
      type: 'gap',
      parse: StepsV1.gap,
      holds: (s) => s is GapStep,
      station: Station.exercises,
      count: PieceCount.one,
      says: 'The sentence is read in German; the three words are buttons.',
    ),
    PieceType(
      type: 'build',
      parse: StepsV1.build,
      holds: (s) => s is BuildStep,
      station: Station.exercises,
      count: PieceCount.one,
      says: 'The sentence is read in German; the tiles are buttons.',
    ),
    PieceType(
      type: 'article',
      parse: StepsV1.article,
      holds: (s) => s is ArticleStep,
      station: Station.exercises,
      count: PieceCount.one,
      says: 'The noun is read in German; der, die and das are buttons.',
    ),
    PieceType(
      type: 'match',
      parse: StepsV1.match,
      holds: (s) => s is MatchStep,
      station: Station.exercises,
      count: PieceCount.eachPair,
      needs: (drawings: 'optional', audio: 'no'),
      says: 'Both columns are buttons; a word is read in German, a drawing as its English meaning.',
    ),
    PieceType(
      type: 'reading',
      parse: StepsV1.reading,
      holds: (s) => s is ReadingStep,
      station: Station.reading,
      count: PieceCount.eachQuestion,
      says: 'The text and the questions are read in German; the answers are buttons.',
    ),
    PieceType(
      type: 'expressions',
      parse: StepsV1.expressions,
      holds: (s) => s is ExpressionsStep,
      station: Station.expressions,
      count: PieceCount.none,
      says: 'Each tile is a button that reads the expression, in German.',
    ),
    PieceType(
      type: 'choice',
      parse: StepsV1.choice,
      holds: (s) => s is ChoiceStep,
      station: Station.exercises,
      count: PieceCount.one,
      says: 'The prompt is read in German; the three sentences are buttons.',
    ),
    PieceType(
      type: 'argue',
      parse: StepsV1.argue,
      holds: (s) => s is ArgueStep,
      station: Station.argue,
      count: PieceCount.five,
      says: 'The points and the connectors are buttons, read in German.',
    ),
    PieceType(
      type: 'listen',
      parse: StepsV1.listen,
      holds: (s) => s is ListenStep,
      station: Station.listen,
      count: PieceCount.none,
      needs: (drawings: 'no', audio: 'required'),
      ofCourse: true,
      available: StepsV1.listenThere,
      says: 'The lines are read in German as they are said; hearing it again and going on are buttons.',
    ),
    PieceType(
      type: 'hear_pick',
      parse: StepsV1.hearPick,
      holds: (s) => s is HearPickStep,
      station: Station.exercises,
      count: PieceCount.one,
      needs: (drawings: 'no', audio: 'required'),
      ofCourse: true,
      available: StepsV1.lineThere,
      says: 'A play button, then the three texts as buttons, read in German.',
    ),
    PieceType(
      type: 'hear_build',
      parse: StepsV1.hearBuild,
      holds: (s) => s is HearBuildStep,
      station: Station.exercises,
      count: PieceCount.one,
      needs: (drawings: 'no', audio: 'required'),
      ofCourse: true,
      available: StepsV1.lineThere,
      says: 'A play button; the tiles are buttons, read in German.',
    ),
    PieceType(
      type: 'hear_word',
      parse: StepsV1.hearWord,
      holds: (s) => s is HearWordStep,
      station: Station.exercises,
      count: PieceCount.one,
      needs: (drawings: 'required', audio: 'required'),
      ofCourse: true,
      available: StepsV1.wordThere,
      says: 'A play button, then three drawings as buttons, each read as its English meaning.',
    ),
    PieceType(
      type: 'grammar',
      parse: StepsV1.grammar,
      holds: (s) => s is GrammarStep,
      station: Station.grammar,
      count: PieceCount.none,
      ofCourse: true,
      available: StepsV1.cardThere,
      says: "The rule is read in German (with its English for A0 and A1), then each example's sentence; the exercises follow as their own types.",
    ),
    // The grammar cards' own exercises (2026-12-21).
    PieceType(
      type: 'grammar.sort',
      parse: StepsV1.sort,
      holds: (s) => s is SortStep,
      station: Station.grammar,
      count: PieceCount.one,
      onCards: true,
      says: 'The word is read in German; the columns are buttons.',
    ),
    PieceType(
      type: 'grammar.endings',
      parse: StepsV1.endings,
      holds: (s) => s is EndingsStep,
      station: Station.grammar,
      count: PieceCount.one,
      onCards: true,
      says: 'Each row is read in German with its gap; the endings are buttons.',
    ),
    PieceType(
      type: 'grammar.change',
      parse: StepsV1.change,
      holds: (s) => s is ChangeStep,
      station: Station.grammar,
      count: PieceCount.one,
      onCards: true,
      says: 'The sentence is read in German; its words are buttons.',
    ),
    // Wohin oder wo? (2026-12-23).
    PieceType(
      type: 'grammar.place',
      parse: StepsV1.place,
      holds: (s) => s is PlaceStep,
      station: Station.grammar,
      count: PieceCount.one,
      needs: (drawings: 'required', audio: 'no'),
      onCards: true,
      says: 'The sentence is read in German; each picture is a button that says what happens in it, each word a button read in German.',
    ),
  ];

  /// The types that are parts of a grammar card, not steps of a topic.
  static final List<PieceType> _parts = [
    PieceType(
      type: 'grammar.example',
      part: GrammarExample.fromJson,
      station: Station.grammar,
      count: PieceCount.none,
      says: 'The sentence is read in German, then its English for A0 and A1.',
    ),
    PieceType(
      type: 'grammar.scene',
      part: RuleScene.fromJson,
      station: Station.grammar,
      count: PieceCount.none,
      says: 'The sentence is read in German with why it is so, then its English for A0 and A1; the chips are buttons.',
    ),
  ];

  /// Active type versions of the catalog this app doesn't draw, each with
  /// the reason (`test/pieces/catalog_test.dart` holds the registry and
  /// this list to the catalog: every active type version is in one of
  /// them). None today.
  static const Map<String, String> notDrawn = {};

  static final Map<String, PieceType> _byName = {
    for (final piece in all) piece.name: piece,
  };

  /// The names of the step types drawn (any version): the step kinds the
  /// app shows in a topic.
  static final Set<String> types = Set.unmodifiable({
    for (final piece in all)
      if (piece.isStep && !piece.onCards) piece.type,
  });

  /// The names of the types a grammar card can ask as an exercise: what has
  /// one answer and needs nothing on the phone.
  static final Set<String> exercises = Set.unmodifiable({
    for (final piece in _steps)
      if (piece.count == PieceCount.one && piece.available == null) piece.type,
  });

  /// The types only a learner with the course gets.
  static final Set<String> ofCourse = Set.unmodifiable({
    for (final piece in all)
      if (piece.ofCourse) piece.type,
  });

  /// What this app reads beside pieces, said in the same header; an app that
  /// doesn't say so gets what it always got.
  /// - `grammar_path`: it follows the grammar path (2026-12-21). The backend then
  ///   sends the path, the stricter "Geschafft" and how far each rule is.
  /// - `course_b1`: it knows B1's units from its discussions (2027). The backend
  ///   then sends them, with their rules, once they are switched on; who sees them
  ///   is `CourseSwitches.levels`.
  static const reads = ['course_b1@1', 'grammar_path@1'];

  /// What `X-Pieces` says: every type version drawn and what else the app
  /// [reads], sorted, `type@v` joined by commas.
  static final String header = () {
    final names = [for (final piece in all) piece.name, ...reads]..sort();
    return names.join(',');
  }();

  /// The entry for [type] at version [v] (1 when the data names none: what
  /// an older backend, or content kept from before the catalog, sends);
  /// null: not drawn by this app.
  static PieceType? of(Object? type, [Object? v]) => switch (v ?? 1) {
    final int version => _byName['$type@$version'],
    _ => null,
  };

  /// The entry of a step's JSON: by its `type` and `v` (the piece catalog),
  /// or by its `kind` alone (before it).
  static PieceType? ofJson(Json step) =>
      of(step['type'] ?? step['kind'], step['v']);

  /// The entry a parsed [step] came from.
  static PieceType ofStep(TopicStep step) =>
      _steps.firstWhere((piece) => piece.holds(step));

  /// Whether this app shows [step] of [topic] (their JSON): a type version
  /// it draws as a topic's step, with what that needs on the phone.
  static bool shows(Json step, Json topic) {
    final piece = ofJson(step);
    if (piece == null || !piece.isStep || piece.onCards) return false;
    return piece.available?.call(step, topic) ?? true;
  }

  /// The step of [json] in [topic]. [FormatException] for a type version
  /// the app doesn't draw, or data that is incomplete.
  static TopicStep parse(Json json, [Json topic = const {}]) {
    final piece = ofJson(json);
    final parse = piece?.parse;
    if (parse == null) {
      final v = json['v'];
      throw FormatException(
        'a step the app can\'t show: ${json['type'] ?? json['kind']}'
        '${v == null ? '' : '@$v'}',
      );
    }
    return parse(json, topic);
  }

  /// A part of a composition that is no step ([type]: what it is when the
  /// data names no type: content from before the catalog), parsed by its
  /// entry. [FormatException] for a type version the app doesn't draw, or
  /// data that is incomplete.
  static T part<T extends Object>(Json json, {required String type}) {
    final piece = of(json['type'] ?? type, json['v']);
    final parsed = piece?.part?.call(json);
    if (parsed is! T) {
      throw FormatException(
        'a part the app can\'t show: ${json['type'] ?? type}'
        '${json['v'] == null ? '' : '@${json['v']}'}',
      );
    }
    return parsed;
  }
}
