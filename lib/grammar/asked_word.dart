/// A word that is asked for in a sentence, and all that says where it stands:
/// the noun after it, that noun's gender, the case its rule wants, the verb it
/// is a form of. Read from the exercise and the plain tables (`forms.dart`);
/// what they don't say is null here, never guessed. Why a wrong word is wrong
/// (`why_wrong.dart`) and which forms are shown beside it (`form_row.dart`)
/// come from the same reading.
library;

import 'forms.dart';
import 'scene.dart';

/// A wrong word and all that says where it stood.
class AskedWord {
  AskedWord({
    required this.rule,
    required this.sentence,
    required this.answer,
    required this.chosen,
    required this.options,
    required this.show,
    this.typed = false,
  });

  final String rule, sentence, answer, chosen;

  /// Whether the learner wrote [chosen]: it is none of [options] then.
  final bool typed;

  /// Every word there was to choose from, the right one among them.
  final List<String> options;

  /// The rule's own reason ("Akkusativ: der Hund, den Hund").
  final String show;

  /// The noun the gap stands before ("Ich habe ___ Hund."); null: another word
  /// comes first, so it isn't sure.
  late final String? noun = () {
    final at = sentence.indexOf('___');
    if (at < 0) return null;
    final next = sentenceWords(sentence.substring(at + 3)).firstOrNull;
    if (next == null) return null;
    final bare = bareWord(next);
    return bare.isNotEmpty && RegExp(r'^[A-ZÄÖÜ]').hasMatch(bare) ? bare : null;
  }();

  /// The article the reason names the noun with first ("die Arbeit, der
  /// Arbeit": "die"); null: it doesn't.
  late final String? _article = noun == null
      ? null
      : RegExp(
          '(?:^|[ :,])(der|die|das|den|dem) ${RegExp.escape(noun!)}'
          r'(?![\wäöüß])',
        ).firstMatch(show)?.group(1);

  /// Whether the reason names the noun as it stands here ("Wo? Dativ: der
  /// Wäsche", "den Abend: jeden Abend"), not in its plain form ("der Tag, im
  /// Akkusativ: jeden").
  bool get _namedInPlace =>
      rule == 'case.two_way_preposition' ||
      rule == 'article.dieser' &&
          !show.contains('Akkusativ') &&
          !show.contains('Dativ');

  /// The noun's gender: as its plain form in the reason says it, else as it is
  /// known; null: neither.
  late final Gender? gender = show.startsWith('Plural')
      ? Gender.plural
      : switch (_namedInPlace ? null : _article) {
          'der' => Gender.der,
          'das' => Gender.das,
          'die' => Gender.die,
          _ => noun == null ? null : Nouns.genderOf(noun!),
        };

  /// Whether a preposition stands right before the gap.
  late final bool _afterPreposition = switch (sentenceWords(
    sentence.split('___').first,
  ).lastOrNull) {
    final before? => Prepositions.has(before),
    null => false,
  };

  /// Whether the noun can stand at [place], as far as the rule and its reason
  /// say.
  bool allows(Place place) {
    if (kase != null && place.kase != kase) return false;
    if (gender != null && place.gender != gender) return false;
    if (place.kase == Case.nominative && _afterPreposition) return false;
    final article = _namedInPlace ? _article : null;
    return article == null || Determiner.parse(article)!.places.contains(place);
  }

  /// The case that is asked for, as the rule or its reason says; null: not
  /// said.
  late final Case? kase = switch (rule) {
    'case.accusative' ||
    'case.accusative_preposition' ||
    'phrase.es_gibt' => Case.accusative,
    'case.dative_preposition' || 'case.dative_verb' => Case.dative,
    'gender.noun' => Case.nominative,
    _ when show.contains('Akkusativ') => Case.accusative,
    _ when show.contains('Dativ') => Case.dative,
    _ => null,
  };

  /// The case, where neither says it but the sentence does: a noun at the end
  /// of a plain sentence with "sein" ("Das ist ___ Haus.") is nominative; and
  /// beside a subject that can be nothing else ("Kennst du ___ Frau?") it is not.
  /// Of a form that is both, "das" or "meine", that leaves one; null: it doesn't
  /// say it either.
  late final Case? kaseInSentence = () {
    if (kase != null) return kase;
    final own = sentence
        .split(RegExp(r'(?<=[.!?:])\s+'))
        .where((s) => s.contains('___'))
        .firstOrNull;
    if (own == null || _twoClauses.hasMatch(own)) return null;
    final words = [
      for (final w in sentenceWords(own)) bareWord(w).toLowerCase(),
    ];
    if (words.any((w) => Verbs.known(w)?.verb == 'sein')) {
      return _nounAtEnd.hasMatch(own) ? Case.nominative : null;
    }
    // (These have a nominative beside their subject.)
    if (words.any((w) => Verbs.known(w)?.verb == 'werden') ||
        words.any(_named.hasMatch)) {
      return null;
    }
    return words.any(_subjects.contains) ? Case.accusative : null;
  }();

  static final _twoClauses = RegExp(
    r'[,;]| (und|oder|aber|denn|sondern|dass|weil|wenn|ob|als|wie) ',
  );
  static final _nounAtEnd = RegExp(r'___ [A-ZÄÖÜ][a-zäöüß]+[.!?]?$');
  static final _named = RegExp(r'^(heiß|bleib|blieb|hieß)');
  static const _subjects = {'ich', 'du', 'er', 'wir', 'man'};

  static final _verb = RegExp(r'^[a-zäöüß]+n$');

  /// The verb all of it is about, where it can be told: named by the reason
  /// ("lesen: du liest"), else from the forms.
  late final String? infinitive = () {
    final head = show.split(':').first;
    if (show.contains(':') && _verb.hasMatch(head)) return head;
    if (show.startsWith('Der Infinitiv')) return answer;
    if (rule != 'tense.participle' &&
        !rule.startsWith('passive.') &&
        !show.startsWith('Das Partizip')) {
      final present =
          rule != 'conjugation.imperative' &&
          (rule.startsWith('conjugation.') || rule.startsWith('tense.'));
      return Verbs.infinitiveOf(options, of: present ? answer : null);
    }
    // (The participle isn't one, nor is a made-up "gemachen".)
    return Verbs.infinitiveOf([
      for (final o in options)
        if (o != answer && !o.startsWith('ge')) o,
    ]);
  }();
}
