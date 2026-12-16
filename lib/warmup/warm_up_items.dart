import 'package:flutter/foundation.dart';

import '../learner/learner_profile.dart';
import '../settings/learner_settings.dart';

/// How a warm-up lays its tiles out (2026-12-16).
enum WarmUpShape {
  /// The tiles fill the room under the tutor, one under the other (A0–A2).
  full,

  /// One slim row of tiles to glance at (B1 and up).
  compact,
}

/// How the English shows on a warm-up's tiles.
enum WarmUpEnglish {
  /// Under the German, as a help line (A0): nothing needs a tap.
  shown,

  /// Under the German, smaller (A1).
  small,

  /// On the tile's back: a tap turns it (A2, B1).
  onTap,

  /// None (B2 and up): German only; the back is a German example.
  never;

  /// Whether it shows on a tile's front, under the German.
  bool get onFront => this == shown || this == small;
}

/// The small line mark a tile carries, by what it gives.
enum WarmUpMark { word, pattern, phrase, help }

/// Something in German, with its English (null where there is none).
@immutable
class Said {
  const Said(this.de, [this.en]);

  final String de;
  final String? en;

  @override
  bool operator ==(Object other) =>
      other is Said && other.de == de && other.en == en;

  @override
  int get hashCode => Object.hash(de, en);

  @override
  String toString() => en == null ? de : '$de ($en)';
}

/// One thing the warm-up shows, as a tile: what it says, in German with its
/// English, and its back (what a tap turns it to). The kinds are the only
/// thing the warm-up's pages know about a source's items.
@immutable
sealed class WarmUpItem {
  const WarmUpItem();

  /// The same for the same item in every plan: what "seen" is kept by.
  String get id;

  WarmUpMark get mark;

  /// Everything it says in German, in order, for a screen reader, a test or
  /// the tutor's line.
  List<String> get german;
}

/// Mut: one warm line, and what may follow it (questions in the learner's
/// language are okay).
final class CourageItem extends WarmUpItem {
  const CourageItem({required this.line, required this.back, this.more});

  final Said line;
  final Said? more;
  final Said back;

  @override
  String get id => 'courage';

  @override
  WarmUpMark get mark => WarmUpMark.help;

  @override
  List<String> get german => [line.de, ?more?.de];
}

/// A step of "So geht's", with its glyph.
enum HowToGlyph {
  /// Just start speaking: a mouth's sound waves.
  speak,

  /// Pauses are fine: two bars.
  pause,

  /// A tap on the orb: a circle and a finger's dot.
  tap,
}

@immutable
class HowToStep {
  const HowToStep(this.glyph, this.text);

  final HowToGlyph glyph;
  final Said text;
}

/// So geht's: three tiny steps, for the first calls.
final class HowToItem extends WarmUpItem {
  const HowToItem({required this.steps, required this.back});

  final List<HowToStep> steps;
  final Said back;

  @override
  String get id => 'how-to';

  @override
  WarmUpMark get mark => WarmUpMark.help;

  @override
  List<String> get german => [for (final s in steps) s.text.de];
}

/// Erster Satz: a whole sentence to open the call with, ready to read
/// aloud; at A1–A2 a few to pick from, the one picked the learner's.
final class FirstLineItem extends WarmUpItem {
  const FirstLineItem({required this.variants, required this.back, this.picked})
    : assert(variants.length > 0);

  final List<Said> variants;

  /// Which of [variants] the learner picked; null: none yet.
  final int? picked;

  final Said back;

  /// Whether there is a choice to make.
  bool get choosing => variants.length > 1;

  /// The learner's sentence: the one picked, else the first.
  Said get line => variants[(picked ?? 0).clamp(0, variants.length - 1)];

  @override
  String get id => 'first-line';

  @override
  WarmUpMark get mark => WarmUpMark.phrase;

  @override
  List<String> get german => [for (final v in variants) v.de];
}

/// One question of the tutor's and an answer to it.
@immutable
class Exchange {
  const Exchange(this.ask, this.answer);

  final Said ask, answer;
}

/// How the Probe rehearses the opening.
enum RehearsalMode {
  /// The exchanges shown with their answers (A0, A1).
  shown,

  /// The question, and the answer picked from three cards (A2).
  pick,

  /// An open question, with sentence starters (B1).
  starters,
}

/// Probe: the tutor's likely first question, and a ready answer.
final class RehearsalItem extends WarmUpItem {
  /// The exchanges with their answers; [back] another answer.
  const RehearsalItem.shown(this.exchanges, {required Said this.back})
    : mode = RehearsalMode.shown,
      question = null,
      answers = const [],
      right = 0;

  /// [question] and three [answers] to pick from, [right] the one that fits.
  const RehearsalItem.pick({
    required Said this.question,
    required this.answers,
    required this.right,
  }) : mode = RehearsalMode.pick,
       exchanges = const [],
       back = null;

  /// An open [question], and [answers] as sentence starters.
  const RehearsalItem.starters({
    required Said this.question,
    required this.answers,
  }) : mode = RehearsalMode.starters,
       exchanges = const [],
       right = 0,
       back = null;

  final RehearsalMode mode;
  final List<Exchange> exchanges;
  final Said? question;
  final List<Said> answers;
  final int right;
  final Said? back;

  @override
  String get id => 'rehearsal';

  @override
  WarmUpMark get mark => WarmUpMark.phrase;

  @override
  List<String> get german => switch (mode) {
    RehearsalMode.shown => [
      for (final e in exchanges) ...[e.ask.de, e.answer.de],
    ],
    _ => [question!.de, for (final a in answers) a.de],
  };
}

/// Rettungssätze: what to say when lost; from B1 also words that buy time.
final class LifelinesItem extends WarmUpItem {
  const LifelinesItem({
    required this.lines,
    required this.back,
    this.gainTime = const [],
  });

  final List<Said> lines;
  final List<Said> gainTime;
  final Said back;

  @override
  String get id => 'lifelines';

  @override
  WarmUpMark get mark => WarmUpMark.help;

  @override
  List<String> get german => [
    for (final l in lines) l.de,
    for (final g in gainTime) g.de,
  ];
}

/// Wort: a word with its article, and an example.
final class WordItem extends WarmUpItem {
  const WordItem({
    required this.article,
    required this.word,
    required this.example,
    this.drawing,
  });

  /// der, die or das.
  final String article;
  final Said word;
  final Said example;

  /// The topics' drawing of it (`WordDrawings`), if there is one.
  final String? drawing;

  @override
  String get id => 'word-${word.de}';

  @override
  WarmUpMark get mark => WarmUpMark.word;

  @override
  List<String> get german => ['$article ${word.de}', example.de];
}

/// Satz: a useful phrase, and an example.
final class PhraseItem extends WarmUpItem {
  const PhraseItem({required this.phrase, required this.example, this.drawing});

  final Said phrase;
  final Said example;
  final String? drawing;

  @override
  String get id => 'phrase';

  @override
  WarmUpMark get mark => WarmUpMark.phrase;

  @override
  List<String> get german => [phrase.de, example.de];
}

/// Muster: a pattern, and one example with the word it moves ([moved]).
final class PatternItem extends WarmUpItem {
  const PatternItem({
    required this.rule,
    required this.example,
    required this.moved,
  });

  /// "weil: das Verb ans Ende".
  final Said rule;
  final Said example;

  /// The word of [example] the pattern is about (the verb at the end).
  final String moved;

  @override
  String get id => 'pattern';

  @override
  WarmUpMark get mark => WarmUpMark.pattern;

  @override
  List<String> get german => [rule.de, example.de];
}

/// Satzanfänge: starters to give and link opinions (B1).
final class StartersItem extends WarmUpItem {
  const StartersItem({required this.starters});

  final List<Said> starters;

  @override
  String get id => 'starters';

  @override
  WarmUpMark get mark => WarmUpMark.phrase;

  @override
  List<String> get german => [for (final s in starters) s.de];
}

/// An expression for a discussion (B2 and up), with an example; German
/// only.
final class ExpressionItem extends WarmUpItem {
  const ExpressionItem({
    required this.index,
    required this.expression,
    required this.example,
  });

  final int index;
  final Said expression;
  final Said example;

  @override
  String get id => 'expression-$index';

  @override
  WarmUpMark get mark => WarmUpMark.phrase;

  @override
  List<String> get german => [expression.de, example.de];
}

/// What a warm-up shows a learner before a call, and how
/// ([WarmUpSource.itemsFor]).
@immutable
class WarmUpPlan {
  const WarmUpPlan({
    required this.items,
    required this.shape,
    required this.english,
    required this.defaultOn,
    this.roomy = false,
  });

  final List<WarmUpItem> items;
  final WarmUpShape shape;
  final WarmUpEnglish english;

  /// Whether the warm-up is on unless the learner chose.
  final bool defaultOn;

  /// More room around the tiles, and larger words (A0).
  final bool roomy;

  /// The heading's English help line shows (A0–A1).
  bool get help => english.onFront;

  T? _first<T extends WarmUpItem>() => items.whereType<T>().firstOrNull;

  FirstLineItem? get firstLine => _first<FirstLineItem>();
  LifelinesItem? get lifelines => _first<LifelinesItem>();

  /// The Spickzettel's order: the first sentence (the learner's own, ready
  /// to read: the choice was the warm-up's), the lifelines, then the rest
  /// as the warm-up has them.
  List<WarmUpItem> get cheatSheet => [
    if (firstLine case final first?)
      FirstLineItem(variants: [first.line], back: first.back),
    ?lifelines,
    for (final item in items)
      if (item is! FirstLineItem && item is! LifelinesItem) item,
  ];

  /// The same plan with [picked] as the learner's first sentence.
  WarmUpPlan withFirstLine(int picked) => WarmUpPlan(
    items: [
      for (final item in items)
        if (item is FirstLineItem)
          FirstLineItem(
            variants: item.variants,
            back: item.back,
            picked: picked,
          )
        else
          item,
    ],
    shape: shape,
    english: english,
    defaultOn: defaultOn,
    roomy: roomy,
  );

  /// One line for the tutor's instructions: what the learner had in front
  /// of them before the call, and which tiles they turned ([seen], by id).
  /// Nothing sends it yet ([WarmUpCarry]).
  String tutorLine({Set<String> seen = const {}}) {
    String quoted(Iterable<String> words) =>
        words.map((w) => '«$w»').join(', ');
    final parts = [
      for (final item in items)
        switch (item) {
          CourageItem() => null,
          HowToItem() => null,
          FirstLineItem(:final line) => 'first sentence ${quoted([line.de])}',
          RehearsalItem() => 'rehearsed ${quoted(item.german)}',
          LifelinesItem() => 'lifelines ${quoted(item.german)}',
          WordItem(:final article, :final word) =>
            'word ${quoted(['$article ${word.de}'])}',
          PhraseItem(:final phrase) => 'phrase ${quoted([phrase.de])}',
          PatternItem(:final rule) => 'pattern ${quoted([rule.de])}',
          StartersItem() => 'sentence starters ${quoted(item.german)}',
          ExpressionItem(:final expression) =>
            'expression ${quoted([expression.de])}',
        },
    ].nonNulls;
    final turned = items.where((i) => seen.contains(i.id)).length;
    return 'Before this call the learner warmed up with: ${parts.join('; ')} '
        '(they looked closely at $turned of ${items.length}); bring these in '
        'where they fit.';
  }
}

/// Who the warm-up is for, as far as a source may use it: today's
/// [LevelWarmUp] uses the level, and fills in the names, the language they
/// may ask in, the Anrede and the calls so far.
@immutable
class WarmUpLearner {
  const WarmUpLearner({
    required this.level,
    required this.tutorName,
    this.name,
    this.explainsIn,
    this.explanationAmount,
    this.formal = false,
    this.callsBefore = 0,
    this.pickedFirstLine,
  });

  /// From a `/v1/me` answer ([me]; null when there is none): their first
  /// name (`display_name`), and what explaining and the Anrede are set to,
  /// or mean on automatic (its `automatic`). [level] wins over the answer's
  /// when given (the gate's, from onboarding); A1 when neither says, as the
  /// backend's default.
  factory WarmUpLearner.fromMe(
    Map<String, dynamic>? me, {
    required String tutorName,
    CefrLevel? level,
    int callsBefore = 0,
    int? pickedFirstLine,
  }) {
    final settings = LearnerSettings.fromJson(me ?? const {});
    final known = level ?? settings.level ?? CefrLevel.a1;
    T? resolved<T>(Setting setting, T? Function(String wire) read) {
      final now = settings[setting];
      if (now is String) return read(now);
      if (settings.automatic[setting] case final String auto) return read(auto);
      return null;
    }

    final rawName = me?['display_name'];
    final name = rawName is String && rawName.trim().isNotEmpty
        ? rawName.trim()
        : null;
    return WarmUpLearner(
      level: known,
      tutorName: tutorName,
      name: name,
      explainsIn: resolved(Setting.explanationsIn, ExplanationLanguage.of),
      explanationAmount: resolved(
        Setting.explanationAmount,
        (w) => ExplanationAmount.values.where((a) => a.wire == w).firstOrNull,
      ),
      formal:
          resolved(Setting.address, (w) => w == Address.formal.wire) ?? false,
      callsBefore: callsBefore,
      pickedFirstLine: pickedFirstLine,
    );
  }

  final CefrLevel level;
  final String tutorName;

  /// Their first name; null if not known.
  final String? name;

  /// The language the tutor explains in for them; null: not known.
  final ExplanationLanguage? explainsIn;

  /// How much the tutor explains in it; null: not known (the level's
  /// default, as on the backend).
  final ExplanationAmount? explanationAmount;

  /// The tutor says "Sie" to them.
  final bool formal;

  /// Calls they have had on this device.
  final int callsBefore;

  /// The first sentence they picked before, at this level; null: none.
  final int? pickedFirstLine;

  /// [explanationAmount], or what the backend makes of the level on
  /// automatic (`Learner.explanation_amount`).
  ExplanationAmount get amount =>
      explanationAmount ??
      switch (level) {
        CefrLevel.a0 || CefrLevel.a1 || CefrLevel.a2 => ExplanationAmount.often,
        CefrLevel.b1 || CefrLevel.b2 => ExplanationAmount.whenStuck,
        CefrLevel.c1 => ExplanationAmount.germanOnly,
      };

  WarmUpLearner copyWith({int? callsBefore, int? pickedFirstLine}) =>
      WarmUpLearner(
        level: level,
        tutorName: tutorName,
        name: name,
        explainsIn: explainsIn,
        explanationAmount: explanationAmount,
        formal: formal,
        callsBefore: callsBefore ?? this.callsBefore,
        pickedFirstLine: pickedFirstLine ?? this.pickedFirstLine,
      );
}
