// The words of a call under the tutor (2026-12-25): each speaker has a place of
// their own, and nothing else on the page moves for them. A whole pretend call
// goes over the tutor page, looked at in every frame, on four phones at three
// text sizes.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/call_lines.dart';
import 'package:german_tutor_mobile/live/call_turn.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/theme/app_tokens.dart';
import 'package:german_tutor_mobile/widgets/call_button.dart';
import 'package:german_tutor_mobile/widgets/live_captions.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/one_after_other.dart';
import 'package:german_tutor_mobile/widgets/rolling_words.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/word_on_table.dart';

import '../screens/cheat_sheet_harness.dart';

void main() {
  group('the places', () {
    CaptionPlaces of(double room, {double scale = 1, double card = 76}) =>
        CaptionPlaces.of(
          room,
          tutorLine: 27 * scale,
          learnerLine: 24 * scale,
          card: card * scale,
        );

    test('the more room, the more lines for the tutor, up to four', () {
      expect(of(197).tutorLines, 4); // 440 × 956
      expect(of(167).tutorLines, 3); // 402 × 874
      expect(of(116).tutorLines, 2); // 375 × 667
      expect(of(400).tutorLines, 4);
      for (final room in [197.0, 167.0, 116.0, 400.0]) {
        expect(of(room).learnerLines, 2, reason: '$room');
      }
    });

    test('in any room, at any text size: inside it, a line each at least, one '
        'under the other', () {
      for (var room = 0.0; room <= 420; room += 1) {
        for (final scale in [0.8, 1.0, 1.3, 2.0, 3.1]) {
          final at = of(room, scale: scale);
          final why = 'room $room, text × $scale';
          expect(at.tutorLines, inInclusiveRange(1, 4), reason: why);
          expect(at.learnerLines, inInclusiveRange(1, 2), reason: why);
          expect(at.tutorEnd, 27 * scale * at.tutorLines, reason: why);
          expect(at.aside, greaterThanOrEqualTo(at.tutorEnd), reason: why);
          expect(at.learnerTop, greaterThanOrEqualTo(at.aside), reason: why);
          if (room < 51 * scale) continue; // two lines don't fit at all
          expect(at.learnerEnd, lessThanOrEqualTo(room + 0.001), reason: why);
        }
      }
    });
  });

  group('the words', () {
    const style = TextStyle(
      fontSize: 18,
      height: 1.5,
      color: Color(0xFF000000),
    );

    Future<void> show(WidgetTester tester, String text, {bool still = false}) =>
        tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: still),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 200,
                  height: 54,
                  child: RollingWords(text, style: style, lines: 2),
                ),
              ),
            ),
          ),
        );

    const long =
        'Heute regnet es den ganzen Tag, und morgen kommt vielleicht '
        'schon wieder die Sonne heraus.';

    testWidgets('a line too many rolls them all up by one line, evenly', (
      tester,
    ) async {
      await show(tester, long);
      final all = _words(tester).single;
      final lines = {for (final w in all) w.top}.toList()..sort();
      expect(lines.length, greaterThan(3));

      // As many words as two lines hold: nothing has rolled.
      final said = long.split(' ');
      final fits = all.where((w) => w.top <= lines[1]).length;
      await tester.pumpWidget(const SizedBox());
      await show(tester, said.take(fits).join(' '));
      final before = _words(tester).single;
      expect(before.first.top, greaterThan(0));

      // The next word starts the third line.
      await show(tester, said.take(fits + 1).join(' '));
      var last = before.first.top;
      expect(_words(tester).single.first.top, last);
      for (var t = 0; t < 320; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        final now = _words(tester).single;
        expect(now.first.top, lessThanOrEqualTo(last));
        for (final (i, w) in now.take(fits).indexed) {
          expect(w.left, before[i].left);
          expect(
            w.top - before[i].top,
            moreOrLessEquals(now.first.top - before.first.top, epsilon: 0.01),
          );
        }
        last = now.first.top;
      }
      expect(before.first.top - last, moreOrLessEquals(27, epsilon: 0.5));
      expect(_words(tester).single.last.bottom, lessThanOrEqualTo(54.5));
    });

    testWidgets('new words light up, those before them stay lit', (
      tester,
    ) async {
      List<double> alphas() {
        final spans = <double>[];
        tester.widget<RichText>(find.byType(RichText)).text.visitChildren((s) {
          if (s is TextSpan && (s.text ?? '').isNotEmpty) {
            spans.add(s.style?.color?.a ?? 1);
          }
          return true;
        });
        return spans;
      }

      await show(tester, 'Guten');
      await show(tester, 'Guten Morgen');
      expect(alphas(), [1, closeTo(0.38, 0.01)]);
      await tester.pump(const Duration(milliseconds: 80));
      expect(alphas().first, 1);
      expect(alphas().last, inExclusiveRange(0.38, 1));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(alphas(), [1]);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('with reduce motion they are there at once, one line higher', (
      tester,
    ) async {
      await show(tester, 'Heute regnet es', still: true);
      await show(tester, long, still: true);
      expect(_words(tester).single.last.bottom, lessThanOrEqualTo(54.5));
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('one after the other', () {
    testWidgets('the old one is gone before the new one comes', (tester) async {
      Widget at(String text) => MaterialApp(
        home: OneAfterOther(child: Text(text, key: ValueKey(text))),
      );
      await tester.pumpWidget(at('eins'));
      await tester.pumpWidget(at('zwei'));
      for (var t = 0; t < 320; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_together(tester), lessThan(0.001));
      }
      expect(find.text('eins'), findsNothing);
      expect(find.text('zwei'), findsOneWidget);
    });
  });

  group('a whole call, in every frame', () {
    for (final (size, insets) in const [
      (Size(440, 956), EdgeInsets.only(top: 62, bottom: 34)),
      (Size(402, 874), EdgeInsets.only(top: 62, bottom: 34)),
      (Size(375, 667), EdgeInsets.only(top: 20)),
      (Size(360, 640), EdgeInsets.only(top: 24)),
    ]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        testWidgets('${size.width.round()} × ${size.height.round()}, text × '
            '$scale', (tester) async {
          final page = await openTutorPage(
            tester,
            size: size,
            insets: insets,
            textScale: scale,
          );
          await _goThroughCall(tester, page);
        });
      }
    }

    testWidgets('with reduce motion too', (tester) async {
      final page = await openTutorPage(tester, reduceMotion: true);
      await _goThroughCall(tester, page);
    });
  });

  group('what stands in the learner\'s place', () {
    Finder line(CallLine line) => find.text(line.de);

    testWidgets('until the tutor is heard, that they come', (tester) async {
      final page = await openTutorPage(tester);
      await tapOrb(tester);
      expect(line(CallLine.coming('Nico')), findsOneWidget);
      expect(find.text('Nico will be here in a moment …'), findsOneWidget);
      page.session.show(status: LiveStatus.live);
      await frames(tester, 400);
      expect(line(CallLine.coming('Nico')), findsOneWidget);
      page.session.show(tutor: 'Hallo');
      await frames(tester, 400);
      expect(line(CallLine.coming('Nico')), findsNothing);
      expect(find.text('Nico will be here in a moment …'), findsNothing);
    });

    testWidgets('no greeting, and it is the learner\'s turn: that they may '
        'speak', (tester) async {
      final page = await openTutorPage(tester);
      await tapOrb(tester);
      page.session.show(status: LiveStatus.live, turn: CallTurn.learner);
      await frames(tester, 400);
      expect(line(CallLine.yourTurn), findsOneWidget);
    });

    testWidgets('the learner lets their turn go by, or taps the orb in it: '
        'that they may speak, until they do', (tester) async {
      final page = await inCall(tester);
      final session = page.session;
      session.show(turn: CallTurn.learner);
      await frames(tester, 400);
      expect(line(CallLine.yourTurn), findsNothing);
      session.show(waits: true);
      await frames(tester, 400);
      expect(line(CallLine.yourTurn), findsOneWidget);
      session.show(waits: false, student: 'Also');
      await frames(tester, 400);
      expect(line(CallLine.yourTurn), findsNothing);
      expect(find.text('Also'), findsOneWidget);

      session.show(tutor: 'Ja?');
      session.show(turn: CallTurn.learner);
      await frames(tester, 100);
      await tester.tap(orb);
      await frames(tester, 400);
      expect(line(CallLine.yourTurn), findsOneWidget);
      expect(find.text('Also'), findsNothing);
      session.show(student: 'Ich');
      await frames(tester, 400);
      expect(line(CallLine.yourTurn), findsNothing);
      // While they speak, a tap says nothing they don't know.
      await tester.tap(orb);
      await frames(tester, 400);
      expect(line(CallLine.yourTurn), findsNothing);
      expect(session.asked, ['start']);
    });

    testWidgets('the microphone off: that it is, and the orb turns it on', (
      tester,
    ) async {
      final page = await inCall(tester);
      page.session.show(student: 'Ich heiße Ana', muted: true);
      await frames(tester, 400);
      expect(line(CallLine.muted), findsOneWidget);
      expect(find.text('Ich heiße Ana'), findsNothing);
      await tester.tap(orb);
      expect(page.session.asked.last, 'mute false');
      page.session.show(muted: false);
      await frames(tester, 400);
      expect(line(CallLine.muted), findsNothing);
      expect(find.text('Ich heiße Ana'), findsOneWidget);
    });

    testWidgets('no connection: that it comes back; a tap does nothing', (
      tester,
    ) async {
      final page = await inCall(tester);
      page.session
        ..reconnecting = true
        ..show();
      await frames(tester, 400);
      expect(line(CallLine.again), findsOneWidget);
      await tester.tap(orb);
      expect(page.session.asked, ['start']);
      page.session
        ..reconnecting = false
        ..show();
      await frames(tester, 400);
      expect(line(CallLine.again), findsNothing);
    });

    testWidgets('its English only with help (A0–A1)', (tester) async {
      for (final help in const [true, false]) {
        await tester.pumpWidget(_alone(line: CallLine.yourTurn, help: help));
        expect(line(CallLine.yourTurn), findsOneWidget);
        expect(
          find.text(CallLine.yourTurn.en),
          help ? findsOneWidget : findsNothing,
        );
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  testWidgets('the newest words are in full ink, the other\'s are quieter', (
    tester,
  ) async {
    Color? ink(String text) => tester
        .widget<RichText>(find.text(text, findRichText: true))
        .text
        .style
        ?.color;
    final colors = AppTheme.light.colorScheme;
    for (final last in const [true, false]) {
      await tester.pumpWidget(
        _alone(tutor: 'Wie geht es dir?', learner: 'Gut.', learnerLast: last),
      );
      await tester.pumpAndSettle();
      expect(ink('Gut.'), last ? colors.onSurface : colors.onSurfaceVariant);
      expect(
        ink('Wie geht es dir?'),
        last ? colors.onSurfaceVariant : colors.onSurface,
      );
    }
  });

  testWidgets('a screen reader reads who said what, in German, and only the '
      'lines nobody would hear otherwise by itself', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_alone(tutor: 'Wie geht es dir?', learner: 'Gut.'));
    for (final said in ['Nico: Wie geht es dir?', 'Du: Gut.']) {
      final node = tester.getSemantics(find.bySemanticsLabel(said));
      expect(
        '${node.attributedLabel.attributes.single}',
        contains('de'),
        reason: said,
      );
      expect(node.flagsCollection.isLiveRegion, isFalse, reason: said);
    }
    for (final (line, aloud) in [
      (CallLine.muted, true),
      (CallLine.again, true),
      (CallLine.yourTurn, false),
    ]) {
      await tester.pumpWidget(_alone(line: line));
      await tester.pumpAndSettle();
      final node = tester.getSemantics(find.bySemanticsLabel(line.de));
      expect(node.flagsCollection.isLiveRegion, aloud, reason: line.de);
    }
    handle.dispose();
  });
}

/// The captions alone, in the room a phone of 402 × 874 has for them.
Widget _alone({
  String tutor = '',
  String learner = '',
  bool learnerLast = true,
  CallLine? line,
  bool help = false,
}) => MaterialApp(
  theme: AppTheme.light,
  home: Center(
    child: SizedBox(
      width: 402,
      height: 167,
      child: LiveCaptions(
        name: 'Nico',
        tutor: tutor,
        learner: learner,
        learnerLast: learnerLast,
        line: line,
        help: help,
        taught: const Stream.empty(),
      ),
    ),
  ),
);

/// Where every word on the page's [RollingWords] is, text by text.
List<List<Rect>> _words(WidgetTester tester) => [
  for (final text
      in find
          .descendant(
            of: find.byType(RollingWords),
            matching: find.byType(RichText),
          )
          .evaluate())
    _wordsIn(text.renderObject! as RenderParagraph),
];

List<Rect> _wordsIn(RenderParagraph paragraph) => [
  for (final word in RegExp(r'\S+').allMatches(paragraph.text.toPlainText()))
    paragraph
        .getBoxesForSelection(
          TextSelection(baseOffset: word.start, extentOffset: word.end),
        )
        .first
        .toRect()
        .shift(paragraph.localToGlobal(Offset.zero)),
];

/// Of all places where one thing follows another: how strongly the two show at
/// the same time, at most.
double _together(WidgetTester tester) {
  var most = 0.0;
  for (final place in find.byType(OneAfterOther).evaluate()) {
    final shown = <double>[];
    void look(Element e) {
      if (e.widget case final FadeTransition fade) {
        shown.add(fade.opacity.value);
      } else {
        e.visitChildren(look);
      }
    }

    place.visitChildren(look);
    shown.sort();
    if (shown.length > 1) most = math.max(most, shown[shown.length - 2]);
  }
  return most;
}

Rect _rectOf(Element e) {
  final box = e.renderObject! as RenderBox;
  return MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );
}

/// A call with everything that can happen in one, word by word, watched in
/// every frame ([_Watch]).
Future<void> _goThroughCall(WidgetTester tester, TutorPage page) async {
  final session = page.session;
  final watch = _Watch(tester);

  Future<void> go(int ms) async {
    for (var t = 0; t < ms; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      watch.look();
    }
  }

  Future<void> tutor(String text, {int every = 96}) async {
    final said = text.split(' ');
    for (var i = 1; i <= said.length; i++) {
      session.show(tutor: said.take(i).join(' '));
      await go(every);
    }
  }

  Future<void> learner(String text, {int every = 96}) async {
    final said = text.split(' ');
    for (var i = 1; i <= said.length; i++) {
      session.show(student: said.take(i).join(' '));
      await go(every);
    }
  }

  await tester.tap(orb);
  await go(400);
  session
    ..limits = const LiveLimits(limitSeconds: 600)
    ..show(status: LiveStatus.live);
  await go(200);
  await tutor('Hallo Ana! Schön, dass du da bist.');
  session.show(turn: CallTurn.learner);
  await go(200);
  await learner(
    'Hallo! Ich möchte heute über meinen neuen Garten sprechen, weil er so '
    'groß ist und ich noch gar nichts über Blumen weiß.',
  );
  session.show(turn: CallTurn.thinking);
  await go(300);
  const long =
      'Oh, ein Garten, wie schön! Was wächst denn schon bei dir? Manche fangen '
      'mit Tomaten an, andere mit Kräutern. Und wer hilft dir dabei?';
  await tutor(long);
  session.teach(const LiveWord('Garten', article: 'der', gloss: 'garden'));
  await go(700);
  expect(find.byType(WordCard), findsOneWidget);
  session.show(turn: CallTurn.learner);
  await go(300);
  // The learner answers: the card gives way to their words.
  await learner('Meine Nachbarin.');
  await go(400);
  expect(find.byType(WordCard), findsNothing);
  expect(find.text('Meine Nachbarin.'), findsOneWidget);
  await tutor('Toll!');
  session.show(turn: CallTurn.learner, waits: true);
  await go(400);
  session.show(waits: false, muted: true);
  await go(400);
  session.show(muted: false);
  session
    ..reconnecting = true
    ..show();
  await go(400);
  session
    ..reconnecting = false
    ..show();
  await go(400);
  await tutor('Bis bald, Ana!');
  session.show(status: LiveStatus.offline);
  await go(400);
  expect(watch.rolled, isTrue, reason: 'no text was long enough to roll');
  expect(tester.takeException(), isNull);
}

/// What holds in every frame of a call.
class _Watch {
  _Watch(this.tester)
    : _tutor = tester.getRect(find.byType(TutorCharacter)),
      _orb = tester.getRect(orb);

  final WidgetTester tester;
  final Rect _tutor, _orb;
  Map<Element, List<Rect>> _before = {};
  bool rolled = false;

  void look() {
    // The tutor and the orb stand still.
    expect(tester.getRect(find.byType(TutorCharacter)), _tutor);
    expect(tester.getRect(orb), _orb);

    final places = find.byType(RollingWords).evaluate().toList();
    final now = <Element, List<Rect>>{};
    for (final box in places) {
      RenderParagraph? text;
      void look(Element e) {
        if (e.renderObject case final RenderParagraph found) {
          text = found;
        } else {
          e.visitChildren(look);
        }
      }

      box.visitChildren(look);
      final words = now[box] = _wordsIn(text!);
      if (words.isEmpty) continue;
      final place = _rectOf(box);
      final before = _before[box];
      // A word that stands there stays where it is: only all of them together
      // move up, as a line too many comes.
      var up = 0.0;
      if (before != null && before.isNotEmpty) {
        up = words.first.top - before.first.top;
        expect(up, lessThanOrEqualTo(0));
        for (final (i, was) in before.indexed) {
          expect(words[i].left, was.left);
          expect(words[i].top - was.top, moreOrLessEquals(up, epsilon: 0.01));
        }
      }
      if (up < 0) rolled = true;
      // Once they stand, the newest word can be read, on a whole line.
      if (up == 0 && before != null && before.length == words.length) {
        expect(words.last.bottom, lessThanOrEqualTo(place.bottom + 1));
        expect(words.last.top, greaterThanOrEqualTo(place.top - 1));
      }
      final right = words.map((w) => w.right).reduce(math.max);
      expect(right, lessThanOrEqualTo(place.right + 0.5));
    }
    _before = now;

    // Never two texts on each other.
    expect(_together(tester), lessThan(0.001));

    // What is under the tutor's words keeps clear of them, and all of it of
    // the ring around the orb.
    final ring = _orb.inflate(9);
    final hers = places.isEmpty ? null : _rectOf(places.first);
    final others = [
      for (final e in [
        ...places.skip(1),
        ...find.byType(WordCard).evaluate(),
        ...find
            .descendant(
              of: find.byType(LiveCaptions),
              matching: find.byType(HelpLine),
            )
            .evaluate(),
      ])
        _rectOf(e),
    ];
    for (final box in others) {
      // (Two turns of the tutor's share the first place while they change.)
      if (hers != null && box.top > hers.top + 0.5) {
        expect(box.top, greaterThanOrEqualTo(hers.bottom - 0.01));
      }
      expect(box.bottom, lessThanOrEqualTo(ring.top - Space.lg + 0.01));
    }

    // The buttons keep clear of the ring too, and of the words.
    for (final button in find.byType(CallButton).evaluate()) {
      final box = _rectOf(button);
      expect(box.overlaps(ring), isFalse);
      if (hers != null) expect(box.overlaps(hers), isFalse);
      for (final other in others) {
        expect(box.overlaps(other), isFalse);
      }
    }
  }
}
