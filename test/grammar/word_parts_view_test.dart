// The page of "Wortbau" (2026-12-23): parts that are carried, thrown or tapped to
// their places in a word; how each is judged as it docks; and how the finished
// word goes into its sentence. What is seen, felt and heard of that.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/word_parts.dart';
import 'package:german_tutor_mobile/lab/exercise_kinds.dart' show RoundFrame;
import 'package:german_tutor_mobile/review/review_scheduler.dart' show Recall;
import 'package:german_tutor_mobile/widgets/exercise/answer_pill.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_page.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/verdict.dart';
import 'package:german_tutor_mobile/widgets/grammar/site_painter.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/answered_sentence.dart';
import 'package:german_tutor_mobile/widgets/grammar/word_parts_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/word_site.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart'
    show CardLook;
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../exercise/finger.dart';
import '../topics/topic_harness.dart';
import 'word_ask.dart';
import 'word_parts_fits.dart' show expectWordClear, placeOf, tileOf;

/// Two dots and "er" belong on it; "s" and "e" don't.
final _buch = wordOf(
  'plural.noun',
  'Ich lese zwei ___.',
  'B[ü]ch[er]',
  ['Buchs', 'Bucher'],
  de: 'das Buch, die Bücher',
  means: 'I’m reading two books.',
)!;

/// "er" belongs on it. Of "Kinden" the app says that there is no such word; of
/// "Kinds" nothing.
final _kind = wordOf(
  'plural.noun',
  'Wir haben zwei ___.',
  'Kind[er]',
  ['Kinds', 'Kinden'],
  de: 'das Kind, die Kinder',
  means: 'We have two children.',
)!;

/// "ge" belongs between its halves, and can be put in front.
final _kauf = wordOf(
  'tense.participle',
  'Wir haben schon Brot ___.',
  'ein[ge]kauf[t]',
  ['geeinkauft', 'einkauft'],
  de: 'einkaufen: ge- steht in der Mitte.',
  means: 'We’ve already bought bread.',
)!;

/// Its "e" becomes an "i".
final _sprich = wordOf(
  'conjugation.stem_change',
  '___ du gut Deutsch?',
  'Spr[i]chst',
  ['Sprechst', 'Spricht'],
  de: 'sprechen: du sprichst',
  means: 'Do you speak German well?',
)!;

class Log {
  final answers = <Recall>[];
  int nexts = 0;
}

Future<Log> open(
  WidgetTester tester,
  WordParts ask, {
  bool help = false,
  bool explains = true,
  bool reduceMotion = false,
  bool reader = false,
  double scale = 1,
  Size size = const Size(390, 844),
  int waits = 1300,
  bool round = false,
}) async {
  final log = Log();
  final view = WordPartsView(
    ask: ask,
    seed: 0,
    help: help,
    explains: explains,
    cues: StepCues.alone(onNext: () => log.nexts++),
    onAnswer: log.answers.add,
  );
  await show(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(accessibleNavigation: reader),
        child: round ? RoundFrame(child: view) : page(view),
      ),
    ),
    reduceMotion: reduceMotion,
    textScale: scale,
    size: size,
  );
  await frames(tester, waits);
  return log;
}

final Finder word = find.byKey(const ValueKey('word'));
Finder get _weiter => find.text('Weiter').hitTestable();
SitePainter painter(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(
              find.descendant(
                of: word,
                matching: find.byWidgetPredicate(
                  (w) => w is CustomPaint && w.painter is SitePainter,
                ),
              ),
            )
            .painter!
        as SitePainter;

/// The word as it stands there now.
List<PlacedPiece> frame(WidgetTester tester) {
  final SitePainter(:site, :row, :on) = painter(tester);
  return site.frame(row.at, on);
}

/// The place [at] on the page, as it is now.
Rect slot(WidgetTester tester, PartPlace at) =>
    painter(tester).site
        .slotOf(WordSite.at(frame(tester), at))
        .outerRect
        .shift(tester.getTopLeft(word));

/// What is on the word, to a screen reader.
String made(WidgetTester tester) => tester
    .widget<Semantics>(
      find.descendant(of: word, matching: find.byType(Semantics)).first,
    )
    .properties
    .attributedLabel!
    .string;

AnswerPill pill(WidgetTester tester, WordParts ask, String part) =>
    tester.widget(
      find.descendant(of: tileOf(ask, part), matching: find.byType(AnswerPill)),
    );

/// The reason under the sentence: why the last part was wrong, if that is said;
/// and whether the rule stands there.
({String? why, bool ruled}) reason(WidgetTester tester) {
  final all = find.byType(PageReason);
  if (all.evaluate().isEmpty) return (why: null, ruled: false);
  final PageReason(:told, :shown, :why) = tester.widget(all.last);
  return (why: told ?? shown ? why?.de : null, ruled: shown);
}

/// How the finished word looks in its sentence.
CardLook stands(WidgetTester tester, String word) => tester
    .widget<AnswerPill>(
      find.descendant(
        of: find.byType(PagePaper),
        matching: find.widgetWithText(AnswerPill, word),
      ),
    )
    .look;

/// How far the rule's line under its letters is drawn there; 0: not at all.
double sign(WidgetTester tester) {
  final lines = find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is CardUnderlinePainter,
  );
  if (lines.evaluate().isEmpty) return 0;
  final painter = tester.widget<CustomPaint>(lines).painter!;
  return (painter as CardUnderlinePainter).t.value;
}

/// A finger takes the tile with [part] to [place], and stays there.
Future<TestGesture> carryTo(
  WidgetTester tester,
  WordParts ask,
  String part,
  PartPlace place,
) {
  final from = tester.getCenter(tileOf(ask, part));
  return carry(tester, from, slot(tester, place).center - from);
}

/// [part] is tapped, and the finger is off it long enough for the next one.
Future<void> tap(WidgetTester tester, WordParts ask, String part) async {
  await tester.tap(tileOf(ask, part));
  await frames(tester, 300);
}

/// [there], but for a rounding hair.
Matcher isAt(Offset there) => offsetMoreOrLessEquals(there, epsilon: 0.1);

/// It is gone, with everything that was still to come.
Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  group('carried', () {
    testWidgets('a part is where the finger is, its place opens for it, and '
        'it becomes letters of the word there', (tester) async {
      final log = await open(tester, _buch);
      expect(made(tester), 'Buch');
      final shut = slot(tester, PartPlace.end);
      final from = tester.getCenter(tileOf(_buch, 'er'));
      final finger = await carryTo(tester, _buch, 'er', PartPlace.end);
      expect(tester.getCenter(tileOf(_buch, 'er')), isAt(shut.center));
      expect(pill(tester, _buch, 'er').held, isTrue);
      await frames(tester, 700);
      final now = WordSite.at(frame(tester), PartPlace.end);
      expect((now.near, now.shown), (1, 1));
      // Back out of it: it closes, and nothing has happened.
      await move(tester, finger, const Offset(-20, 200));
      await frames(tester, 700);
      expect(WordSite.at(frame(tester), PartPlace.end).near, 0);
      await letGo(tester, finger);
      await frames(tester, 1000);
      expect(tester.getCenter(tileOf(_buch, 'er')), isAt(from));
      expect(made(tester), 'Buch');
      expect(log.answers, isEmpty);
      // And in again.
      await letGo(tester, await carryTo(tester, _buch, 'er', PartPlace.end));
      expect(made(tester), 'Bucher');
      await frames(tester, 800);
      expect(WordSite.at(frame(tester), PartPlace.end).grown, 1);
      expect(pill(tester, _buch, 'er').onTap, isNull);
      expect(log.answers, isEmpty);
    });

    testWidgets('thrown at its place it flies there; thrown back down it goes '
        'home', (tester) async {
      final log = await open(tester, _kind);
      final from = tester.getCenter(tileOf(_kind, 'er'));
      final to = slot(tester, PartPlace.end).center - from;
      final finger = await tester.startGesture(from);
      var ms = 0;
      Future<void> goes(Offset by, int times, int each) async {
        for (var i = 0; i < times; i++) {
          ms += each;
          await finger.moveBy(by, timeStamp: Duration(milliseconds: ms));
          await tester.pump(Duration(milliseconds: each));
        }
      }

      await goes(to / 12, 12, 16);
      await goes(const Offset(0, 14), 3, 10);
      await finger.up(timeStamp: Duration(milliseconds: ms));
      await frames(tester, 1300);
      expect(made(tester), 'Kind');
      expect(log.answers, isEmpty);
      expect(tester.getCenter(tileOf(_kind, 'er')), isAt(from));
      // (Just off, but fast, and in its direction.)
      await tester.flingFrom(from, to / to.distance * 40, 1500);
      await frames(tester, 700);
      expect(log.answers, [Recall.knew]);
      await close(tester);
    });

    testWidgets('of two places the nearer one opens', (tester) async {
      final log = await open(tester, _kauf);
      final finger = await carryTo(tester, _kauf, 'ge', PartPlace.front);
      await frames(tester, 700);
      bool opens(PartPlace place) =>
          WordSite.at(frame(tester), place).near > 0.9;
      expect((opens(PartPlace.front), opens(PartPlace.between)), (true, false));
      await move(
        tester,
        finger,
        slot(tester, PartPlace.between).center -
            tester.getCenter(tileOf(_kauf, 'ge')),
      );
      await frames(tester, 700);
      expect((opens(PartPlace.front), opens(PartPlace.between)), (false, true));
      await letGo(tester, finger);
      await frames(tester, 700);
      expect(made(tester), 'eingekauf');
      expect(log.answers, isEmpty);
      await close(tester);
    });
  });

  group('tapped', () {
    testWidgets('a part flies to its place by itself, and the next one can be '
        'tapped meanwhile', (tester) async {
      final log = await open(tester, _buch);
      await tap(tester, _buch, 'er');
      await tap(tester, _buch, PartTile.dots);
      expect(log.answers, isEmpty);
      await frames(tester, 600);
      expect(log.answers, [Recall.knew]);
      expect(made(tester), 'Bücher');
      await frames(tester, 1300);
      expect(word, findsNothing);
      expect(stands(tester, 'Bücher'), CardLook.right);
      expect(reason(tester), (why: null, ruled: true));
      expect(log.nexts, 0);
      await frames(tester, 7000);
      expect(log.answers, [Recall.knew]);
      expect(log.nexts, 1);
    });

    testWidgets('"ge" could go to two places: both show, until one of them or '
        'the tile is tapped', (tester) async {
      final log = await open(tester, _kauf);
      expect(placeOf(PartPlace.between), findsNothing);
      await tap(tester, _kauf, 'ge');
      expect(pill(tester, _kauf, 'ge').look, CardLook.chosen);
      for (final place in [PartPlace.front, PartPlace.between]) {
        expect(placeOf(place).hitTestable(), findsOneWidget);
        expect(
          tester.getSize(placeOf(place)).shortestSide,
          greaterThanOrEqualTo(48),
        );
        expect(WordSite.at(frame(tester), place).near, greaterThan(0.5));
      }
      await tap(tester, _kauf, 'ge');
      expect(placeOf(PartPlace.between), findsNothing);
      expect(pill(tester, _kauf, 'ge').look, CardLook.offered);
      await tap(tester, _kauf, 'ge');
      await tester.tap(placeOf(PartPlace.between));
      await frames(tester, 700);
      expect(made(tester), 'eingekauf');
      expect(placeOf(PartPlace.front), findsNothing);
      await tap(tester, _kauf, 't');
      await frames(tester, 600);
      expect(log.answers, [Recall.knew]);
      await close(tester);
    });

    testWidgets('twice at once it is a slip: one goes, the other stays', (
      tester,
    ) async {
      final log = await open(tester, _kind);
      await tester.tap(tileOf(_kind, 'en'));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(tileOf(_kind, 'er'));
      await tester.pump(const Duration(milliseconds: 60));
      expect(pill(tester, _kind, 'en').look, CardLook.chosen);
      expect(pill(tester, _kind, 'er').look, CardLook.offered);
      expect(log.answers, isEmpty);
      await close(tester);
    });
  });

  group('a wrong part', () {
    testWidgets('sits there for a moment, goes home and dims; the word it '
        'would have made gets its reason at once, and that stays', (
      tester,
    ) async {
      final log = await open(tester, _kind);
      final tile = tileOf(_kind, 'en'), from = tester.getCenter(tile);
      await tester.tap(tile);
      var ms = 0;
      while (reason(tester).why == null) {
        await tester.pump(const Duration(milliseconds: 10));
        ms += 10;
        expect(ms, lessThan(500));
      }
      expect(reason(tester), (why: '„Kinden“ gibt es nicht.', ruled: false));
      // It is there till just before it goes home again.
      await frames(tester, WordPartsView.sits.inMilliseconds - 60);
      expect(
        tester.getCenter(tile),
        offsetMoreOrLessEquals(
          slot(tester, PartPlace.end).center,
          epsilon: 1.5,
        ),
      );
      expect(pill(tester, _kind, 'en').look, CardLook.chosen);
      await frames(tester, 100 + WordPartsView.dims.inMilliseconds);
      expect(pill(tester, _kind, 'en').look, CardLook.dimmed);
      expect(pill(tester, _kind, 'en').onTap, isNull);
      await frames(tester, 700);
      expect(tester.getCenter(tile), isAt(from));
      // Nothing is red, nothing is over: the word is as it was.
      expect(made(tester), 'Kind');
      expect(log.answers, isEmpty);
      expect(find.text('Weiß nicht').hitTestable(), findsOneWidget);
      await frames(tester, 5000);
      expect(reason(tester).why, isNotNull);
    });

    testWidgets('holds nobody up: the right one can follow at once. Then it '
        'wasn\'t known, and the page waits', (tester) async {
      final log = await open(tester, _kind);
      await tap(tester, _kind, 'en');
      await tap(tester, _kind, 'er');
      await frames(tester, 700);
      expect(log.answers, [Recall.notYet]);
      expect(made(tester), 'Kinder');
      await frames(tester, 1300);
      expect(reason(tester), (why: '„Kinden“ gibt es nicht.', ruled: true));
      expect(stands(tester, 'Kinder'), CardLook.reveal);
      await frames(tester, 20000);
      expect(log.nexts, 0);
      await tester.tap(_weiter);
      expect(log.nexts, 1);
    });

    testWidgets('the app knows nothing of takes the last one\'s reason away', (
      tester,
    ) async {
      await open(tester, _kind);
      await tap(tester, _kind, 'en');
      await frames(tester, 1200);
      expect(reason(tester).why, isNotNull);
      await tap(tester, _kind, 's');
      await frames(tester, 1200);
      expect(reason(tester).why, isNull);
      expect(pill(tester, _kind, 's').look, CardLook.dimmed);
    });

    testWidgets(
      'that has another reason: the one has left before the other can '
      'be read',
      (tester) async {
        await open(tester, _kauf);
        double seen(String reason) {
          final all = find.textContaining(reason);
          if (all.evaluate().isEmpty) return 0;
          final fades = find.ancestor(
            of: all,
            matching: find.byType(FadeTransition),
          );
          return tester
              .widgetList<FadeTransition>(fades)
              .fold(1, (seen, one) => seen * one.opacity.value);
        }

        await tester.tap(tileOf(_kauf, 'en'));
        await frames(tester, 1500);
        expect(seen('Das Partizip endet'), closeTo(1, 0.01));
        await tester.tap(tileOf(_kauf, 'ge'));
        await tester.pump();
        await tester.tap(placeOf(PartPlace.front));
        for (var t = 0; t < 1500; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
          final both = [seen('Das Partizip endet'), seen('nicht am Anfang')];
          expect(both.reduce(math.min), lessThan(0.15), reason: '$t ms: $both');
        }
        expect(seen('nicht am Anfang'), closeTo(1, 0.01));
        await close(tester);
      },
    );

    testWidgets('has no reason from B1 on', (tester) async {
      await open(tester, _kind, explains: false);
      await tap(tester, _kind, 'en');
      await frames(tester, 1200);
      expect(reason(tester).why, isNull);
      expect(pill(tester, _kind, 'en').look, CardLook.dimmed);
    });

    testWidgets('that is wrong only there doesn\'t dim: "ge" can still go '
        'between', (tester) async {
      final log = await open(tester, _kauf);
      await tap(tester, _kauf, 'ge');
      await tester.tap(placeOf(PartPlace.front));
      await frames(tester, 1600);
      expect(reason(tester).why, 'Das ge- steht hier nicht am Anfang.');
      expect(pill(tester, _kauf, 'ge').look, CardLook.offered);
      // (Now there is only one place left for it.)
      await tap(tester, _kauf, 'ge');
      await frames(tester, 600);
      expect(made(tester), 'eingekauf');
      await tap(tester, _kauf, 't');
      await frames(tester, 600);
      expect(log.answers, [Recall.notYet]);
      await close(tester);
    });

    testWidgets('can be taken from right where it is wrong, or tapped there: '
        'nobody waits until it is home', (tester) async {
      Future<void> goesWrong() async {
        await open(tester, _kauf);
        await tap(tester, _kauf, 'ge');
        await tester.tap(placeOf(PartPlace.front));
        while (reason(tester).why == null) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        await frames(tester, 300);
        expect(
          tester.getCenter(tileOf(_kauf, 'ge')),
          offsetMoreOrLessEquals(
            slot(tester, PartPlace.front).center,
            epsilon: 1.5,
          ),
        );
      }

      await goesWrong();
      final from = tester.getCenter(tileOf(_kauf, 'ge'));
      final finger = await tester.startGesture(from);
      await move(tester, finger, const Offset(0, 60));
      expect(pill(tester, _kauf, 'ge').held, isTrue);
      // (It would have gone home by now.)
      await frames(tester, 600);
      expect(
        tester.getCenter(tileOf(_kauf, 'ge')),
        isAt(from + const Offset(0, 60)),
      );
      final to = slot(tester, PartPlace.between).center;
      await move(tester, finger, to - from - const Offset(0, 60));
      await letGo(tester, finger);
      await frames(tester, 600);
      expect(made(tester), 'eingekauf');
      await close(tester);

      await goesWrong();
      await tester.tap(tileOf(_kauf, 'ge'));
      await frames(tester, 700);
      expect(made(tester), 'eingekauf');
      await close(tester);
    });
  });

  group('the finished word', () {
    testWidgets('lights, flies into its sentence and has its sign there 1.6 s '
        'after the last tap', (tester) async {
      for (final (ask, first, last) in [
        (_buch, 'er', PartTile.dots),
        (_buch, PartTile.dots, 'er'),
        (_sprich, null, 'i'),
      ]) {
        await open(tester, ask);
        if (first != null) {
          await tap(tester, ask, first);
          await frames(tester, 900);
        }
        await tester.tap(tileOf(ask, last));
        await tester.pump();
        var ms = 0, lit = false;
        while (sign(tester) < 1) {
          await tester.pump(const Duration(milliseconds: 10));
          ms += 10;
          expect(ms, lessThanOrEqualTo(1600), reason: ask.word);
          if (word.evaluate().isEmpty) continue;
          if (painter(tester).flies.value == 0) {
            lit |= painter(tester).lights.value == 1;
          }
        }
        expect(lit, isTrue);
        expect(ms, greaterThan(1300));
        await close(tester);
      }
    });

    testWidgets('lands exactly as the pill that then stands there', (
      tester,
    ) async {
      await open(tester, _buch);
      await tap(tester, _buch, 'er');
      await tester.tap(tileOf(_buch, PartTile.dots));
      Rect? goal;
      while (word.evaluate().isNotEmpty) {
        final at = painter(tester).goal().pill;
        goal = at.shift(tester.getTopLeft(word));
        await tester.pump(const Duration(milliseconds: 10));
      }
      final there = tester.getRect(cardOf('Bücher').last);
      expect(goal!.center, isAt(there.center));
      expect(goal.width, moreOrLessEquals(there.width, epsilon: 0.1));
      await close(tester);
    });

    testWidgets('with "Weiß nicht" its parts come one after the other', (
      tester,
    ) async {
      final log = await open(tester, _kauf);
      await tester.tap(find.text('Weiß nicht'));
      expect(log.answers, [Recall.notYet]);
      await tester.pump(const Duration(milliseconds: 200));
      expect(pill(tester, _kauf, 'ge').look, CardLook.chosen);
      expect(pill(tester, _kauf, 't').look, CardLook.offered);
      await frames(tester, 200);
      expect(pill(tester, _kauf, 't').look, CardLook.chosen);
      await frames(tester, 2000);
      expect(word, findsNothing);
      expect(stands(tester, 'eingekauft'), CardLook.reveal);
      expect(reason(tester), (why: null, ruled: true));
      await frames(tester, 20000);
      expect(log.answers, [Recall.notYet]);
      expect(log.nexts, 0);
    });

    testWidgets(
      'also while a part that belongs elsewhere still flies to a wrong '
      'place',
      (tester) async {
        for (final ms in [40, 200, 700]) {
          final log = await open(tester, _kauf);
          // "ge" to the front: it belongs in the middle.
          await tester.tap(tileOf(_kauf, 'ge'));
          await frames(tester, 600);
          await tester.tap(placeOf(PartPlace.front));
          await frames(tester, ms);
          await tester.tap(find.text('Weiß nicht'));
          expect(log.answers, [Recall.notYet]);
          await frames(tester, 3000);
          expect(word, findsNothing, reason: '$ms');
          expect(stands(tester, 'eingekauft'), CardLook.reveal, reason: '$ms');
          await tester.pumpWidget(const SizedBox());
        }
      },
    );

    testWidgets('needn\'t be waited for: "Weiter" is there at once', (
      tester,
    ) async {
      final log = await open(tester, _kind);
      await tap(tester, _kind, 'er');
      await frames(tester, 200);
      expect(log.answers, [Recall.knew]);
      expect(word, findsOneWidget);
      await tester.tap(_weiter);
      expect(log.nexts, 1);
      await close(tester);
    });

    testWidgets('with a finger on the paper keeps the page', (tester) async {
      final log = await open(tester, _kind);
      await tap(tester, _kind, 'er');
      await frames(tester, 1700);
      await tester.tapAt(tester.getCenter(find.byType(PagePaper)));
      await frames(tester, 9000);
      expect(log.nexts, 0);
    });
  });

  group('what the hand feels:', () {
    const click = 'HapticFeedbackType.selectionClick';
    const light = 'HapticFeedbackType.lightImpact';
    const well = 'HapticFeedbackType.successNotification';

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      final right = platform == TargetPlatform.iOS ? well : light;
      testWidgets('picked up, a place that opens, docked, and right '
          '(${platform.name})', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        final felt = recordHaptics(tester);
        await open(tester, _buch);
        felt.clear();
        final finger = await carryTo(tester, _buch, 'er', PartPlace.end);
        expect(felt, [click, click]);
        felt.clear();
        await letGo(tester, finger);
        await frames(tester, 900);
        expect(felt, [light]);
        felt.clear();
        await tap(tester, _buch, PartTile.dots);
        expect(felt, [click]);
        await frames(tester, 900);
        expect(felt, [click, right]);
        await close(tester);
        debugDefaultTargetPlatformOverride = null;
      });
    }

    testWidgets('nothing for a wrong one, nor at the end if there was one', (
      tester,
    ) async {
      final felt = recordHaptics(tester);
      await open(tester, _kind);
      felt.clear();
      await tap(tester, _kind, 'en');
      await frames(tester, 1500);
      expect(felt, [click]);
      felt.clear();
      await tap(tester, _kind, 'er');
      await frames(tester, 1500);
      expect(felt, [click, light]);
      await close(tester);
    });
  });

  group('with reduce motion', () {
    testWidgets('it can still be carried, and everything is there at once', (
      tester,
    ) async {
      final log = await open(tester, _buch, reduceMotion: true);
      final finger = await carryTo(tester, _buch, 'er', PartPlace.end);
      expect(painter(tester).row.moving, isFalse);
      expect(WordSite.at(frame(tester), PartPlace.end).near, 1);
      await letGo(tester, finger);
      expect(made(tester), 'Bucher');
      expect(WordSite.at(frame(tester), PartPlace.end).grown, 1);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(tileOf(_buch, PartTile.dots));
      await tester.pump();
      expect(log.answers, [Recall.knew]);
      expect(made(tester), 'Bücher');
      final SitePainter(:falls, :lights, :flies) = painter(tester);
      expect((falls.value, lights.value, flies.value), (1, 1, 0));
      // The finished word can be seen; then it is in its sentence.
      await tester.pump(WordPartsView.stands);
      await tester.pump(const Duration(milliseconds: 16));
      expect(word, findsNothing);
      expect(sign(tester), 1);
      expect(reason(tester).ruled, isTrue);
      await frames(tester, 7000);
      expect(log.nexts, 1);
    });

    testWidgets('a wrong one stands at its place, is named, and is home', (
      tester,
    ) async {
      await open(tester, _kind, reduceMotion: true);
      final tile = tileOf(_kind, 'en'), from = tester.getCenter(tile);
      await tester.tap(tile);
      await tester.pump();
      expect(tester.getCenter(tile), isAt(slot(tester, PartPlace.end).center));
      expect(reason(tester).why, '„Kinden“ gibt es nicht.');
      await tester.pump(WordPartsView.sits);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump();
      expect(tester.getCenter(tile), isAt(from));
      expect(pill(tester, _kind, 'en').look, CardLook.dimmed);
      await close(tester);
    });
  });

  testWidgets('for a screen reader every part is a button, each place says the '
      'word it makes, and what stands there is said', (tester) async {
    final handle = tester.ensureSemantics();
    final log = await open(tester, _kauf, reader: true, help: true);
    expect(
      tester.getSemantics(find.bySemanticsLabel('einkauf')),
      isSemantics(isButton: false, isLiveRegion: true),
    );
    for (final part in ['ge', 't', 'en']) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(part)),
        isSemantics(isButton: true, isSelected: false, hasTapAction: true),
      );
    }
    tester.semantics.tap(find.semantics.byLabel('ge'));
    await frames(tester, 300);
    expect(
      tester.getSemantics(find.bySemanticsLabel('ge')),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    for (final built in ['geeinkauf', 'eingekauf']) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(built)),
        isSemantics(isButton: true, hasTapAction: true),
      );
    }
    tester.semantics.tap(find.semantics.byLabel('eingekauf'));
    await frames(tester, 900);
    expect(find.semantics.byLabel('ge'), findsNothing);
    expect(
      tester.getSemantics(find.bySemanticsLabel('eingekauf')),
      isSemantics(isButton: false, isLiveRegion: true),
    );
    // A wrong part: why is said.
    tester.semantics.tap(find.semantics.byLabel('en'));
    await frames(tester, 900);
    expect(
      find.bySemanticsLabel(RegExp('Das Partizip endet hier auf -t')),
      findsOneWidget,
    );
    tester.semantics.tap(find.semantics.byLabel('t'));
    await frames(tester, 2000);
    expect(log.answers, [Recall.notYet]);
    expect(
      find.bySemanticsLabel(RegExp('Wir haben schon Brot eingekauft')),
      findsOneWidget,
    );
    expect(find.semantics.byLabel('en'), findsNothing);
    handle.dispose();
  });

  testWidgets('two dots are read as the letter they make', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, _buch, reader: true);
    expect(
      tester.getSemantics(find.bySemanticsLabel('ü')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    handle.dispose();
  });

  testWidgets(
    'the sheet goes down for a verdict and a reason, and stays clear of '
    'the word that is being built',
    (tester) async {
      for (final (size, scale) in const [
        (Size(390, 844), 1.0),
        (Size(390, 844), 1.6),
        (Size(320, 568), 1.0),
        (Size(320, 568), 1.6),
      ]) {
        for (final (help, explains) in const [
          (true, true),
          (false, true),
          (false, false),
        ]) {
          for (final (ask, wrong) in [
            (_kauf, 'en'),
            (_kind, 'en'),
            (_buch, 'e'),
          ]) {
            final what = '${ask.full} $size $scale $help $explains';
            await open(
              tester,
              ask,
              help: help,
              explains: explains,
              scale: scale,
              size: size,
              round: true,
            );
            expectWordClear(tester, reason: what);
            await tester.tap(tileOf(ask, wrong));
            for (var t = 0; t < 1500; t += 32) {
              await tester.pump(const Duration(milliseconds: 32));
              expectWordClear(tester, reason: '$what, after $t ms');
            }
            expect(find.byType(VerdictLine), findsOneWidget, reason: what);
            await close(tester);
          }
        }
      }
    },
  );

  group('on a small phone at large text', () {
    const small = Size(320, 568);

    testWidgets('the word and its tiles are in sight; what stands over them '
        'moves only on the app\'s spring', (tester) async {
      await open(tester, _kauf, help: true, scale: 1.6, size: small);
      final foot = tester.getRect(find.byType(PageFoot));
      final window = tester.getRect(find.byType(ExercisePage));
      Rect paper() => tester.getRect(find.byType(PagePaper));
      for (final part in ['ge', 't', 'en']) {
        final tile = tester.getRect(tileOf(_kauf, part));
        expect(tile.bottom, lessThanOrEqualTo(foot.top));
        expect(tile.top, greaterThan(tester.getRect(word).bottom - 1));
      }
      var last = paper().top;
      Future<void> goes(int ms) async {
        for (var t = 0; t < ms; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.takeException(), isNull);
          final now = paper().top;
          // (A jump would be the height of the verdict or a reason, 75 pt or
          // more. The spring does 8 % of its way in a frame at the most, and the
          // way is as long as those two together.)
          expect((now - last).abs(), lessThan(20));
          last = now;
        }
      }

      // Its reason comes into sight.
      await tester.tap(tileOf(_kauf, 'en'));
      await goes(1500);
      final told = tester.getRect(find.byType(PageReason).last);
      expect(told.top, greaterThanOrEqualTo(window.top));
      // The finished word goes to where its sentence is.
      await tester.tap(tileOf(_kauf, 'ge'));
      await goes(300);
      await tester.tap(placeOf(PartPlace.between));
      await goes(900);
      await tester.tap(tileOf(_kauf, 't'));
      await goes(1900);
      expect(word, findsNothing);
      final stands = tester.getRect(cardOf('eingekauft').last);
      expect(stands.top, greaterThanOrEqualTo(window.top));
      expect(stands.bottom, lessThanOrEqualTo(foot.top));
      // Then the rule does.
      await goes(1500);
      expectRuleInSight(tester);
      await close(tester);
    });
  });

  testWidgets('a page that is turned round has everything in its place, '
      'whatever was going on', (tester) async {
    for (final (what, ms) in [
      ('open', -1),
      ('on its way', 100),
      ('sits there', 400),
      ('home again', 1500),
    ]) {
      final log = await open(tester, _kind);
      if (ms > 0) {
        await tester.tap(tileOf(_kind, 'en'));
        await frames(tester, ms);
      }
      tester.view.physicalSize = const Size(700, 390) * 3;
      await tester.pump();
      expect(tester.takeException(), isNull, reason: what);
      await frames(tester, 2000);
      expect(tester.takeException(), isNull, reason: what);
      expect(made(tester), 'Kind', reason: what);
      expect(log.answers, isEmpty, reason: what);
      await tester.tap(tileOf(_kind, 'er'));
      await frames(tester, 100);
      tester.view.physicalSize = const Size(390, 844) * 3;
      await frames(tester, 2600);
      expect(tester.takeException(), isNull, reason: what);
      expect(log.answers, [ms < 0 ? Recall.knew : Recall.notYet]);
      expect(word, findsNothing);
      expect(cardOf('Kinder'), findsOneWidget, reason: what);
      await close(tester);
    }
  });
}
