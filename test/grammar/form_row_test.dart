// The forms that stand side by side after a wrong answer (2026-12-23): for
// every wrong option of every gap on the live cards and in the delivery either
// the right row of three, or none. The tables here are written by hand: they
// share nothing with the app's own (`forms.dart`).
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/form_row.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/grammar/why_wrong.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

import 'delivery.dart';
import 'fake_grammar.dart';

/// Every wrong option on the live cards, and what becomes of it: it has a row by
/// (c)ase, (g)ender or (p)erson; only its letters turn into the right ones (~);
/// or it is another word (-).
const _cards = {
  'conjugation.sein_haben':
      'bin: bist p, ist p | Hast: Habe p, Hat p | sind: seid p, ist p | '
      'hat: habe p, haben p',
  'question.word':
      'Wer: Wo -, Wann - | Wo: Wer -, Wann - | Wann: Wo -, Was - | '
      'Wie: Wo -, Wann -',
  'pronoun.subject':
      'Er: Sie -, Es - | Sie: Er -, Ihr - | Ich: Du -, Er - | '
      'Er: Sie -, Es -',
  'conjugation.ending':
      'kommst: komme p, kommt p | kochen: kocht p, kochst p | '
      'arbeitet: arbeite p, arbeiten p | trinke: trinkst p, trinkt p',
  'conjugation.stem_change':
      'isst: esst p, essen p | Sprichst: Sprechst ~, Spricht p | '
      'liest: lest p, lese p | fährst: fahrst ~, fährt p',
  'gender.noun':
      'Der: Die g, Das g | Die: Der g, Das g | Das: Der g, Die g | '
      'Die: Der g, Das g',
  'plural.noun':
      'Äpfel: Apfels ~, Apfeln ~ | Kinder: Kinds ~, Kinden ~ | '
      'Autos: Auto ~, Autoen ~',
  'negation.nicht_kein':
      'keine: nicht -, kein g | nicht: kein -, keine - | '
      'keine: nicht -, kein ~ | nicht: kein -, keine -',
  'case.accusative':
      'einen: ein c, eine g | den: der c, dem c | eine: einen g, ein g | '
      'das: den g, der ~',
  'article.possessive':
      'mein: meine g, meinen g | ihr: sein -, ihre g | '
      'Seine: Ihre -, Sein ~ | unser: unsere g, unseren ~',
  'conjugation.modal':
      'kann: kannt ~, können p | bestellen: bestelle ~, bestellt ~ | '
      'Kannst: Kann p, Können p',
  'word_order.second_verb_end': 'gelesen: lesen ~, lese ~',
  'conjugation.imperative':
      'Sprich: Sprichst ~, Sprechen p | kommt: komm ~, kommst ~ | '
      'Warten: Wartet p, Warte p',
  'case.dative_preposition':
      'der: die c, dem g | dem: den c, der c | '
      'meiner: meine c, meinen ~ | dem: das c, den ~',
  'preposition.choice':
      'um: am -, im - | Am: Um -, Im - | nach: zu -, in - | '
      'im: am -, um -',
  'tense.war_hatte':
      'war: bin ~, warst p | Hattest: Hast ~, Hatte p | '
      'waren: war p, sind ~ | hatten: haben ~, hatte p',
  'tense.perfekt_auxiliary':
      'sind: haben -, hat - | habe: bin -, ist - | ist: hat -, haben -',
  'tense.participle':
      'geschlafen: schlafen ~, geschlaft ~ | '
      'eingekauft: geeinkauft ~, einkauft ~ | '
      'telefoniert: getelefoniert ~, telefonieren ~',
  'connector.main': 'aber: weil -, dass - | denn: weil -, dass -',
  'word_choice.false_friend': 'werden: bekommen -, kommen -',
  'word_choice.other':
      'Termin: Appointment -, Datum - | bezahlen: payen -, geben - | '
      'Urlaub: Holiday -, Freizeit -',
  'phrase.es_gibt':
      'gibt: ist -, geben ~ | keine: nicht -, keiner c | '
      'einen: ein c, einem c',
  'phrase.polite_request':
      'hätte: habe ~, hatte ~ | Könnten: Konnten ~, Könnte p',
  'time.clock_date':
      'acht: sieben -, neun - | nach: vor -, um - | um: am -, im - | '
      'dritten: dritte ~, drei ~',
  'tense.choice':
      'war: bin ~, werde - | hatte: habe ~, hätte ~ | '
      'haben: machen -, werden -',
  'tense.modal_past':
      'musste: muss ~, musst ~ | konnte: kann ~, konnten p | '
      'wollten: wollen ~, wollte p | Durftet: Dürft ~, Durfte p',
  'case.pronoun':
      'dich: dir c, du c | mir: mich c, ich c | ihn: ihm c, er c | '
      'mir: mich c, ich c',
  'case.dative_verb':
      'mir: mich c, ich c | meinem: meinen c, mein c | '
      'Ihnen: Sie c, Ihr - | dir: dich c, du c',
  'case.accusative_preposition':
      'mein: meinem c, meinen g | deine: deiner c, deinen g | '
      'den: dem c, der c | die: der c, den g',
  'case.two_way_preposition':
      'den: dem c, der c | dem: den c, der c | den: dem c, der c | '
      'dem: das c, den ~',
  'preposition.verb':
      'auf: für -, an - | an: auf -, mit - | für: in -, auf - | '
      'mit: an -, auf -',
  'reflexive.pronoun':
      'dich: dir c, sich - | dich: dir c, sich - | sich: ihn -, ihm - | '
      'uns: sich -, unser -',
  'adjective.ending':
      'neues: neuer ~, neuen ~ | schwarzen: schwarzer ~, schwarzes ~ | '
      'junge: jungen ~, junger ~ | kleinen: kleiner ~, kleines ~',
  'article.dieser':
      'Dieses: Dieser ~, Diese ~ | Welcher: Welches g, Welche g | '
      'jeden: jeder c, jedes g | diese: dieser c, dieses g',
  'comparison.form':
      'schneller: schnell ~, am schnellsten ~ | '
      'besser: guter ~, am besten ~ | kältesten: kälter ~, kalt ~ | '
      'wie: als -, dass -',
  'connector.adverb': 'deshalb: weil -, denn - | trotzdem: obwohl -, aber -',
};

/// der, den, dem; die, die, der; das, das, dem; die, die, den: by the noun, each
/// as Nominativ, Akkusativ, Dativ.
const _declined = [
  'der den dem, die die der, das das dem, die die den',
  'dieser diesen diesem, diese diese dieser, dieses dieses diesem, '
      'diese diese diesen',
  'jeder jeden jedem, jede jede jeder, jedes jedes jedem',
  'welcher welchen welchem, welche welche welcher, welches welches welchem, '
      'welche welche welchen',
  'ein einen einem, eine eine einer, ein ein einem',
  'kein keinen keinem, keine keine keiner, kein kein keinem, '
      'keine keine keinen',
  'mein meinen meinem, meine meine meiner, mein mein meinem, '
      'meine meine meinen',
  'dein deinen deinem, deine deine deiner, dein dein deinem, '
      'deine deine deinen',
  'sein seinen seinem, seine seine seiner, sein sein seinem, '
      'seine seine seinen',
  'ihr ihren ihrem, ihre ihre ihrer, ihr ihr ihrem, ihre ihre ihren',
  'unser unseren unserem, unsere unsere unserer, unser unser unserem, '
      'unsere unsere unseren',
  'euer euren eurem, eure eure eurer, euer euer eurem, eure eure euren',
];
const _pronouns = [
  'ich mich mir', 'du dich dir', 'er ihn ihm', 'es es ihm', 'sie sie ihr', //
  'wir uns uns', 'ihr euch euch', 'sie sie ihnen', 'Sie Sie Ihnen',
];

/// ich, du, er, wir, ihr, sie.
final _verbs = [
  'bin bist ist sind seid sind', 'war warst war waren wart waren', //
  'habe hast hat haben habt haben',
  'hatte hattest hatte hatten hattet hatten',
  'hätte hättest hätte hätten hättet hätten',
  'kann kannst kann können könnt können',
  'konnte konntest konnte konnten konntet konnten',
  'könnte könntest könnte könnten könntet könnten',
  'muss musst muss müssen müsst müssen',
  'musste musstest musste mussten musstet mussten',
  'will willst will wollen wollt wollen',
  'wollte wolltest wollte wollten wolltet wollten',
  'soll sollst soll sollen sollt sollen',
  'darf darfst darf dürfen dürft dürfen',
  'durfte durftest durfte durften durftet durften',
  'mag magst mag mögen mögt mögen',
  'möchte möchtest möchte möchten möchtet möchten',
  'esse isst isst essen esst essen', 'fahre fährst fährt fahren fahrt fahren',
  'falle fällst fällt fallen fallt fallen',
  'gefalle gefällst gefällt gefallen gefallt gefallen',
  'fange fängst fängt fangen fangt fangen',
  'gebe gibst gibt geben gebt geben', 'halte hältst hält halten haltet halten',
  'lade lädst lädt laden ladet laden', 'lese liest liest lesen lest lesen',
  'nehme nimmst nimmt nehmen nehmt nehmen',
  'schlafe schläfst schläft schlafen schlaft schlafen',
  'sehe siehst sieht sehen seht sehen',
  'spreche sprichst spricht sprechen sprecht sprechen',
  'verspreche versprichst verspricht versprechen versprecht versprechen',
  'trage trägst trägt tragen tragt tragen',
  'vergesse vergisst vergisst vergessen vergesst vergessen',
  'verlasse verlässt verlässt verlassen verlasst verlassen',
  'vermisse vermisst vermisst vermissen vermisst vermissen',
  'arbeite arbeitest arbeitet arbeiten arbeitet arbeiten',
  'koste kostest kostet kosten kostet kosten',
  'warte wartest wartet warten wartet warten',
  for (final stem in [
    'bestell', 'brauch', 'denk', 'geh', 'hör', 'kenn', 'koch', 'komm', 'leb', //
    'lieb', 'mach', 'sag', 'schreib', 'spiel', 'steh', 'besteh', 'studier',
    'trink', 'verdien',
  ])
    '${stem}e ${stem}st ${stem}t ${stem}en ${stem}t ${stem}en',
];

/// du, ihr, Sie.
const _requests = [
  'geh geht gehen', 'hör hört hören', 'iss esst essen', 'lies lest lesen', //
  'nimm nehmt nehmen', 'öffne öffnet öffnen', 'spiel spielt spielen',
  'sprich sprecht sprechen', 'steh steht stehen', 'trink trinkt trinken',
  'vergiss vergesst vergessen', 'warte wartet warten',
];

const _nouns = {
  'der':
      'Abend Anwalt Anzug Apfel Arzt Bericht Brief Bruder Bus Bäcker Fehler '
      'Film Fisch Flug Fluss Freund Hund Hut Kaffee Käse Kühlschrank Lehrer '
      'Löffel Monat Mond Ofen Park Parkplatz Plan Regenschirm Salat Schirm '
      'Schreibtisch Sommer Spiegel Supermarkt Tag Taxifahrer Tee Tisch Traum '
      'Vater Wagen Weg Wein Winter Zucker Zug',
  'die':
      'Adresse Antwort Arbeit Familie Feier Flasche Frage Frau Freundin '
      'Gitarre Hilfe Hochzeit Karte Katze Küche Lösung Milch Mutter Oma Pause '
      'Person Pizza Polizei Post Schuld Schule Schwester Sprache Stadt Suppe '
      'Tasse Toilette Tür Türkei Wahrheit Wand Wäsche Wohnung Zeit',
  'das':
      'Auto Bett Bier Boot Brot Buch Doppelzimmer Ei Fahrrad Flugzeug Fenster '
      'Französisch Geld Geschenk Gesicht Glas Handtuch Handy Haus Hotel Kind '
      'Land Lied Messer Picknick Problem Rad Restaurant Salz Spiel Wasser Wort '
      'Zimmer',
};

/// Where the sentence alone says the case, what stands in the nominative; all
/// else there is accusative.
const _subjects = {
  'ihr Bruder', 'unser Haus', 'welcher Bus', 'keine Frau', 'kein Wasser', //
  'kein Arzt', 'mein Freund', 'deine Mutter', 'sein Traum', 'unser Auto',
  'dieser Anzug',
};
const _cases = ['Nominativ', 'Akkusativ', 'Dativ'];
const _genders = ['der', 'die', 'das'];

/// The case [step]'s gap has, as its rule, a preposition before it, its reason or
/// the list above say.
int _caseOf(String rule, GapStep step, String noun) {
  final before = sentenceWords(step.sentence.split('___').first).lastOrNull;
  switch (before?.toLowerCase()) {
    case 'aus' || 'bei' || 'mit' || 'nach' || 'seit' || 'von' || 'zu':
      return 2;
    case 'durch' || 'für' || 'gegen' || 'ohne' || 'um':
      return 1;
  }
  switch (rule) {
    case 'case.dative_verb':
      return 2;
    case 'case.accusative' || 'phrase.es_gibt':
      return 1;
    case 'gender.noun':
      return 0;
    case 'case.two_way_preposition':
      return step.show!.de.contains('Akkusativ') ? 1 : 2;
  }
  return _subjects.contains('${step.options.first.toLowerCase()} $noun')
      ? 0
      : 1;
}

/// Whom [label] names, as places in [_verbs].
Set<int> _whom(String label) => {
  for (final one
      in label
          .replaceAll('sie, Sie', 'they')
          .replaceAll('er, sie', 'er')
          .split(', '))
    const {'ich': 0, 'du': 1, 'er': 2, 'wir': 3, 'ihr': 4, 'they': 5}[one]!,
};

/// What is wrong with [row], for [chosen] in [step]'s gap; null: nothing.
String? _faultOf(FormRow row, String rule, GapStep step, String chosen) {
  final forms = [for (final c in row.cells) c.form];
  final answer = step.options.first;
  String low(String s) => row.kind == FormKind.kase ? s : s.toLowerCase();
  if (forms.length != 3) return 'not three';
  if (forms[row.right].toLowerCase() != answer.toLowerCase()) return 'right';
  final picked = {
    for (final (i, form) in forms.indexed)
      if (low(form) == low(chosen) || form == chosen.toLowerCase()) i,
  };
  if (row.picked.isEmpty || row.picked.contains(row.right)) return 'picked';
  if (picked.difference(row.picked).difference({row.right}).isNotEmpty ||
      row.picked.difference(picked).isNotEmpty) {
    return 'picked ${row.picked}, not $picked';
  }
  final all = forms.join(' ');
  if (row.kind == FormKind.person) {
    if (rule == 'conjugation.imperative') {
      if (row.cells.map((c) => c.label).join(' ') != 'du ihr Sie') {
        return 'whom';
      }
      return _requests.contains(all) ? null : 'no request';
    }
    final told = [for (final c in row.cells) _whom(c.label)];
    if (told.expand((t) => t).toSet().length !=
        told.fold(0, (n, t) => n + t.length)) {
      return 'the same person twice';
    }
    final verb = _verbs.map((v) => v.split(' ')).where((six) {
      for (final (i, form) in forms.indexed) {
        final whose = {
          for (final (p, f) in six.indexed)
            if (f == form) p,
        };
        if (whose.length != told[i].length || !whose.containsAll(told[i])) {
          return false;
        }
      }
      return true;
    });
    if (verb.isEmpty) return 'no such verb';
    // (Whom the sentence itself names, beside its verb.)
    final clause = step.sentence
        .split(',')
        .firstWhere((s) => s.contains('___'));
    final named = {
      for (final w in sentenceWords(clause))
        ?const {'ich': 0, 'du': 1, 'er': 2, 'es': 2, 'wir': 3}[bareWord(w)
            .toLowerCase()],
    };
    return named.length == 1 && !told[row.right].contains(named.single)
        ? 'another person'
        : null;
  }
  final next = sentenceWords(step.sentence.split('___').last).firstOrNull;
  final noun = bareWord(next ?? '');
  final one = [
    for (final MapEntry(key: article, value: nouns) in _nouns.entries)
      if (nouns.split(' ').contains(noun)) article,
  ].firstOrNull;
  if (row.kind == FormKind.kase &&
      _pronouns.contains(all) &&
      answer != 'der' &&
      answer != 'die') {
    if (row.cells.map((c) => c.label).join(' ') != _cases.join(' ')) {
      return 'labels';
    }
    // (Where it is two cases, the exercise's own rule names the one.)
    final named = [
      for (final (i, kase) in _cases.indexed)
        if (step.show!.de.contains(kase)) i,
    ];
    return forms.where((f) => f == answer).length == 1 ||
            named.length == 1 && named.single == row.right
        ? null
        : 'two cases';
  }
  if (one == null) return 'whose gender is $noun?';
  final gender = _genders.indexOf(one), kase = _caseOf(rule, step, noun);
  final tables = [
    for (final d in _declined)
      [for (final column in d.split(', ')) column.split(' ')],
  ];
  if (row.kind == FormKind.kase) {
    if (row.cells.map((c) => c.label).join(' ') != _cases.join(' ')) {
      return 'labels';
    }
    if (row.right != kase) return 'it is ${_cases[kase]}';
    return tables.any((t) => t[gender].join(' ') == all) ? null : 'no such row';
  }
  if (row.cells.map((c) => '${c.label} ${c.article}').join(' ') !=
      'der der die die das das') {
    return 'labels';
  }
  if (row.right != gender) return 'it is $one $noun';
  return tables.any(
        (t) => [for (final g in t.take(3)) g[kase]].join(' ') == all,
      )
      ? null
      : 'no such row';
}

FormRow? _rowOf(String rule, GapStep step, String? chosen) => FormRow.of(
  rule: rule,
  answer: step.options.first,
  chosen: chosen,
  sentence: step.sentence,
  options: step.options,
  show: step.show,
);

bool _sameWord(String rule, GapStep step, String chosen) => FormRow.sameWord(
  rule: rule,
  answer: step.options.first,
  chosen: chosen,
  sentence: step.sentence,
  options: step.options,
  show: step.show,
);

void main() {
  final live = {
    for (final card in fixtureStages().cards)
      card.key: [...card.exercises.whereType<GapStep>()],
  }..removeWhere((_, steps) => steps.isEmpty);

  /// Every wrong option of [all] has a row that is right, or none; and one says
  /// what the reason over it says. How many there are of each kind.
  Map<FormKind?, int> check(Map<String, List<GapStep>> all) {
    final count = <FormKind?, int>{};
    for (final MapEntry(key: rule, value: steps) in all.entries) {
      for (final step in steps) {
        for (final chosen in step.options.skip(1)) {
          final why = '$rule: ${step.sentence} $chosen';
          final row = _rowOf(rule, step, chosen);
          count[row?.kind] = (count[row?.kind] ?? 0) + 1;
          if (row == null) continue;
          expect(_faultOf(row, rule, step, chosen), isNull, reason: why);
          expect(_sameWord(rule, step, chosen), isTrue, reason: why);
          final reason = WhyWrong.word(
            rule: rule,
            answer: step.options.first,
            chosen: chosen,
            sentence: step.sentence,
            options: step.options,
            show: step.show,
          )?.de;
          final said = {
            for (final (i, kase) in _cases.indexed)
              if (reason?.contains(kase) ?? false) i,
          };
          expect(
            said.difference({...row.picked, row.right}),
            isEmpty,
            reason: '$why: $reason',
          );
          if (row.kind != FormKind.kase) {
            expect(said, isEmpty, reason: '$why: $reason');
          }
        }
        // Not known: the same forms as after one of the wrong ones, without a
        // mark; or none, where none has any.
        final rows = [
          for (final chosen in step.options.skip(1))
            ?_rowOf(rule, step, chosen),
        ];
        final unsure = _rowOf(rule, step, null);
        expect(unsure?.cells, rows.firstOrNull?.cells);
        expect(unsure?.right, rows.firstOrNull?.right);
        expect(unsure?.picked ?? const {}, isEmpty);
      }
    }
    return count;
  }

  test('every wrong option on the live cards is a form of the right word, with '
      'its row or without, or another word', () {
    expect(live.keys.toSet(), _cards.keys.toSet());
    for (final MapEntry(key: rule, value: steps) in live.entries) {
      expect(
        [
          for (final step in steps)
            '${step.options.first}: ${[for (final chosen in step.options.skip(1)) '$chosen ${switch (_rowOf(rule, step, chosen)?.kind) {
                FormKind.kase => 'c',
                FormKind.gender => 'g',
                FormKind.person => 'p',
                null => _sameWord(rule, step, chosen) ? '~' : '-',
              }}'].join(', ')}',
        ]..sort(),
        _cards[rule]!.split(' | ')..sort(),
        reason: rule,
      );
    }
  });

  test('its row on the live cards is the right one', () {
    expect(check(live), {
      FormKind.kase: 42,
      FormKind.gender: 25,
      FormKind.person: 36,
      null: 145,
    });
  });

  test('and in the delivery', () {
    final all = <String, List<GapStep>>{};
    for (final level in [TopicLevel.a0, TopicLevel.a1, TopicLevel.a2]) {
      for (final MapEntry(key: rule, value: items) in practiceAt(
        level,
      ).entries) {
        (all[rule] ??= []).addAll([
          for (final item in items)
            ?switch (item.step) {
              final GapStep gap => gap,
              _ => null,
            },
        ]);
      }
    }
    final count = check(all);
    expect(count[FormKind.kase], greaterThanOrEqualTo(200));
    expect(count[FormKind.gender], greaterThanOrEqualTo(80));
    expect(count[FormKind.person], greaterThanOrEqualTo(330));
  }, skip: skipped);

  test('der, die, das: a noun\'s own article, and the one that was picked', () {
    final row = FormRow.articles(answer: 'das', chosen: 'der');
    expect(
      [for (final c in row.cells) (c.form, c.article)],
      [('der', 'der'), ('die', 'die'), ('das', 'das')],
    );
    expect(row.right, 2);
    expect(row.picked, {0});
    expect(FormRow.articles(answer: 'das').picked, isEmpty);
  });

  test('a form that stands in two of the three is marked in both', () {
    final row = FormRow.of(
      rule: 'case.dative_preposition',
      answer: 'dem',
      chosen: 'das',
      sentence: 'Er fährt mit ___ Fahrrad.',
      options: ['dem', 'das', 'den'],
      show: const RuleShow(
        sign: RuleSign.link,
        words: [
          ShownWord(at: 2, word: 'mit'),
          ShownWord(at: 3, word: 'd[em]'),
        ],
        de: 'mit + Dativ: das Fahrrad, mit dem Fahrrad',
        en: '',
      ),
    )!;
    expect('${row.cells}', '[Nominativ: das, Akkusativ: das, Dativ: dem]');
    expect(row.right, 2);
    expect(row.picked, {0, 1});
  });
}
