/// What is left of an exercise once its round is over (2026-12-23): the
/// sentence it was about, as it is right, with what its rule shows in it; of a
/// whole table, the names of its columns.
library;

import 'package:flutter/foundation.dart';

import '../topics/topic_models.dart';
import 'rule_task.dart';
import 'scene.dart';

/// One column of a sort, or one row of a table of endings: what it is called,
/// and what belongs there.
typedef TableLine = ({String name, String? article, String holds});

@immutable
class RoundLine {
  const RoundLine(
    this.text, {
    this.en = '',
    this.show,
    this.why,
    this.note,
    this.table = const [],
    this.words = '',
  });

  /// The sentence; a noun with its article; of a table its name.
  final String text;

  /// What it means; empty: nothing is known of it.
  final String en;

  /// What the rule shows in it, and why.
  final RuleShow? show;

  /// What decides in a table.
  final RuleReason? why;

  /// What else is said about it (B1 and up).
  final String? note;

  /// What stands in a table.
  final List<TableLine> table;

  /// Of a sort the words that stand in it, one column after the other: its [text] is
  /// only what the columns are called.
  final String words;

  /// It is a noun alone: its colour is all there is to show.
  bool get _noun => show?.sign == RuleSign.article && show!.de.isEmpty;

  /// Whether there is more of it to see than [text] and what it means.
  bool get opens =>
      show != null && !_noun || why != null || note != null || table.isNotEmpty;

  /// Its sign belongs to it from the start: der, die and das have their colours
  /// wherever they stand.
  bool get signed => _noun;

  /// Of what was asked: a [step], or a [task] to write or to say, for [rule].
  static RoundLine of({
    TopicStep? step,
    RuleTask? task,
    required String rule,
  }) => switch ((task, step)) {
    (final task?, _) => RoundLine(
      task.full,
      en: task.en,
      show: task.ofNoun
          ? RuleShow.ofNoun(
              task.answer,
              task.full.substring(task.answer.length).trim(),
            )
          : task.show?.under(rule),
    ),
    (_, final step?) => _ofStep(step, rule),
    _ => throw ArgumentError('neither a step nor a task'),
  };

  /// The sentence that [step] is about, as it is right.
  static String sentenceOf(TopicStep step) => _ofStep(step, '').text;

  static RoundLine _ofStep(TopicStep step, String rule) => switch (step) {
    GapStep(:final sentence, :final options) => RoundLine(
      StepsV1.filled(sentence, options.take(1)),
      en: step.en,
      show: step.show?.under(rule),
      note: step.note,
    ),
    BuildStep(:final sentence, :final tiles) => RoundLine(
      StepsV1.filled(sentence, tiles),
      en: step.en,
      show: step.show?.under(rule),
      note: step.note,
    ),
    ArticleStep(:final noun, :final article, :final en) => RoundLine(
      '$article $noun',
      en: en,
      show: RuleShow.ofNoun(article, noun),
    ),
    ChoiceStep() => _ofChoice(step, rule),
    ChangeStep(:final to) => RoundLine(
      to.text,
      en: to.en,
      show: to.show?.under(rule),
    ),
    PlaceStep(:final asked) => RoundLine(
      asked.de,
      en: asked.en,
      show: asked.show?.under(rule),
    ),
    SortStep(:final columns, :final why) => RoundLine(
      [for (final c in columns) c.de].join(' · '),
      why: why,
      table: [
        for (final (i, c) in columns.indexed)
          (
            name: c.de,
            article: c.article,
            holds: _together(_held(step, i), sentences: '\n'),
          ),
      ],
      words: _together([
        for (final (i, _) in columns.indexed) ..._held(step, i),
      ], sentences: ' '),
    ),
    EndingsStep(:final word, :final en, :final rows, :final why) => RoundLine(
      word,
      en: en,
      why: why,
      table: [
        for (final r in rows)
          (
            name: r.who,
            article: null,
            holds: '${r.before}${r.ending}${r.after}',
          ),
      ],
    ),
    // (No other kind is asked in a round.)
    _ => const RoundLine(''),
  };

  /// What was put into a column of [sort], as it stands there.
  static List<String> _held(SortStep sort, int column) => [
    for (final item in sort.items)
      if (item.column == column) item.then ?? item.de,
  ];

  /// Words with a comma between them; [sentences] have their full stop already (until
  /// 2026-12-29: "Kommst du heute?, Haben Sie Zeit?").
  static String _together(List<String> all, {required String sentences}) =>
      all.join(all.any((one) => _ends.hasMatch(one)) ? sentences : ', ');

  static final _ends = RegExp(r'[.!?]$');

  /// The right one of the sentences. Where the question is what a sentence
  /// means („Der Kuchen ist alle.“ Was heißt „alle“ hier?), that one, and what
  /// was asked for as its English.
  static RoundLine _ofChoice(ChoiceStep step, String rule) {
    final answer = step.options.first, show = step.show;
    return switch (_quoted.firstMatch(step.prompt)?.group(1)) {
      final about? => RoundLine(
        about,
        en: answer,
        why: show == null || show.de.isEmpty
            ? null
            : (de: show.de, en: show.en),
        note: step.note,
      ),
      null => RoundLine(
        answer,
        en: step.en,
        show: show?.under(rule),
        note: step.note,
      ),
    };
  }

  static final _quoted = RegExp('^„([^“]+)“');
}
