// "Satzbahn" (2026-12-23): one word of a sentence is loose. Which one it is,
// where it can go, how each place counts, what a wrong one says, and which
// sentences are left out because the word has a second right place.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/loose_word.dart';
import 'package:german_tutor_mobile/grammar/round_line.dart';
import 'package:german_tutor_mobile/grammar/scene.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/review/review_scheduler.dart' show Recall;

import 'loose_word_fits.dart';
import 'rule_line.dart';

const _verbFinal = 'word_order.verb_final';
const _verbSecond = 'word_order.verb_second';
const _verbAtEnd = 'word_order.second_verb_end';
const _perfect = 'tense.perfekt_auxiliary';

LooseWord? ask(
  String sentence,
  List<String> words, {
  String rule = _verbAtEnd,
  String means = 'What it means.',
}) => LooseWord.of(order(sentence, words, means: means), rule: rule);

/// What each place makes: "=" right, "~" nearly, "x" wrong.
List<String> laid(LooseWord? ask) => [
  for (final place in ask!.places)
    '${switch (place.counts) {
      Recall.knew => '=',
      Recall.nearly => '~',
      Recall.notYet => 'x',
    }} ${place.sentence}',
];

/// What a wrong place says, by the sentence it makes.
String whyOf(LooseWord? ask, String sentence) =>
    ask!.places.singleWhere((p) => p.sentence == sentence).why!.de;

void main() {
  group('on the live cards', () {
    final cards =
        (jsonDecode(File('test/pieces/grammar_v2.json').readAsStringSync())
                as Map<String, dynamic>)['cards']
            as List;
    final asked = <String, List<(LooseWord, RoundLine)>>{};
    for (final card in cards.cast<Map<String, dynamic>>()) {
      final rule = card['key'] as String;
      for (final e in card['exercises'] as List) {
        final step = Pieces.parse(e as Map<String, dynamic>);
        if (LooseWord.of(step, rule: rule) case final ask?) {
          (asked[rule] ??= []).add((ask, RoundLine.of(step: step, rule: rule)));
        }
      }
    }
    final all = asked.values.expand((asks) => asks);

    test('39 exercises of 11 rules can be asked so', () {
      expect(
        {for (final MapEntry(:key, :value) in asked.entries) key: value.length},
        {
          'word_order.verb_second': 4,
          // ("Woher kommst du?" is too short.)
          'word_order.question': 2,
          'word_order.second_verb_end': 4,
          'word_order.verb_final': 4,
          'conjugation.modal': 4,
          'separable.prefix': 4,
          'tense.perfekt_auxiliary': 4,
          'tense.modal_past': 4,
          'tense.choice': 1,
          'connector.main': 4,
          'connector.adverb': 4,
        },
      );
    });

    testWidgets(
      'all of them fit a small phone at large text',
      (tester) =>
          everyLooseWordFits(tester, all.map((one) => one.$1), help: true),
    );

    test('the finished sentence is the exercise\'s own, with its rule', () {
      for (final (ask, line) in all) {
        expect(ask.sentence, line.text);
        expect(ask.show!.de, line.show!.de);
        expect(ask.show!.words, hasLength(line.show!.words.length));
        expect(ask.en, line.en);
        expect(ask.placeAt(ask.at).counts, Recall.knew);
      }
    });

    test('each place makes another sentence out of the same words, with one '
        'capital more or less; one is right, and a wrong one says where', () {
      List<String> sorted(String sentence) => [
        for (final word in sentenceWords(sentence))
          bareWord(word).toLowerCase(),
      ]..sort();
      for (final (ask, _) in all) {
        expect(ask.others.length, greaterThanOrEqualTo(LooseWord.least));
        final made = [for (final place in ask.places) place.sentence];
        expect(made.toSet(), hasLength(made.length), reason: ask.sentence);
        for (final place in ask.places) {
          expect(sorted(place.sentence), sorted(ask.sentence));
          expect(place.sentence, matches(RegExp('^[A-ZÄÖÜ].*[.?!]\$')));
          expect(place.why != null, place.counts == Recall.notYet);
        }
        expect(
          ask.places.where((p) => p.counts == Recall.knew),
          hasLength(1),
          reason: ask.sentence,
        );
        expect(
          ask.places.where((p) => p.counts == Recall.notYet),
          isNotEmpty,
          reason: ask.sentence,
        );
      }
    });
  });

  group('which word is loose', () {
    test('the last one of a bracket', () {
      final loose = ask('Er soll morgen nicht fahren.', ['soll', 'fahren'])!;
      expect(loose.word, 'fahren');
      expect(loose.others, ['er', 'soll', 'morgen', 'nicht']);
      expect(loose.at, 4);
      expect(loose.asks, 'Wohin kommt „fahren“?');
      expect(loose.asksEn, 'Where does “fahren” go?');
    });

    test('the one in second place, and the one at the end', () {
      expect(
        ask('Heute spielen wir im Garten.', [
          'Heute=1',
          'spielen=2',
        ], rule: _verbSecond)!.word,
        'spielen',
      );
      expect(
        ask('Er schläft, weil er krank ist.', [
          'weil=0',
          'ist=Ende',
        ], rule: _verbFinal)!.word,
        'ist',
      );
    });

    test('not the one in first place: people also say "Du malst Bilder?"', () {
      expect(
        ask('Malst du gerne kleine Bilder?', [
          'Malst=1',
          'du',
        ], rule: 'word_order.question'),
        isNull,
      );
    });

    test('never of "nicht_position"', () {
      expect(
        ask('Ich kaufe das Auto nicht.', [
          'nicht=Ende',
        ], rule: 'negation.nicht_position'),
        isNull,
      );
    });

    test('not where the sign is about something else', () {
      expect(
        LooseWord.of(
          line('Ich helfe meinem Bruder heute.', ['helfe', 'mein[em]']),
          rule: 'case.dative_verb',
        ),
        isNull,
      );
    });

    test('three other words are left, at least', () {
      expect(ask('Wir müssen gehen.', ['müssen', 'gehen']), isNull);
      expect(ask('Wir müssen jetzt gehen.', ['müssen', 'gehen']), isNotNull);
    });
  });

  group('where it can go', () {
    test('anywhere in its own clause, and not outside it', () {
      expect(
        laid(
          ask('Er schläft, weil er krank ist.', [
            'weil=0',
            'ist=Ende',
          ], rule: _verbFinal),
        ),
        [
          'x Er schläft, ist weil er krank.',
          'x Er schläft, weil ist er krank.',
          'x Er schläft, weil er ist krank.',
          '= Er schläft, weil er krank ist.',
        ],
      );
    });

    test('the comma after its clause goes with the clause\'s end', () {
      expect(
        laid(
          ask('Weil er krank ist, bleibt er im Bett.', [
            'Weil=0',
            'ist=Ende',
          ], rule: _verbFinal),
        ),
        [
          'x Ist weil er krank, bleibt er im Bett.',
          'x Weil ist er krank, bleibt er im Bett.',
          'x Weil er ist krank, bleibt er im Bett.',
          '= Weil er krank ist, bleibt er im Bett.',
        ],
      );
    });

    test('the capital letter and the full stop go with the place', () {
      expect(
        laid(
          ask('Heute spielen wir im Garten.', [
            'Heute=1',
            'spielen=2',
          ], rule: _verbSecond),
        ),
        [
          'x Spielen heute wir im Garten.',
          '= Heute spielen wir im Garten.',
          'x Heute wir spielen im Garten.',
          'x Heute wir im spielen Garten.',
          'x Heute wir im Garten spielen.',
        ],
      );
    });
  });

  group('the first word, further inside', () {
    String inside(
      String sentence, {
      List<String>? words,
      String means = 'What it means.',
    }) {
      final all = [for (final w in sentenceWords(sentence)) bareWord(w)];
      return ask(
        sentence,
        words ?? [all[1], all.last],
        means: means,
      )!.others.first;
    }

    test('is small', () {
      for (final (sentence, first) in [
        ('Wir müssen jetzt gehen.', 'wir'),
        ('Mein Bruder soll morgen kochen.', 'mein'),
        ('Leider kann ich nicht kommen.', 'leider'),
        ('Morgen kann ich nicht kommen.', 'morgen'),
        ('Im Sommer kann man hier baden.', 'im'),
        ('Warum willst du nicht kommen?', 'warum'),
        ('Könnt ihr mir bitte helfen?', 'könnt'),
        ('Frisches Brot kann ich selbst backen.', 'frisches'),
      ]) {
        expect(inside(sentence), first, reason: sentence);
      }
    });

    test('and big, where it is a noun or a name', () {
      expect(inside('Paul muss heute lange arbeiten.'), 'Paul');
      expect(inside('Kinder dürfen hier nicht spielen.'), 'Kinder');
    });

    test('"Sie" is big where it means "you"', () {
      expect(
        inside('Sie müssen hier warten.', means: 'You have to wait here.'),
        'Sie',
      );
      expect(
        inside('Sie müssen hier warten.', means: 'They have to wait here.'),
        'sie',
      );
    });
  });

  group('how it counts', () {
    test('what people say as well is nearly right: only a phrase with a '
        'preposition is left behind the word', () {
      expect(
        laid(
          ask('Wir sind mit dem Rad gekommen.', [
            'sind',
            'gekommen',
          ], rule: _perfect),
        ),
        [
          'x Gekommen wir sind mit dem Rad.',
          'x Wir gekommen sind mit dem Rad.',
          '~ Wir sind gekommen mit dem Rad.',
          'x Wir sind mit gekommen dem Rad.',
          'x Wir sind mit dem gekommen Rad.',
          '= Wir sind mit dem Rad gekommen.',
        ],
      );
    });

    test('two of them, or one with a number, too; not one with "zu viel"', () {
      String nearly(String sentence, List<String> words) =>
          laid(ask(sentence, words, rule: _perfect))
              .where((s) => s.startsWith('~'))
              .join(' ');
      expect(
        nearly('Er ist am Montag nach Rom geflogen.', ['ist', 'geflogen']),
        '~ Er ist geflogen am Montag nach Rom. '
        '~ Er ist am Montag geflogen nach Rom.',
      );
      expect(
        nearly('Wir haben um neun gegessen.', ['haben', 'gegessen']),
        '~ Wir haben gegessen um neun.',
      );
      expect(
        nearly('Ich habe zu viel gegessen.', ['habe', 'gegessen']),
        isEmpty,
      );
    });

    test('a word in front of the verb is, too, where the sentence doesn\'t '
        'begin with who it is about', () {
      expect(
        laid(ask('Hier kann man gut essen.', ['kann', 'essen'])),
        contains('~ Hier essen kann man gut.'),
      );
      expect(
        laid(ask('Man kann hier gut essen.', ['kann', 'essen'])),
        contains('x Man essen kann hier gut.'),
      );
    });

    test('and one that opens a question', () {
      expect(
        laid(ask('Willst du mit uns essen?', ['Willst', 'essen'])),
        contains('~ Essen willst du mit uns?'),
      );
    });

    test('a verb\'s prefix is only right at the end', () {
      expect(
        laid(
          ask('Morgen steht er früh auf.', [
            'steht',
            'auf',
          ], rule: 'separable.prefix'),
        ),
        [
          'x Auf morgen steht er früh.',
          'x Morgen auf steht er früh.',
          'x Morgen steht auf er früh.',
          'x Morgen steht er auf früh.',
          '= Morgen steht er früh auf.',
        ],
      );
    });

    test('"trotzdem" with the verb at the end: some say it', () {
      final some = laid(
        ask('Es regnet, trotzdem gehen wir raus.', [
          'trotzdem=1',
          'gehen=2',
        ], rule: 'connector.adverb'),
      );
      expect(some.last, '~ Es regnet, trotzdem wir raus gehen.');
      expect(some.where((s) => s.startsWith('x')), isNotEmpty);
    });
  });

  group('what a wrong place says', () {
    late final fahren = ask('Er soll morgen nicht fahren.', ['soll', 'fahren']);

    test('right after which word', () {
      expect(
        whyOf(fahren, 'Er soll fahren morgen nicht.'),
        '„fahren“ steht hier direkt nach „soll“.',
      );
      expect(
        fahren!.placeAt(2).why!.en,
        '“fahren” comes right after “soll” here.',
      );
    });

    test('at the beginning', () {
      expect(
        whyOf(fahren, 'Fahren er soll morgen nicht.'),
        '„fahren“ steht hier am Anfang.',
      );
      expect(
        fahren!.placeAt(0).why!.en,
        '“fahren” stands at the beginning here.',
      );
    });

    test('at the end; but only of the whole sentence', () {
      final spielen = ask('Heute spielen wir im Garten.', [
        'Heute=1',
        'spielen=2',
      ], rule: _verbSecond);
      expect(
        whyOf(spielen, 'Heute wir im Garten spielen.'),
        '„spielen“ steht hier am Ende.',
      );
      expect(spielen!.places.last.why!.en, '“spielen” stands at the end here.');
      final bin = ask('Weil ich heute krank bin, bleibe ich im Bett.', [
        'Weil=0',
        'bin=Ende',
      ], rule: _verbFinal);
      expect(
        whyOf(bin, 'Weil ich heute bin krank, bleibe ich im Bett.'),
        '„bin“ steht hier direkt nach „heute“.',
      );
    });
  });

  group('what isn\'t asked: the word has a second right place', () {
    void never(String what, String sentence, List<String> words, String rule) =>
        test(what, () => expect(ask(sentence, words, rule: rule), isNull));

    never(
      '"und" after a clause that doesn\'t begin with who',
      'Am Abend lese ich, und ich höre Musik.',
      ['und=0', 'ich=1', 'höre=2'],
      'connector.main',
    );
    never(
      'something joined, which may come after the last verb',
      'Ich habe gestern Brot und Käse gekauft.',
      ['habe', 'gekauft'],
      _perfect,
    );
    never('something compared', 'Er soll besser als sein Bruder kochen.', [
      'soll',
      'kochen',
    ], _verbAtEnd);
    never(
      'a word that isn\'t the last of its clause',
      'Ich weiß, dass er kommen will.',
      ['dass=0', 'kommen=Ende'],
      _verbFinal,
    );

    test('but "und" is, after one that does', () {
      expect(
        ask('Ich lese viel, und ich höre Musik.', [
          'und=0',
          'ich=1',
          'höre=2',
        ], rule: 'connector.main'),
        isNotNull,
      );
    });
  });

  group('the sentence before', () {
    String was(LooseWord? ask) => ask!.before!.words
        .map((w) => w.other == null ? '[${w.text}]' : w.text)
        .join(' ');
    String added(LooseWord? ask) => ask!.others[ask.before!.added];

    test('a new word takes the verb\'s place', () {
      final kann = LooseWord.of(
        change(
          'Ich esse heute nichts.',
          'Ich kann heute nichts essen.',
          ['kann', 'essen'],
          same: {'esse': 'v', 'essen': 'v'},
        ),
        rule: _verbAtEnd,
      );
      expect(was(kann), 'Ich [esse] heute nichts.');
      expect(added(kann), 'kann');
      expect(kann!.asks, 'Sag es mit „kann“. Wohin kommt „essen“?');
      expect(kann.asksEn, 'Say it with kann. Where does “essen” go?');
    });

    test('or another one does, and the verb has to go', () {
      final weil = LooseWord.of(
        change(
          'Er schläft, denn er ist krank.',
          'Er schläft, weil er krank ist.',
          ['weil=0', 'ist=Ende'],
          same: {'denn': 'c', 'weil': 'c'},
        ),
        rule: _verbFinal,
      );
      expect(was(weil), 'Er schläft, denn er [ist] krank.');
      expect(added(weil), 'weil');
      expect(laid(weil).last, '= Er schläft, weil er krank ist.');
    });

    test('where more happens than that, it is asked right away', () {
      for (final (from, to) in [
        // Two words are new.
        ('Ich esse heute.', 'Ich kann heute nichts essen.'),
        // Another word goes elsewhere, too.
        ('Heute esse ich nichts.', 'Ich kann heute nichts essen.'),
      ]) {
        final loose = LooseWord.of(
          change(
            from,
            to,
            ['kann', 'essen'],
            same: {'esse': 'v', 'essen': 'v'},
          ),
          rule: _verbAtEnd,
        );
        expect(loose!.before, isNull, reason: from);
        expect(loose.asks, 'Wohin kommt „essen“?');
      }
    });
  });

  group('a sentence of the learner\'s own', () {
    LooseWord? own(String said, String correct) =>
        LooseWord.ofOwn(said: said, correct: correct);

    test('is asked where only one word stood wrong', () {
      final ask = own(
        'Weil ich bin erkältet, gehe ich nicht raus.',
        'Weil ich erkältet bin, gehe ich nicht raus.',
      )!;
      expect(ask.word, 'bin');
      expect(ask.show, isNull);
      expect(ask.sentence, 'Weil ich erkältet bin, gehe ich nicht raus.');
    });

    test('and of what they put there only that is wrong: of the rest nobody '
        'knows', () {
      expect(
        laid(own('Ich habe gegessen heute.', 'Ich habe heute gegessen.')),
        [
          '~ Gegessen ich habe heute.',
          '~ Ich gegessen habe heute.',
          'x Ich habe gegessen heute.',
          '= Ich habe heute gegessen.',
        ],
      );
    });

    test('of two neighbours the verb is the loose one', () {
      final ask = own(
        'Heute ich bleibe im Bett.',
        'Heute bleibe ich im Bett.',
      )!;
      expect(ask.word, 'bleibe');
      expect(whyOf(ask, 'Heute ich bleibe im Bett.'), contains('„ich“'));
      expect(ask.places.first.sentence, 'Bleibe heute ich im Bett.');
    });

    test('its first word is written small as the learner wrote it', () {
      final ask = own(
        'Du bleibst heute im Bett?',
        'Bleibst du heute im Bett?',
      )!;
      expect(ask.word, 'bleibst');
      expect(ask.places[1].sentence, 'Du bleibst heute im Bett?');
      expect(ask.placeAt(0).counts, Recall.knew);
    });

    test('never with "nicht" or "gern" as the loose one, nor with a word that '
        'is wrong, too long a way, or too few', () {
      expect(
        own('Sie tanzt nicht heute.', 'Sie tanzt heute nicht.')?.word,
        isNot('nicht'),
      );
      expect(
        own('Ich gern trinke Tee.', 'Ich trinke gern Tee.')?.word,
        isNot('gern'),
      );
      expect(own('Ich habe ein Bruder.', 'Ich habe einen Bruder.'), isNull);
      expect(own('Ich habe Hunger.', 'Ich habe Hunger.'), isNull);
      expect(own('Ich esse.', 'Esse ich.'), isNull);
      expect(
        own(
          'Ich gehe heute nach Hause früh.',
          'Früh gehe ich heute nach Hause.',
        ),
        isNull,
      );
    });
  });
}
