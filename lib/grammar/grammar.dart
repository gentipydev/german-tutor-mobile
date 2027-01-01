import 'package:flutter/foundation.dart';

import '../pieces/pieces.dart';
import '../topics/topic_models.dart';
import 'path.dart';
import 'practice.dart';
import 'scene.dart';

/// How a grammar card's example shows its rule (the placement check's
/// style): a word travels into its place ([move]), words or parts of them
/// light up ([light]), words take their article's colour ([article]).
enum GrammarMotion {
  move,
  light,
  article;

  static GrammarMotion? fromWire(Object? wire) => switch (wire) {
    'move' => move,
    'light' => light,
    'article' => article,
    _ => null,
  };
}

/// An example of a grammar card: a German sentence, what it means, and how
/// its rule is shown.
@immutable
class GrammarExample {
  const GrammarExample({
    required this.de,
    required this.en,
    required this.motion,
    required this.focus,
    this.from,
  });

  factory GrammarExample.fromJson(Map<String, dynamic> json) {
    final motion = GrammarMotion.fromWire(json['motion']);
    final focus = json['focus'];
    // (What the type `grammar.example` requires: a sentence, a motion, at
    // least one focus word; a move, where it starts.)
    if (motion == null ||
        focus is! List ||
        focus.isEmpty ||
        json['de'] is! String ||
        (json['de'] as String).trim().isEmpty ||
        (motion == GrammarMotion.move && json['from'] is! num)) {
      throw FormatException('a grammar example the app can\'t show', json);
    }
    return GrammarExample(
      de: json['de'] as String,
      en: '${json['en'] ?? ''}',
      motion: motion,
      focus: [for (final f in focus) '$f'],
      from: (json['from'] as num?)?.toInt(),
    );
  }

  final String de, en;
  final GrammarMotion motion;
  final List<String> focus;

  /// A move: the index of the word above which the travelling word starts.
  final int? from;

  /// The sentence's words, as laid out: split on spaces, punctuation kept.
  List<String> get tokens => de.split(' ');

  static final _edges = RegExp(
    r'^[„“"'
    "'"
    r'(]+|[.,!?;:…“"'
    "'"
    r')]+$',
  );

  /// A token without the punctuation around it.
  static String bare(String token) => token.replaceAll(_edges, '');

  /// The index of the word that travels (a move); -1 if none.
  int get moving => motion == GrammarMotion.move
      ? tokens.map(bare).toList().indexOf(focus.first)
      : -1;

  /// What colour each word takes (an article example): its article, by the
  /// word's index.
  Map<int, String> get articles {
    if (motion != GrammarMotion.article) return const {};
    final words = tokens.map(bare).toList();
    final out = <int, String>{};
    for (final item in focus) {
      final at = item.lastIndexOf('=');
      if (at < 0) continue;
      final word = item.substring(0, at), article = item.substring(at + 1);
      for (var i = 0; i < words.length; i++) {
        if (words[i] == word && !out.containsKey(i)) {
          out[i] = article;
          break;
        }
      }
    }
    return out;
  }

  /// Each word's parts, lit or not (a light example): a word named in
  /// [focus] whole is lit whole; "geh[st]" lights its bracketed parts. The
  /// punctuation around a word stays unlit.
  List<List<WordPart>> get parts {
    final words = tokens;
    final plain = [for (final w in words) bare(w)];
    final lit = <int, List<WordPart>>{};
    if (motion == GrammarMotion.light) {
      for (final item in focus) {
        final text = item.replaceAll('[', '').replaceAll(']', '');
        for (var i = 0; i < plain.length; i++) {
          if (plain[i] != text || lit.containsKey(i)) continue;
          lit[i] = item.contains('[')
              ? _bracketed(item)
              : [(text: text, lit: true)];
          break;
        }
      }
    }
    return [
      for (var i = 0; i < words.length; i++)
        switch (lit[i]) {
          final inner? => _around(words[i], plain[i], inner),
          null => [(text: words[i], lit: false)],
        },
    ];
  }

  static List<WordPart> _bracketed(String item) {
    final out = <WordPart>[];
    final re = RegExp(r'\[([^\[\]]+)\]|([^\[\]]+)');
    for (final m in re.allMatches(item)) {
      if (m.group(1) case final lit?) out.add((text: lit, lit: true));
      if (m.group(2) case final plain?) out.add((text: plain, lit: false));
    }
    return out;
  }

  static List<WordPart> _around(
    String word,
    String bare,
    List<WordPart> inner,
  ) {
    final at = word.indexOf(bare);
    return [
      if (at > 0) (text: word.substring(0, at), lit: false),
      ...inner,
      if (at >= 0 && at + bare.length < word.length)
        (text: word.substring(at + bare.length), lit: false),
    ];
  }
}

/// A grammar card (the course, 2026-12-17): a rule of A0 to B1 in a few
/// words, as a sentence to play with ([scene]) and with its practice (both
/// since 2026-12-21, in the set `grammar.v2`). Two examples and three or
/// four exercises of its own are what it always had: the examples serve the
/// Spickzettel, and both stand in where the set has no more than that.
@immutable
class GrammarCard {
  const GrammarCard({
    required this.key,
    required this.level,
    required this.titleDe,
    required this.ruleDe,
    required this.ruleEn,
    required this.examples,
    required this.exercises,
    this.scene,
    this.practice = const [],
    this.rev,
    this.pieces = const [],
  });

  /// The types a card's exercises are of.
  static const exerciseTypes = {'gap', 'build', 'choice'};

  /// The card as the set `grammar` holds it; null for one this app can't
  /// show whole (an example or exercise it doesn't know). Its examples and
  /// exercises are pieces: each is read by its type's entry in the piece
  /// registry ([Pieces]).
  static GrammarCard? maybe(Map<String, dynamic> json) {
    try {
      final level = TopicLevel.fromWire(json['level']);
      if (level == null) return null;
      final pieces = <PieceInfo>[];
      final examples = <GrammarExample>[];
      for (final e in json['examples'] as List) {
        final example = e as Map<String, dynamic>;
        examples.add(
          Pieces.part<GrammarExample>(example, type: 'grammar.example'),
        );
        if (PieceInfo.maybe(example) case final info?) pieces.add(info);
      }
      final exercises = <TopicStep>[];
      for (final x in json['exercises'] as List) {
        final step = x as Map<String, dynamic>;
        if (!exerciseTypes.contains(step['type'] ?? step['kind'])) continue;
        exercises.add(Pieces.parse(step));
        if (PieceInfo.maybe(step) case final info?) pieces.add(info);
      }
      if (examples.isEmpty || exercises.isEmpty) return null;
      final (scene, sceneInfo) = _sceneOf(json['scene']);
      if (sceneInfo != null) pieces.insert(0, sceneInfo);
      return GrammarCard(
        key: json['key'] as String,
        level: level,
        titleDe: json['title_de'] as String,
        ruleDe: json['rule_de'] as String,
        ruleEn: '${json['rule_en'] ?? ''}',
        examples: examples,
        exercises: exercises,
        scene: scene,
        practice: [
          for (final p in (json['practice'] as List?) ?? const [])
            if (p is Map<String, dynamic>) ?PracticeItem.maybe(p),
        ],
        rev: switch (json['rev']) {
          final int rev => rev,
          _ => null,
        },
        pieces: pieces,
      );
    } catch (e) {
      debugPrint('GrammarCard: left out (${json['key']}): $e');
      return null;
    }
  }

  /// The card's scene, if it has one this app can play: without it the card
  /// shows its examples.
  static (RuleScene?, PieceInfo?) _sceneOf(Object? json) {
    if (json is! Map<String, dynamic>) return (null, null);
    try {
      return (
        Pieces.part<RuleScene>(json, type: 'grammar.scene'),
        PieceInfo.maybe(json),
      );
    } catch (e) {
      debugPrint('GrammarCard: a scene left out: $e');
      return (null, null);
    }
  }

  /// The brain's pattern key ("case.accusative").
  final String key;
  final TopicLevel level;

  /// Its German name (the catalog's), and the rule in German and English.
  final String titleDe, ruleDe, ruleEn;
  final List<GrammarExample> examples;

  /// [GapStep], [BuildStep] or [ChoiceStep], the right answer first.
  final List<TopicStep> exercises;

  /// The rule as a sentence to play with; null: not in this set.
  final RuleScene? scene;

  /// The exercises a round is drawn from, of every level the rule is
  /// practised at; empty: not in this set, [exercises] are asked.
  final List<PracticeItem> practice;

  /// The same card with [practice] to draw its rounds from.
  @visibleForTesting
  GrammarCard practising(List<PracticeItem> practice) => GrammarCard(
    key: key,
    level: level,
    titleDe: titleDe,
    ruleDe: ruleDe,
    ruleEn: ruleEn,
    examples: examples,
    exercises: exercises,
    scene: scene,
    practice: practice,
    rev: rev,
    pieces: pieces,
  );

  /// The level a learner at [learner] finds it under: its own, or A0 where
  /// a beginner can practise it already.
  TopicLevel levelFor(TopicLevel learner) =>
      learner == TopicLevel.a0 && practice.any((i) => i.level == learner)
      ? learner
      : level;

  /// Its revision in the piece catalog (raised when its rule, its pieces'
  /// order or one of its pieces changes); null for a card that names none.
  final int? rev;

  /// The pieces its scene, its examples and its exercises came from, in
  /// order; empty for content that names none.
  final List<PieceInfo> pieces;
}

/// The grammar cards the phone has (the content set `grammar.v2`; `grammar`
/// from a backend before it).
@immutable
class GrammarSet {
  GrammarSet(this.version, List<GrammarCard> cards)
    : cards = List.unmodifiable(cards),
      _byKey = {for (final c in cards) c.key: c};

  /// The set as the backend serves it (`GET /v1/content/grammar`), or as
  /// the phone keeps its items.
  factory GrammarSet.fromItems(
    String version,
    List<Map<String, dynamic>> items,
  ) => GrammarSet(version, [for (final i in items) ?GrammarCard.maybe(i)]);

  static final none = GrammarSet('', const []);

  /// The set the app has now: set at start-up from what the phone kept,
  /// and again when a newer one comes (tests set their own). Read by the
  /// topics' parser, as `UnitClips.current` is: a unit's Grammatik is a
  /// station only with its card on the phone.
  static GrammarSet current = none;

  final String version;
  final List<GrammarCard> cards;
  final Map<String, GrammarCard> _byKey;

  bool has(String? key) => key != null && _byKey.containsKey(key);
  GrammarCard? operator [](String? key) => key == null ? null : _byKey[key];

  bool get isEmpty => cards.isEmpty;

  /// What of it a learner sees who doesn't have their level's course: B1's rules
  /// come with B1's course (`Topic.needsCourse` says the same of its units).
  late final GrammarSet outsideCourse =
      cards.any((c) => c.level.index > TopicLevel.a2.index)
      ? GrammarSet(version, [
          for (final c in cards)
            if (c.level.index <= TopicLevel.a2.index) c,
        ])
      : this;

  /// The cards a learner at [level] sees in the list: those of their own
  /// level alone (the user's choice, 2026-12-22), in the path's order. Where
  /// the set has none for it, those of the nearest level before it.
  List<GrammarCard> listFor(TopicLevel level) {
    final reach = reachOf(level);
    return [
      for (final card in reach)
        if (card.levelFor(level) == reach.first.levelFor(level)) card,
    ];
  }

  /// Every card a learner at [level] can practise, by the level each is found
  /// at ([GrammarCard.levelFor]): their own first, then what came before it,
  /// the nearest first; within a level in the order of the path
  /// ([GrammarPath]; without it, their own).
  List<GrammarCard> reachOf(TopicLevel level) {
    final by = <TopicLevel, List<GrammarCard>>{};
    for (final c in cards) {
      final at = c.levelFor(level);
      if (at.index <= level.index) (by[at] ??= []).add(c);
    }
    final path = GrammarPath.current;
    if (path.reaches(level)) {
      final own = {for (final (i, c) in cards.indexed) c.key: i};
      for (final group in by.values) {
        group.sort((a, b) {
          final byPath = path.placeOf(a.key).compareTo(path.placeOf(b.key));
          return byPath != 0 ? byPath : own[a.key]!.compareTo(own[b.key]!);
        });
      }
    }
    final levels = by.keys.toList()..sort((a, b) => b.index.compareTo(a.index));
    return [for (final l in levels) ...by[l]!];
  }

  /// Whether its cards are sentences to play with.
  bool get plays => cards.any((c) => c.scene != null);
}
