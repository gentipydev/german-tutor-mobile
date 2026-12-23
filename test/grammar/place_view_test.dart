// Wohin oder wo? on its pages (2026-12-23): which picture fits the sentence,
// which word fits the picture, and before them the picture to play with.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/grammar/place.dart';
import 'package:german_tutor_mobile/grammar/practice.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/exercise/exercise_parts.dart';
import 'package:german_tutor_mobile/widgets/exercise/form_strip.dart';
import 'package:german_tutor_mobile/widgets/grammar/grammar_card_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/place/place_picture.dart';
import 'package:german_tutor_mobile/widgets/grammar/place/place_scene.dart';
import 'package:german_tutor_mobile/widgets/grammar/place_play_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/place_view.dart';
import 'package:german_tutor_mobile/widgets/grammar/stage/rule_scene_view.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/topics/single_step.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';

import '../course/course_harness.dart' hide marks;
import '../course/fake_sound.dart';
import '../topics/topic_harness.dart';
import 'fake_grammar.dart';
import 'own_practice.dart' hide show;
import 'place_pieces.dart';

/// A picture to pick: the sentence is about the mouse that runs about under the
/// table (the dative).
PlaceStep get _pictures => placeStep('a2_mouse_under_table');

/// A word to pick: the cat jumps onto the cupboard (the accusative).
PlaceStep get _word => placeStep('a2_cat_on_cupboard');

Future<(List<bool>, List<String>)> open(
  WidgetTester tester,
  PlaceStep step, {
  bool help = true,
  bool reduceMotion = false,
  Size size = const Size(390, 844),
  double textScale = 1,
  int seed = 3,
  int settle = 1300,
}) async {
  useSound();
  final answers = <bool>[], log = <String>[];
  await show(
    tester,
    page(
      SingleStepView(
        step: step,
        help: help,
        seed: seed,
        rule: placeRule,
        cues: StepCues.alone(onNext: () => log.add('next')),
        onAnswer: answers.add,
      ),
    ),
    reduceMotion: reduceMotion,
    size: size,
    textScale: textScale,
  );
  await frames(tester, settle);
  return (answers, log);
}

Future<List<String>> openPlay(
  WidgetTester tester,
  PlaceStep step, {
  bool help = true,
  bool reduceMotion = false,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  useSound();
  final log = <String>[];
  await show(
    tester,
    page(
      PlacePlayView(
        step: step,
        help: help,
        rule: placeRule,
        cues: StepCues.alone(onNext: () => log.add('next')),
      ),
    ),
    reduceMotion: reduceMotion,
    size: size,
    textScale: textScale,
  );
  await frames(tester, 900);
  return log;
}

Finder cardFor(PlaceWay way) => find.byKey(ValueKey('place-${way.name}'));

PlaceCard cardOfWay(WidgetTester tester, PlaceWay way) =>
    tester.widget<PlaceCard>(cardFor(way));

PlacePose poseOf(WidgetTester tester, PlaceWay way) =>
    cardOfWay(tester, way).pose.value;

/// What the one picture of a page shows now.
PlacePose pose(WidgetTester tester) =>
    tester.widget<PlacePictureView>(find.byType(PlacePictureView)).pose.value;

/// What a screen reader is given of the sentence on the paper.
bool says(String sentence) =>
    find.semantics.byLabel(sentence).evaluate().isNotEmpty;

const _play = ValueKey('place-play');

/// Carries the thing of the picture to play with from [from] to [to] of its
/// way, in steps, and leaves the finger on it.
Future<TestGesture> carry(
  WidgetTester tester,
  double from,
  List<double> to, {
  TestGesture? with_,
}) async {
  final box = tester.getRect(find.byKey(_play));
  final scale = box.width / PlaceScene.box.width;
  Offset at(double x) => Offset(box.left + x * scale, box.center.dy);
  final finger = with_ ?? await tester.startGesture(at(from));
  var here = from;
  for (final x in to) {
    for (var s = 1; s <= 6; s++) {
      await finger.moveTo(at(here + (x - here) * s / 6));
      await tester.pump(const Duration(milliseconds: 16));
    }
    here = x;
  }
  return finger;
}

void main() {
  group('which picture fits', () {
    testWidgets('the sentence on its paper, two pictures as buttons that say '
        'what happens in them, and "Weiß nicht"', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, _pictures);
      expect(find.text('Welches Bild passt?'), findsOneWidget);
      expect(find.text('Which picture fits?'), findsOneWidget);
      expect(says('Die Maus läuft unter dem Tisch.'), isTrue);
      for (final label in [
        'Wohin? Von außen hinein.',
        'Wo? Die ganze Zeit dort.',
      ]) {
        final node = find.semantics.byLabel(label);
        expect(node, findsOne);
        final data = node.evaluate().single.getSemanticsData();
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.hasAction(SemanticsAction.tap), isTrue);
        expect(
          data.attributedLabel.attributes.single,
          isA<LocaleStringAttribute>(),
        );
      }
      expect(find.text(PageFoot.unsure).hitTestable(), findsOneWidget);
      expect(find.byType(ContinueButton), findsNothing);
      // Why isn't said before it is answered, nor what it means: that would say
      // which picture it is.
      expect(find.text('Wo? Dativ: dem Tisch'), findsNothing);
      final meaning = find.text(
        '“The mouse is running around under the table.”',
      );
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.ancestor(
                of: meaning,
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity,
        0,
      );
      // Two pictures side by side, each large enough for a finger.
      final a = tester.getRect(cardFor(PlaceWay.into));
      final b = tester.getRect(cardFor(PlaceWay.inside));
      expect(a.size, b.size);
      expect(a.top, b.top);
      expect(a.overlaps(b), isFalse);
      expect(a.height, greaterThanOrEqualTo(48));
      handle.dispose();
    });

    testWidgets('they take turns, never both at once', (tester) async {
      await open(tester, _pictures, settle: 0);
      final scene = PlaceScene.of(_pictures.place, _pictures.relation)!;
      var into = poseOf(tester, PlaceWay.into).x;
      var inside = poseOf(tester, PlaceWay.inside).x;
      var first = 0, second = 0;
      final reached = <double>{};
      // Three rounds of them, frame by frame.
      for (var t = 0; t < 3 * 3400; t += 20) {
        await tester.pump(const Duration(milliseconds: 20));
        final a = poseOf(tester, PlaceWay.into),
            b = poseOf(tester, PlaceWay.inside);
        final movedA = (a.x - into).abs() > 0.01 && a.seen == 1;
        final movedB = (b.x - inside).abs() > 0.01;
        expect(movedA && movedB, isFalse, reason: 'both at $t ms');
        if (movedA) first++;
        if (movedB) second++;
        into = a.x;
        inside = b.x;
        reached
          ..add(a.x)
          ..add(b.x);
        // The one stays inside all the time; the other has no line yet.
        expect(b.inside, 1);
        expect(
          b.x,
          inInclusiveRange(scene.rest - scene.sway, scene.rest + scene.sway),
        );
        expect([a.sign, b.sign], everyElement(PlaceCase.none));
        // The room is fuller only with the thing in it.
        expect(a.inside > 0.5, scene.walk().isInside(a.x), reason: '${a.x}');
      }
      expect(first, greaterThan(100));
      expect(second, greaterThan(100));
      // From outside to its place; and to and fro about it.
      expect(reached, contains(scene.near));
      expect(reached, contains(closeTo(scene.rest, 0.01)));
      expect(reached, contains(closeTo(scene.rest + scene.sway, 0.5)));
    });

    testWidgets('the right one: it is sage and the other pale, each says what '
        'happened in it, the sentence shows its sign and why, and the page '
        'goes on by itself', (tester) async {
      final haptics = recordHaptics(tester);
      final (answers, log) = await open(tester, _pictures);
      await tester.tap(cardFor(PlaceWay.inside));
      await tester.pump();
      expect(answers, [true]);
      expect(cardOfWay(tester, PlaceWay.inside).look, CardLook.chosen);
      // (While it is taken in there is nothing to go on with.)
      expect(find.byType(ContinueButton), findsNothing);
      await frames(tester, 400);
      expect(cardOfWay(tester, PlaceWay.inside).look, CardLook.right);
      expect(cardOfWay(tester, PlaceWay.into).look, CardLook.dimmed);
      expect(find.byType(ContinueButton).hitTestable(), findsOneWidget);
      expect(haptics.where((h) => h.contains('lightImpact')), hasLength(1));
      await frames(tester, 1300);
      // From the tap to the sentence with its sign: 1.6 s at most.
      final a = poseOf(tester, PlaceWay.into),
          b = poseOf(tester, PlaceWay.inside);
      expect((a.sign, a.drawn), (PlaceCase.accusative, 1));
      expect((b.sign, b.drawn), (PlaceCase.dative, 1));
      expect(find.text('Wo? Dativ: dem Tisch'), findsOneWidget);
      expect(find.text('Where? Dative: dem Tisch'), findsOneWidget);
      expect(log, isEmpty);
      await frames(tester, 5000);
      expect(log, ['next']);
    });

    testWidgets('a wrong one turns pale, the right one shows, nothing is felt, '
        'and the page waits', (tester) async {
      final haptics = recordHaptics(tester);
      final (answers, log) = await open(tester, _pictures);
      haptics.clear();
      await tester.tap(cardFor(PlaceWay.into));
      await frames(tester, 400);
      expect(answers, [false]);
      expect(cardOfWay(tester, PlaceWay.into).look, CardLook.dimmed);
      await frames(tester, 400);
      expect(cardOfWay(tester, PlaceWay.inside).look, CardLook.reveal);
      await frames(tester, 1200);
      expect(find.text('Wo? Dativ: dem Tisch'), findsOneWidget);
      expect(poseOf(tester, PlaceWay.inside).drawn, 1);
      // (Only the touch itself was felt.)
      expect(haptics.where((h) => !h.contains('selectionClick')), isEmpty);
      await frames(tester, 6000);
      expect(log, isEmpty);
      // A second tap is no second answer.
      await tester.tap(cardFor(PlaceWay.inside), warnIfMissed: false);
      await tester.pump();
      expect(answers, [false]);
      await tester.tap(find.byType(ContinueButton));
      expect(log, ['next']);
    });

    testWidgets('"Weiß nicht" shows the right one', (tester) async {
      final (answers, _) = await open(tester, _pictures);
      await tester.tap(find.text(PageFoot.unsure));
      await frames(tester, 1800);
      expect(answers, [false]);
      expect(cardOfWay(tester, PlaceWay.inside).look, CardLook.reveal);
      expect(cardOfWay(tester, PlaceWay.into).look, CardLook.dimmed);
      expect(find.text('Wo? Dativ: dem Tisch'), findsOneWidget);
    });

    testWidgets('"Weiter" goes on at once, while things still move', (
      tester,
    ) async {
      final (_, log) = await open(tester, _pictures);
      await tester.tap(cardFor(PlaceWay.inside));
      await frames(tester, 400);
      await tester.tap(find.byType(ContinueButton));
      expect(log, ['next']);
    });

    testWidgets('with reduce motion both stand with their lines from the '
        'start, and everything is there at once', (tester) async {
      final (answers, _) = await open(tester, _pictures, reduceMotion: true);
      final a = poseOf(tester, PlaceWay.into),
          b = poseOf(tester, PlaceWay.inside);
      // The arrow over the edge, the point inside: that tells them apart.
      expect((a.sign, a.drawn), (PlaceCase.accusative, 1));
      expect((b.sign, b.drawn), (PlaceCase.dative, 1));
      await frames(tester, 3000);
      expect(poseOf(tester, PlaceWay.into).x, a.x);
      expect(poseOf(tester, PlaceWay.inside).x, b.x);
      await tester.tap(cardFor(PlaceWay.inside));
      await tester.pump();
      expect(answers, [true]);
      expect(cardOfWay(tester, PlaceWay.inside).look, CardLook.right);
      expect(find.byType(ContinueButton).hitTestable(), findsOneWidget);
      expect(find.text('Wo? Dativ: dem Tisch'), findsOneWidget);
    });

    testWidgets('the pictures stand in an order of their own for each seed', (
      tester,
    ) async {
      final lefts = <bool>{};
      for (var seed = 0; seed < 8; seed++) {
        await open(tester, _pictures, seed: seed, settle: 100);
        lefts.add(
          tester.getRect(cardFor(PlaceWay.into)).left <
              tester.getRect(cardFor(PlaceWay.inside)).left,
        );
        await tester.pumpWidget(const SizedBox());
      }
      expect(lefts, {true, false});
    });

    testWidgets('at A2 there is no English on it', (tester) async {
      await open(tester, _pictures, help: false);
      expect(find.text('Which picture fits?'), findsNothing);
      await tester.tap(cardFor(PlaceWay.inside));
      await frames(tester, 1800);
      expect(find.text('Wo? Dativ: dem Tisch'), findsOneWidget);
      expect(find.text('Where? Dative: dem Tisch'), findsNothing);
      expect(find.textContaining('The mouse'), findsNothing);
    });
  });

  group('which word fits', () {
    testWidgets('one picture plays over a sentence with a gap, and two words '
        'are there for it', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, _word);
      expect(find.text('Welches Wort passt?'), findsOneWidget);
      expect(find.byType(PlacePictureView), findsOneWidget);
      expect(find.semantics.byLabel('Wohin? Von außen hinein.'), findsOne);
      expect(cardOf('den').hitTestable(), findsOneWidget);
      expect(cardOf('dem').hitTestable(), findsOneWidget);
      expect(says('Die Katze springt auf … Schrank.'), isTrue);
      // It plays: over the edge, again and again.
      final seen = <double>{};
      for (var t = 0; t < 2400; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
        seen.add(pose(tester).x);
        expect(pose(tester).sign, PlaceCase.none);
      }
      expect(seen.length, greaterThan(10));
      handle.dispose();
    });

    testWidgets('the right word stands in the sentence, the picture says what '
        'happened, and under the paper stands why', (tester) async {
      final (answers, _) = await open(tester, _word);
      await tester.tap(cardOf('den').hitTestable());
      await frames(tester, 2000);
      expect(answers, [true]);
      expect(
        (pose(tester).sign, pose(tester).drawn),
        (PlaceCase.accusative, 1),
      );
      expect(find.text('Wohin? Akkusativ: den Schrank'), findsOneWidget);
      expect(find.byType(ContinueButton).hitTestable(), findsOneWidget);
    });

    testWidgets('a wrong word is told why, with its three forms, and becomes '
        'the right one', (tester) async {
      final (answers, _) = await open(tester, _word);
      await tester.tap(cardOf('dem').hitTestable());
      await frames(tester, 3600);
      expect(answers, [false]);
      expect(find.byType(FormStrip), findsOneWidget);
      expect(find.text('„dem Schrank“ ist Dativ.'), findsOneWidget);
      expect(find.text('Wohin? Akkusativ: den Schrank'), findsOneWidget);
      expect(pose(tester).sign, PlaceCase.accusative);
    });

    testWidgets('two words or one: "in den" and "im" are a pill each', (
      tester,
    ) async {
      final (answers, _) = await open(tester, placeStep('a2_cat_into_garden'));
      expect(cardOf('in den').hitTestable(), findsOneWidget);
      await tester.tap(cardOf('im').hitTestable());
      await frames(tester, 2000);
      expect(answers, [true]);
      expect(pose(tester).sign, PlaceCase.dative);
      expect(find.text('Wo? Dativ: in dem Garten, im Garten'), findsOneWidget);
    });

    testWidgets('with reduce motion the picture stands with its line', (
      tester,
    ) async {
      await open(tester, _word, reduceMotion: true);
      final before = pose(tester);
      expect((before.sign, before.drawn), (PlaceCase.accusative, 1));
      await frames(tester, 2000);
      expect(pose(tester).x, before.x);
    });
  });

  group('the picture to play with', () {
    testWidgets('says what to do, shows the sentence with three dots for the '
        'article, and "Weiter" is there from the start', (tester) async {
      final handle = tester.ensureSemantics();
      final log = await openPlay(tester, _pictures);
      expect(
        find.text('Beweg die Maus. Was passiert mit dem Artikel?'),
        findsOneWidget,
      );
      expect(
        find.text('Move the mouse. What happens to the article?'),
        findsOneWidget,
      );
      expect(says('Die Maus läuft unter … Tisch.'), isTrue);
      expect(pose(tester).x, PlaceScene.start);
      // Nothing is asked, and nothing counts.
      expect(find.byType(ProgressDots), findsNothing);
      expect(find.text(PageFoot.unsure), findsNothing);
      await tester.tap(find.byType(ContinueButton).hitTestable());
      expect(log, ['next']);
      // For a screen reader the picture is a button that moves the thing.
      final button = find.semantics.byLabel('Beweg die Maus');
      expect(button, findsOne);
      final data = button.evaluate().single.getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });

    testWidgets('carried over the edge the article is "den", with an arrow '
        'over the edge; moved on inside it is "dem", with a point; outside '
        'three dots again', (tester) async {
      final handle = tester.ensureSemantics();
      final haptics = recordHaptics(tester);
      await openPlay(tester, _pictures);
      final scene = PlaceScene.of(_pictures.place, _pictures.relation)!;
      // Up to the edge: nothing yet.
      final finger = await carry(tester, PlaceScene.start, [scene.from - 4]);
      expect(pose(tester).x, closeTo(scene.from - 4, 0.5));
      expect(pose(tester).held, greaterThan(0));
      expect(says('Die Maus läuft unter … Tisch.'), isTrue);
      expect(pose(tester).sign, PlaceCase.none);
      haptics.clear();
      // Its middle is over the edge.
      await carry(tester, scene.from - 4, [scene.from + 4], with_: finger);
      await frames(tester, 900);
      expect(says('Die Maus läuft unter den Tisch.'), isTrue);
      expect(
        (pose(tester).sign, pose(tester).drawn),
        (PlaceCase.accusative, 1),
      );
      expect(pose(tester).inside, 1);
      expect(find.text('Wohin? Akkusativ: den Tisch'), findsOneWidget);
      expect(haptics.where((h) => h.contains('selectionClick')), hasLength(1));
      // 86 points more, in the same go.
      await carry(tester, scene.from + 4, [scene.from + 80], with_: finger);
      expect(says('Die Maus läuft unter den Tisch.'), isTrue);
      await carry(tester, scene.from + 80, [scene.from + 96], with_: finger);
      await frames(tester, 1300);
      expect(says('Die Maus läuft unter dem Tisch.'), isTrue);
      expect((pose(tester).sign, pose(tester).drawn), (PlaceCase.dative, 1));
      expect(find.text('Wo? Dativ: dem Tisch'), findsOneWidget);
      expect(find.text('Wohin? Akkusativ: den Tisch'), findsNothing);
      // To and fro inside changes nothing.
      await carry(tester, scene.from + 96, [
        scene.from + 20,
        scene.from + 90,
      ], with_: finger);
      expect(says('Die Maus läuft unter dem Tisch.'), isTrue);
      // Out again.
      await carry(tester, scene.from + 90, [scene.from - 30], with_: finger);
      await finger.up();
      await frames(tester, 900);
      expect(says('Die Maus läuft unter … Tisch.'), isTrue);
      expect(pose(tester).drawn, 0);
      expect(pose(tester).inside, 0);
      expect(pose(tester).held, 0);
      expect(pose(tester).x, closeTo(scene.from - 30, 0.5));
      handle.dispose();
    });

    testWidgets('let go just inside, it is "dem" after 14 points more', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await openPlay(tester, _pictures);
      final scene = PlaceScene.of(_pictures.place, _pictures.relation)!;
      final finger = await carry(tester, PlaceScene.start, [scene.from + 8]);
      await finger.up();
      await frames(tester, 900);
      expect(says('Die Maus läuft unter den Tisch.'), isTrue);
      final again = await carry(tester, scene.from + 8, [scene.from + 20]);
      expect(says('Die Maus läuft unter den Tisch.'), isTrue);
      await carry(tester, scene.from + 20, [scene.from + 26], with_: again);
      await again.up();
      await frames(tester, 1300);
      expect(says('Die Maus läuft unter dem Tisch.'), isTrue);
      handle.dispose();
    });

    testWidgets('a tap moves it by itself: in, then to and fro, then out '
        'again', (tester) async {
      final handle = tester.ensureSemantics();
      await openPlay(tester, _pictures);
      final scene = PlaceScene.of(_pictures.place, _pictures.relation)!;
      await tester.tap(find.byKey(_play));
      await frames(tester, 1800);
      expect(pose(tester).x, closeTo(scene.rest, 0.5));
      expect(says('Die Maus läuft unter den Tisch.'), isTrue);
      await tester.tap(find.byKey(_play));
      await frames(tester, 1800);
      expect(pose(tester).x, closeTo(scene.rest + scene.sway, 0.5));
      expect(says('Die Maus läuft unter dem Tisch.'), isTrue);
      await tester.tap(find.byKey(_play));
      await frames(tester, 1800);
      expect(pose(tester).x, closeTo(PlaceScene.start, 0.5));
      expect(says('Die Maus läuft unter … Tisch.'), isTrue);
      expect(pose(tester).held, 0);
      handle.dispose();
    });

    testWidgets('thrown at the place it goes in by itself, and thrown back '
        'out again', (tester) async {
      final handle = tester.ensureSemantics();
      await openPlay(tester, _pictures);
      final scene = PlaceScene.of(_pictures.place, _pictures.relation)!;
      final box = tester.getRect(find.byKey(_play));
      final scale = box.width / PlaceScene.box.width;
      await tester.flingFrom(
        Offset(box.left + PlaceScene.start * scale, box.center.dy),
        const Offset(40, 0),
        1200,
      );
      await frames(tester, 1800);
      expect(pose(tester).x, closeTo(scene.rest, 0.5));
      expect(says('Die Maus läuft unter den Tisch.'), isTrue);
      await tester.flingFrom(
        Offset(box.left + scene.rest * scale, box.center.dy),
        const Offset(-30, 0),
        1200,
      );
      await frames(tester, 1800);
      expect(pose(tester).x, closeTo(PlaceScene.start, 0.5));
      expect(says('Die Maus läuft unter … Tisch.'), isTrue);
      // Let go slowly, it stays where it is.
      final finger = await carry(tester, PlaceScene.start, [90]);
      await tester.pump(const Duration(milliseconds: 300));
      await finger.up();
      await frames(tester, 900);
      expect(pose(tester).x, closeTo(90, 0.5));
      handle.dispose();
    });

    testWidgets('"in den" and "im": the preposition stays while the article is '
        'three dots, and the two words become one', (tester) async {
      final handle = tester.ensureSemantics();
      final step = placeStep('a2_cat_into_garden');
      await openPlay(tester, step);
      expect(
        find.text('Beweg die Katze. Was passiert mit dem Artikel?'),
        findsOneWidget,
      );
      expect(says('Die Katze läuft in … Garten.'), isTrue);
      await tester.tap(find.byKey(_play));
      await frames(tester, 1800);
      expect(says('Die Katze läuft in den Garten.'), isTrue);
      await tester.tap(find.byKey(_play));
      await frames(tester, 1800);
      expect(says('Die Katze läuft im Garten.'), isTrue);
      expect(find.text('Wo? Dativ: in dem Garten, im Garten'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('with reduce motion each state is there at once, by a tap and '
        'by hand', (tester) async {
      final handle = tester.ensureSemantics();
      await openPlay(tester, _pictures, reduceMotion: true);
      final scene = PlaceScene.of(_pictures.place, _pictures.relation)!;
      await tester.tap(find.byKey(_play));
      await tester.pump();
      expect(pose(tester).x, scene.rest);
      expect(
        (pose(tester).sign, pose(tester).drawn),
        (PlaceCase.accusative, 1),
      );
      expect(pose(tester).inside, 1);
      expect(says('Die Maus läuft unter den Tisch.'), isTrue);
      await tester.tap(find.byKey(_play));
      await tester.pump();
      expect((pose(tester).sign, pose(tester).drawn), (PlaceCase.dative, 1));
      expect(says('Die Maus läuft unter dem Tisch.'), isTrue);
      await tester.tap(find.byKey(_play));
      await tester.pump();
      expect(pose(tester).drawn, 0);
      expect(says('Die Maus läuft unter … Tisch.'), isTrue);
      // Dragging still works.
      final finger = await carry(tester, PlaceScene.start, [scene.from + 10]);
      await tester.pump();
      expect(says('Die Maus läuft unter den Tisch.'), isTrue);
      expect(pose(tester).held, 0);
      await finger.up();
      handle.dispose();
    });

    testWidgets('a phone that is turned, or whose text grows, keeps the thing '
        'and the article where they are', (tester) async {
      final handle = tester.ensureSemantics();
      await openPlay(tester, _pictures);
      final scene = PlaceScene.of(_pictures.place, _pictures.relation)!;
      await tester.tap(find.byKey(_play));
      await frames(tester, 400);
      // In the middle of its way.
      tester.view.physicalSize = const Size(844, 390) * 3;
      await tester.pump();
      expect(tester.takeException(), isNull);
      await frames(tester, 1800);
      expect(pose(tester).x, closeTo(scene.rest, 0.5));
      expect(says('Die Maus läuft unter den Tisch.'), isTrue);
      tester.view.physicalSize = const Size(320, 568) * 3;
      await tester.pump();
      expect(tester.takeException(), isNull);
      await frames(tester, 600);
      expect(says('Die Maus läuft unter den Tisch.'), isTrue);
      expect(pose(tester).sign, PlaceCase.accusative);
      handle.dispose();
    });

    for (final (size, scale) in const [
      (Size(390, 844), 1.0),
      (Size(390, 844), 1.6),
      (Size(375, 667), 1.0),
      (Size(320, 568), 1.0),
      (Size(320, 568), 1.6),
    ]) {
      testWidgets('every picture fits ${size.width.round()} × '
          '${size.height.round()} at $scale: the picture in sight, "Weiter" '
          'under it', (tester) async {
        for (final name in placeExamples().keys) {
          final step = placeStep(name);
          await openPlay(
            tester,
            step,
            size: size,
            textScale: scale,
            help: scale == 1,
          );
          expect(tester.takeException(), isNull, reason: name);
          final picture = tester.getRect(find.byKey(_play));
          final foot = tester.getRect(find.byType(ContinueButton));
          final task = tester.getRect(find.textContaining('Beweg'));
          expect(
            picture.top,
            greaterThanOrEqualTo(task.bottom - 0.5),
            reason: name,
          );
          expect(picture.bottom, lessThanOrEqualTo(foot.top), reason: name);
          expect(picture.left, greaterThanOrEqualTo(0));
          expect(picture.right, lessThanOrEqualTo(size.width));
          expect(picture.height, greaterThanOrEqualTo(72), reason: name);
          expect(foot.bottom, lessThanOrEqualTo(size.height));
          // In, to and fro, out: nothing breaks on the way.
          for (var i = 0; i < 3; i++) {
            await tester.tap(find.byKey(_play));
            await frames(tester, 1500);
            expect(tester.takeException(), isNull, reason: '$name, tap $i');
          }
          await tester.pumpWidget(const SizedBox());
          await frames(tester, 100);
        }
      });
    }
  });

  group('on its card', () {
    Future<List<String>> card(
      WidgetTester tester, {
      required List<PracticeItem> practice,
      String rule = placeRule,
      StepCues? cues,
    }) async {
      useSound();
      final log = <String>[];
      await show(
        tester,
        page(
          GrammarCardView(
            card: fixtureStages()[rule]!.practising(practice),
            help: false,
            level: TopicLevel.a2,
            seed: 1,
            learner: FakeGrammarLearner(),
            cues: cues ?? StepCues.alone(onNext: () => log.add('next')),
            onDone: () => log.add('done'),
          ),
        ),
      );
      await until(tester, find.text(GrammarCardView.practise));
      return log;
    }

    Future<void> practise(WidgetTester tester) async {
      await tester.tap(find.text(GrammarCardView.practise).hitTestable());
      await tester.pump();
      await frames(tester, 1200);
    }

    List<PracticeItem> withPictures() => [
      ...accusativePractice(level: 'A2'),
      placeItem('a2_mouse_under_table'),
      placeItem('a2_cat_on_cupboard'),
    ];

    testWidgets('before the first round of a visit the picture is there to '
        'play with: under the rule\'s title, none of the round\'s six, and '
        '"Weiter" begins the round', (tester) async {
      final log = await card(tester, practice: withPictures());
      await practise(tester);
      expect(find.byType(PlacePlayView), findsOneWidget);
      // The first Wohin oder wo? of the learner's practice.
      expect(
        tester.widget<PlacePlayView>(find.byType(PlacePlayView)).step.into.de,
        'Die Maus läuft unter den Tisch.',
      );
      expect(find.byType(ProgressDots), findsNothing);
      expect(find.byType(SingleStepView), findsNothing);
      expect(find.text('Wohin oder wo?'), findsOneWidget);
      await tester.tap(find.byType(ContinueButton).hitTestable());
      await tester.pump();
      await frames(tester, 1200);
      expect(find.byType(PlacePlayView), findsNothing);
      expect(find.byType(ProgressDots), findsOneWidget);
      // The round: six of them, and one of the two pictures among them.
      final asked = await playRound(tester);
      expect(asked, hasLength(6));
      expect(asked.whereType<PlaceStep>(), hasLength(1));
      expect(log, ['done']);
      // Another round in the same visit begins at once.
      await tester.tap(find.text(GrammarCardView.anotherRound).hitTestable());
      await tester.pump();
      await frames(tester, 1200);
      expect(find.byType(PlacePlayView), findsNothing);
      expect(find.byType(SingleStepView), findsWidgets);
    });

    testWidgets('back from it leads to the rule, and from there the round '
        'begins without it', (tester) async {
      final back = InnerBack();
      await card(
        tester,
        practice: withPictures(),
        cues: StepCues.alone(back: back),
      );
      await practise(tester);
      expect(find.byType(PlacePlayView), findsOneWidget);
      expect(back.pop(), isTrue);
      await tester.pump();
      await frames(tester, 1200);
      expect(find.byType(PlacePlayView), findsNothing);
      expect(find.byType(RuleSceneView), findsOneWidget);
      await practise(tester);
      expect(find.byType(PlacePlayView), findsNothing);
      expect(find.byType(SingleStepView), findsWidgets);
    });

    testWidgets('a practice without such an exercise goes straight to its '
        'round', (tester) async {
      await card(tester, practice: accusativePractice(level: 'A2'));
      await practise(tester);
      expect(find.byType(PlacePlayView), findsNothing);
      expect(find.byType(SingleStepView), findsWidgets);
    });

    testWidgets('and so does one that has them only at another level', (
      tester,
    ) async {
      await card(
        tester,
        practice: [
          ...accusativePractice(level: 'A2'),
          placeItem('a2_mouse_under_table', level: 'A1'),
        ],
      );
      await practise(tester);
      expect(find.byType(PlacePlayView), findsNothing);
    });
  });
}
