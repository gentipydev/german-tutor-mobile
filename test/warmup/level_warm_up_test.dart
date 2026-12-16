import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/warmup/level_warm_up.dart';

// Today's warm-up: the items and the shape for each level (2026-12-16).
void main() {
  const source = LevelWarmUp();

  WarmUpLearner learner(
    CefrLevel level, {
    String? name = 'Ana',
    String tutor = 'Emma',
    int callsBefore = 0,
    bool formal = false,
    ExplanationAmount? amount,
    String? language,
    int? picked,
  }) => WarmUpLearner(
    level: level,
    tutorName: tutor,
    name: name,
    callsBefore: callsBefore,
    formal: formal,
    explanationAmount: amount,
    explainsIn: language == null ? null : ExplanationLanguage.of(language),
    pickedFirstLine: picked,
  );

  WarmUpPlan plan(
    CefrLevel level, {
    int callsBefore = 0,
    bool formal = false,
  }) =>
      source.planFor(learner(level, callsBefore: callsBefore, formal: formal));

  List<Type> kinds(WarmUpPlan p) => [for (final i in p.items) i.runtimeType];

  group('the set and the shape for every level', () {
    test('A0: full and roomy, English shown, on by default', () {
      final p = plan(CefrLevel.a0);
      expect(p.shape, WarmUpShape.full);
      expect(p.roomy, isTrue);
      expect(p.english, WarmUpEnglish.shown);
      expect(p.english.onFront, isTrue);
      expect(p.help, isTrue);
      expect(p.defaultOn, isTrue);
      expect(kinds(p), [
        CourageItem,
        HowToItem,
        FirstLineItem,
        RehearsalItem,
        LifelinesItem,
        WordItem,
        WordItem,
      ]);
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

    test('A1: full, English small', () {
      final p = plan(CefrLevel.a1);
      expect(p.shape, WarmUpShape.full);
      expect(p.roomy, isFalse);
      expect(p.english, WarmUpEnglish.small);
      expect(p.help, isTrue);
      expect(p.defaultOn, isTrue);
      expect(kinds(p), [
        CourageItem,
        HowToItem,
        FirstLineItem,
        RehearsalItem,
        LifelinesItem,
        WordItem,
        PhraseItem,
      ]);
    });

    test('A2: full, English on tap, no Mut and no So geht\'s', () {
      final p = plan(CefrLevel.a2);
      expect(p.shape, WarmUpShape.full);
      expect(p.english, WarmUpEnglish.onTap);
      expect(p.help, isFalse);
      expect(p.defaultOn, isTrue);
      expect(kinds(p), [
        FirstLineItem,
        RehearsalItem,
        LifelinesItem,
        PhraseItem,
        PatternItem,
      ]);
      final pattern = p.items.whereType<PatternItem>().single;
      expect(pattern.rule.de, 'weil: das Verb ans Ende');
      expect(pattern.example.de, endsWith('${pattern.moved}.'));
    });

    test('B1: compact, English on tap, with Satzanfänge', () {
      final p = plan(CefrLevel.b1);
      expect(p.shape, WarmUpShape.compact);
      expect(p.english, WarmUpEnglish.onTap);
      expect(p.defaultOn, isTrue);
      expect(kinds(p), [
        RehearsalItem,
        LifelinesItem,
        StartersItem,
        PatternItem,
      ]);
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
      test('${level.code}: compact, off by default, German only', () {
        final p = plan(level);
        expect(p.shape, WarmUpShape.compact);
        expect(p.english, WarmUpEnglish.never);
        expect(p.defaultOn, isFalse);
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
        expect(LevelWarmUp.onFor(level), plan(level).defaultOn);
      }
    });

    test('itemsFor gives the same plan at once', () async {
      final l = learner(CefrLevel.a1);
      final p = await source.itemsFor(l);
      expect(kinds(p), kinds(source.planFor(l)));
    });

    test('every item has its own id', () {
      for (final level in CefrLevel.values) {
        final ids = plan(level).items.map((i) => i.id).toList();
        expect(ids.toSet(), hasLength(ids.length), reason: level.code);
      }
    });
  });

  group('So geht\'s', () {
    test('only in the first three calls, at A0 and A1', () {
      for (final level in [CefrLevel.a0, CefrLevel.a1]) {
        for (final calls in [0, 1, 2]) {
          expect(
            plan(level, callsBefore: calls).items.whereType<HowToItem>(),
            hasLength(1),
            reason: '${level.code}, $calls calls before',
          );
        }
        for (final calls in [3, 4, 20]) {
          expect(
            plan(level, callsBefore: calls).items.whereType<HowToItem>(),
            isEmpty,
            reason: '${level.code}, $calls calls before',
          );
        }
      }
    });

    test('never from A2 on', () {
      for (final level in [CefrLevel.a2, CefrLevel.b1, CefrLevel.b2]) {
        expect(plan(level).items.whereType<HowToItem>(), isEmpty);
      }
    });

    test('three steps: speak, pauses, a tap on the circle, with the tutor', () {
      final howTo = plan(CefrLevel.a0).items.whereType<HowToItem>().single;
      expect(howTo.steps.map((s) => s.glyph), HowToGlyph.values);
      expect(howTo.steps.map((s) => s.text.de), [
        'Einfach anfangen zu sprechen.',
        'Pausen sind okay.',
        'Kreis antippen: Emma stoppt und hört zu.',
      ]);
    });
  });

  group('Erster Satz', () {
    test('both names in it', () {
      final line = plan(CefrLevel.a0).firstLine!;
      expect(line.choosing, isFalse);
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
        final variants = source
            .planFor(learner(level, name: null))
            .firstLine!
            .variants;
        for (final v in variants) {
          expect(v.de, startsWith('Hallo Emma! '));
          expect(v.de, isNot(contains('null')));
          expect(v.de, isNot(contains('Ich bin .')));
        }
      }
    });

    test('A1 and A2: three to pick from, each with both names', () {
      for (final level in [CefrLevel.a1, CefrLevel.a2]) {
        final line = plan(level).firstLine!;
        expect(line.choosing, isTrue);
        expect(line.variants, hasLength(3));
        expect(line.picked, isNull);
        for (final v in line.variants) {
          expect(v.de, startsWith('Hallo Emma!'));
          expect(v.de, contains('Ana'));
          expect(v.en, contains('Ana'));
        }
      }
    });

    test('the one picked before is the learner\'s', () {
      final p = source.planFor(learner(CefrLevel.a1, picked: 2));
      expect(p.firstLine!.picked, 2);
      expect(p.firstLine!.line, p.firstLine!.variants[2]);
      expect(p.withFirstLine(1).firstLine!.picked, 1);
      // At A0 there is nothing to pick.
      expect(
        source.planFor(learner(CefrLevel.a0, picked: 2)).firstLine!.picked,
        isNull,
      );
    });

    test('A2\'s "korrigieren" follows the Anrede', () {
      final du = plan(CefrLevel.a2).firstLine!.variants.last.de;
      final sie = plan(CefrLevel.a2, formal: true).firstLine!.variants.last.de;
      expect(du, endsWith('Bitte korrigiere meine Fehler.'));
      expect(sie, endsWith('Bitte korrigieren Sie meine Fehler.'));
    });
  });

  group('Probe', () {
    RehearsalItem rehearsal(CefrLevel level, {bool formal = false}) =>
        plan(level, formal: formal).items.whereType<RehearsalItem>().single;

    test('A0: one exchange, shown with its answer', () {
      final r = rehearsal(CefrLevel.a0);
      expect(r.mode, RehearsalMode.shown);
      expect(r.exchanges, hasLength(1));
      expect(r.exchanges.single.ask.de, "Wie geht's?");
      expect(r.exchanges.single.answer.de, 'Gut, danke! Und dir?');
      expect(r.back, isNotNull);
    });

    test('A1: two exchanges', () {
      final r = rehearsal(CefrLevel.a1);
      expect(r.mode, RehearsalMode.shown);
      expect(r.exchanges, hasLength(2));
      expect(r.exchanges.last.ask.de, 'Was machst du gern?');
    });

    test('A2: the answer picked from three cards, one of them right', () {
      final r = rehearsal(CefrLevel.a2);
      expect(r.mode, RehearsalMode.pick);
      expect(r.question!.de, 'Wie war dein Wochenende?');
      expect(r.answers, hasLength(3));
      expect(r.answers[r.right].de, 'Schön! Ich habe Freunde getroffen.');
    });

    test('B1: an open question, with sentence starters', () {
      final r = rehearsal(CefrLevel.b1);
      expect(r.mode, RehearsalMode.starters);
      expect(r.question!.de, 'Was hast du am Wochenende gemacht?');
      expect(r.answers, hasLength(3));
      for (final s in r.answers) {
        expect(s.de, contains('…'));
      }
    });

    test('with "Sie", the tutor asks and the learner answers formally', () {
      final a0 = rehearsal(CefrLevel.a0, formal: true).exchanges.single;
      expect(a0.ask.de, 'Wie geht es Ihnen?');
      expect(a0.answer.de, 'Gut, danke! Und Ihnen?');
      final a1 = rehearsal(CefrLevel.a1, formal: true).exchanges.last;
      expect(a1.ask.de, 'Was machen Sie gern?');
      expect(a1.answer.de, endsWith('Und Sie?'));
      expect(
        rehearsal(CefrLevel.a2, formal: true).question!.de,
        'Wie war Ihr Wochenende?',
      );
      expect(
        rehearsal(CefrLevel.b1, formal: true).question!.de,
        'Was haben Sie am Wochenende gemacht?',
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

  group('Mut', () {
    CourageItem courage(WarmUpLearner l) =>
        source.planFor(l).items.whereType<CourageItem>().single;

    test('A0–A1 only', () {
      for (final level in CefrLevel.values) {
        expect(
          plan(level).items.whereType<CourageItem>(),
          hasLength(level.index <= CefrLevel.a1.index ? 1 : 0),
          reason: level.code,
        );
      }
    });

    test('the tutor helps; questions in their language are okay', () {
      final c = courage(learner(CefrLevel.a0, language: 'sq'));
      expect(c.line.de, 'Keine Sorge: Fehler gehören dazu. Emma hilft.');
      expect(c.more!.de, 'Fragen auf Albanisch sind okay.');
      expect(c.more!.en, 'Questions in Albanian are okay.');
    });

    test('English when the language isn\'t known', () {
      expect(
        courage(learner(CefrLevel.a1)).more!.de,
        'Fragen auf Englisch sind okay.',
      );
    });

    test('not with "Nur Deutsch"', () {
      final c = courage(
        learner(CefrLevel.a1, amount: ExplanationAmount.germanOnly),
      );
      expect(c.more, isNull);
      expect(
        courage(learner(CefrLevel.a1, amount: ExplanationAmount.whenStuck))
            .more,
        isNotNull,
      );
    });

    test('not for a language only known by its code', () {
      expect(courage(learner(CefrLevel.a0, language: 'nl')).more, isNull);
    });
  });

  group('the words', () {
    test('what the app says itself never says "du" or "Sie"', () {
      final pronoun = RegExp(r'\b(du|dich|dir|dein\w*|Sie|Ihnen|Ihr\w*)\b');
      for (final formal in [false, true]) {
        for (final level in CefrLevel.values) {
          for (final item in plan(level, formal: formal).items) {
            final own = switch (item) {
              CourageItem() => [item.line, ?item.more, item.back],
              HowToItem() => [for (final s in item.steps) s.text, item.back],
              FirstLineItem() => [item.back],
              RehearsalItem() => [?item.back],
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
        for (final item in plan(level).items) {
          for (final de in item.german) {
            expect(de.length, lessThanOrEqualTo(60), reason: de);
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
    test('the Spickzettel: Erster Satz, Rettungssätze, then the rest', () {
      final p = plan(CefrLevel.a1);
      final sheet = p.cheatSheet;
      expect(sheet.first, isA<FirstLineItem>());
      expect(sheet[1], isA<LifelinesItem>());
      expect(sheet.skip(1).toSet(), {
        for (final item in p.items)
          if (item is! FirstLineItem) item,
      });
      expect(sheet, hasLength(p.items.length));
    });

    test('the Spickzettel has the learner\'s own first sentence, not the '
        'choice', () {
      final p = plan(CefrLevel.a1);
      expect(p.firstLine!.choosing, isTrue);
      // Nothing picked: the first.
      var first = p.cheatSheet.first as FirstLineItem;
      expect(first.choosing, isFalse);
      expect(first.line.de, p.firstLine!.variants.first.de);
      // Picked: that one.
      final picked = p.withFirstLine(2);
      first = picked.cheatSheet.first as FirstLineItem;
      expect(first.choosing, isFalse);
      expect(first.line.de, p.firstLine!.variants[2].de);
      expect(first.back, p.firstLine!.back);
    });

    test('the tutor\'s line: one line, with the first sentence', () {
      final p = plan(CefrLevel.a1);
      final line = p.tutorLine(seen: {'first-line', 'lifelines'});
      expect(line, isNot(contains('\n')));
      expect(line, contains(p.firstLine!.line.de));
      expect(line, contains('2 of ${p.items.length}'));
      // The hook sends nothing yet, and never fails.
      const NoWarmUpCarry().withCall(p, seen: {'first-line'});
    });
  });

  group('the learner, from /v1/me', () {
    test('name, level, and what explaining and the Anrede mean', () {
      final l = WarmUpLearner.fromMe(
        {
          'display_name': ' Ana ',
          'level': 'A2',
          'preferences': {'explanations_in': 'sq'},
          'automatic': {
            'explanations_in': 'en',
            'explanation_amount': 'often',
            'address': 'sie',
          },
        },
        tutorName: 'Nico',
        callsBefore: 2,
      );
      expect(l.name, 'Ana');
      expect(l.level, CefrLevel.a2);
      expect(l.explainsIn!.code, 'sq');
      expect(l.explanationAmount, ExplanationAmount.often);
      expect(l.formal, isTrue);
      expect(l.callsBefore, 2);
    });

    test('the gate\'s level wins; A1 when nobody says', () {
      expect(
        WarmUpLearner.fromMe(
          {'level': 'B2'},
          tutorName: 'Nico',
          level: CefrLevel.a0,
        ).level,
        CefrLevel.a0,
      );
      final none = WarmUpLearner.fromMe(null, tutorName: 'Nico');
      expect(none.level, CefrLevel.a1);
      expect(none.name, isNull);
      expect(none.formal, isFalse);
      // The level's default, as on the backend.
      expect(none.amount, ExplanationAmount.often);
      expect(
        WarmUpLearner.fromMe({'level': 'C1'}, tutorName: 'Nico').amount,
        ExplanationAmount.germanOnly,
      );
    });

    test('a value set wins over automatic; an empty name is none', () {
      final l = WarmUpLearner.fromMe({
        'display_name': '  ',
        'preferences': {'address': 'du', 'explanation_amount': 'german_only'},
        'automatic': {'address': 'sie', 'explanation_amount': 'often'},
      }, tutorName: 'Emma');
      expect(l.name, isNull);
      expect(l.formal, isFalse);
      expect(l.explanationAmount, ExplanationAmount.germanOnly);
    });
  });
}

/// Every English line on [item].
List<String> _english(WarmUpItem item) {
  final said = switch (item) {
    CourageItem() => [item.line, ?item.more, item.back],
    HowToItem() => [for (final s in item.steps) s.text, item.back],
    FirstLineItem() => [...item.variants, item.back],
    RehearsalItem() => [
      for (final e in item.exchanges) ...[e.ask, e.answer],
      ?item.question,
      ...item.answers,
      ?item.back,
    ],
    LifelinesItem() => [...item.lines, ...item.gainTime, item.back],
    WordItem() => [item.word, item.example],
    PhraseItem() => [item.phrase, item.example],
    PatternItem() => [item.rule, item.example],
    StartersItem() => item.starters,
    ExpressionItem() => [item.expression, item.example],
  };
  return [for (final s in said) ?s.en];
}
