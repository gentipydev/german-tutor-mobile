import 'package:flutter/foundation.dart';

import '../learner/learner_profile.dart';
import '../settings/learner_settings.dart';

/// How the English shows on the Spickzettel's tiles.
enum SheetEnglish {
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
enum SheetMark { word, pattern, phrase, help }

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

/// One thing the Spickzettel holds, as a tile: what it says, in German with
/// its English, and its back (what a tap turns it to). The kinds are the
/// only thing the sheet knows about a source's items.
///
/// Until 2026-12-17 these were the warm-up's items: the page of tiles
/// before a call. That page is gone, and with it the kinds only it used
/// (Mut, So geht's, Probe); the kinds to read off during a call stayed.
@immutable
sealed class CheatSheetItem {
  const CheatSheetItem();

  /// The same for the same item in every plan, and its own within one.
  String get id;

  SheetMark get mark;

  /// Everything it says in German, in order, for a screen reader or a test.
  List<String> get german;
}

/// Erster Satz: a whole sentence to open the call with, ready to read
/// aloud.
final class FirstLineItem extends CheatSheetItem {
  const FirstLineItem({required this.line, required this.back});

  final Said line;
  final Said back;

  @override
  String get id => 'first-line';

  @override
  SheetMark get mark => SheetMark.phrase;

  @override
  List<String> get german => [line.de];
}

/// Rettungssätze: what to say when lost; from B1 also words that buy time.
final class LifelinesItem extends CheatSheetItem {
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
  SheetMark get mark => SheetMark.help;

  @override
  List<String> get german => [
    for (final l in lines) l.de,
    for (final g in gainTime) g.de,
  ];
}

/// Wort: a word with its article, and an example.
final class WordItem extends CheatSheetItem {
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
  SheetMark get mark => SheetMark.word;

  @override
  List<String> get german => ['$article ${word.de}', example.de];
}

/// Satz: a useful phrase, and an example.
final class PhraseItem extends CheatSheetItem {
  const PhraseItem({required this.phrase, required this.example, this.drawing});

  final Said phrase;
  final Said example;
  final String? drawing;

  @override
  String get id => 'phrase-${phrase.de}';

  @override
  SheetMark get mark => SheetMark.phrase;

  @override
  List<String> get german => [phrase.de, example.de];
}

/// Muster: a pattern, and one example with the word it moves ([moved]).
final class PatternItem extends CheatSheetItem {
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
  String get id => 'pattern-${rule.de}';

  @override
  SheetMark get mark => SheetMark.pattern;

  @override
  List<String> get german => [rule.de, example.de];
}

/// Satzanfänge: starters to give and link opinions (B1).
final class StartersItem extends CheatSheetItem {
  const StartersItem({required this.starters});

  final List<Said> starters;

  @override
  String get id => 'starters';

  @override
  SheetMark get mark => SheetMark.phrase;

  @override
  List<String> get german => [for (final s in starters) s.de];
}

/// An expression for a discussion (B2 and up), with an example; German
/// only.
final class ExpressionItem extends CheatSheetItem {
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
  SheetMark get mark => SheetMark.phrase;

  @override
  List<String> get german => [expression.de, example.de];
}

/// The sentences a conversation is about (a rehearsal's three), under a name of
/// their own.
final class SentencesItem extends CheatSheetItem {
  const SentencesItem({
    required this.name,
    required this.lines,
    required this.back,
  });

  final Said name;
  final List<Said> lines;
  final Said back;

  @override
  String get id => 'sentences';

  @override
  SheetMark get mark => SheetMark.phrase;

  @override
  List<String> get german => [for (final l in lines) l.de];
}

/// Whom the learner plays in a rehearsal: what they are asked for there, each
/// thing with what it is ("0171 39200 12", "Telefon").
final class PartItem extends CheatSheetItem {
  const PartItem({required this.name, required this.facts, required this.back});

  final Said name;
  final List<(String, Said)> facts;
  final Said back;

  @override
  String get id => 'part';

  @override
  SheetMark get mark => SheetMark.word;

  @override
  List<String> get german => [
    for (final (fact, what) in facts) '${what.de}: $fact',
  ];
}

/// What the Spickzettel holds for a learner in a call, and how its English
/// shows (`CheatSheetSource.sheetFor`).
@immutable
class CheatSheetPlan {
  const CheatSheetPlan({
    required this.items,
    required this.english,
    this.first = const [],
    this.own = const [],
  });

  /// The level's items, as their source has them.
  final List<CheatSheetItem> items;
  final SheetEnglish english;

  /// What this call puts before them ([withFirst]): a Sprechzeit's phrases.
  final List<CheatSheetItem> first;

  /// The learner's own, in a free conversation ([withOwn]): words that are
  /// due, the pattern being practised. They come after the first sentence,
  /// which is what a shy beginner needs as the call starts.
  final List<CheatSheetItem> own;

  /// The heading's English help line shows (A0–A1).
  bool get help => english.onFront;

  T? _first<T extends CheatSheetItem>() => items.whereType<T>().firstOrNull;

  FirstLineItem? get firstLine => _first<FirstLineItem>();
  LifelinesItem? get lifelines => _first<LifelinesItem>();

  /// The sheet's order: what this call puts first ([first]), the first
  /// sentence, the learner's own ([own]), the lifelines, then the rest as
  /// the source has them. An item of [first] or [own] that the source has
  /// too shows once, where it comes first.
  List<CheatSheetItem> get sheet {
    final ids = <String>{};
    return [
      for (final item in [
        ...first,
        ?firstLine,
        ...own,
        ?lifelines,
        for (final item in items)
          if (item is! FirstLineItem && item is! LifelinesItem) item,
      ])
        if (ids.add(item.id)) item,
    ];
  }

  /// The same plan once the conversation is under way: without the sentence
  /// to open it with.
  CheatSheetPlan get underWay => CheatSheetPlan(
    items: [
      for (final item in items)
        if (item is! FirstLineItem) item,
    ],
    english: english,
    first: first,
    own: own,
  );

  /// The same plan with [items] before everything else: a unit's three
  /// phrases in its Sprechzeit.
  CheatSheetPlan withFirst(List<CheatSheetItem> items) => CheatSheetPlan(
    items: this.items,
    english: english,
    first: items,
    own: own,
  );

  /// The same plan with the learner's own [items] after the first sentence:
  /// in a free conversation, words that are due and the pattern being
  /// practised.
  CheatSheetPlan withOwn(List<CheatSheetItem> items) => CheatSheetPlan(
    items: this.items,
    english: english,
    first: first,
    own: items,
  );
}

/// Who the Spickzettel is for, as far as a source may use it: today's
/// [LevelCheatSheet] uses the level, and fills in the names and the Anrede.
@immutable
class CheatSheetLearner {
  const CheatSheetLearner({
    required this.level,
    required this.tutorName,
    this.name,
    this.formal = false,
    this.pickedFirstLine,
  });

  /// From a `/v1/me` answer ([me]; null when there is none): their first
  /// name (`display_name`), and what the Anrede is set to, or means on
  /// automatic (its `automatic`). [level] wins over the answer's when given
  /// (the gate's, from onboarding); A1 when neither says, as the backend's
  /// default.
  factory CheatSheetLearner.fromMe(
    Map<String, dynamic>? me, {
    required String tutorName,
    CefrLevel? level,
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
    return CheatSheetLearner(
      level: known,
      tutorName: tutorName,
      name: name,
      formal:
          resolved(Setting.address, (w) => w == Address.formal.wire) ?? false,
      pickedFirstLine: pickedFirstLine,
    );
  }

  final CefrLevel level;
  final String tutorName;

  /// Their first name; null if not known.
  final String? name;

  /// The tutor says "Sie" to them.
  final bool formal;

  /// The first sentence they picked on this device, at this level, while
  /// the warm-up let them pick one of three (until 2026-12-17); null: none,
  /// and the first is theirs.
  final int? pickedFirstLine;

  CheatSheetLearner copyWith({int? pickedFirstLine}) => CheatSheetLearner(
    level: level,
    tutorName: tutorName,
    name: name,
    formal: formal,
    pickedFirstLine: pickedFirstLine ?? this.pickedFirstLine,
  );
}
