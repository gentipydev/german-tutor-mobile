/// What a rule asks for beyond picking and building (2026-12-21): a word or a
/// sentence the learner writes themselves, or says aloud ([RuleTask]). Made on
/// the phone from the exercises a card holds, so nothing new is written, checked
/// or downloaded: a gap is written instead of picked, a sentence is changed in
/// writing instead of by a tap.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../topics/topic_models.dart';
import 'forms.dart';
import 'scene.dart';
import 'why_wrong.dart';

/// How something written was: right, wrong, or neither for sure (a slip of the
/// finger, a word that means the same): worth another try.
enum Written { right, wrong, unsure }

/// What the learner does with what is [RuleTask.shown].
enum TaskKind {
  /// One word is missing; its base form may stand beside it.
  word('Das fehlende Wort schreiben', 'Write the missing word.'),

  /// The end of a sentence is missing; its words stand under it, mixed up.
  words('Den Satz zu Ende schreiben', 'Finish the sentence with these words.'),

  /// A sentence becomes another ("Mach eine Frage.").
  change('', ''),

  /// Something is wrong in a sentence.
  fix('Den Satz richtig schreiben', 'Write the sentence correctly.');

  const TaskKind(this.de, this.en);

  /// What it asks for in writing; a [change] says so itself.
  final String de, en;
}

@immutable
class RuleTask {
  const RuleTask({
    required this.kind,
    required this.shown,
    required this.answer,
    required this.full,
    this.asksDe = '',
    this.asksEn = '',
    this.cue,
    this.words = const [],
    this.wrong = const [],
    this.en = '',
    this.show,
  });

  final TaskKind kind;

  /// The sentence on the page: with its gap (`___`), or to be changed.
  final String shown;

  /// What is missing, or the whole new sentence.
  final String answer;

  /// The finished sentence.
  final String full;

  /// For a [TaskKind.change]: what to do.
  final String asksDe, asksEn;

  /// The missing word's base form ("ein", "lesen"); null: the English says it.
  final String? cue;

  /// For [TaskKind.words]: the words, in the right order.
  final List<String> words;

  /// The answers that are known to be wrong.
  final List<String> wrong;

  /// What the finished sentence means.
  final String en;

  /// What the rule does in the finished sentence.
  final RuleShow? show;

  /// Too long to write on a phone: a sentence of more than this many letters.
  static const mostLetters = 44;

  /// Whether it can be written; said, it always can.
  bool get writable => answer.length <= mostLetters;

  /// What [typed] is, and why where it is wrong. Capital letters and the marks
  /// around the words don't count, and "ae" stands for "ä". Only a form or an
  /// order that is known to be wrong is; anything else may be a slip.
  ({Written how, RuleReason? why}) judge(String typed, {required String rule}) {
    final said = _plain(typed);
    if (said == _plain(answer) || said == _plain(full)) {
      return (how: Written.right, why: null);
    }
    // (As it is spelt: "fuer" is "für" when that is one of the wrong ones.)
    final known = wrong.where((w) => _plain(w) == said).firstOrNull;
    if (kind == TaskKind.word) {
      final why = WhyWrong.word(
        rule: rule,
        answer: answer,
        chosen: known ?? _cased(typed.trim()),
        sentence: shown,
        options: [answer, ...wrong],
        show: show,
      );
      return known != null || why != null
          ? (how: Written.wrong, why: why)
          : (how: Written.unsure, why: null);
    }
    final whole = kind == TaskKind.words && _words(typed) <= _words(answer)
        ? StepsV1.filled(shown, [typed.trim()])
        : typed;
    final why = WhyWrong.sentence(
      rule: rule,
      right: full,
      chosen: known ?? whole,
      show: show,
    );
    List<String> sorted(String s) => _plain(s).split(' ')..sort();
    final certain =
        known != null ||
        // The same words in another order; one word in another form.
        listEquals(sorted(whole), sorted(full)) ||
        why != null && _words(whole) == _words(full);
    return certain
        ? (how: Written.wrong, why: why)
        : (how: Written.unsure, why: null);
  }

  /// The help for a second try at a word: its first letter; null for a
  /// sentence.
  String? get firstLetter =>
      kind == TaskKind.word ? answer.substring(0, 1) : null;

  /// [word] with a capital letter only where the answer has one.
  String _cased(String word) =>
      word.isEmpty || RegExp('^[A-ZÄÖÜ]').hasMatch(answer)
      ? word
      : word.substring(0, 1).toLowerCase() + word.substring(1);

  static int _words(String text) => _plain(text).split(' ').length;

  /// A text by its letters alone: "Für Sie!" and "fuer sie" are the same.
  static String _plain(String text) => [
    for (final word in sentenceWords(text.toLowerCase()))
      if (bareWord(word) case final bare when bare.isNotEmpty)
        bare
            .replaceAll('ä', 'ae')
            .replaceAll('ö', 'oe')
            .replaceAll('ü', 'ue')
            .replaceAll('ß', 'ss')
            .replaceAll('’', "'"),
  ].join(' ');

  /// The words in another order than the right one, the same for a [seed].
  List<String> mixed(int seed) {
    final out = [...words];
    final random = math.Random(seed);
    for (var i = 0; i < 8 && (i == 0 || listEquals(out, words)); i++) {
      out.shuffle(random);
    }
    return out;
  }

  /// The task [step] makes, an exercise of [rule]; null: none (a table to fill,
  /// a question about a word).
  static RuleTask? of(TopicStep? step, {required String rule}) =>
      switch (step) {
        GapStep(:final sentence, :final options, :final en, :final show) =>
          _oneGap(sentence) && !options.first.contains(' ')
              ? RuleTask(
                  kind: TaskKind.word,
                  shown: sentence,
                  answer: options.first,
                  full: StepsV1.filled(sentence, options.take(1)),
                  cue: cueOf(
                    rule: rule,
                    answer: options.first,
                    options: options,
                    reason: show?.de ?? '',
                  ),
                  wrong: options.sublist(1),
                  en: en,
                  show: show,
                )
              : null,
        ArticleStep(:final noun, :final article, :final en) => RuleTask(
          kind: TaskKind.word,
          shown: '___ $noun',
          answer: article,
          full: '$article $noun',
          cue: _articles,
          wrong: [
            for (final a in const ['der', 'die', 'das'])
              if (a != article) a,
          ],
          en: en,
        ),
        BuildStep(:final sentence, :final tiles, :final en, :final show) =>
          switch (_together(sentence)) {
            final shown? => RuleTask(
              kind: TaskKind.words,
              shown: shown,
              answer: tiles.join(' '),
              full: StepsV1.filled(sentence, tiles),
              words: tiles,
              en: en,
              show: show,
            ),
            null => null,
          },
        ChangeStep(:final prompt, :final promptEn, :final from, :final to) =>
          RuleTask(
            kind: TaskKind.change,
            asksDe: _asked(prompt),
            asksEn: _asked(promptEn),
            shown: from.text,
            answer: to.text,
            full: to.text,
            en: to.en,
            show: to.show,
          ),
        ChoiceStep(:final options, :final prompt, :final en, :final show)
            when prompt == 'Was ist richtig?' && _near(options) =>
          RuleTask(
            kind: TaskKind.fix,
            shown: options[1],
            answer: options.first,
            full: options.first,
            wrong: options.sublist(1),
            en: en,
            show: show,
          ),
        _ => null,
      };

  static bool _oneGap(String sentence) =>
      '___'.allMatches(sentence).length == 1;

  /// "Heute ___ ___ ___." with its slots as one; null: something stands between
  /// them.
  static String? _together(String sentence) {
    final one = sentence.replaceAll(RegExp(r'___( ___)+'), '___');
    return _oneGap(one) ? one : null;
  }

  /// "Mach eine Frage: Was kommt zuerst?": what to do, without what to tap.
  static String _asked(String prompt) {
    final at = prompt.indexOf(':');
    return at < 0 ? prompt : '${prompt.substring(0, at)}.';
  }

  /// Whether the first wrong sentence is the right one but for its order or one
  /// word: what is to be mended is then plain.
  static bool _near(List<String> options) {
    List<String> words(String s) => [
      for (final w in sentenceWords(s)) bareWord(w).toLowerCase(),
    ];
    final right = words(options[0]), wrong = words(options[1]);
    if (listEquals([...right]..sort(), [...wrong]..sort())) return true;
    final (longer, shorter) = right.length > wrong.length
        ? (right, wrong)
        : (wrong, right);
    if (longer.length == shorter.length) {
      var other = 0;
      for (var i = 0; i < right.length; i++) {
        if (right[i] != wrong[i]) other++;
      }
      return other == 1;
    }
    return longer.length == shorter.length + 1 &&
        [for (var i = 0; i < longer.length; i++) i]
            .any((i) => listEquals([...longer]..removeAt(i), shorter));
  }

  static const _articles = 'der, die, das';

  /// What stands beside a gap to write: the plain form of the word that is
  /// missing, or the few words it is one of. Null: the sentence and its
  /// English say enough, or no plain form is certain.
  static String? cueOf({
    required String rule,
    required String answer,
    List<String> options = const [],
    String reason = '',
  }) {
    final head = reason.split(':').first;
    final named =
        reason.contains(':') && RegExp(r'^[a-zäöüß]+n$').hasMatch(head);
    switch (rule) {
      case 'gender.noun':
        return _articles;
      case 'negation.nicht_kein':
        return 'nicht, kein';
      case 'conjugation.sein_haben' || 'tense.perfekt_auxiliary':
        return 'sein, haben';
      case 'reflexive.pronoun':
        return 'mich, dich, sich …';
      case 'connector.adverb':
        return 'deshalb, trotzdem';
      case 'phrase.es_gibt':
        return answer.toLowerCase() == 'gibt'
            ? 'geben'
            : Determiner.parse(answer)?.base;
      case 'phrase.polite_request':
        return Verbs.known(answer)?.verb ?? Determiner.parse(answer)?.base;
      case 'time.clock_date':
        // ("am ___ Mai (drei)")
        return RegExp(r'(te|ten)$').hasMatch(answer)
            ? options.where((o) => !RegExp(r'ten?$').hasMatch(o)).firstOrNull
            : null;
      case 'comparison.form':
        if (const {'als', 'wie'}.contains(answer)) return 'als, wie';
        final steps = reason.split(', ');
        return steps.length == 3 ? steps.first : null;
      case 'plural.noun':
        return RegExp(r'^(?:der|die|das) \S+?(?=,)')
            .firstMatch(reason)
            ?.group(0);
      case 'adjective.ending':
        return _stem(options);
      case 'tense.participle' || 'word_order.second_verb_end':
        if (named) return head;
        if (reason.startsWith('Der Infinitiv')) return answer;
        return Verbs.infinitiveOf([
          for (final o in options)
            if (o != answer && !o.startsWith('ge')) o,
        ]);
      case 'conjugation.imperative':
        final verb = named ? head : Verbs.infinitiveOf(options);
        return switch (head) {
          'Sie' => verb,
          'ihr' => '$verb, ihr',
          _ => '$verb, du',
        };
    }
    if (rule.startsWith('conjugation.') || rule.startsWith('tense.')) {
      return named ? head : Verbs.infinitiveOf([answer, ...options]);
    }
    if (rule.startsWith('case.') || rule.startsWith('article.')) {
      if (Prepositions.has(answer)) return null;
      final row = Pronouns.rowOf(answer, options);
      if (row != null && options.any((o) => o == row.first)) return row.first;
      final all = {for (final o in options) Determiner.parse(o)?.base};
      if (all.length == 1 && all.single != null) {
        return all.single == 'der' ? _articles : all.single;
      }
    }
    return null;
  }

  /// "neu-" of neuen, neue, neuer.
  static String? _stem(List<String> options) =>
      switch (AdjectiveEnding.of(options.first, options)) {
        (:final stem, ending: _) => '$stem-',
        null => null,
      };
}
