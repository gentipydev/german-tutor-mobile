import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/cheatsheet/level_cheat_sheet.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';

// Today's Spickzettel: the items for each level. They were the warm-up's
// (2026-12-16) until the page of tiles before a call went (2026-12-17):
// what only that page used (Mut, So geht's, Probe, a choice of first
// sentences, its shapes and the line for the tutor) is no longer here, and
// neither are its tests.
void main() {
  const source = LevelCheatSheet();

  CheatSheetLearner learner(
    CefrLevel level, {
    String? name = 'Ana',
    String tutor = 'Emma',
    bool formal = false,
    int? picked,
  }) => CheatSheetLearner(
    level: level,
    tutorName: tutor,
    name: name,
    formal: formal,
    pickedFirstLine: picked,
  );

  CheatSheetPlan plan(CefrLevel level, {bool formal = false}) =>
      source.planFor(learner(level, formal: formal));

  List<Type> kinds(CheatSheetPlan p) => [
    for (final i in p.items) i.runtimeType,
  ];

  group('the set for every level', () {
    test('A0: English shown, on by default', () {
      final p = plan(CefrLevel.a0);
      expect(p.english, SheetEnglish.shown);
      expect(p.english.onFront, isTrue);
      expect(p.help, isTrue);
      expect(kinds(p), [FirstLineItem, LifelinesItem, WordItem, WordItem]);
      final words = p.items.whereType<WordItem>();
      expect(words.map((w) => '${w.article} ${w.word.de}'), [
        'der Name',
        'die Familie',
      ]);
      // German and English both on every tile: nothing needs a tap.
      for (final item in p.items) {
        expect(_english(item), isNotEmpty, reason: item.id);
      }
    });

    test('A1: English small', () {
      final p = plan(CefrLevel.a1);
      expect(p.english, SheetEnglish.small);
      expect(p.help, isTrue);
      expect(kinds(p), [FirstLineItem, LifelinesItem, WordItem, PhraseItem]);
    });

    test('A2: English on tap', () {
      final p = plan(CefrLevel.a2);
      expect(p.english, SheetEnglish.onTap);
      expect(p.help, isFalse);
      expect(kinds(p), [FirstLineItem, LifelinesItem, PhraseItem, PatternItem]);
      final pattern = p.items.whereType<PatternItem>().single;
      expect(pattern.rule.de, 'weil: das Verb ans Ende');
      expect(pattern.example.de, endsWith('${pattern.moved}.'));
    });

    test('B1: English on tap, with Satzanfänge', () {
      final p = plan(CefrLevel.b1);
      expect(p.english, SheetEnglish.onTap);
      expect(kinds(p), [LifelinesItem, StartersItem, PatternItem]);
      final starters = p.items.whereType<StartersItem>().single;
      expect(starters.starters.map((s) => s.de), [
        'Ich finde, dass …',
        'Zum Beispiel …',
        'Außerdem …',
        'Aber …',
      ]);
      final pattern = p.items.whereType<PatternItem>().single;
      expect(pattern.example.de, endsWith('${pattern.moved}.'));
    });

    for (final level in [CefrLevel.b2, CefrLevel.c1]) {
      test('${level.code}: off by default, German only', () {
        final p = plan(level);
        expect(p.english, SheetEnglish.never);
        expect(source.onByDefault(learner(level)), isFalse);
        expect(p.items, hasLength(3));
        expect(p.items, everyElement(isA<ExpressionItem>()));
        expect(p.items.first.german.first, 'Es kommt darauf an.');
        expect(
          p.items.map((i) => i.german.first),
          contains('Einerseits …, andererseits …'),
        );
        for (final item in p.items) {
          expect(_english(item), isEmpty, reason: item.id);
        }
      });
    }

    test('on by default up to B1', () {
      for (final level in CefrLevel.values) {
        expect(
          source.onByDefault(learner(level)),
          level.index <= CefrLevel.b1.index,
          reason: level.code,
        );
        expect(
          LevelCheatSheet.onFor(level),
          source.onByDefault(learner(level)),
        );
      }
    });

    test('sheetFor gives the same plan at once, whatever the call is '
        'about', () async {
      final l = learner(CefrLevel.a1);
      final p = await source.sheetFor(l);
      expect(kinds(p), kinds(source.planFor(l)));
      final about = await source.sheetFor(l, topic: 'baecker');
      expect(about.sheet.map((i) => i.id), p.sheet.map((i) => i.id));
    });

    test('every item has its own id', () {
      for (final level in CefrLevel.values) {
        final ids = plan(level).items.map((i) => i.id).toList();
        expect(ids.toSet(), hasLength(ids.length), reason: level.code);
      }
    });

    test('nothing of the warm-up\'s page is left: no Mut, no So geht\'s, no '
        'Probe', () {
      for (final formal in [false, true]) {
        for (final level in CefrLevel.values) {
          final said = [
            for (final item in plan(level, formal: formal).items)
              ...item.german,
          ].join(' ');
          expect(said, isNot(contains('Keine Sorge')), reason: level.code);
          expect(said, isNot(contains('Einfach anfangen')), reason: level.code);
          expect(said, isNot(contains("Wie geht's?")), reason: level.code);
          expect(said, isNot(contains('Wochenende gemacht')));
        }
      }
    });
  });

  group('Erster Satz', () {
    test('both names in it', () {
      final line = plan(CefrLevel.a0).firstLine!;
      expect(line.line.de, 'Hallo Emma! Ich heiße Ana und ich lerne Deutsch.');
      expect(
        line.line.en,
        "Hello Emma! My name is Ana and I'm learning German.",
      );
      final nico = source.planFor(learner(CefrLevel.a0, tutor: 'Nico'));
      expect(nico.firstLine!.line.de, startsWith('Hallo Nico!'));
    });

    test('without a name, the tutor\'s alone', () {
      final p = source.planFor(learner(CefrLevel.a0, name: null));
      expect(p.firstLine!.line.de, 'Hallo Emma! Ich lerne Deutsch.');
      final word = p.items.whereType<WordItem>().first;
      expect(word.example.de, 'Mein Name ist …');
      for (final level in [CefrLevel.a1, CefrLevel.a2]) {
        for (final picked in [null, 0, 1, 2]) {
          final line = source
              .planFor(learner(level, name: null, picked: picked))
              .firstLine!
              .line;
          expect(line.de, startsWith('Hallo Emma! '));
          expect(line.de, isNot(contains('null')));
          expect(line.de, isNot(contains('Ich bin .')));
        }
      }
    });

    test('A1 and A2: one sentence, the first, with both names', () {
      for (final level in [CefrLevel.a1, CefrLevel.a2]) {
        final line = plan(level).firstLine!.line;
        expect(line.de, startsWith('Hallo Emma!'));
        expect(line.de, contains('Ana'));
        expect(line.en, contains('Ana'));
      }
      expect(
        plan(CefrLevel.a1).firstLine!.line.de,
        'Hallo Emma! Ich heiße Ana und ich lerne Deutsch.',
      );
    });

    test('the one a learner picked while the warm-up let them is still '
        'theirs', () {
      // The warm-up's page offered three at A1 and A2; the device kept the
      // pick, and the Spickzettel still shows it.
      final first = source.planFor(learner(CefrLevel.a1)).firstLine!.line;
      final second = source
          .planFor(learner(CefrLevel.a1, picked: 1))
          .firstLine!
          .line;
      final third = source
          .planFor(learner(CefrLevel.a1, picked: 2))
          .firstLine!
          .line;
      expect(second.de, 'Hallo Emma! Ich bin Ana. Ich spreche noch langsam.');
      expect(
        third.de,
        'Hallo Emma! Ich bin Ana. Heute möchte ich viel sprechen.',
      );
      expect({first.de, second.de, third.de}, hasLength(3));
      // A pick out of range (or at A0, which never had a choice): the
      // nearest there is.
      expect(
        source.planFor(learner(CefrLevel.a1, picked: 9)).firstLine!.line,
        third,
      );
      expect(
        source.planFor(learner(CefrLevel.a0, picked: 2)).firstLine!.line.de,
        'Hallo Emma! Ich heiße Ana und ich lerne Deutsch.',
      );
    });

    test('A2\'s "korrigieren" follows the Anrede', () {
      String third({required bool formal}) => source
          .planFor(learner(CefrLevel.a2, formal: formal, picked: 2))
          .firstLine!
          .line
          .de;
      expect(third(formal: false), endsWith('Bitte korrigiere meine Fehler.'));
      expect(
        third(formal: true),
        endsWith('Bitte korrigieren Sie meine Fehler.'),
      );
    });
  });

  group('Rettungssätze', () {
    List<String> lines(CefrLevel level) =>
        plan(level).lifelines!.lines.map((l) => l.de).toList();

    test('A0: three', () {
      expect(lines(CefrLevel.a0), [
        'Langsamer, bitte.',
        'Noch einmal, bitte.',
        'Ich verstehe nicht.',
      ]);
    });

    test('A1 adds "Was bedeutet …?"', () {
      expect(lines(CefrLevel.a1), hasLength(4));
      expect(lines(CefrLevel.a1).last, 'Was bedeutet …?');
    });

    test('A2: three, with "Wie sagt man … auf Deutsch?"', () {
      expect(lines(CefrLevel.a2), hasLength(3));
      expect(lines(CefrLevel.a2), contains('Wie sagt man … auf Deutsch?'));
    });

    test('B1: "Wie sagt man …?" and words to gain time', () {
      final l = plan(CefrLevel.b1).lifelines!;
      expect(l.lines.map((s) => s.de), ['Wie sagt man …?']);
      expect(l.gainTime.map((s) => s.de), [
        'Also …',
        'Moment, ich überlege.',
        'Wie soll ich sagen …',
      ]);
    });
  });

  group('the words', () {
    test('what the app says itself never says "du" or "Sie"', () {
      final pronoun = RegExp(r'\b(du|dich|dir|dein\w*|Sie|Ihnen|Ihr\w*)\b');
      for (final formal in [false, true]) {
        for (final level in CefrLevel.values) {
          for (final item in plan(level, formal: formal).items) {
            final own = switch (item) {
              FirstLineItem() => [item.back],
              LifelinesItem() => [item.back],
              _ => <Said>[],
            };
            for (final said in own) {
              expect(pronoun.hasMatch(said.de), isFalse, reason: said.de);
            }
          }
        }
      }
    });

    test('A0–A1: short enough to read aloud in one breath', () {
      for (final level in [CefrLevel.a0, CefrLevel.a1]) {
        for (final picked in [null, 1, 2]) {
          final p = source.planFor(learner(level, picked: picked));
          for (final item in p.items) {
            for (final de in item.german) {
              expect(de.length, lessThanOrEqualTo(60), reason: de);
            }
          }
        }
      }
    });

    test('every German line ends its sentence, or trails off on purpose', () {
      for (final level in CefrLevel.values) {
        for (final item in plan(level).items) {
          for (final de in item.german) {
            if (item is PatternItem && de == item.rule.de) continue;
            if (item is WordItem && !de.contains(' ', 4)) continue;
            expect(de, matches(RegExp(r'[.!?…“]$')), reason: de);
          }
        }
      }
    });
  });

  group('the plan', () {
    test('the sheet: Erster Satz, Rettungssätze, then the rest', () {
      final p = plan(CefrLevel.a1);
      final sheet = p.sheet;
      expect(sheet.first, isA<FirstLineItem>());
      expect(sheet[1], isA<LifelinesItem>());
      expect(sheet.skip(1).toSet(), {
        for (final item in p.items)
          if (item is! FirstLineItem) item,
      });
      expect(sheet, hasLength(p.items.length));
      // B1 has no first sentence: its lifelines come first.
      expect(plan(CefrLevel.b1).sheet.first, isA<LifelinesItem>());
    });

    test('what a call puts first comes before everything else (the seam '
        'for a Sprechzeit\'s phrases, and a learner\'s own words)', () {
      const phrases = [
        PhraseItem(
          phrase: Said('Ich hätte gern …', "I'd like …"),
          example: Said('Ich hätte gern zwei Brötchen.', "I'd like two rolls."),
        ),
        PhraseItem(
          phrase: Said('Was kostet das?', 'How much is that?'),
          example: Said('Was kostet das Brot?', 'How much is the bread?'),
        ),
      ];
      final base = plan(CefrLevel.a1);
      final p = base.withFirst(phrases);
      expect(p.sheet.take(2), phrases);
      expect(p.sheet.skip(2), base.sheet);
      expect(p.english, base.english);
      expect(p.items, base.items);
      // The level's own stay as they are.
      expect(base.sheet, hasLength(base.items.length));
      // Every tile its own id, the two phrases too.
      final ids = p.sheet.map((i) => i.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
    });

    test('the learner\'s own come after the first sentence', () {
      const own = [
        WordItem(
          article: 'das',
          word: Said('Brot', 'bread'),
          example: Said('Ich kaufe das Brot.', "I'm buying the bread."),
        ),
      ];
      final base = plan(CefrLevel.a1);
      final p = base.withOwn(own);
      expect(p.sheet.first, isA<FirstLineItem>());
      expect(p.sheet[1], own.single);
      expect(p.sheet[2], isA<LifelinesItem>());
      expect(p.sheet, hasLength(base.sheet.length + 1));
    });

    test('an item the call puts first isn\'t shown a second time', () {
      final base = plan(CefrLevel.a2);
      final pattern = base.items.whereType<PatternItem>().single;
      final p = base.withFirst([pattern]);
      expect(p.sheet.first, pattern);
      expect(p.sheet.whereType<PatternItem>(), hasLength(1));
      expect(p.sheet, hasLength(base.sheet.length));
    });
  });

  group('the learner, from /v1/me', () {
    test('name, level, and what the Anrede means', () {
      final l = CheatSheetLearner.fromMe(
        {
          'display_name': ' Ana ',
          'level': 'A2',
          'automatic': {'address': 'sie'},
        },
        tutorName: 'Nico',
        pickedFirstLine: 1,
      );
      expect(l.name, 'Ana');
      expect(l.level, CefrLevel.a2);
      expect(l.formal, isTrue);
      expect(l.pickedFirstLine, 1);
      expect(l.copyWith(pickedFirstLine: 2).pickedFirstLine, 2);
      expect(l.copyWith().name, 'Ana');
    });

    test('the gate\'s level wins; A1 when nobody says', () {
      expect(
        CheatSheetLearner.fromMe(
          {'level': 'B2'},
          tutorName: 'Nico',
          level: CefrLevel.a0,
        ).level,
        CefrLevel.a0,
      );
      final none = CheatSheetLearner.fromMe(null, tutorName: 'Nico');
      expect(none.level, CefrLevel.a1);
      expect(none.name, isNull);
      expect(none.formal, isFalse);
      expect(none.pickedFirstLine, isNull);
    });

    test('a value set wins over automatic; an empty name is none', () {
      final l = CheatSheetLearner.fromMe({
        'display_name': '  ',
        'preferences': {'address': 'du'},
        'automatic': {'address': 'sie'},
      }, tutorName: 'Emma');
      expect(l.name, isNull);
      expect(l.formal, isFalse);
    });
  });
}

/// Every English line on [item].
List<String> _english(CheatSheetItem item) {
  final said = switch (item) {
    FirstLineItem() => [item.line, item.back],
    LifelinesItem() => [...item.lines, ...item.gainTime, item.back],
    WordItem() => [item.word, item.example],
    PhraseItem() => [item.phrase, item.example],
    PatternItem() => [item.rule, item.example],
    StartersItem() => item.starters,
    ExpressionItem() => [item.expression, item.example],
    SentencesItem() => [item.name, ...item.lines, item.back],
    PartItem() => [item.name, for (final (_, what) in item.facts) what],
  };
  return [for (final s in said) ?s.en];
}
