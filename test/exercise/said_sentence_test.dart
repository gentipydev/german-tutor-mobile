// A finished sentence can be heard (2026-12-23): once it is answered a small
// speaker stands on its paper, where the phone has a German voice; the word that
// is said is marked, where the voice tells it.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/said_sentence.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';

import '../course/fake_sound.dart';
import '../topics/topic_harness.dart';
import 'exercise_kinds.dart';

/// What each kind says once it is answered; the others are tables, or have a
/// recording of their own.
const says = {
  'gap': 'Ich fahre mit dem Bus zur Arbeit.',
  'article': 'die Schwester',
  'build': 'Meine Schwester kann schon gut schwimmen.',
  'choice': 'Heute gehe ich ins Kino.',
  'change': 'Heute trinke ich Tee.',
  'write': 'Ich habe einen Bruder.',
  'say': 'Ich habe einen Bruder.',
  'why': 'Ich helfe meinem Bruder.',
  'rail': 'Er schläft, weil er krank ist.',
  'parts': 'Ich lese zwei Bücher.',
  'parts_two': 'Wir haben schon Brot eingekauft.',
  'place': 'Die Maus läuft unter dem Tisch.',
  'place_word': 'Die Katze läuft in den Garten.',
};

/// The kinds that say something.
final heard = [
  for (final kind in kinds)
    if (says.containsKey(kind.name)) kind,
];

/// The speaker, where a finger can reach it.
Finder speaker() => find.byType(SentenceSpeaker).hitTestable();

/// Where each word of the sentence would be marked, on the screen.
List<Rect> wordsOf(WidgetTester tester) {
  final mark = tester.widget<SaidMark>(find.byType(SaidMark));
  final from = tester.getTopLeft(find.byType(SaidMark));
  return [
    for (var i = 0; i < mark.text.split(' ').length; i++)
      mark
          .boxesOf(i)
          .map((b) => b.box.outerRect)
          .reduce((a, b) => a.expandToInclude(b))
          .shift(from),
  ];
}

/// What is marked now: the boxes and their colours.
List<(Rect, Color)> marked(WidgetTester tester) {
  final from = tester.getTopLeft(find.byType(SaidMark));
  final painter =
      tester
              .widget<CustomPaint>(
                find.descendant(
                  of: find.byType(SaidMark),
                  matching: find.byType(CustomPaint),
                ),
              )
              .painter!
          as dynamic;
  return [
    for (final (:box, :color)
        in painter.now as List<({RRect box, Color color})>)
      (box.outerRect.shift(from), color),
  ];
}

void main() {
  for (final kind in kinds) {
    final text = says[kind.name];
    testWidgets(
      '${kind.name}: ${text == null ? 'has no speaker' : 'its '
                'speaker is there once it is answered, says the finished '
                'sentence, and stops with a second tap'}',
      (tester) async {
        final handle = tester.ensureSemantics();
        final label = find.bySemanticsLabel(RegExp(SentenceSpeaker.listen));
        final sound = FakeUnitSound(canSay: true);
        await openKind(tester, kind, sound: sound);
        expect(speaker(), findsNothing);
        expect(label, findsNothing);
        await answerKind(tester, kind);
        // (Outside a round nothing is read out by itself; a recording is.)
        expect(sound.played.whereType<String>(), isEmpty);
        if (text == null) {
          expect(find.byType(SentenceSpeaker), findsNothing);
        } else {
          expect(speaker(), findsOneWidget);
          expect(tester.getSize(speaker()), const Size(48, 48));
          expect(
            tester.getSemantics(label).label,
            '${SentenceSpeaker.listen}, ${SentenceSpeaker.listenEn}',
          );
          await tester.tap(speaker());
          await tester.pump();
          expect(sound.played, [text]);
          expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
          await tester.tap(speaker());
          await tester.pump();
          expect((sound.playing.value, sound.stops), (null, 1));
          expect(find.byIcon(Icons.volume_up_outlined), findsOneWidget);
          // Heard to its end, and then left while it is said.
          await tester.tap(speaker());
          await frames(tester, 700);
          expect((sound.playing.value, sound.stops), (null, 1));
          await tester.tap(speaker());
          await tester.pump();
          expect(sound.playing.value, text);
        }
        await tester.pumpWidget(const SizedBox());
        expect(sound.playing.value, isNull);

        // Without a voice.
        await openKind(tester, kind);
        await answerKind(tester, kind);
        expect(find.byType(SentenceSpeaker), findsNothing);
        expect(find.byType(SaidMark), findsNothing);
        handle.dispose();
      },
    );
  }

  testWidgets('after a wrong answer it is there once the right word stands', (
    tester,
  ) async {
    await openKind(tester, kinds.first, sound: FakeUnitSound(canSay: true));
    await tester.tap(cardOf('den'));
    var t = 0;
    for (; speaker().evaluate().isEmpty; t += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(t, lessThan(5000));
    }
    expect(t, greaterThan(1000));
    expect(lookOf(tester, 'dem'), CardLook.reveal);
    expect(
      tester
          .getRect(find.byType(PagePaper))
          .contains(tester.getCenter(cardOf('dem'))),
      isTrue,
    );
  });

  testWidgets('an exercise of a unit, without a sign or with a note: it is '
      'there as well, right or wrong', (tester) async {
    for (final note in [null, 'Nach „mit“ steht der Dativ.']) {
      for (final wrong in [false, true]) {
        final sound = FakeUnitSound(canSay: true);
        final kind = Kind(
          'gap',
          step: {
            'type': 'gap',
            'sentence': 'Ich fahre mit ___ Bus.',
            'options': ['dem', 'den'],
            'note': ?note,
          },
        );
        await openKind(tester, kind, sound: sound);
        await tester.tap(cardOf(wrong ? 'den' : 'dem'));
        for (var t = 0; speaker().evaluate().isEmpty; t += 50) {
          expect(t, lessThan(5000), reason: 'note: $note, wrong: $wrong');
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.tap(speaker());
        await tester.pump();
        expect(sound.played, ['Ich fahre mit dem Bus.']);
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 300);
      }
    }
  });

  testWidgets('said aloud: only once the learner has said it', (tester) async {
    final kind = kinds.firstWhere((k) => k.say);
    await openKind(tester, kind, sound: FakeUnitSound(canSay: true));
    await frames(tester, 3000);
    expect(speaker(), findsNothing);
    await tester.tap(find.text('Zeigen').hitTestable());
    await frames(tester, 400);
    expect(speaker(), findsOneWidget);
  });

  testWidgets('from A2 on a screen reader hears German only', (tester) async {
    final handle = tester.ensureSemantics();
    await openKind(
      tester,
      kinds.first,
      help: false,
      sound: FakeUnitSound(canSay: true),
    );
    await answerKind(tester, kinds.first);
    expect(find.bySemanticsLabel(SentenceSpeaker.listen), findsOneWidget);
    handle.dispose();
  });

  group('the paper has room for it', () {
    for (final (:size, :scale, dark: _) in looks.where((l) => !l.dark)) {
      for (final help in [true, false]) {
        testWidgets('${size.width.round()} × ${size.height.round()} at $scale, '
            '${help ? 'with' : 'without'} English', (tester) async {
          for (final kind in heard) {
            await openKind(
              tester,
              kind,
              size: size,
              scale: scale,
              help: help,
              sound: FakeUnitSound(canSay: true),
            );
            await answerKind(tester, kind);
            expect(tester.takeException(), isNull, reason: kind.name);
            final icon = tester.getRect(find.byIcon(Icons.volume_up_outlined));
            final paper = tester.getRect(find.byType(PagePaper));
            final words = wordsOf(tester);
            expect(paper.deflate(8).contains(icon.topLeft), isTrue);
            expect(paper.deflate(8).contains(icon.bottomRight), isTrue);
            for (final (i, word) in words.indexed) {
              final why = '${kind.name}: word $i';
              expect(paper.contains(word.topLeft), isTrue, reason: why);
              expect(paper.contains(word.bottomRight), isTrue, reason: why);
              expect(word.overlaps(icon), isFalse, reason: why);
              if (i == 0) continue;
              final before = words[i - 1];
              expect(
                word.top >= before.bottom - 12 || word.left >= before.right - 8,
                isTrue,
                reason: '$why stands after the one before',
              );
            }
            // What the sentence means ends before it.
            for (final e in find.byType(Meaning).evaluate()) {
              final line = find.descendant(
                of: find.byWidget(e.widget),
                matching: find.byType(RichText),
              );
              for (final l in line.evaluate()) {
                final p = l.renderObject! as RenderParagraph;
                final all = p.getBoxesForSelection(
                  TextSelection(
                    baseOffset: 0,
                    extentOffset: p.text.toPlainText().length,
                  ),
                );
                for (final box in all) {
                  final on = box.toRect().shift(p.localToGlobal(Offset.zero));
                  expect(on.overlaps(icon), isFalse, reason: kind.name);
                }
              }
            }
            await tester.pumpWidget(const SizedBox());
            await frames(tester, 300);
          }
        });
      }
    }

    test('beside the English; without it beside the last line, or under it '
        'where that is too long', () {
      SpeakerRoom room({
        bool speaks = true,
        String meaning = '',
        double last = 100,
      }) => SentenceSpeaker.roomOn(
        speaks: speaks,
        meaning: meaning,
        last: last,
        width: 300,
      );
      expect(room(speaks: false, meaning: 'I am.'), SentenceSpeaker.none);
      expect(room(meaning: 'I am.', last: 300).under, 0);
      expect(room(meaning: 'I am.').beside, greaterThan(20));
      expect(room(), SentenceSpeaker.none);
      expect(room(last: 290).under, greaterThan(20));
      expect(room(last: 290).beside, 0);
    });
  });

  group('the word that is said', () {
    for (final kind in heard) {
      testWidgets('${kind.name}: is marked, each in its turn', (tester) async {
        final text = says[kind.name]!, count = text.split(' ').length;
        final sound = FakeUnitSound(
          canSay: true,
          tells: true,
          lasts: Duration(milliseconds: 400 * count),
        );
        await openKind(tester, kind, sound: sound);
        await answerKind(tester, kind);
        expect(marked(tester), isEmpty);
        final words = wordsOf(tester);
        await tester.tap(speaker());
        await tester.pump();
        for (var i = 0; i < count; i++) {
          await tester.pump(Duration(milliseconds: i == 0 ? 200 : 400));
          final (box, color) = marked(tester).single;
          expect(box, words[i], reason: 'word $i');
          expect(color.a, inInclusiveRange(0.05, 0.3));
        }
        await tester.pump(const Duration(milliseconds: 400));
        expect(marked(tester), isEmpty);
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets(
      'a pill has all of it, and only gets deeper in its own colour',
      (tester) async {
        final scheme = AppTheme.light.colorScheme;
        for (final (kind, colours) in [
          (kinds[0], {3: scheme.onSurface, 4: scheme.primary}),
          // (A noun in its gender's colour, too.)
          (kinds[1], {0: scheme.onSurface, 1: scheme.onSurface}),
        ]) {
          final count = says[kind.name]!.split(' ').length;
          final sound = FakeUnitSound(
            canSay: true,
            tells: true,
            lasts: Duration(milliseconds: 400 * count),
          );
          await openKind(tester, kind, sound: sound);
          await answerKind(tester, kind);
          await tester.tap(speaker());
          await tester.pump(const Duration(milliseconds: 200));
          for (var i = 0; i < count; i++) {
            final (box, color) = marked(tester).single;
            if (colours[i] case final own?) {
              expect(
                color.withValues(alpha: 1),
                own,
                reason: '${kind.name} $i',
              );
            }
            if (i == (kind.name == 'gap' ? 3 : 0)) {
              final pill = tester.getRect(
                cardOf(kind.name == 'gap' ? 'dem' : 'die'),
              );
              expect((box.center - pill.center).distance, lessThan(1));
              expect(box.height, greaterThan(30));
            }
            await tester.pump(const Duration(milliseconds: 400));
          }
          await tester.pumpWidget(const SizedBox());
          await frames(tester, 300);
        }
      },
    );

    testWidgets('a voice that does not tell marks nothing', (tester) async {
      await openKind(tester, kinds.first, sound: FakeUnitSound(canSay: true));
      await answerKind(tester, kinds.first);
      await tester.tap(speaker());
      for (var t = 0; t < 600; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(marked(tester), isEmpty);
      }
    });

    test('is found by its first letter', () {
      const text = 'Ich helfe  dem Mann.';
      expect(
        [
          for (final at in [0, 2, 4, 8, 11, 15, 19]) SaidMark.wordAt(text, at),
        ],
        [0, 0, 1, 1, 2, 3, 3],
      );
    });
  });

  for (final dark in [false, true]) {
    testWidgets('looks: ${dark ? 'dark, large on a small phone' : 'light'}', (
      tester,
    ) async {
      final shots = <ui.Image>[];
      for (final kind in heard) {
        final count = says[kind.name]!.split(' ').length;
        await openKind(
          tester,
          kind,
          dark: dark,
          size: dark ? const Size(320, 568) : const Size(390, 844),
          scale: dark ? 1.6 : 1,
          sound: FakeUnitSound(
            canSay: true,
            tells: true,
            lasts: Duration(milliseconds: 400 * count),
          ),
        );
        await answerKind(tester, kind);
        await tester.ensureVisible(find.byType(SentenceSpeaker));
        await tester.pump();
        await tester.tap(speaker());
        // (Its second word, the article's pill.)
        await frames(tester, kind.name == 'article' ? 300 : 700);
        final page = tester.renderObject<RenderRepaintBoundary>(
          find
              .ancestor(
                of: find.byType(AmbientWash),
                matching: find.byType(RepaintBoundary),
              )
              .first,
        );
        shots.add((await tester.runAsync(() => page.toImage()))!);
        await tester.pumpWidget(const SizedBox());
        await frames(tester, 300);
      }
      final sheet = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
        var x = 0.0, h = 0;
        for (final shot in shots) {
          canvas.drawImage(shot, Offset(x, 0), Paint());
          x += shot.width + 12;
          h = math.max(h, shot.height);
        }
        return recorder.endRecording().toImage(x.round() - 12, h);
      });
      await expectLater(
        sheet,
        matchesGoldenFile('goldens/said_${dark ? 'dark' : 'light'}.png'),
      );
      await frames(tester, 9000);
    });
  }
}
