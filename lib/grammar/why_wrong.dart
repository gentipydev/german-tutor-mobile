/// Why a wrong answer is wrong (2026-12-21): the case, the gender, the person,
/// the tense or the place of a word, in a few plain words. What the rule asks
/// for stands under it already (`RuleShow.de`); this says what was picked
/// instead: "„der Hund“ ist Nominativ."
///
/// Worked out from tables on the phone (`forms.dart`), and only said where it
/// is certain: null is the answer to everything else. What a learner wrote
/// themselves (`typed`) isn't one of the answers that are known to be wrong: a
/// reason for it also says that it is.
library;

import '../topics/topic_models.dart' show RuleReason;
import 'asked_word.dart';
import 'forms.dart';
import 'scene.dart';

abstract final class WhyWrong {
  /// Why [chosen] can't stand where [answer] does, in an exercise of [rule]:
  /// in the gap (`___`) of [sentence], beside the other [options].
  static RuleReason? word({
    required String rule,
    required String answer,
    required String chosen,
    String sentence = '',
    Iterable<String> options = const [],
    RuleShow? show,
    bool typed = false,
  }) {
    if (_same(answer, chosen)) return null;
    final asked = AskedWord(
      rule: rule,
      sentence: sentence,
      answer: answer,
      chosen: chosen,
      // (Something written needn't be a word: only what there was to pick from
      // tells the verb, or the row of a pronoun.)
      options: {answer, if (options.isEmpty) chosen, ...options}.toList(),
      show: show?.de ?? '',
      typed: typed,
    );
    return switch (rule) {
      'negation.nicht_kein' => _negation(asked) ?? _determiner(asked),
      'adjective.ending' => _adjective(asked),
      'comparison.form' => _comparison(asked),
      'plural.noun' => _plural(asked),
      'question.word' => _question(asked),
      'preposition.choice' => _place(asked),
      'preposition.verb' => _withVerb(asked),
      'connector.main' ||
      'word_order.verb_final' ||
      'connector.adverb' => _connector(asked),
      'reflexive.pronoun' => _reflexive(asked),
      'conjugation.imperative' => _imperative(asked),
      'tense.participle' => _participle(asked),
      'word_order.second_verb_end' => _secondVerb(asked),
      // (Of one's own sentences: "Das ist eine Tisch.")
      'gender.noun' => _gender(asked) ?? _determiner(asked),
      'pronoun.subject' => _subject(asked),
      'phrase.polite_request' => _polite(asked),
      'phrase.es_gibt' => _thereIs(asked),
      'time.clock_date' => _clock(asked) ?? _place(asked),
      'relative.pronoun' => _relative(asked),
      'case.genitive_preposition' => _genitive(asked),
      _ when rule.startsWith('passive.') => _passive(asked, show),
      _ when rule.startsWith('conjugation.') || rule.startsWith('tense.') =>
        _verb(asked),
      _ => _preposition(asked) ?? _determiner(asked) ?? _pronoun(asked),
    };
  }

  /// Why [chosen] is wrong as a whole sentence where [right] is meant: a word
  /// in the wrong place ([show] names the ones that count), one too many or
  /// missing, or another form.
  static RuleReason? sentence({
    required String rule,
    required String right,
    required String chosen,
    RuleShow? show,
    bool typed = false,
  }) {
    final a = _bare(right), b = _bare(chosen);
    if (_sameWords(a, b)) return null;
    List<String> any(List<String> words) =>
        [for (final w in words) w.toLowerCase()]..sort();
    if (_sameWords(any(a), any(b))) {
      return _order(b, show, right: a, rule: rule, typed: typed);
    }
    if (_joined(b, show) case final joined?) return joined;
    if (rule == 'case.genitive_preposition') {
      if (_noClause(b) case final reason?) return reason;
    }
    // (Another sentence altogether, one with a word more or less: "Ich mag
    // Musik" is as right as "Ich mag die Musik".)
    if (typed && a.length != b.length) return null;
    if (rule == 'tense.choice') return typed ? null : _otherTense(b);
    if (rule == 'question.word' && a.length > 1 && b.length > 1) {
      // ("Wie oft lernst du …?": its own question word says what it asks.)
      String asks(List<String> s) =>
          _asksFor.containsKey('${s[0]} ${s[1]}'.toLowerCase())
          ? '${s[0]} ${s[1]}'
          : s[0];
      if (!_same(asks(a), asks(b))) return _asks(asks(b));
    }
    if (rule == 'phrase.polite_request' && a.length != b.length) {
      return _rude(b);
    }
    if (a.length == b.length) {
      final other = [
        for (var i = 0; i < a.length; i++)
          if (!_same(a[i], b[i])) i,
      ];
      if (rule == 'case.genitive_preposition') {
        if (_phrase(a, b, other, show) case final reason?) return reason;
      }
      if (other case [final at]) {
        // (A relative clause begins after its comma.)
        final written = sentenceWords(right);
        final words = rule == 'relative.pronoun' && written.length == a.length
            ? written
            : a;
        return word(
          rule: rule,
          answer: a[at],
          chosen: b[at],
          sentence: [for (final (i, w) in words.indexed) i == at ? '___' : w]
              .join(' '),
          show: show,
          typed: typed,
        );
      }
      return null;
    }
    if (rule == 'passive.modal') {
      if (_active(a, b) case final reason?) return reason;
    }
    final (longer, shorter) = a.length > b.length ? (a, b) : (b, a);
    if (longer.length != shorter.length + 1) return null;
    for (var i = 0; i < longer.length; i++) {
      if (!_sameWords([...longer]..removeAt(i), shorter)) continue;
      final word = longer[i];
      // ("…, den ich suche": it stands for a noun there.)
      final article =
          rule != 'relative.pronoun' && Determiner.parse(word) != null;
      return identical(longer, a)
          ? (
              de: article
                  ? 'Bei dir fehlt der Artikel „$word“.'
                  : 'Bei dir fehlt „$word“.',
              en: article
                  ? 'You left out the article “$word”.'
                  : 'You left out “$word”.',
            )
          : (
              de: article
                  ? 'Der Artikel „$word“ ist hier zu viel.'
                  : '„$word“ ist hier zu viel.',
              en: article
                  ? 'The article “$word” shouldn’t be here.'
                  : '“$word” shouldn’t be here.',
            );
    }
    return null;
  }

  // ---- Articles, adjectives, pronouns -----------------------------------------

  /// der, die or das: always the noun's own ("der Schule" may be a dative, but
  /// nobody learning the articles asks for one).
  static RuleReason? _gender(AskedWord a) {
    final noun = a.noun;
    final gender = switch (a.answer.toLowerCase()) {
      'der' => Gender.der,
      'das' => Gender.das,
      'die' => Gender.die,
      _ => null,
    };
    // ("dsa" is a slip.)
    if (a.typed && Determiner.parse(a.chosen) == null) return null;
    return noun == null || gender == null ? null : _isWord(noun, gender);
  }

  /// "„Glas“ ist ein das-Wort."
  static RuleReason _isWord(String noun, Gender gender) => (
    de: '„$noun“ ist ein ${gender.article}-Wort.',
    en: '“$noun” is a ${gender.article} word.',
  );

  static RuleReason? _determiner(AskedWord a) {
    final answer = Determiner.parse(a.answer);
    final chosen = Determiner.parse(a.chosen);
    if (answer == null || chosen == null) return null;
    if (answer.base != chosen.base) return _owner(a, answer, chosen);
    final noun = a.noun;
    final targets = answer.places.where(a.allows).toSet();
    if (targets.isEmpty) return null;
    final phrase = noun == null
        ? a.chosen.toLowerCase()
        : '${a.chosen.toLowerCase()} $noun';
    // (A form of one case alone says so whatever the noun is: "einem".)
    final only = {for (final p in chosen.places) p.kase};
    if (only.length == 1 &&
        !targets.any((t) => only.contains(t.kase)) &&
        (a.gender == null || chosen.places.any((p) => p.gender == a.gender))) {
      return _isCase(a.gender == null ? a.chosen.toLowerCase() : phrase, [
        only.single,
      ]);
    }
    RuleReason? reason;
    for (final target in targets) {
      final here = [
        for (final p in chosen.places)
          if (p.gender == target.gender) p.kase,
      ]..sort((x, y) => x.index.compareTo(y.index));
      final why = here.isEmpty
          ? _isGender(noun, target.gender, a.chosen, chosen)
          : _isCase(phrase, here);
      if (reason != null && reason != why) return null;
      reason = why;
    }
    return reason;
  }

  static RuleReason _isCase(String phrase, List<Case> cases) => (
    de: '„$phrase“ ist ${cases.map((c) => c.de).join(' und ')}.',
    en: '“$phrase” is ${cases.map((c) => c.en).join(' and ')}.',
  );

  /// "„Glas“ ist ein das-Wort. „eine“ gehört zu die-Wörtern."
  static RuleReason? _isGender(
    String? noun,
    Gender gender,
    String form,
    Determiner chosen,
  ) {
    if (gender == Gender.plural) return null;
    final definite = chosen.base == 'der';
    if (noun == null && definite) return null;
    final own = [
      for (final g in const [Gender.der, Gender.die, Gender.das])
        if (chosen.places.any((p) => p.gender == g)) g.article,
    ];
    final (de, en) = (
      '„${form.toLowerCase()}“ gehört zu ${own.map((a) => '$a-').join(' und ')}'
          'Wörtern.',
      '“${form.toLowerCase()}” goes with ${own.join(' and ')} words.',
    );
    if (noun == null) return (de: de, en: en);
    final word = _isWord(noun, gender);
    return definite ? word : (de: '${word.de} $de', en: '${word.en} $en');
  }

  /// "„eure“ gehört zu „ihr“, nicht zu „wir“."
  static RuleReason? _owner(AskedWord a, Determiner answer, Determiner chosen) {
    final own = Determiner.owners[chosen.base];
    final whose =
        RegExp(r'\((\w+)\)').firstMatch(a.sentence)?.group(1) ??
        Determiner.owners[answer.base];
    if (own == null || whose == null || own == whose) return null;
    return (
      de: '„${a.chosen.toLowerCase()}“ gehört zu „$own“, nicht zu „$whose“.',
      en: '“${a.chosen.toLowerCase()}” belongs to $own, not to $whose.',
    );
  }

  static RuleReason? _adjective(AskedWord a) {
    final all = [a.answer, a.chosen];
    final form = AdjectiveEnding.of(a.chosen, all);
    final gender = a.gender, noun = a.noun;
    if (form == null || gender == null || noun == null) return null;
    final ending = form.ending;
    if (gender == Gender.plural) {
      return ending != 'e'
          ? null
          : (
              de: '„${a.chosen}“ steht ohne Artikel: ${a.chosen} $noun.',
              en: '“${a.chosen}” stands without an article: ${a.chosen} $noun.',
            );
    }
    if (AdjectiveEnding.whereEnds(ending, gender) case final there?) {
      final (:article, :kase) = there;
      final example = [
        if (kase == Case.dative) 'mit',
        article,
        a.chosen,
        noun,
      ].join(' ');
      return kase == Case.nominative
          ? (
              de: '„${a.chosen}“ steht nach „$article“: $example.',
              en: '“${a.chosen}” comes after $article: $example.',
            )
          : (
              de: '„${a.chosen}“ steht im ${kase.de}: $example.',
              en: '“${a.chosen}” is for the ${kase.en}: $example.',
            );
    }
    final other = switch (ending) {
      'er' => ('der', 'ein neuer Plan'),
      'es' => ('das', 'ein neues Haus'),
      _ => null,
    };
    if (other == null) return null;
    final (article, example) = other;
    return (
      de:
          '„$noun“ ist ein ${gender.article}-Wort. -$ending gehört zu '
          '$article-Wörtern: $example.',
      en:
          '“$noun” is a ${gender.article} word. -$ending goes with $article '
          'words: $example.',
    );
  }

  static RuleReason? _pronoun(AskedWord a) {
    final row = Pronouns.rowOf(a.answer, a.options);
    if (row == null) return null;
    final cases = Pronouns.casesOf(a.chosen, row);
    if (cases.isNotEmpty) {
      return cases.any(Pronouns.casesOf(a.answer, row).contains)
          ? null
          : _isCase(a.chosen, cases);
    }
    if (_beforeNoun(a.chosen) case final reason?) return reason;
    // (Both datives of "sie": hers, and theirs.)
    switch ((a.answer, a.chosen)) {
      case ('sie', 'ihr' || 'ihnen'):
        return _isCase(a.chosen, const [Case.dative]);
      case ('ihr', 'ihnen'):
        return (
          de: '„ihnen“ steht für mehrere.',
          en: '“ihnen” is for several people.',
        );
      case ('ihnen', 'ihr'):
        return (
          de: '„ihr“ steht für eine Frau.',
          en: '“ihr” is for one woman.',
        );
    }
    // Somebody else ("ihn" where "ihr" is meant).
    final whose = Pronouns.ownerOf(a.chosen);
    return whose == null || whose == row.first
        ? null
        : (
            de: '„${a.chosen}“ gehört zu „$whose“, nicht zu „${row.first}“.',
            en: '“${a.chosen}” belongs to $whose, not to ${row.first}.',
          );
  }

  static const _stands = {
    'ich': ('sagt man von sich selbst', 'is for yourself'),
    'du': ('sagt man zu einem Freund', 'is for one friend'),
    'er': ('steht für der-Wörter und Männer', 'stands for der words and men'),
    'es': ('steht für das-Wörter', 'stands for das words'),
    'wir': ('heißt: ich und andere', 'means: others and I'),
    'ihr': ('sagt man zu mehreren Freunden', 'is for several friends'),
  };

  /// ich, du, er …: the verb's own person where that decides, else whom the
  /// picked one stands for.
  static RuleReason? _subject(AskedWord a) {
    final chosen = a.chosen;
    // ("sie" is she, they and, with a capital in mid-sentence, polite.)
    final (de, en) = switch (chosen.toLowerCase()) {
      'sie' when a.answer.toLowerCase() == 'du' => (
        'sagt man nicht zu Freunden',
        'isn’t for friends',
      ),
      'sie' => (
        'steht für die-Wörter, Frauen und mehrere',
        'stands for die words, women and several people',
      ),
      final word => _stands[word] ?? ('', ''),
    };
    return de.isEmpty ? null : (de: '„$chosen“ $de.', en: '“$chosen” $en.');
  }

  /// "ich hätte gern": a form that asks for nothing, or another case.
  static RuleReason? _polite(AskedWord a) {
    final answer = Verbs.known(a.answer), chosen = Verbs.known(a.chosen);
    if (answer == null || chosen == null) return _determiner(a);
    final form = a.chosen.toLowerCase();
    if (answer.verb == 'möchten' && chosen.tense == Tense.wish) {
      return (
        de: 'Nach „$form gern“ steht ein Nomen, kein Verb.',
        en: 'After “$form gern” comes a noun, not a verb.',
      );
    }
    return _verb(a);
  }

  /// "Ich habe gern …" where "ich hätte gern" is meant: whose form it is, else
  /// that it asks for nothing. ("Kann ich bitte …?" does.)
  static RuleReason? _noWish(AskedWord a, VerbForm chosen, VerbForm answer) {
    final form = a.chosen.toLowerCase();
    // ("hätte" is hers as well: the sentence says who it is.)
    final ich = RegExp(r'\bich\b', caseSensitive: false).hasMatch(a.sentence);
    final who = ich ? const {Person.ich} : answer.persons;
    if (_isPerson(form, chosen.persons, not: who) case final reason?) {
      return reason;
    }
    if (chosen.tense == Tense.past) return _isPast(form);
    return chosen.verb == 'haben'
        ? (
            de: '„$form“ ist keine Bitte: So sagt man, was ist.',
            en: '“$form” asks for nothing: it says how things are.',
          )
        : null;
  }

  static RuleReason _isPast(String form) => (
    de: '„$form“ ist Vergangenheit: früher, gestern.',
    en: '“$form” is the past: earlier, yesterday.',
  );

  /// A request without a polite word in it.
  static RuleReason? _rude(List<String> sentence) {
    bool has(String word) => sentence.any((w) => _same(w, word));
    if (has('will')) {
      return (
        de: '„ich will“ klingt nicht höflich.',
        en: '“ich will” doesn’t sound polite.',
      );
    }
    return const ['bitte', 'hätte', 'möchte', 'könnte', 'könnten'].any(has)
        ? null
        : (de: 'Das klingt wie ein Befehl.', en: 'That sounds like an order.');
  }

  /// "es gibt": one form for one thing and for many, then the accusative.
  static RuleReason? _thereIs(AskedWord a) {
    if (Verbs.formOf(a.chosen, 'geben') != null &&
        a.answer.toLowerCase() == 'gibt') {
      return (
        de: '„Es gibt“ hat nur diese eine Form: gibt.',
        en: '“Es gibt” only has this one form: gibt.',
      );
    }
    return _negation(a) ?? _determiner(a);
  }

  static const _hours = [
    'eins', 'zwei', 'drei', 'vier', 'fünf', 'sechs', 'sieben', 'acht', //
    'neun', 'zehn', 'elf', 'zwölf',
  ];

  /// "halb sieben" is 6:30, "Viertel vor acht" is 7:45; "am dritten Mai".
  static RuleReason? _clock(AskedWord a) {
    final before = sentenceWords(a.sentence.split('___').first);
    final after = sentenceWords(a.sentence.split('___').last);
    final last = before.isEmpty ? '' : bareWord(before.last);
    int? hour(String word) => switch (_hours.indexOf(bareWord(word))) {
      -1 => null,
      final at => at + 1,
    };
    RuleReason time(String said, int hour, int minutes) {
      final h = minutes < 0 ? (hour == 1 ? 12 : hour - 1) : hour;
      final m = '${minutes < 0 ? 60 + minutes : minutes}'.padLeft(2, '0');
      return (de: '„$said“ ist $h:$m Uhr.', en: '“$said” is $h:$m.');
    }

    if (last == 'halb') {
      final h = hour(a.chosen);
      return h == null ? null : time('halb ${a.chosen}', h, -30);
    }
    final minutes = switch (last) {
      'Viertel' => 15,
      'fünf' => 5,
      'zehn' => 10,
      'zwanzig' => 20,
      _ => null,
    };
    if (minutes != null && after.isNotEmpty) {
      final h = hour(after.first), way = a.chosen;
      if (h != null && way == 'um') {
        return (
          de: '„um“ antwortet auf „Um wie viel Uhr?“.',
          en: '“um” answers “at what time?”.',
        );
      }
      if (h != null && (way == 'vor' || way == 'nach')) {
        return time(
          '$last $way ${bareWord(after.first)}',
          h,
          way == 'vor' ? -minutes : minutes,
        );
      }
    }
    // The date: "der dritte", "am dritten", never "drei".
    if (!RegExp(r'(te|ten)$').hasMatch(a.answer)) return null;
    if (!RegExp(r'te[n]?$').hasMatch(a.chosen)) {
      return (
        de: 'Ein Datum ist keine Zahl wie „${a.chosen}“: Es endet auf -te oder -ten.',
        en: 'A date isn’t a number like “${a.chosen}”: it ends in -te or -ten.',
      );
    }
    if (a.answer.replaceFirst(RegExp(r'n$'), '') !=
        a.chosen.replaceFirst(RegExp(r'n$'), '')) {
      return RegExp(r'(z|ß)igste').hasMatch(a.answer)
          ? (
              de: 'Ab 20 hat das Datum -ste oder -sten.',
              en: 'From 20 on a date has -ste or -sten.',
            )
          : null;
    }
    return a.chosen.endsWith('n')
        ? (
            de: '„${a.chosen}“ steht nach „am“: am ${a.chosen} Mai.',
            en: '“${a.chosen}” comes after am: am ${a.chosen} Mai.',
          )
        : (
            de: '„${a.chosen}“ steht nach „der“: der ${a.chosen} Mai.',
            en: '“${a.chosen}” comes after der: der ${a.chosen} Mai.',
          );
  }

  /// "Ihr", "unser", "euer": not a pronoun, but before a noun.
  static RuleReason? _beforeNoun(String chosen) =>
      const {'Ihr', 'unser', 'euer'}.contains(chosen)
      ? (
          de: '„$chosen“ steht vor einem Nomen: $chosen Haus.',
          en: '“$chosen” stands before a noun: $chosen Haus.',
        )
      : null;

  static RuleReason? _reflexive(AskedWord a) {
    if (a.chosen == 'sich') {
      return (
        de: '„sich“ gehört zu er, sie, es und Sie.',
        en: '“sich” goes with er, sie, es and Sie.',
      );
    }
    if (a.answer == 'sich') {
      return const {'ihn', 'ihm', 'ihr', 'sie', 'es'}.contains(a.chosen)
          ? (
              de: '„${a.chosen}“ ist eine andere Person.',
              en: '“${a.chosen}” is somebody else.',
            )
          : null;
    }
    return _pronoun(a);
  }

  // ---- Verbs --------------------------------------------------------------------

  static RuleReason? _verb(AskedWord a) {
    final verb = a.infinitive;
    final answer = Verbs.formOf(a.answer, verb);
    final chosen = Verbs.formOf(a.chosen, verb);
    if (answer == null || chosen == null) return null;
    final form = a.chosen.toLowerCase();
    if (chosen.tense != answer.tense || chosen.verb != answer.verb) {
      if (chosen.tense == Tense.wish) {
        return (
          de: '„$form“ ist ein Wunsch: Ich hätte gern einen Kaffee.',
          en: '“$form” is for wishes: Ich hätte gern einen Kaffee.',
        );
      }
      if (answer.tense == Tense.wish) return _noWish(a, chosen, answer);
      if (answer.tense == Tense.past && chosen.verb == 'werden') {
        return (
          de: '„$form“ zeigt die Zukunft.',
          en: '“$form” is about the future.',
        );
      }
      if (chosen.tense == answer.tense) {
        return form == chosen.verb
            ? (
                de: 'Hier passt „${answer.verb}“, nicht „$form“.',
                en: 'Here it is ${answer.verb}, not $form.',
              )
            : (
                de:
                    '„$form“ kommt von „${chosen.verb}“. '
                    'Hier passt „${answer.verb}“.',
                en:
                    '“$form” comes from ${chosen.verb}. '
                    'Here it is ${answer.verb}.',
              );
      }
      return chosen.tense == Tense.present
          ? (
              de: '„$form“ ist Präsens: jetzt, heute.',
              en: '“$form” is the present: now, today.',
            )
          : _isPast(form);
    }
    return _isPerson(form, chosen.persons, not: answer.persons);
  }

  /// "„kommt“ gehört zu er, sie, es und ihr."
  static RuleReason? _isPerson(
    String form,
    Set<Person> persons, {
    Set<Person> not = const {},
  }) {
    if (persons.isEmpty || persons.any(not.contains)) return null;
    final words = [
      for (final p in Person.values)
        if (persons.contains(p))
          ...switch (p) {
            Person.er => const ['er', 'sie', 'es'],
            Person.sie => const ['sie', 'Sie'],
            _ => [p.words],
          },
    ];
    String list(String and) => words.length == 1
        ? words.single
        : '${words.sublist(0, words.length - 1).join(', ')} $and ${words.last}';
    return (
      de: '„$form“ gehört zu ${list('und')}.',
      en: '“$form” goes with ${list('and')}.',
    );
  }

  static RuleReason? _imperative(AskedWord a) {
    final verb = a.infinitive;
    if (verb == null) return null;
    final to = a.show.split(':').first;
    final form = a.chosen;
    if (form.toLowerCase() == verb) {
      return to == 'Sie'
          ? null
          : (
              de: '„$form“ sagt man mit „Sie“: $form Sie …!',
              en: '“$form” is said with Sie: $form Sie …!',
            );
    }
    final persons = Verbs.formOf(form, verb)?.persons;
    if (persons == null) {
      return Verbs.changes(verb)
          ? (
              de: 'Der Vokal ändert sich hier: aus e wird i oder ie.',
              en: 'The vowel changes here: e becomes i or ie.',
            )
          : null;
    }
    if (persons.contains(Person.du) && form.endsWith('st')) {
      return to == 'ihr' || to == 'Sie'
          ? _isPerson(form.toLowerCase(), const {Person.du})
          : (
              de: 'In einer Bitte fällt -st weg.',
              en: 'In a request -st is dropped.',
            );
    }
    return persons.contains(Person.ihr) && to != 'ihr'
        ? (
            de: '„$form“ sagt man zu „ihr“.',
            en: '“$form” is said to several friends (ihr).',
          )
        : null;
  }

  static final _withGe = RegExp(
    r'^(ab|an|auf|aus|ein|fern|her|hin|los|mit|nach|vor|weg|weh|zu|zurück)?ge',
  );

  static RuleReason? _participle(AskedWord a) {
    final chosen = a.chosen, answer = a.answer;
    if (chosen == a.infinitive) return _isInfinitive(chosen);
    final ge = RegExp('^ge').hasMatch(chosen);
    if (ge && a.show.contains('kein ge-')) {
      return (
        de: 'Das ge- ist hier zu viel.',
        en: 'There is a ge- too many here.',
      );
    }
    if (ge && a.show.contains('in der Mitte')) {
      return (
        de: 'Das ge- steht hier nicht am Anfang.',
        en: 'The ge- isn’t at the beginning here.',
      );
    }
    // ("ver-gessen" has none, whatever its letters say.)
    if (_withGe.hasMatch(answer) && !chosen.contains('ge')) {
      return (de: 'Bei dir fehlt das ge-.', en: 'You left out the ge-.');
    }
    final ending = answer.endsWith('en') ? 'en' : 't';
    return chosen.endsWith(ending)
        ? null
        : (
            de: 'Das Partizip endet hier auf -$ending.',
            en: 'The participle ends in -$ending here.',
          );
  }

  static RuleReason _isInfinitive(String verb) =>
      (de: '„$verb“ ist der Infinitiv.', en: '“$verb” is the infinitive.');

  static RuleReason? _secondVerb(AskedWord a) {
    final verb = a.infinitive;
    if (verb == null) return null;
    if (a.chosen == verb) return _isInfinitive(verb);
    if (a.answer == verb && a.chosen.startsWith('ge')) {
      return (
        de: '„${a.chosen}“ ist das Partizip: Ich habe ${a.chosen}.',
        en: '“${a.chosen}” is the participle: Ich habe ${a.chosen}.',
      );
    }
    final form = Verbs.formOf(a.chosen, verb);
    return form == null ? null : _isPerson(a.chosen, form.persons);
  }

  // ---- Small words ----------------------------------------------------------------

  static RuleReason? _preposition(AskedWord a) {
    final answer = Prepositions.caseOf(a.answer);
    final chosen = Prepositions.caseOf(a.chosen);
    if (answer == null || chosen == null || answer.kase == chosen.kase) {
      return null;
    }
    final p = a.chosen.toLowerCase();
    return (
      de: 'Nach „$p“ steht der ${chosen.kase.de}: ${chosen.example}.',
      en: 'After “$p” comes the ${chosen.kase.en}: ${chosen.example}.',
    );
  }

  static const _times = {'am', 'im', 'um'};
  static const _toPlaces = {'nach', 'zu', 'zum', 'zur', 'ins', 'im'};

  static RuleReason? _place(AskedWord a) {
    final home = a.sentence.contains('___ Hause');
    final answer = a.answer.toLowerCase(), chosen = a.chosen.toLowerCase();
    return switch (chosen) {
      'nach' when home => (
        de: '„nach Hause“ sagt, wohin.',
        en: '“nach Hause” says where to.',
      ),
      'zu' when home => (
        de: '„zu Hause“ sagt, wo.',
        en: '“zu Hause” says where.',
      ),
      _ when home => (
        de: 'Es heißt „nach Hause“ oder „zu Hause“.',
        en: 'It is “nach Hause” or “zu Hause”.',
      ),
      // ("im Kino" is a place, "im Mai" a time.)
      'im' when answer == 'ins' => (
        de: '„im“ sagt, wo. Hier fragt man: Wohin?',
        en: '“im” says where. Here the question is: where to?',
      ),
      'ins' when answer == 'im' => (
        de: '„ins“ sagt, wohin.',
        en: '“ins” says where to.',
      ),
      'am' when _times.contains(answer) => (
        de: '„am“ steht bei Tagen und Tageszeiten: am Montag, am Abend.',
        en: '“am” goes with days and times of day: am Montag, am Abend.',
      ),
      'im' when _times.contains(answer) => (
        de: '„im“ steht bei Monaten und Jahreszeiten: im Mai, im Winter.',
        en: '“im” goes with months and seasons: im Mai, im Winter.',
      ),
      'um' when _times.contains(answer) => (
        de: '„um“ steht bei der Uhrzeit: um drei Uhr.',
        en: '“um” goes with the time: um drei Uhr.',
      ),
      'zu' when answer == 'zum' => (
        de: 'Bei dir fehlt der Artikel: zu + dem = zum.',
        en: 'You left out the article: zu + dem = zum.',
      ),
      'zu' when answer == 'zur' => (
        de: 'Bei dir fehlt der Artikel: zu + der = zur.',
        en: 'You left out the article: zu + der = zur.',
      ),
      'zu' when _toPlaces.contains(answer) => (
        de: '„zu“ steht bei Personen: zu Anna.',
        en: '“zu” goes with people: zu Anna.',
      ),
      'nach' when _toPlaces.contains(answer) => (
        de: '„nach“ steht bei Städten und Ländern: nach Berlin.',
        en: '“nach” goes with cities and countries: nach Berlin.',
      ),
      _ => null,
    };
  }

  static const _verbsWith = {
    'an': 'denken an',
    'auf': 'warten auf',
    'für': 'danken für',
    'mit': 'sprechen mit',
    'nach': 'fragen nach',
    'über': 'reden über',
    'um': 'bitten um',
    'von': 'träumen von',
    'zu': 'gehören zu',
  };

  static RuleReason? _withVerb(AskedWord a) =>
      switch (_verbsWith[a.chosen.toLowerCase()]) {
        final verb? => (
          de: '„${a.chosen}“ gehört zu anderen Verben: $verb.',
          en: '“${a.chosen}” goes with other verbs: $verb.',
        ),
        null => null,
      };

  static const _asksFor = {
    'wer': ('nach der Person', 'who it is'),
    'was': ('nach der Sache', 'what it is'),
    'wann': ('nach der Zeit', 'about the time'),
    'wo': ('nach dem Ort', 'about the place'),
    'wohin': ('nach dem Ziel', 'where to'),
    'woher': ('nach der Herkunft', 'where from'),
    'warum': ('nach dem Grund', 'about the reason'),
    'wie': ('nach der Art', 'how it is'),
    'wen': ('nach der Person im Akkusativ', 'whom it is, in the accusative'),
    'wem': ('nach der Person im Dativ', 'to whom, in the dative'),
    'wie viel': ('nach der Menge: wie viel Zeit', 'how much'),
    'wie viele': ('nach der Zahl: wie viele Kinder', 'how many'),
    'wie oft': ('danach, wie viele Male', 'how many times'),
    'wie lange': ('nach der Dauer', 'how long it takes'),
    'wie spät': ('nach der Uhrzeit', 'what the time is'),
    'wie alt': ('nach dem Alter', 'how old someone is'),
  };

  static RuleReason? _question(AskedWord a) => _asks(a.chosen);

  static RuleReason? _asks(String word) => switch (_asksFor[word
      .toLowerCase()]) {
    (final de, final en) => (de: '„$word“ fragt $de.', en: '“$word” asks $en.'),
    null => null,
  };

  static const _verbAtEnd = {'weil', 'dass', 'wenn', 'ob', 'als', 'obwohl'};
  static const _verbSecond = {'denn', 'aber', 'und', 'oder', 'sondern'};

  static RuleReason? _connector(AskedWord a) {
    final word = a.chosen.toLowerCase();
    if (a.rule == 'connector.adverb') {
      switch (word) {
        case 'deshalb':
          return (
            de: '„deshalb“ nennt die Folge.',
            en: '“deshalb” names the result.',
          );
        case 'trotzdem':
          return (
            de: '„trotzdem“ sagt: Das erwartet man nicht.',
            en: '“trotzdem” says it isn’t what you’d expect.',
          );
      }
      if (_verbSecond.contains(word)) {
        return (
          de: 'Nach „$word“ kommt erst das Subjekt, dann das Verb.',
          en: 'After “$word” comes the subject first, then the verb.',
        );
      }
    }
    final end = _verbAtEnd.contains(word);
    if (!end && !_verbSecond.contains(word)) return null;
    if (_verbAtEnd.contains(a.answer.toLowerCase()) == end) return null;
    return end
        ? (
            de: 'Nach „$word“ steht das Verb am Ende.',
            en: 'After “$word” the verb is at the end.',
          )
        : (
            de: 'Nach „$word“ steht das Verb auf Position 2.',
            en: 'After “$word” the verb is in second place.',
          );
  }

  static RuleReason? _negation(AskedWord a) {
    final chosen = a.chosen.toLowerCase();
    if (chosen == 'nein') {
      return (
        de: '„nein“ ist eine Antwort und steht allein.',
        en: '“nein” is an answer and stands alone.',
      );
    }
    final negates = Determiner.parse(chosen)?.base == 'kein';
    if (a.answer.toLowerCase() == 'nicht') {
      return negates
          ? (
              de: '„kein“ steht nur vor einem Nomen.',
              en: '“kein” only stands before a noun.',
            )
          : null;
    }
    return chosen == 'nicht'
        ? (
            de: 'Ein Nomen ohne Artikel verneint man mit „kein“.',
            en: 'A noun without an article is negated with kein.',
          )
        : null;
  }

  static RuleReason? _plural(AskedWord a) {
    final one = RegExp(r'^(der|die|das) (\S+?),').firstMatch(a.show);
    if (one == null) return null;
    if (a.chosen == one.group(2)) {
      return (
        de: '„${a.chosen}“ ist nur eins: ${one.group(1)} ${a.chosen}.',
        en: '“${a.chosen}” is just one: ${one.group(1)} ${a.chosen}.',
      );
    }
    // (What is there to choose from is made up, or a case of the noun; what
    // somebody writes may be a word of its own.)
    return a.typed ||
            _declines(a.chosen, one.group(1)!, one.group(2)!, a.answer)
        ? null
        : (
            de: '„${a.chosen}“ gibt es nicht.',
            en: 'There is no “${a.chosen}”.',
          );
  }

  /// Whether [form] is a case of [article] [noun]: "des Apfels", "den Äpfeln".
  static bool _declines(String form, String article, String noun, String many) {
    if (form == '${many}n') return true;
    // (Of "der Name" it isn't "des Names".)
    final weak = article == 'der' && RegExp(r'[^es]e$').hasMatch(noun);
    return article != 'die' &&
        !weak &&
        (form == '${noun}s' || form == '${noun}es');
  }

  static RuleReason? _comparison(AskedWord a) {
    final chosen = a.chosen;
    if (const {'als', 'wie'}.contains(a.answer)) {
      return switch (chosen) {
        'wie' => (
          de: '„wie“ steht nach „so“: so groß wie.',
          en: '“wie” comes after so: so groß wie.',
        ),
        'als' => (
          de: '„als“ steht nach -er: größer als.',
          en: '“als” comes after -er: größer als.',
        ),
        'von' => (
          de: 'Beim Vergleich steht „als“ oder „wie“, nicht „von“.',
          en: 'To compare, it is als or wie, not von.',
        ),
        _ => null,
      };
    }
    final steps = a.show.split(', ');
    if (steps.length != 3) return null;
    return switch (steps.indexOf(chosen)) {
      0 => (
        de: '„$chosen“ ist die Grundform, ohne Vergleich.',
        en: '“$chosen” is the plain form, without comparing.',
      ),
      1 => (
        de: '„$chosen“ vergleicht zwei: $chosen als …',
        en: '“$chosen” compares two: $chosen als …',
      ),
      2 => (
        de: '„$chosen“ ist die höchste Stufe: mehr geht nicht.',
        en: '“$chosen” is the highest step: nothing is more.',
      ),
      _ => null,
    };
  }

  // ---- After A2 ----------------------------------------------------------------------

  /// der, die, das, den at the beginning of a relative clause ("der Film, ___ ich
  /// meine"): the noun before it says der, die or das, its own clause the case.
  static RuleReason? _relative(AskedWord a) {
    final answer = a.answer.toLowerCase(), chosen = a.chosen.toLowerCase();
    const forms = {'der', 'die', 'das', 'den'};
    final parts = a.sentence.split('___');
    // (Another word of the sentence: "…, den er sucht" for "…, den sie sucht".)
    if (!forms.contains(answer) ||
        parts.length != 2 ||
        !parts.first.trimRight().endsWith(',')) {
      return null;
    }
    switch (chosen) {
      case 'dem' || 'denen':
        return _isCase(chosen, const [Case.dative]);
      case 'dass':
        return (
          de: '„dass“ steht nach Verben wie „wissen“: Ich weiß, dass …',
          en: '“dass” comes after verbs like wissen: Ich weiß, dass …',
        );
      case 'er' || 'ihn' || 'sie' || 'es':
        return (
          de: 'Mit „$chosen“ beginnt kein Relativsatz.',
          en: 'A relative clause doesn’t begin with “$chosen”.',
        );
    }
    // The noun right before it: "jemanden, der …" has none.
    final before = [for (final w in sentenceWords(parts.first)) bareWord(w)];
    final noun = before.length < 2 ? '' : before.last;
    final hasNoun = RegExp(r'^[A-ZÄÖÜ]').hasMatch(noun);
    // "Die Wohnung, was wir gesehen haben": the one word for everything. ("das
    // Lied, was gerade läuft" is said by many: written, it isn't called wrong.)
    if (chosen == 'was') {
      return !hasNoun || a.typed && answer == 'das'
          ? null
          : (
              de: 'Nach einem Nomen steht „der“, „die“ oder „das“, nicht „was“.',
              en: 'After a noun comes “der”, “die” or “das”, not “was”.',
            );
    }
    if (chosen == 'wo') {
      return (
        de: '„wo“ sagt den Ort: die Stadt, wo ich wohne.',
        en: '“wo” is for a place: die Stadt, wo ich wohne.',
      );
    }
    if (!forms.contains(chosen)) return null;
    // ("den Mann, der …": the one is the other in another case. Which one, the
    // relative clause says, not the noun before it: "einen Bruder, den in Wien
    // wohnt" comes from there.)
    if (answer == 'der' && chosen == 'den') {
      return (
        de: '„den“ steht für „ihn“. Im Relativsatz braucht man hier „er“.',
        en: '“den” stands for “ihn”. The relative clause needs “er” here.',
      );
    }
    if (answer == 'den' && chosen == 'der') {
      final next = sentenceWords(parts.last).map(bareWord).firstOrNull;
      const who = {'ich', 'du', 'er', 'sie', 'es', 'wir', 'ihr', 'man'};
      return who.contains(next)
          ? (
              de: '„der“ steht für „er“. Das Subjekt ist hier aber „$next“.',
              en: '“der” stands for “er”. But the subject here is “$next”.',
            )
          : (
              de: '„der“ steht für „er“. Im Relativsatz braucht man hier „ihn“.',
              en: '“der” stands for “er”. The relative clause needs “ihn” here.',
            );
    }
    if (!hasNoun) return null;
    final gender = switch (answer) {
      'das' => Gender.das,
      'der' || 'den' => Gender.der,
      _ when Nouns.isSeveral(noun) => Gender.plural,
      _ =>
        // ("die …in" is a woman: no plural ends so.)
        Nouns.genderOf(noun) ?? (noun.endsWith('in') ? Gender.die : null),
    };
    // (Where its own gender is another one, the clause is about another word.)
    final own = Nouns.genderOf(noun);
    if (gender == null ||
        gender != Gender.plural && own != null && own != gender) {
      return null;
    }
    return gender == Gender.plural ? _isPlural(noun) : _isWord(noun, gender);
  }

  /// "„Schuhe“ ist Plural: die Schuhe."
  static RuleReason _isPlural(String noun) => (
    de: '„$noun“ ist Plural: die $noun.',
    en: '“$noun” is plural: die $noun.',
  );

  /// "Das Fenster wird repariert.", "Die Miete muss bezahlt werden.": a form of
  /// "werden", the participle, or the modal verb before both. ([show]'s first word
  /// is the verb in second place.)
  static RuleReason? _passive(AskedWord a, RuleShow? show) {
    final answer = a.answer.toLowerCase(), chosen = a.chosen.toLowerCase();
    final first = show?.words.firstOrNull?.bare;
    final form = Verbs.known(answer), other = Verbs.known(chosen);
    if (Determiner.parse(answer) != null) return _noSubject(a);
    // "werden", at the end after a modal verb.
    if (answer == 'werden' &&
        first != null &&
        first.toLowerCase() != answer &&
        Verbs.known(first) != null) {
      if (chosen == 'worden') {
        final before = sentenceWords(a.sentence.split('___').first).lastOrNull;
        return before == null
            ? null
            : (
                de: '„worden“ steht im Perfekt: Es ist $before worden.',
                en: '“worden” is for the perfect: Es ist $before worden.',
              );
      }
      return other?.verb == 'werden' ||
              const {'wurde', 'wurden', 'würde', 'würden'}.contains(chosen)
          ? (
              de: 'Nach „$first“ steht am Ende der Infinitiv: werden.',
              en: 'After “$first” the infinitive is at the end: werden.',
            )
          : null;
    }
    if (form != null) {
      if (other == null) return null;
      final about = _about(a.show);
      if (other.verb == form.verb) {
        if (other.tense != form.tense ||
            form.persons.any(other.persons.contains)) {
          return null;
        }
        // ("„werden“ gehört zu … sie" would be right about "die Küche", too: of
        // a noun what counts is how many.)
        final several = form.persons.contains(Person.sie);
        return about != null &&
                other.persons.contains(several ? Person.er : Person.sie)
            ? (
                de:
                    '„$chosen“ ist ${several ? 'Singular' : 'Plural'}. '
                    '„$about“ ist ${several ? 'Plural' : 'Singular'}.',
                en:
                    '“$chosen” is ${several ? 'singular' : 'plural'}. '
                    '“$about” is ${several ? 'plural' : 'singular'}.',
              )
            : _isPerson(chosen, other.persons);
      }
      // "Die Tür muss nicht angefasst werden.": for "darf nicht".
      if (form.verb == 'dürfen' &&
          other.verb == 'müssen' &&
          other.tense == form.tense &&
          (!a.typed || a.show.startsWith('dürfen:')) &&
          RegExp(r'\bnicht\b').hasMatch(a.sentence)) {
        return (
          de: '„$chosen nicht“ heißt: Es ist nicht nötig.',
          en: '“$chosen nicht” means: there is no need to.',
        );
      }
      // (Written, "ist repariert" and "ist repariert worden" may be meant.)
      if (form.verb == 'werden' && other.verb == 'sein' && !a.typed) {
        return (
          de: '„$chosen“ sagt, wie etwas ist. Hier passiert etwas.',
          en: '“$chosen” says how something is. Here something happens.',
        );
      }
      // "Der Aufzug hat repariert."
      final done = show?.words.lastOrNull?.bare;
      if (form.verb != 'werden' ||
          other.verb != 'haben' ||
          other.tense != Tense.present ||
          done == null) {
        return null;
      }
      final who = other.persons.contains(Person.er) ? 'Jemand' : 'Wir';
      // ("der Aufzug" would be "den Aufzug" there.)
      final what =
          about != null &&
              (form.persons.contains(Person.sie) ||
                  RegExp('^(die|das) ').hasMatch(about))
          ? about
          : 'etwas';
      return (
        de: 'Mit „$chosen“ ist es Aktiv: $who $chosen $what $done.',
        en: 'With “$chosen” it is active: $who $chosen $what $done.',
      );
    }
    // Of the words that are left only the participle: the last one, or the one
    // before "werden".
    final after = [
      for (final w in sentenceWords(a.sentence.split('___').last)) bareWord(w),
    ].where((w) => w.isNotEmpty).toList();
    if (after.isNotEmpty && !(after.length == 1 && after.single == 'werden')) {
      return null;
    }
    final verb = a.infinitive;
    if (verb == null && a.typed) return null;
    if (verb == null || chosen == verb) return _participle(a);
    for (final prefix in const ['be', 'ver', 'er', 'ent', 'zer']) {
      // "geantwortet" is of "antworten".
      if (verb.startsWith(prefix) &&
          chosen == 'ge${answer.substring(prefix.length)}') {
        return (
          de:
              '„$chosen“ kommt von „${verb.substring(prefix.length)}“. '
              'Hier passt „$verb“.',
          en:
              '“$chosen” comes from ${verb.substring(prefix.length)}. '
              'Here it is $verb.',
        );
      }
    }
    // (What somebody writes may be the participle of another verb.)
    final begins = verb.substring(0, 2);
    return !a.typed || chosen.replaceFirst('ge', '').startsWith(begins)
        ? _ownParticiple(a, verb)
        : null;
  }

  /// Who or what a passive is about, where its rule names a noun: "werden: die
  /// Küche wird", "viele Sprachen: „werden“."
  static String? _about(String show) {
    final named =
        RegExp(r'^[a-zäöüß]+en: (.+) \S+$').firstMatch(show)?.group(1) ??
        RegExp('^([^:„]+): „').firstMatch(show)?.group(1);
    return named != null && RegExp(r'\s[A-ZÄÖÜ][a-zäöüß]+$').hasMatch(named)
        ? named
        : null;
  }

  /// What is wrong with a participle of [verb], unless the hint would only lead to
  /// the next mistake: "Bei dir fehlt das ge-" under "gießt" to "gegießt", "-en"
  /// under "gestreicht" to "gestreichen".
  static RuleReason? _ownParticiple(AskedWord a, String verb) {
    final hint = _participle(a);
    final answer = a.answer, chosen = a.chosen;
    final stem = verb.replaceFirst(RegExp(r'e?n$'), '');
    final regular = answer.endsWith('t') && answer.contains(stem);
    if (hint == null || regular || a.show.contains('kein ge-')) return hint;
    final ending = answer.endsWith('en') ? 'en' : 't';
    final leads = _withGe.hasMatch(answer) && !chosen.contains('ge')
        ? answer.replaceFirst('ge', '') == chosen
        : chosen.replaceFirst(RegExp(r'(en|n|t)$'), '') + ending == answer;
    if (leads) return hint;
    return chosen == '${stem}t' ||
            chosen == '${stem}et' ||
            Verbs.formOf(chosen, verb)?.tense == Tense.present
        ? (
            de: '„$chosen“ ist Präsens. Das Partizip ist unregelmäßig: $answer.',
            en: '“$chosen” is the present. The participle is irregular: $answer.',
          )
        : (
            de: '„$verb“ ist unregelmäßig: $answer.',
            en: '“$verb” is irregular: $answer.',
          );
  }

  /// "Den Kaffee wird gebracht.": what was the object is the subject now.
  static RuleReason? _noSubject(AskedWord a) {
    final answer = Determiner.parse(a.answer),
        chosen = Determiner.parse(a.chosen);
    final noun = a.noun, its = a.chosen.toLowerCase();
    final him = answer?.places.contains((
      kase: Case.nominative,
      gender: Gender.der,
    ));
    return noun == null ||
            him != true ||
            chosen?.base != answer?.base ||
            !its.endsWith('en')
        ? null
        : (
            de:
                '„$its $noun“ ist Akkusativ. Das Subjekt ist hier '
                '„${a.answer.toLowerCase()} $noun“.',
            en:
                '“$its $noun” is accusative. The subject here is '
                '“${a.answer.toLowerCase()} $noun”.',
          );
  }

  /// "Die Heizung muss reparieren." for "… muss repariert werden.": the verb as it
  /// is where somebody does it.
  static RuleReason? _active(List<String> right, List<String> chosen) {
    final n = right.length;
    if (n < 4 || chosen.length != n - 1 || !_same(right.last, 'werden')) {
      return null;
    }
    final done = right[n - 2], verb = chosen.last;
    final begins = verb.length < 3 ? verb : verb.substring(0, 2);
    if (!_sameWords(right.sublist(0, n - 2), chosen.sublist(0, n - 2)) ||
        !verb.endsWith('n') ||
        _same(verb, done) ||
        !done.replaceFirst(RegExp('^ge'), '').startsWith(begins)) {
      return null;
    }
    return (
      de: '„$verb“ ist Aktiv. Im Passiv: $done werden.',
      en: '“$verb” is active. In the passive: $done werden.',
    );
  }

  /// "Trotz wir gestritten haben, …": a whole clause after "trotz". ("trotz ihr"
  /// may be "despite her".)
  static RuleReason? _noClause(List<String> chosen) {
    const who = {'ich', 'du', 'er', 'sie', 'es', 'wir', 'man'};
    final at = chosen.indexWhere((w) => _same(w, 'trotz') || _same(w, 'wegen'));
    if (at < 0 || at + 1 >= chosen.length || !who.contains(chosen[at + 1])) {
      return null;
    }
    final word = chosen[at].toLowerCase();
    return word == 'wegen'
        ? (
            de: 'Nach „wegen“ kommt ein Nomen. Mit einem ganzen Satz: „weil“.',
            en: 'After “wegen” comes a noun. With a whole clause it’s “weil”.',
          )
        : (
            de: 'Nach „$word“ kommt ein Nomen, kein ganzer Satz.',
            en: 'After “$word” comes a noun, not a whole clause.',
          );
  }

  /// "wegen des Regens", "trotz der Kälte": the article, the noun's own -s, or
  /// the word before both. The reason names the noun in its plain form.
  static RuleReason? _genitive(AskedWord a) {
    final answer = a.answer.toLowerCase(), chosen = a.chosen.toLowerCase();
    if (answer == 'wegen' || answer == 'trotz') {
      return switch (chosen) {
        'trotz' => (
          de: 'Mit „trotz“ hält uns etwas nicht auf.',
          en: 'With “trotz”, something doesn’t stop us.',
        ),
        'wegen' => (
          de: '„wegen“ nennt den Grund.',
          en: '“wegen” names the reason.',
        ),
        'weil' || 'obwohl' => (
          de: 'Nach „$chosen“ kommt ein ganzer Satz.',
          en: 'After “$chosen” comes a whole clause.',
        ),
        'deshalb' || 'deswegen' || 'trotzdem' => (
          de: 'Nach „$chosen“ kommt gleich das Verb.',
          en: 'The verb comes right after “$chosen”.',
        ),
        _ => null,
      };
    }
    final plain = _plainNoun.firstMatch(a.show);
    final noun = plain?.group(2);
    const own = {'ein', 'mein', 'dein', 'sein', 'ihr', 'unser'};
    // "eines Termins"
    if (own.where((w) => answer == '${w}es').firstOrNull case final word?) {
      return switch (chosen.startsWith(word)
          ? chosen.substring(word.length)
          : null) {
        'en' => _isCase(chosen, const [Case.accusative]),
        'em' => _isDative(chosen, a.noun, noun),
        'e' || 'er' => (
          de: '„$chosen“ gehört zu die-Wörtern.',
          en: '“$chosen” goes with die words.',
        ),
        '' when noun != null => _isCase('$chosen $noun', const [
          Case.nominative,
        ]),
        _ => null,
      };
    }
    // "meiner Erkältung", "seiner Probleme"
    if (own.where((w) => answer == '${w}er').firstOrNull case final word?) {
      final its = a.noun;
      if (its == null || !chosen.startsWith(word)) return null;
      final many = Nouns.isSeveral(its);
      return switch (chosen.substring(word.length)) {
        'e' => _isCase('$chosen $its', const [
          Case.nominative,
          Case.accusative,
        ]),
        'em' => _isCase(chosen, const [Case.dative]),
        'en' when many => (
          de: '„$chosen“ ist im Plural Dativ: mit $chosen ${_toMany(its)}.',
          en: 'In the plural “$chosen” is dative: mit $chosen ${_toMany(its)}.',
        ),
        'es' when !many => (
          de: '„$chosen“ gehört zu der- und das-Wörtern.',
          en: '“$chosen” goes with der and das words.',
        ),
        _ => null,
      };
    }
    if (answer == 'des' || answer == 'der') {
      // (Of die-words the noun in the sentence is its plain form, and so is
      // the plural.)
      final many =
          answer == 'der' && a.noun != null && Nouns.isSeveral(a.noun!);
      final gender = switch (plain?.group(1)) {
        _ when many => Gender.plural,
        'der' => Gender.der,
        'das' => Gender.das,
        'die' => Gender.die,
        _ => null,
      };
      final name = answer == 'der' ? a.noun ?? noun : noun;
      return switch (chosen) {
        'dem' => _isDative('dem', a.noun, noun),
        'den' when gender == Gender.der => _isCase('den', const [
          Case.accusative,
        ]),
        'der' when gender == Gender.der && name != null => _isCase(
          'der $name',
          const [Case.nominative],
        ),
        'die' when answer == 'der' && name != null => _isCase(
          'die $name',
          const [Case.nominative, Case.accusative],
        ),
        'das' when gender == Gender.das && name != null => _isCase(
          'das $name',
          const [Case.nominative, Case.accusative],
        ),
        'des' => (
          de: '„des“ gehört zu der- und das-Wörtern.',
          en: '“des” goes with der and das words.',
        ),
        'der' || 'die' || 'das'
            when name != null && gender != null && gender != Gender.plural =>
          _isWord(name, gender),
        'das' when many => _isPlural(a.noun!),
        _ => null,
      };
    }
    // The noun: "des Schadens".
    if (noun == null || !a.answer.startsWith(RegExp('[A-ZÄÖÜ]'))) return null;
    if (a.chosen == noun) {
      final ending = a.answer == '${noun}es' ? '-es' : '-s';
      return (
        de: 'Bei dir fehlt das $ending: des ${a.answer}.',
        en: 'You left out the $ending: des ${a.answer}.',
      );
    }
    if (a.chosen == '${noun}n') {
      return (
        de: '„${a.chosen}“ ist Dativ im Plural.',
        en: '“${a.chosen}” is the dative of the plural.',
      );
    }
    return Nouns.undotted(a.chosen) == noun ||
            a.chosen == '${noun}e' && Nouns.isSeveral(a.chosen)
        ? _isPlural(a.chosen)
        : null;
  }

  /// "„dem“ ist Dativ." The card itself says that many say "wegen dem Regen": so
  /// what decides is the -s the noun has ([its], beside [plain]).
  static RuleReason _isDative(String chosen, String? its, String? plain) =>
      plain != null && (its == '${plain}s' || its == '${plain}es')
      ? (
          de: '„$chosen“ ist Dativ. Das -s an „$its“ zeigt aber den Genitiv.',
          en: '“$chosen” is dative. But the -s on “$its” shows the genitive.',
        )
      : _isCase(chosen, const [Case.dative]);

  /// "Problemen" of "Probleme".
  static String _toMany(String noun) =>
      RegExp(r'[ns]$').hasMatch(noun) ? noun : '${noun}n';

  /// "der Regen: wegen des Regens", "ein Termin: wegen eines Termins"
  static final _plainNoun = RegExp(
    r'^(der|die|das|eine?) ([A-ZÄÖÜ][a-zäöüß]+):',
  );

  /// Nouns whose plural may look the same: "trotz der Fehler" is the genitive of
  /// several.
  static final _maybeSeveral = RegExp(r'(er|el|en|lein)$');

  /// "Trotz den Regen …": article and noun in another case. ("Trotz dem Regen" is
  /// said, and written in places: nobody is told that it is wrong.)
  static RuleReason? _phrase(
    List<String> right,
    List<String> chosen,
    List<int> other,
    RuleShow? show,
  ) {
    if (other case [final at, final next] when next == at + 1) {
      final plain = _plainNoun.firstMatch(show?.de ?? '');
      if (plain == null || chosen[next] != plain.group(2)) return null;
      final article = plain.group(1)!, its = chosen[at].toLowerCase();
      return switch ((article, its)) {
        ('der', 'den') => _isCase('den ${chosen[next]}', const [
          Case.accusative,
        ]),
        ('der', 'der') when !_maybeSeveral.hasMatch(chosen[next]) => _isCase(
          'der ${chosen[next]}',
          const [Case.nominative],
        ),
        ('das', 'das') => _isCase('das ${chosen[next]}', const [
          Case.nominative,
          Case.accusative,
        ]),
        _ => null,
      };
    }
    return null;
  }

  // ---- Word order --------------------------------------------------------------------

  /// Where [word] stands in [words]; -1: it doesn't.
  static int _find(List<String> words, String word) =>
      words.indexWhere((w) => _same(w, word));

  /// What is wrong with the order of [chosen], the words of [right]; null: not
  /// said. (By the time it is read the sentence beside it is right: so it says how it
  /// was "bei dir".) Whatever it says is so in any sentence: the same words often
  /// have more than one right order ("Ich fahre im Sommer nach Paris."), and [typed]
  /// may be one of them.
  static RuleReason? _order(
    List<String> chosen,
    RuleShow? show, {
    required List<String> right,
    required String rule,
    bool typed = false,
  }) {
    if (show == null) return null;
    String? tagged(String tag) =>
        show.words.where((w) => w.tag == tag).firstOrNull?.bare;
    bool last(List<String> words, String word) =>
        words.isNotEmpty && _same(words.last, word);
    RuleReason atEnd(String verb) => (
      de: '„$verb“ steht bei dir am Ende.',
      en: 'You have “$verb” at the end.',
    );
    // (A verb that is there twice, "er ist …, weil er … ist": which of them is
    // meant can only be told of the answers there are to choose from.)
    if (typed &&
        show.words.any(
          (w) => right.where((other) => _same(other, w.bare)).length > 1,
        )) {
      return null;
    }
    if (show.words.where((w) => w.tag == 'Ende').firstOrNull case final end?) {
      // ("Weil er ehrlich ist, mag ich ihn.": another clause comes first.)
      if (!_same(chosen.first, right.first)) return null;
      final from = right.lastIndexWhere((w) => _same(w, end.bare));
      final at = chosen.lastIndexWhere((w) => _same(w, end.bare));
      return _stillAfter(chosen, at, then: right.length - 1 - from);
    }
    // (Of a passive the verb that opens the bracket: "wird", "muss".)
    final passive = rule.startsWith('passive.') && show.sign == RuleSign.bracket
        ? show.words.first.bare
        : null;
    final twoBefore =
        passive != null && _find(chosen, passive) > _find(right, passive);
    final second = tagged('2') ?? (twoBefore ? passive : null);
    final first = tagged('1'), joins = tagged('0');
    if (second != null) {
      final at = _find(chosen, second);
      if (at < 0) return null;
      final verb = chosen[at];
      if (joins != null) {
        final from = _find(chosen, joins);
        if (at == from + 1) {
          return (
            de: '„$verb“ steht bei dir direkt nach „${chosen[from]}“.',
            en: 'You have “$verb” right after “${chosen[from]}”.',
          );
        }
        return at == chosen.length - 1 && !last(right, verb)
            ? atEnd(verb)
            : null;
      }
      if (first != null) {
        final asks = _find(chosen, first);
        if (at < asks) {
          // ("Ich bleibe deshalb hier." is right; "Du wohnst wo?" isn't.)
          return rule == 'connector.adverb'
              ? null
              : (
                  de: '„$verb“ steht bei dir vor „${chosen[asks]}“.',
                  en: 'You have “$verb” before “${chosen[asks]}”.',
                );
        }
        if (at == chosen.length - 1 && !last(right, verb)) return atEnd(verb);
        final between = chosen.sublist(asks + 1, at).join(' ');
        final usual = right
            .sublist(_find(right, first) + 1, _find(right, second))
            .join(' ');
        return between.isEmpty || _same(between, usual)
            ? null
            : (
                de:
                    'Zwischen „${chosen[asks]}“ und „$verb“ steht bei dir '
                    '„$between“.',
                en: 'You have “$between” between “${chosen[asks]}” and “$verb”.',
              );
      }
      if (at == chosen.length - 1 && !last(right, verb)) return atEnd(verb);
      // Two parts before the verb: what opens the right sentence, and another.
      final opens = right.sublist(0, _find(right, second));
      final before = chosen.sublist(0, at), n = opens.length;
      if (before.length <= n) return null;
      final (one, two) = _sameWords(before.sublist(0, n), opens)
          ? (before.sublist(0, n), before.sublist(n))
          : (
              before.sublist(0, before.length - n),
              before.sublist(before.length - n),
            );
      return !_sameWords(one, opens) && !_sameWords(two, opens)
          ? null // ("Diese Antwort gefällt mir.")
          : (
              de:
                  'Vor „$verb“ stehen bei dir zwei Teile: „${one.join(' ')}“ und '
                  '„${two.join(' ')}“.',
              en:
                  'You have two parts before “$verb”: “${one.join(' ')}” and '
                  '“${two.join(' ')}”.',
            );
    }
    if (first != null) {
      final at = _find(chosen, first);
      if (at <= 0) return null;
      final verb = chosen[at];
      return at == chosen.length - 1
          ? atEnd(verb)
          : (
              de: '„$verb“ steht bei dir nicht am Anfang.',
              en: 'You don’t have “$verb” at the beginning.',
            );
    }
    // Two words and no places: "nicht" and what it stands before, a verb and the
    // second one. (Written, it may be right: "Kaufen kann man das nicht.")
    if (show.words case [final a, final b] when !typed) {
      final from = _find(chosen, a.bare), to = _find(chosen, b.bare);
      if (from < 0 || to < 0) return null;
      if (a.bare == 'nicht' && to > from + 1) {
        final between = chosen.sublist(from + 1, to).join(' ');
        return (
          de: 'Zwischen „nicht“ und „${chosen[to]}“ steht bei dir „$between“.',
          en: 'You have “$between” between “nicht” and “${chosen[to]}”.',
        );
      }
      return to < from
          ? (
              de: '„${chosen[to]}“ steht bei dir vor „${chosen[from]}“.',
              en: 'You have “${chosen[to]}” before “${chosen[from]}”.',
            )
          : last(right, b.bare)
          ? _stillAfter(chosen, to)
          : null;
    }
    return null;
  }

  /// "Nach „sehen“ steht bei dir noch „Sie“." [then]: so many words come after its
  /// clause.
  static RuleReason? _stillAfter(List<String> chosen, int at, {int then = 0}) {
    if (at < 0 || at >= chosen.length - 1 - then) return null;
    final after = chosen.sublist(at + 1, chosen.length - then);
    return after.length > 4
        ? (
            de: '„${chosen[at]}“ steht bei dir nicht am Ende.',
            en: 'You don’t have “${chosen[at]}” at the end.',
          )
        : (
            de: 'Nach „${chosen[at]}“ steht bei dir noch „${after.join(' ')}“.',
            en: 'You still have “${after.join(' ')}” after “${chosen[at]}”.',
          );
  }

  /// A verb left in one piece where it splits: "Ich aufstehe früh."
  static RuleReason? _joined(List<String> chosen, RuleShow? show) {
    if (show?.words case [final a, final b]) {
      final whole = '${b.bare}${a.bare}'.toLowerCase();
      if (chosen.any((w) => w.toLowerCase() == whole)) {
        return (
          de: '„$whole“ trennt man hier: ${a.bare.toLowerCase()} … ${b.bare}.',
          en: '“$whole” splits here: ${a.bare.toLowerCase()} … ${b.bare}.',
        );
      }
    }
    return null;
  }

  static RuleReason _otherTense(List<String> chosen) =>
      chosen.any((w) => Verbs.known(w)?.verb == 'werden')
      ? (de: 'Das ist die Zukunft.', en: 'That is the future.')
      : (
          de: 'Das ist Präsens: jetzt, heute.',
          en: 'That is the present: now, today.',
        );

  // ---- Words -------------------------------------------------------------------------

  static List<String> _bare(String sentence) => [
    for (final w in sentenceWords(sentence))
      if (bareWord(w) case final bare when bare.isNotEmpty) bare,
  ];

  static bool _same(String a, String b) => a.toLowerCase() == b.toLowerCase();

  static bool _sameWords(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_same(a[i], b[i])) return false;
    }
    return true;
  }
}
