/// What a rule asks for beyond picking and building (2026-12-21): a word or a
/// sentence the learner writes themselves, or says aloud ([RuleTask]). Made on
/// the phone from the exercises a card holds, so nothing new is written, checked
/// or downloaded: a gap is written instead of picked, a sentence is changed in
/// writing instead of by a tap.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../topics/topic_models.dart';
import 'form_row.dart';
import 'forms.dart';
import 'scene.dart';
import 'why_wrong.dart';

/// How something written was: right; wrong, where that is certain; the same words
/// in another order, which may be right, too; or neither for sure (a slip of the
/// finger, a word that means the same). The last two are worth another try.
enum Written { right, wrong, other, unsure }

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
    this.ofNoun = false,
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

  /// A noun alone, and its der, die or das is what is missing.
  final bool ofNoun;

  /// Too long to write on a phone: a sentence of more than this many letters.
  static const mostLetters = 44;

  /// Whether it can be written; said, it always can.
  bool get writable => answer.length <= mostLetters;

  /// What [typed] is, and why where it is wrong. Capital letters and the marks
  /// around the words don't count, and "ae" stands for "ä". Wrong is only what the
  /// exercise knows to be, or what a reason can be given for that is certain.
  ({Written how, RuleReason? why}) judge(String typed, {required String rule}) {
    final said = _plain(typed);
    if (said == _plain(answer) || said == _plain(full)) {
      return (how: Written.right, why: null);
    }
    final known = _known(typed), chosen = placed(typed);
    if (kind == TaskKind.word) {
      final why = WhyWrong.word(
        rule: rule,
        answer: answer,
        chosen: chosen,
        sentence: shown,
        options: [answer, ...wrong],
        show: show,
        typed: known == null,
      );
      return known != null || why != null
          ? (how: Written.wrong, why: why)
          : (how: Written.unsure, why: null);
    }
    final why = WhyWrong.sentence(
      rule: rule,
      right: full,
      chosen: chosen,
      show: show,
      typed: known == null,
    );
    if (known != null || why != null) return (how: Written.wrong, why: why);
    return (
      how: _sameWords(chosen) ? Written.other : Written.unsure,
      why: null,
    );
  }

  /// The one of the wrong answers that [typed] is: "fuer" is "für".
  String? _known(String typed) {
    final said = _plain(typed);
    return wrong.where((w) => _plain(w) == said).firstOrNull;
  }

  /// [typed] as it stands on the paper: a word in the sentence, spelt as the
  /// exercise spells it where it knows it; or the whole sentence.
  String placed(String typed) =>
      _known(typed) ??
      (kind == TaskKind.word ? _cased(typed.trim()) : _whole(typed));

  /// The forms of the missing word to show where [word] was [placed] (null:
  /// "Weiß nicht"); null: none.
  FormRow? formsOf(String? word, {required String rule}) => switch (kind) {
    TaskKind.word when ofNoun => FormRow.articles(
      answer: answer,
      chosen: word?.toLowerCase(),
    ),
    TaskKind.word => FormRow.of(
      rule: rule,
      answer: answer,
      chosen: word,
      sentence: shown,
      options: wrong,
      show: show,
    ),
    _ => null,
  };

  /// Whether [word] is another form of the missing one.
  bool turns(String word, {required String rule}) =>
      kind == TaskKind.word &&
      (ofNoun
          ? wrong.contains(word.toLowerCase())
          : FormRow.sameWord(
              rule: rule,
              answer: answer,
              chosen: word,
              sentence: shown,
              options: wrong,
              show: show,
            ));

  /// What helps with a second try at [typed]: how the word begins (one letter more
  /// than is right already, but never all of them), how the sentence begins, or only
  /// to look again. It doesn't say that it was wrong: that isn't known.
  RuleReason look(String typed) {
    if (kind == TaskKind.word) {
      final mine = _plain(typed), most = math.max(1, answer.length - 1);
      var shows = 1;
      while (shows < most &&
          mine.startsWith(_plain(answer.substring(0, shows)))) {
        shows++;
      }
      final begins = answer.substring(0, shows);
      return (
        de: 'Das Wort beginnt mit „$begins…“.',
        en: 'The word begins with “$begins…”.',
      );
    }
    final whole = _whole(typed);
    if (!_sameWords(whole)) {
      return (de: 'Schau noch einmal hin.', en: 'Have another look.');
    }
    // (As far as the first word that is another.)
    final mine = _plain(whole).split(' '), words = sentenceWords(full);
    var at = 0;
    while (at < words.length - 1 && _plain(words[at]) == mine[at]) {
      at++;
    }
    final begins = [...words.take(at), bareWord(words[at])].join(' ');
    return (
      de: 'Hier beginnt der Satz so: „$begins …“',
      en: 'Here the sentence begins like this: “$begins …”',
    );
  }

  /// That, as long as it mostly is: for the room it takes under what is written.
  RuleReason get looks {
    final words = sentenceWords(full);
    return look(
      kind == TaskKind.word
          ? answer
          : [words.first, ...words.skip(1).toList().reversed].join(' '),
    );
  }

  /// [typed] as a whole sentence: of one to finish it may be the end alone.
  String _whole(String typed) =>
      kind == TaskKind.words && _words(typed) <= _words(answer)
      ? StepsV1.filled(shown, [typed.trim()])
      : typed;

  /// Whether [sentence] is [full] in another order.
  bool _sameWords(String sentence) {
    List<String> sorted(String s) => _plain(s).split(' ')..sort();
    return listEquals(sorted(sentence), sorted(full));
  }

  /// [word] with a capital letter only where the answer has one.
  String _cased(String word) =>
      word.isEmpty || RegExp('^[A-ZÄÖÜ]').hasMatch(answer)
      ? word
      : word.substring(0, 1).toLowerCase() + word.substring(1);

  static int _words(String text) => _plain(text).split(' ').length;

  /// A text by its letters alone: "Für Sie!" and "fuer sie" are the same. (A
  /// comma without a space after it parts two words, too.)
  static String _plain(String text) => [
    for (final word in sentenceWords(
      text.toLowerCase().replaceAll(
        RegExp(r'(?<=[a-zäöüß])[,;.!?](?=\S)'),
        ' ',
      ),
    ))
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
                  show: show?.under(rule),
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
          ofNoun: true,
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
              show: show?.under(rule),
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
            show: to.show?.under(rule),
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
            show: show?.under(rule),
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
        // ("Das ist eine Tisch.": of one's own sentences, "ein" is asked for.)
        final base = Determiner.parse(answer)?.base;
        return base == null || base == 'der' ? _articles : base;
      case 'negation.nicht_kein':
        return 'nicht, kein';
      case 'conjugation.sein_haben' || 'tense.perfekt_auxiliary':
        return 'sein, haben';
      case 'reflexive.pronoun':
        return 'mich, dich, sich …';
      case 'connector.adverb':
        return 'deshalb, trotzdem';
      case 'relative.pronoun':
        return '$_articles …';
      case 'case.genitive_preposition':
        // ("der Unfall: wegen des Unfalls")
        return const {'wegen', 'trotz'}.contains(answer.toLowerCase())
            ? 'wegen, trotz'
            : RegExp(r'^(?:der|die|das|(?:[mds]?ein|ihr|unser)e?) \S+(?=:)')
                  .firstMatch(reason)
                  ?.group(0);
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
      return named ? head : Verbs.infinitiveOf(options, of: answer);
    }
    // ("… muss abgeholt ___.": that it is "werden" is what is asked.)
    // ("Die Bücher ___ …", müssen: that would be the answer itself.)
    if (rule.startsWith('passive.')) {
      return named && head != answer.toLowerCase() ? head : null;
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
