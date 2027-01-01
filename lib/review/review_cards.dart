import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../course/station.dart';
import '../course/unit_clips.dart';
import '../data/course_state_repository.dart';
import '../grammar/grammar.dart';
import '../grammar/loose_word.dart';
import '../grammar/path.dart';
import '../grammar/practice.dart';
import '../grammar/rule_ask.dart';
import '../grammar/rule_practice.dart';
import '../notebook/notebook_models.dart';
import '../topics/topic_models.dart';
import 'own_sentence.dart';

/// What a review card asks for.
enum ReviewKind {
  /// The drawing (or the meaning) first, then the word; the learner says
  /// how well they knew it.
  recall,

  /// der, die or das.
  article,

  /// Heard, then picked (a word's drawing, a line's text).
  listen,

  /// A line built from its words.
  build,

  /// A line with one word missing.
  gap,

  /// Was ist richtig? (one of the learner's own patterns: the correct form
  /// beside what was said, never labelled as theirs); a rule's exercise to pick
  /// from.
  choose,

  /// A word or a sentence of a rule, written.
  write,

  /// The same said aloud; the learner says how it went.
  say,
}

/// Where a card comes from.
enum ReviewSource { unit, notebook, mistake, rule }

/// The front and back of a recall card: a word's drawing or its meaning,
/// then the word.
@immutable
class RecallPrompt {
  const RecallPrompt({
    required this.german,
    required this.english,
    this.drawing,
    this.topic,
    this.wordId,
    this.lineId,
  });

  /// The word with its article ("die Brezel").
  final String german;

  /// What it means.
  final String english;

  /// Its drawing's id, where it has one (shown first, else [english]).
  final String? drawing;

  /// Where its recording is, if it has one: a unit's word, or its line.
  final String? topic, wordId, lineId;
}

/// One card of the review: something the learner met, kept under one [key]
/// with one schedule, asked in turn in each of its [kinds].
@immutable
sealed class ReviewItem {
  const ReviewItem();

  /// Its name in the learner's cards ("word:baecker/brot", "line:…",
  /// "nb:412", "fix:case.accusative/1a2b3c4d").
  String get key;
  ReviewSource get source;

  /// The unit it comes from (unit cards).
  String? get topicId => null;

  /// The rule it practises: of the learner's own cards, and of a unit's
  /// exercise that tests one. Its answer counts for the rule, whose card can
  /// be opened from it.
  String? get pattern => null;

  /// When it last went wrong outside the review: it is due then, however far
  /// off its next time was. Null: not known to have.
  DateTime? get slipped => null;

  /// The ways it can be asked, in turn.
  List<ReviewKind> get kinds;

  /// How it is asked on its [reps]th review.
  ReviewKind kindAt(int reps) => kinds[reps % kinds.length];

  /// The step that asks it as [kind] ([RecallPrompt] for a recall, [RuleAsk]
  /// for a rule, else a [TopicStep] the exercise views show); [seed] picks the
  /// other options.
  Object stepFor(ReviewKind kind, int seed);
}

/// A word of a unit whose Wörter are done.
class UnitWordCard extends ReviewItem {
  UnitWordCard({required this.topic, required this.word, required this.others});

  final String topic;
  final TopicWord word;

  /// The unit's other words (for "Welches Wort?").
  final List<TopicWord> others;

  @override
  String get key => 'word:$topic/${word.id}';

  @override
  ReviewSource get source => ReviewSource.unit;

  @override
  String? get topicId => topic;

  List<TopicWord> get _drawn => [
    for (final w in others)
      if (w.drawing != null && w.id != null && w.id != word.id) w,
  ];

  bool get _heard =>
      word.drawing != null &&
      _drawn.length >= 2 &&
      UnitClips.current.hasWord(topic, word.id);

  @override
  late final List<ReviewKind> kinds = [
    ReviewKind.recall,
    if (word.noun) ReviewKind.article,
    if (_heard) ReviewKind.listen,
  ];

  @override
  Object stepFor(ReviewKind kind, int seed) => switch (kind) {
    ReviewKind.article => ArticleStep(
      noun: word.de,
      article: word.article!,
      en: word.en,
    ),
    ReviewKind.listen => HearWordStep(
      topic: topic,
      options: [word, ...(_drawn..shuffle(math.Random(seed))).take(2)],
    ),
    _ => RecallPrompt(
      german: word.full,
      english: word.en,
      drawing: word.drawing,
      topic: topic,
      wordId: word.id,
    ),
  };
}

/// A line the learner says in a unit's dialogue, once its Dialog is done:
/// built, heard, or recalled from its meaning. (No gap is made from a line:
/// another word of the unit often fits it too, "Einen Tee, bitte." The
/// units' own gaps are cards of their own, [UnitExerciseCard].)
class UnitLineCard extends ReviewItem {
  UnitLineCard({
    required this.topic,
    required this.line,
    required this.dialogue,
  });

  final String topic;
  final DialogueLine line;
  final DialogueStep dialogue;

  @override
  String get key => 'line:$topic/${line.id}';

  @override
  ReviewSource get source => ReviewSource.unit;

  @override
  String? get topicId => topic;

  String get _said => line.said;

  /// The other lines of the scene, for "Was hörst du?".
  List<String> get _otherLines => {
    for (final l in dialogue.lines)
      if (l.said != _said) l.said,
  }.toList();

  /// The line with its longest short sentence to build, the rest as it is:
  /// three to five words that only fit together one way. Left out: a
  /// sentence after "Ja," or "Gut," (then the order is free: "Gut, das mache
  /// ich." and "Gut, ich mache das."), and one with "auch" (it moves).
  late final ({String sentence, List<String> tiles})? _build = () {
    final sentences = RegExp(r'[^.!?]+[.!?]+')
        .allMatches(_said)
        .map((m) => m.group(0)!.trim())
        .toList();
    String? best;
    var most = 0;
    for (final sentence in sentences) {
      final words = sentence.split(' ');
      final bare = [for (final w in words) _bare(w)];
      if (words.length < 3 || words.length > 5) continue;
      if (words.first.endsWith(',') || bare.contains('auch')) continue;
      if (bare.toSet().length != bare.length) continue;
      if (words.length > most) (best, most) = (sentence, words.length);
    }
    if (best == null) return null;
    final words = best.split(' ');
    return (
      sentence: _said.replaceFirst(
        best,
        [for (final w in words) w.replaceFirst(_bare(w), '___')].join(' '),
      ),
      tiles: [for (final w in words) _bare(w)],
    );
  }();

  bool get _heard =>
      _otherLines.length >= 2 && UnitClips.current.hasLines(topic, [line.id]);

  @override
  late final List<ReviewKind> kinds = [
    if (_build != null) ReviewKind.build,
    if (_heard) ReviewKind.listen,
    ReviewKind.recall,
  ];

  @override
  Object stepFor(ReviewKind kind, int seed) {
    final en = line.saidEn;
    return switch (kind) {
      ReviewKind.build => BuildStep(
        sentence: _build!.sentence,
        tiles: _build.tiles,
        en: en,
      ),
      ReviewKind.listen => HearPickStep(
        topic: topic,
        line: line,
        options: [_said, ...(_otherLines..shuffle(math.Random(seed))).take(2)],
        en: en,
      ),
      _ => RecallPrompt(
        german: _said,
        english: en,
        topic: topic,
        lineId: line.id,
      ),
    };
  }
}

/// A gap or a sentence to build from a unit's own Übungen, once they are
/// done.
class UnitExerciseCard extends ReviewItem {
  const UnitExerciseCard({
    required this.topic,
    required this.step,
    this.pattern,
  }) : assert(step is GapStep || step is BuildStep);

  final String topic;
  final TopicStep step;

  /// The rule it tests ([GrammarPath.exercises]); null: none, or not known.
  @override
  final String? pattern;

  @override
  String get key => switch (step) {
    GapStep(:final sentence, :final options) =>
      'gap:$topic/${_hash('$sentence|${options.first}')}',
    BuildStep(:final sentence, :final tiles) =>
      'build:$topic/${_hash('$sentence|${tiles.join(' ')}')}',
    _ => throw StateError('not a gap or a build'),
  };

  @override
  ReviewSource get source => ReviewSource.unit;

  @override
  String? get topicId => topic;

  @override
  List<ReviewKind> get kinds => [
    step is GapStep ? ReviewKind.gap : ReviewKind.build,
  ];

  @override
  Object stepFor(ReviewKind kind, int seed) => step;
}

/// A word of the notebook: one the tutor taught, or the learner asked
/// about; asked from its meaning (it has no drawing).
class NotebookWordCard extends ReviewItem {
  const NotebookWordCard(this.word);

  final NotebookReviewWord word;

  @override
  String get key => 'nb:${word.id}';

  @override
  ReviewSource get source => ReviewSource.notebook;

  @override
  List<ReviewKind> get kinds => [
    ReviewKind.recall,
    if (word.pos == 'noun' && word.article != null) ReviewKind.article,
  ];

  @override
  Object stepFor(ReviewKind kind, int seed) => kind == ReviewKind.article
      ? ArticleStep(
          noun: word.lemma,
          article: word.article!,
          en: word.gloss ?? '',
        )
      : RecallPrompt(german: word.full, english: word.gloss ?? '');
}

/// One of the learner's own patterns, from what they said: the correct
/// form beside theirs ("Was ist richtig?"), never labelled as theirs. In the
/// course ([varied], 2026-12-21) it is asked another way each time: which one is
/// right, then built from its words, written, said aloud ([OwnSentence]).
/// Where only a word's place was wrong, that word is put where it belongs
/// instead of the sentence being built (Satzbahn, 2026-12-23).
class MistakeCard extends ReviewItem {
  MistakeCard({
    required this.patternKey,
    required this.label,
    required this.said,
    required this.correct,
    this.varied = false,
  });

  final String patternKey, label, said, correct;
  final bool varied;

  late final _own = OwnSentence(rule: patternKey, said: said, correct: correct);

  /// The word that stood in the wrong place; null: it was another mistake.
  late final LooseWord? _loose = LooseWord.ofOwn(said: said, correct: correct);

  @override
  String get key => 'fix:$patternKey/${_hash('$said|$correct')}';

  @override
  ReviewSource get source => ReviewSource.mistake;

  @override
  String? get pattern => patternKey;

  @override
  late final List<ReviewKind> kinds = [
    ReviewKind.choose,
    if (varied) ...[
      if (_own.build != null || _loose != null) ReviewKind.build,
      if (_own.task case final task?) ...[
        if (task.writable) ReviewKind.write,
        ReviewKind.say,
      ],
    ],
  ];

  @override
  Object stepFor(ReviewKind kind, int seed) => switch (kind) {
    ReviewKind.build => switch (_loose) {
      final loose? => RuleAsk.ownPlace(loose),
      null => _own.build!,
    },
    ReviewKind.write => RuleAsk.own(RuleStage.write, _own.task!),
    ReviewKind.say => RuleAsk.own(RuleStage.say, _own.task!),
    _ => ChoiceStep(
      prompt: 'Was ist richtig?',
      options: [correct, said],
      note: label,
    ),
  };
}

/// A rule the learner has been through on its grammar card (in the course,
/// 2026-12-21): recalled days later, each time with another of its
/// exercises at their level ([PracticeRound.one]), asked the way the rule has
/// come to ([RuleStage]). Every second time in one of the new ways, where the
/// rule has an exercise for it ([AskWay], 2026-12-23): Warum? where it is
/// picked, Satzbahn or Wortbau where it is built.
class RuleCard extends ReviewItem {
  RuleCard({
    required this.card,
    required this.level,
    this.marks = PracticeMarks.none,
    this.stage = RuleStage.choose,
    this.slipped,
  });

  final GrammarCard card;
  final TopicLevel level;

  /// What they have done of its exercises, as the session began.
  final PracticeMarks marks;

  /// How the rule is asked now.
  final RuleStage stage;

  /// When it last went wrong in a conversation.
  @override
  final DateTime? slipped;

  @override
  String get key => CourseStateRepository.ruleKey(card.key);

  @override
  ReviewSource get source => ReviewSource.rule;

  @override
  String get pattern => card.key;

  /// The exercises it can ask: at their level, and not a whole table. (Each is
  /// read here for the first time: only once the card is asked.)
  late final List<PracticeItem> _pool = [..._readable];
  Iterable<PracticeItem> get _readable => PracticeRound.poolOf(
    card.practice,
    level,
  ).where((item) => !item.table && item.step != null);

  /// What it asked in this session, by its turn's seed: never one twice.
  final _asked = <int, RuleAsk>{};

  /// A rule said aloud is written every second time: only what is written can
  /// be wrong without the learner noticing.
  @override
  late final List<ReviewKind> kinds = _readable.isEmpty
      ? const []
      : switch (stage) {
          RuleStage.choose => const [ReviewKind.choose],
          RuleStage.build => const [ReviewKind.build],
          RuleStage.write => const [ReviewKind.write],
          RuleStage.say => const [ReviewKind.say, ReviewKind.write],
        };

  /// The exercise asked with [seed]: as [kind] where there is one to ask so,
  /// else as near to it as there is. With an odd [seed] in a new way that
  /// stands for [kind], where one of its exercises can be asked so.
  RuleAsk askedWith(ReviewKind kind, int seed) => _asked[seed] ??= () {
    final way = switch (kind) {
      ReviewKind.build => RuleStage.build,
      ReviewKind.write => RuleStage.write,
      ReviewKind.say => RuleStage.say,
      _ => RuleStage.choose,
    };
    final asked = [for (final ask in _asked.values) ask.item];
    if (seed.isOdd) {
      // (Satzbahn one time and Wortbau the other, where a rule has both.)
      final news = [
        for (final w in AskWay.values)
          if (w.stage == way) w,
      ];
      for (final w in seed % 4 == 1 ? news : news.reversed) {
        final fits = [
          for (final item in _pool)
            if (RuleAsk.so(item, w, rule: pattern) != null) item,
        ];
        if (fits.isEmpty) continue;
        final item = PracticeRound.one(
          fits,
          marks: marks,
          seed: seed,
          without: asked,
        );
        return RuleAsk.so(item, w, rule: pattern)!;
      }
    }
    RuleAsk? so(PracticeItem item) => RuleAsk.of(item, way, rule: pattern);
    final fits = [
      for (final item in _pool)
        if (so(item) != null) item,
    ];
    final item = PracticeRound.one(
      fits.isEmpty ? _pool : fits,
      marks: marks,
      seed: seed,
      without: asked,
    );
    return so(item) ?? RuleAsk.near(item, way, rule: pattern)!;
  }();

  @override
  Object stepFor(ReviewKind kind, int seed) => askedWith(kind, seed);
}

/// The units the learner's level has, with their steps (course order).
typedef ReviewUnit = ({Topic topic, TopicDetail detail});

/// Every card the learner has material for, in course order: the units'
/// words (once Wörter is done), lines (once Dialog is done) and gaps and
/// builds (once the Übungen are done), then the
/// notebook's words, then their own patterns' examples (two newest each).
/// Before them all the [rules] they have practised. [varied]: their own
/// sentences are asked in more than one way (in the course).
List<ReviewItem> reviewItems({
  required List<ReviewUnit> units,
  List<NotebookReviewWord> words = const [],
  List<PracticePattern> patterns = const [],
  List<RuleCard> rules = const [],
  bool varied = false,
}) {
  final out = <ReviewItem>[];
  final seen = <String>{};
  void add(ReviewItem item) {
    if (seen.add(item.key) && item.kinds.isNotEmpty) out.add(item);
  }

  rules.forEach(add);
  final unitWords = <String>{};
  for (final (:topic, :detail) in units) {
    final done = topic.done;
    final all = detail.words;
    if (done.contains(Station.words)) {
      for (final w in all) {
        if (w.id == null) continue;
        add(UnitWordCard(topic: topic.id, word: w, others: all));
        unitWords.add(w.de.toLowerCase());
      }
    }
    final dialogue = detail.dialogue;
    if (dialogue != null && done.contains(Station.dialogue)) {
      for (final l in dialogue.lines) {
        if (l.partner || l.id == null) continue;
        add(UnitLineCard(topic: topic.id, line: l, dialogue: dialogue));
      }
    }
    if (done.contains(Station.exercises)) {
      for (final (i, step) in detail.steps.indexed) {
        if (step is GapStep || step is BuildStep) {
          add(
            UnitExerciseCard(
              topic: topic.id,
              step: step,
              pattern: GrammarPath.current.ruleOf(detail.pieceOf(i)?.id),
            ),
          );
        }
      }
    }
  }
  for (final w in words) {
    if (w.gloss == null || unitWords.contains(w.lemma.toLowerCase())) continue;
    add(NotebookWordCard(w));
  }
  for (final p in patterns) {
    for (final e in p.examples.take(2)) {
      if (e.said.trim().isEmpty || e.said.trim() == e.correct.trim()) continue;
      add(
        MistakeCard(
          patternKey: p.key,
          label: p.labelDe,
          said: e.said.trim(),
          correct: e.correct.trim(),
          varied: varied,
        ),
      );
    }
  }
  return out;
}

final _edges = RegExp(r'^[„“"(]+|[.,!?;:…“")]+$');
String _bare(String token) => token.replaceAll(_edges, '');

/// FNV-1a, 32 bits, as 8 hex digits: a stable short name for a text.
String _hash(String text) {
  var h = 0x811c9dc5;
  for (final c in text.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16).padLeft(8, '0');
}
