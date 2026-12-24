/// The forms of one word side by side (2026-12-23). A wrong answer is often the
/// right word in another form: "den" for "dem", "gehst" for "geht". Then its
/// letters turn into the right ones, and under the sentence stand three forms,
/// with a marker that goes from the learner's to the right one.
///
/// Read from the same tables as the reasons (`why_wrong.dart`), and as strict:
/// where the case, the gender or the person isn't certain, there is no row.
library;

import 'package:flutter/foundation.dart';

import 'asked_word.dart';
import 'forms.dart';
import 'scene.dart';
import 'word_change.dart';

/// What the forms of a [FormRow] differ in.
enum FormKind {
  /// Nominativ, Akkusativ, Dativ: der, den, dem.
  kase,

  /// Before a der-, a die- and a das-word, each in its colour.
  gender,

  /// Whom a verb goes with: ich, du, er.
  person,
}

/// A form, and over it when it is the one.
@immutable
class FormCell {
  const FormCell(this.form, {required this.label, this.article});

  final String form, label;

  /// der, die or das: it has that article's colour.
  final String? article;

  @override
  bool operator ==(Object other) =>
      other is FormCell &&
      other.form == form &&
      other.label == label &&
      other.article == article;

  @override
  int get hashCode => Object.hash(form, label, article);

  @override
  String toString() => '$label: $form';
}

/// Three forms of one word, the right one among them.
@immutable
class FormRow {
  const FormRow(
    this.kind,
    this.cells, {
    required this.right,
    this.picked = const {},
  });

  final FormKind kind;
  final List<FormCell> cells;

  /// The cell of the right form.
  final int right;

  /// The cells the learner's form stands in: "das" is both Nominativ and
  /// Akkusativ. None: they didn't know.
  final Set<int> picked;

  /// The forms to show where [answer] is right and [chosen] was picked (null:
  /// "Weiß nicht"), in an exercise of [rule]: in the gap (`___`) of
  /// [sentence], beside the other [options]. Null: they aren't forms of one
  /// word, or it isn't certain what they differ in.
  static FormRow? of({
    required String rule,
    required String answer,
    required String? chosen,
    String sentence = '',
    Iterable<String> options = const [],
    RuleShow? show,
  }) {
    AskedWord asked(String chosen) => AskedWord(
      rule: rule,
      sentence: sentence,
      answer: answer,
      chosen: chosen,
      options: {answer, ...options}.toList(),
      show: show?.de ?? '',
    );
    if (chosen != null) return _of(asked(chosen));
    // (The forms are the same: of the first of the others that has some.)
    for (final other in options) {
      if (_of(asked(other)) case final row?) {
        return FormRow(row.kind, row.cells, right: row.right);
      }
    }
    return null;
  }

  /// der, die, das: a noun's own article, [chosen] picked in its place.
  static FormRow articles({required String answer, String? chosen}) {
    const all = [Gender.der, Gender.die, Gender.das];
    return FormRow(
      FormKind.gender,
      [for (final g in all) FormCell(g.article, label: '', article: g.article)],
      right: all.indexWhere((g) => g.article == answer),
      picked: {
        for (final (i, g) in all.indexed)
          if (g.article == chosen) i,
      },
    );
  }

  /// Whether the word that was picked is another form of the right one ("gehst"
  /// for "geht", "kleiner" for "kleinen"), not another word ("mein" for "dein",
  /// "auf" for "an").
  static bool sameWord({
    required String rule,
    required String answer,
    required String chosen,
    String sentence = '',
    Iterable<String> options = const [],
    RuleShow? show,
  }) {
    final a = AskedWord(
      rule: rule,
      sentence: sentence,
      answer: answer,
      chosen: chosen,
      options: {answer, ...options}.toList(),
      show: show?.de ?? '',
    );
    if (_of(a) != null) return true;
    final one = Determiner.parse(answer), other = Determiner.parse(chosen);
    if (one != null && other != null) return one.base == other.base;
    if (rule != 'pronoun.subject' &&
        (Pronouns.rowOf(answer, a.options)?.contains(chosen) ?? false)) {
      return true;
    }
    final verb = rule == 'phrase.es_gibt' ? 'geben' : a.infinitive;
    final right = Verbs.formOf(answer, verb),
        picked = Verbs.formOf(chosen, verb);
    if (right != null && picked != null) return right.verb == picked.verb;
    if (rule == 'comparison.form') {
      // ("gut, besser, am besten" are one; "als" and "wie" stand beside them.)
      return !_comparing.contains(answer) && !_comparing.contains(chosen);
    }
    if (rule == 'time.clock_date' &&
        !_ordinal.hasMatch(answer) &&
        !_ordinal.hasMatch(chosen)) {
      return false;
    }
    return _ofOneWord.contains(rule) &&
        WordChange.of(chosen, answer).kept.isNotEmpty;
  }

  /// The rules whose words to pick from are all forms of one, some of them made
  /// up ("fahrst", "geeinkauft"): it is one as long as its letters say so.
  static const _ofOneWord = {
    'adjective.ending',
    'conjugation.ending',
    'conjugation.imperative',
    'conjugation.modal',
    'conjugation.stem_change',
    'plural.noun',
    'tense.modal_past',
    'tense.participle',
    'time.clock_date',
    'word_order.second_verb_end',
  };
  static const _comparing = {'als', 'wie', 'so', 'dass', 'von', 'denn'};

  /// "am dritten Mai", beside "drei": a number in another form. (Not "um" for
  /// "am", nor "neun" for "acht".)
  static final _ordinal = RegExp(r'ten?$');

  static FormRow? _of(AskedWord a) => switch (a.rule) {
    _ when a.answer.toLowerCase() == a.chosen.toLowerCase() => null,
    // (Another person there is another word: "er", "sie".)
    'pronoun.subject' => null,
    // (Neither a participle nor the second verb goes with anyone: "telefoniert",
    // "ich möchte … bestellen".)
    'tense.participle' => null,
    'conjugation.modal' when Verbs.known(a.answer) == null => null,
    'conjugation.imperative' => _request(a),
    'phrase.polite_request' => _persons(a) ?? _declined(a),
    _ when a.rule.startsWith('conjugation.') || a.rule.startsWith('tense.') =>
      _persons(a),
    _ => _declined(a) ?? _pronoun(a),
  };

  // ---- Articles, and what is declined like them --------------------------------

  static FormRow? _declined(AskedWord a) {
    final answer = Determiner.parse(a.answer);
    final chosen = Determiner.parse(a.chosen);
    if (answer == null || chosen == null || answer.base != chosen.base) {
      return null;
    }
    // ("ein" is only ever one.)
    var places = [
      for (final p in answer.places)
        if (a.allows(p) && !(answer.base == 'ein' && p.gender == Gender.plural))
          p,
    ];
    if (places.length > 1) {
      places = [
        for (final p in places)
          if (p.kase == a.kaseInSentence) p,
      ];
    }
    if (places.length != 1) return null;
    final (:kase, :gender) = places.single;
    FormRow? row(FormKind kind, int right, List<FormCell> cells) {
      final form = a.chosen.toLowerCase();
      final picked = {
        for (final (i, c) in cells.indexed)
          if (c.form == form) i,
      };
      return picked.isEmpty
          ? null
          : FormRow(kind, cells, right: right, picked: picked);
    }

    final byCase = row(FormKind.kase, kase.index, [
      for (final k in Case.values)
        FormCell(answer.at((kase: k, gender: gender)), label: k.de),
    ]);
    if (gender == Gender.plural) return byCase;
    const all = [Gender.der, Gender.die, Gender.das];
    final byGender = row(FormKind.gender, all.indexOf(gender), [
      for (final g in all)
        FormCell(
          answer.at((kase: kase, gender: g)),
          label: g.article,
          article: g.article,
        ),
    ]);
    // ("der Schule" is a dative, too, but nobody who learns the articles means
    // that.)
    return a.rule == 'gender.noun' ? byGender ?? byCase : byCase ?? byGender;
  }

  // ---- Pronouns ----------------------------------------------------------------

  static FormRow? _pronoun(AskedWord a) {
    final row = Pronouns.rowOf(a.answer, a.options);
    if (row == null || !row.contains(a.chosen)) return null;
    final cases = [
      for (final kase in Pronouns.casesOf(a.answer, row))
        if (a.kase == null || a.kase == kase) kase,
    ];
    if (cases.length != 1) return null;
    return FormRow(
      FormKind.kase,
      [
        for (final (i, form) in row.indexed)
          FormCell(form, label: Case.values[i].de),
      ],
      right: cases.single.index,
      picked: {for (final kase in Pronouns.casesOf(a.chosen, row)) kase.index},
    );
  }

  // ---- Verbs -------------------------------------------------------------------

  static FormRow? _persons(AskedWord a) {
    final verb = a.infinitive;
    final answer = Verbs.formOf(a.answer, verb);
    final chosen = Verbs.formOf(a.chosen, verb);
    if (answer == null || chosen == null) return null;
    bool goes(VerbForm f, VerbForm with_) =>
        f.verb == with_.verb &&
        f.tense == with_.tense &&
        !f.persons.any(with_.persons.contains);
    if (!goes(chosen, answer)) return null;
    // One more of the same verb: of what there was to pick from, else as it is
    // known.
    final more = [
      for (final word in a.options)
        if (Verbs.formOf(word, verb) case final form?
            when goes(form, answer) && goes(form, chosen))
          (form: word, persons: form.persons),
      for (final own in Verbs.formsOf(answer.verb, answer.tense))
        if (!own.persons.any(answer.persons.contains) &&
            !own.persons.any(chosen.persons.contains))
          own,
    ].firstOrNull;
    if (more == null) return null;
    final all = [
      (a.answer, answer.persons),
      (a.chosen, chosen.persons),
      (more.form, more.persons),
    ]..sort((x, y) => _first(x.$2).compareTo(_first(y.$2)));
    return FormRow(
      FormKind.person,
      [
        for (final (word, persons) in all)
          FormCell(word.toLowerCase(), label: _whom(persons)),
      ],
      right: all.indexWhere((f) => f.$1 == a.answer),
      picked: {all.indexWhere((f) => f.$1 == a.chosen)},
    );
  }

  /// "Komm!", "Kommt!", "Kommen Sie!": whom one asks.
  static FormRow? _request(AskedWord a) {
    final forms = switch (a.infinitive) {
      final verb? => Verbs.requestOf(verb),
      null => null,
    };
    if (forms == null) return null;
    final all = [forms.du, forms.ihr, forms.sie];
    final right = all.indexOf(a.answer.toLowerCase());
    final picked = all.indexOf(a.chosen.toLowerCase());
    if (right < 0 || picked < 0) return null;
    return FormRow(
      FormKind.person,
      [
        for (final (i, form) in all.indexed)
          FormCell(form, label: const ['du', 'ihr', 'Sie'][i]),
      ],
      right: right,
      picked: {picked},
    );
  }

  static int _first(Set<Person> persons) =>
      [for (final p in persons) p.index].reduce((a, b) => a < b ? a : b);

  static String _whom(Set<Person> persons) => [
    for (final p in Person.values)
      if (persons.contains(p))
        switch (p) {
          Person.er => 'er, sie',
          Person.sie => 'sie, Sie',
          _ => p.words,
        },
  ].join(', ');
}
