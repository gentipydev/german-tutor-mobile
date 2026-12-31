import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/config/env.dart';
import 'package:german_tutor_mobile/learner/learner_patch.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/level/level_offer.dart';
import 'package:german_tutor_mobile/level/level_words.dart';

import '../data/fake_backend.dart';

LevelOffer? _read(String kind, String level, String to) =>
    LevelOffer.fromJson(FakeBackend.levelOfferJson(kind, level, to));

void main() {
  group('what the backend suggests', () {
    test('is read with its way, both levels and its name', () {
      final offer = _read('back', 'B1', 'A2')!;
      expect(
        (offer.kind, offer.level, offer.to),
        (LevelStep.back, CefrLevel.b1, CefrLevel.a2),
      );
      expect(offer.name, 'back-B1-A2-1767139200-0');
      expect(_read('up', 'B2', 'C1')!.to, CefrLevel.c1);
    });

    // The backend has C2, this app doesn't (and what comes later, it can't
    // know).
    for (final (why, json) in <(String, Object?)>[
      ('none', null),
      ('no suggestion at all', 'up'),
      (
        'a level the app doesn\'t have',
        FakeBackend.levelOfferJson('up', 'C1', 'C2'),
      ),
      ('from such a level', FakeBackend.levelOfferJson('down', 'C2', 'C1')),
      (
        'a way it doesn\'t know',
        FakeBackend.levelOfferJson('jump', 'A1', 'B2'),
      ),
      ('up that goes down', FakeBackend.levelOfferJson('up', 'A2', 'A1')),
      ('down that goes up', FakeBackend.levelOfferJson('down', 'A1', 'A2')),
      ('back to the same', FakeBackend.levelOfferJson('back', 'A1', 'A1')),
      ('without a name', {'kind': 'up', 'level': 'A1', 'to': 'A2'}),
    ]) {
      test('$why: nothing is suggested', () {
        expect(LevelOffer.fromJson(json), isNull);
      });
    }
  });

  group('it stands', () {
    final offer = _read('up', 'A1', 'A2')!;
    Map<String, dynamic> me(String? level, [Object? said]) => {
      'level': level,
      'preferences': {'address': 'sie', 'level_offer': ?said},
    };

    test('while they are at the level it speaks of', () {
      expect(offer.standsFor(me('A1')), isTrue);
      expect(offer.standsFor(me('A2')), isFalse);
      expect(offer.standsFor(me('A0')), isFalse);
      expect(offer.standsFor(me(null)), isFalse);
      expect(offer.standsFor(null), isFalse);
      expect(offer.standsFor({'level': 'A1'}), isTrue);
    });

    test('until they have answered it: a yes on its way, a no', () {
      for (final taken in [true, false]) {
        final said = LearnerPatch.applyPatch(me('A1'), {
          'preferences': offer.answer(taken: taken)!['preferences'],
        });
        expect(offer.standsFor(said), isFalse);
        expect((said['preferences'] as Map)['address'], 'sie');
      }
      // What they said to an earlier one is no answer to this.
      expect(
        offer.standsFor(me('A1', {'offer': 'up-A1-A2-5-0', 'taken': false})),
        isTrue,
      );
    });
  });

  test('the answer: a yes brings the level with it, a no only itself', () {
    final offer = _read('up', 'B2', 'C1')!;
    expect(offer.answer(taken: true), {
      'level': 'C1',
      'level_source': 'tutor',
      'preferences': {
        'level_offer': {'offer': 'up-B2-C1-1767139200-0', 'taken': true},
      },
    });
    expect(offer.answer(taken: false), {
      'preferences': {
        'level_offer': {'offer': 'up-B2-C1-1767139200-0', 'taken': false},
      },
    });
  });

  group('one to try out (LEVEL_OFFER)', () {
    (LevelStep, CefrLevel)? tried(String wish, CefrLevel level) =>
        switch (LevelOffer.tryOut(wish, level)) {
          final offer? => (offer.kind, offer.to),
          null => null,
        };

    test('the next level that way, or the one it names', () {
      expect(tried('up', CefrLevel.a1), (LevelStep.up, CefrLevel.a2));
      expect(tried(' Up  b1 ', CefrLevel.a1), (LevelStep.up, CefrLevel.b1));
      expect(tried('down', CefrLevel.a2), (LevelStep.down, CefrLevel.a1));
      expect(tried('back', CefrLevel.b1), (LevelStep.back, CefrLevel.a2));
      expect(tried('back A0', CefrLevel.b1), (LevelStep.back, CefrLevel.a0));
      expect(tried('up c1', CefrLevel.a1), (LevelStep.up, CefrLevel.c1));
    });

    test('none where there is none, and none unless it is asked for', () {
      for (final (wish, level) in [
        ('', CefrLevel.a1),
        ('false', CefrLevel.a1),
        ('up', CefrLevel.c1),
        ('down', CefrLevel.a0),
        ('back', CefrLevel.a0),
        ('up C2', CefrLevel.b2),
        ('up A1', CefrLevel.b2),
      ]) {
        expect(tried(wish, level), isNull, reason: '"$wish" at $level');
      }
    });

    test('its yes sets the level as the settings do, its no says nothing', () {
      final offer = LevelOffer.tryOut('up', CefrLevel.a1)!;
      expect(offer.answer(taken: true), {'level': 'A2'});
      expect(offer.answer(taken: false), isNull);
      expect(offer.standsFor({'level': 'A1'}), isTrue);
      expect(offer.standsFor({'level': 'A2'}), isFalse);
    });

    test('it does nothing in a release build', () {
      expect(Env.levelOfferOf('up', debug: true), 'up');
      expect(Env.levelOfferOf('up', debug: false), '');
    });
  });

  group('the words on the card', () {
    test('what it asks, why, and the two answers', () {
      List<Both> all(LevelOffer offer) => [
        LevelWords.asks(offer),
        LevelWords.why(offer),
        LevelWords.yes(offer),
        LevelWords.no(offer),
      ];
      expect(all(_read('up', 'A1', 'A2')!), const [
        (de: 'Wie wäre es mit A2?', en: 'How about A2?'),
        (
          de: 'Die letzten Gespräche klangen schon nach A2.',
          en: 'The last conversations already sounded like A2.',
        ),
        (de: 'A2 ausprobieren', en: 'Try A2'),
        (de: 'Bei A1 bleiben', en: 'Stay at A1'),
      ]);
      expect(all(_read('down', 'A2', 'A1')!), const [
        (de: 'Erst noch einmal A1?', en: 'A1 first?'),
        (
          de:
              'Die letzten Gespräche auf A2 waren noch anstrengend. '
              'Mit A1 wird es leichter.',
          en:
              'The last conversations at A2 were still hard work. '
              'A1 will be easier.',
        ),
        (de: 'Zu A1 wechseln', en: 'Switch to A1'),
        (de: 'Bei A2 bleiben', en: 'Stay at A2'),
      ]);
      expect(all(_read('back', 'A2', 'A1')!), const [
        (de: 'Zurück zu A1?', en: 'Back to A1?'),
        (
          de:
              'A2 ist gerade noch schwer. Das ist normal, '
              'und A2 läuft nicht weg.',
          en:
              'A2 is still hard right now. That is normal, '
              "and A2 isn't going anywhere.",
        ),
        (de: 'Zurück zu A1', en: 'Back to A1'),
        (de: 'Bei A2 bleiben', en: 'Stay at A2'),
      ]);
    });

    test('for every way and level: no du, no Sie, no test, no mistake', () {
      for (final from in CefrLevel.values) {
        for (final to in CefrLevel.values) {
          if (from == to) continue;
          for (final kind
              in to.index > from.index
                  ? [LevelStep.up]
                  : [LevelStep.down, LevelStep.back]) {
            final offer = _read(kind.name, from.wire, to.wire)!;
            for (final (:de, :en) in [
              LevelWords.asks(offer),
              LevelWords.why(offer),
              LevelWords.yes(offer),
              LevelWords.no(offer),
            ]) {
              expect(
                de,
                isNot(
                  matches(
                    RegExp(
                      r'\b(du|dein\w*|dich|dir|Sie|Ihr\w*|Test|Fehler|Prozent)\b',
                    ),
                  ),
                ),
              );
              expect(
                en,
                isNot(matches(RegExp(r'\b(test|mistake|score|percent)\w*'))),
              );
              // C1 is C1+ on the screen, everywhere.
              expect('$de $en', isNot(matches(RegExp(r'C1(?!\+)'))));
            }
          }
        }
      }
    });
  });
}
