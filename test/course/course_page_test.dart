import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';
import 'package:german_tutor_mobile/widgets/topics/training_view.dart';

import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'course_harness.dart';

/// The backend's list in another order than the course's.
class _Shuffled extends FakeTopics {
  @override
  Future<TopicList> topics() async {
    final read = await super.topics();
    return TopicList(help: read.help, topics: read.topics.reversed.toList());
  }
}

/// The Themen page as the course (2026-12-17): the learner's level's topics
/// as units in course order, each with its stations as marks, the first
/// one not finished saying "Als Nächstes"; without the course, the page as
/// it was.
void main() {
  group('as the course', () {
    testWidgets('a fresh learner: the units in order, three open marks each, '
        '"Als Nächstes" on the first', (tester) async {
      await openCourse(tester);
      expect(shownOrder(tester), unitsOf('A0'));
      expect(find.byType(StationMarks), findsNWidgets(unitsOf('A0').length));
      for (final id in unitsOf('A0')) {
        final marks = marksOn(tester, id)!;
        expect(marks.stations, [
          Station.words,
          Station.dialogue,
          Station.exercises,
        ], reason: id);
        expect(marks.done, isEmpty, reason: id);
        expect(filledOn(tester, id), 0, reason: id);
      }
      expect(upNextOn(tester), ['hallo']);
      expect(find.text(TopicCard.upNextLabel), findsOneWidget);
      expect(
        find.descendant(
          of: unitCard('hallo'),
          matching: find.text(TopicCard.upNextLabel),
        ),
        findsOneWidget,
      );
      // No check yet, and the page says it is their course.
      expect(find.byType(TopicCheck), findsNothing);
      expect(find.text(TopicsScreen.courseSubtitle), findsOneWidget);
      expect(find.text(TopicsScreen.subtitle), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the first unit over the second: left column on top, the '
        'second in the right column, lower', (tester) async {
      await openCourse(tester);
      final ids = unitsOf('A0');
      final rects = [for (final id in ids) tester.getRect(unitCard(id))];
      expect(rects[1].left, greaterThan(rects[0].right));
      expect(rects[1].top, greaterThan(rects[0].top));
      expect(rects[2].left, rects[0].left);
      expect(rects[2].top, greaterThan(rects[0].bottom));
      expect(rects[3].left, rects[1].left);
      expect(rects[3].top, greaterThan(rects[1].bottom));
    });

    testWidgets('midway: the finished unit has its check and its marks '
        'filled; the next one says "Als Nächstes" and shows two of three', (
      tester,
    ) async {
      final source = FakeTopics()
        ..stations['hallo'] = {...allThree}
        ..stations['cafe'] = {Station.words, Station.dialogue};
      await openCourse(tester, source: source);
      expect(upNextOn(tester), ['cafe']);
      expect(find.text(TopicCard.upNextLabel), findsOneWidget);
      expect(marksOn(tester, 'hallo')!.done, allThree);
      expect(filledOn(tester, 'hallo'), 3);
      expect(marksOn(tester, 'cafe')!.done, {Station.words, Station.dialogue});
      expect(filledOn(tester, 'cafe'), 2);
      expect(filledOn(tester, 'woher'), 0);
      // The first two marks are the filled ones (the stations in order).
      final dots = tester
          .widgetList<AnimatedContainer>(
            find.descendant(
              of: unitCard('cafe'),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .toList();
      expect(
        [for (final d in dots) (d.decoration! as BoxDecoration).color != null],
        [true, true, false],
      );
      expect(
        find.descendant(
          of: unitCard('hallo'),
          matching: find.byType(TopicCheck),
        ),
        findsOneWidget,
      );
      expect(find.byType(TopicCheck), findsOneWidget);
    });

    testWidgets('a station done out of order still counts: the marks are the '
        'stations\', and the unit stays the next one', (tester) async {
      final source = FakeTopics()..stations['hallo'] = {Station.exercises};
      await openCourse(tester, source: source);
      expect(upNextOn(tester), ['hallo']);
      final dots = tester
          .widgetList<AnimatedContainer>(
            find.descendant(
              of: unitCard('hallo'),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .toList();
      expect(
        [for (final d in dots) (d.decoration! as BoxDecoration).color != null],
        [false, false, true],
      );
    });

    testWidgets('every unit of the level finished: a check on each, no "Als '
        'Nächstes"', (tester) async {
      final source = FakeTopics();
      for (final id in unitsOf('A0')) {
        source.stations[id] = {...allThree};
      }
      await openCourse(tester, source: source);
      expect(upNextOn(tester), isEmpty);
      expect(find.text(TopicCard.upNextLabel), findsNothing);
      expect(find.byType(TopicCheck), findsNWidgets(unitsOf('A0').length));
      for (final id in unitsOf('A0')) {
        expect(filledOn(tester, id), 3, reason: id);
      }
    });

    testWidgets('a unit done before the course (a result, no stations) is '
        'done: the next unit is the next one', (tester) async {
      final source = FakeTopics()..progress['baecker'] = progressJson(11, 11);
      await openCourse(tester, source: source, level: CefrLevel.a1);
      expect(shownOrder(tester), unitsOf('A1'));
      expect(filledOn(tester, 'baecker'), 3);
      expect(upNextOn(tester), ['supermarkt']);
      expect(
        find.descendant(
          of: unitCard('baecker'),
          matching: find.byType(TopicCheck),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a list that comes in another order shows in course order, '
        '"Als Nächstes" on the course\'s first', (tester) async {
      await openCourse(tester, source: _Shuffled(), level: CefrLevel.a2);
      expect(shownOrder(tester), unitsOf('A2'));
      expect(upNextOn(tester), [unitsOf('A2').first]);
      // Top left is unit 1.
      final first = tester.getRect(unitCard(unitsOf('A2').first));
      for (final id in unitsOf('A2').skip(1)) {
        final other = tester.getRect(unitCard(id));
        expect(
          other.top > first.top || other.left > first.left,
          isTrue,
          reason: id,
        );
      }
    });

    testWidgets('A0: the English under "Als Nächstes" (an A0 topic always has '
        'its help lines)', (tester) async {
      await openCourse(tester);
      expect(
        find.descendant(
          of: unitCard('hallo'),
          matching: find.widgetWithText(HelpLine, TopicCard.upNextLabelEn),
        ),
        findsOneWidget,
      );
      // The German over its English.
      expect(
        tester.getRect(find.text(TopicCard.upNextLabel)).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.text(TopicCard.upNextLabelEn)).top,
        ),
      );
      // (The page's own help follows the learner's, which the backend says.)
      expect(find.text(TopicsScreen.courseSubtitleEn), findsNothing);
    });

    testWidgets('A1 with help: "Up next" and the course\'s subtitle in '
        'English', (tester) async {
      await openCourse(
        tester,
        source: FakeTopics(help: true),
        level: CefrLevel.a1,
      );
      expect(find.text(TopicCard.upNextLabelEn), findsOneWidget);
      expect(find.text(TopicsScreen.courseSubtitleEn), findsOneWidget);
      expect(find.text(TopicsScreen.subtitleEn), findsNothing);
    });

    testWidgets('A2: "Als Nächstes", no English', (tester) async {
      await openCourse(tester, level: CefrLevel.a2);
      expect(find.text(TopicCard.upNextLabel), findsOneWidget);
      expect(find.text(TopicCard.upNextLabelEn), findsNothing);
      expect(find.byType(HelpLine), findsNothing);
    });

    testWidgets('what a screen reader hears: "Als Nächstes" first on the next '
        'unit, "2 von 3 Stationen", and "Fertig" for a finished one', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final source = FakeTopics()
        ..stations['hallo'] = {...allThree}
        ..stations['cafe'] = {Station.words, Station.dialogue};
      final page = await openCourse(tester, source: source);
      Topic topic(String id) => page.store.topicOf(id)!;

      final cafe = topic('cafe');
      expect(
        spokenOf(tester, 'cafe'),
        '${TopicCard.upNextLabel}. ${cafe.titleDe}. ${cafe.blurbDe}. '
        'A0, ${cafe.minutes} Minuten. 2 von 3 Stationen',
      );
      expect(TopicCard.stationsLabel(2, 3), '2 von 3 Stationen');

      final hallo = topic('hallo');
      expect(
        spokenOf(tester, 'hallo'),
        '${hallo.titleDe}. ${hallo.blurbDe}. A0, ${hallo.minutes} Minuten. '
        '${TopicCard.finishedLabel}',
      );

      final woher = topic('woher');
      expect(
        spokenOf(tester, 'woher'),
        '${woher.titleDe}. ${woher.blurbDe}. A0, ${woher.minutes} Minuten. '
        '0 von 3 Stationen',
      );
      // One card says "Als Nächstes", and all of it is German.
      expect(
        find.bySemanticsLabel(RegExp('^${TopicCard.upNextLabel}')),
        findsOneWidget,
      );
      final node = tester.getSemantics(unitCard('cafe'));
      expect(node.getSemanticsData().attributedLabel.attributes, isNotEmpty);
      expect(node.flagsCollection.isButton, isTrue);
      handle.dispose();
    });

    testWidgets('a tap opens the unit\'s training as a unit\'s', (
      tester,
    ) async {
      await openCourse(tester);
      await openUnit(tester, 'hallo');
      expect(training(tester).course, isTrue);
      expect(training(tester).detail.topic.id, 'hallo');
    });

    testWidgets('a mark fills as its station is done, with the page open', (
      tester,
    ) async {
      final page = await openCourse(tester);
      expect(filledOn(tester, 'hallo'), 0);
      await page.store.stationDone('hallo', Station.words);
      await frames(tester, 600);
      expect(filledOn(tester, 'hallo'), 1);
      expect(upNextOn(tester), ['hallo']);
      await page.store.stationDone('hallo', Station.dialogue);
      await page.store.stationDone('hallo', Station.exercises);
      await frames(tester, 1200);
      expect(filledOn(tester, 'hallo'), 3);
      // The unit is finished: the next one is next, and its check came.
      expect(upNextOn(tester), ['cafe']);
      expect(
        find.descendant(
          of: unitCard('hallo'),
          matching: find.byType(TopicCheck),
        ),
        findsOneWidget,
      );
    });

    testWidgets('nothing overflows at 390 × 844: text at 1.0 and at 1.5, with '
        'the help lines', (tester) async {
      for (final scale in const [1.0, 1.5]) {
        final source = FakeTopics(help: true)
          ..stations['hallo'] = {...allThree}
          ..stations['cafe'] = {Station.words, Station.dialogue};
        await openCourse(tester, source: source, textScale: scale);
        expect(tester.takeException(), isNull, reason: 'text at $scale');
        expect(upNextOn(tester), ['cafe']);
        // Down to the last card and back.
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
        await frames(tester, 400);
        expect(tester.takeException(), isNull, reason: 'text at $scale');
        // Every mark is inside its card.
        for (final id in unitsOf('A0')) {
          final card = tester.getRect(unitCard(id));
          final marks = tester.getRect(
            find.descendant(
              of: unitCard(id),
              matching: find.byType(StationMarks),
            ),
          );
          expect(card.contains(marks.topLeft), isTrue, reason: id);
          expect(card.contains(marks.bottomRight), isTrue, reason: id);
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      }
    });

    testWidgets('with reduce motion the marks and "Als Nächstes" are there at '
        'once', (tester) async {
      final source = FakeTopics()..stations['hallo'] = {...allThree};
      await openCourse(tester, source: source, reduceMotion: true);
      expect(upNextOn(tester), ['cafe']);
      expect(filledOn(tester, 'hallo'), 3);
      final dot = tester.widget<AnimatedContainer>(
        find
            .descendant(
              of: unitCard('hallo'),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      expect(dot.duration, Duration.zero);
    });
  });

  group('without the course', () {
    testWidgets('the page as it was: no marks, no "Als Nächstes", the old '
        'subtitle, the list as it comes', (tester) async {
      final source = _Shuffled()
        ..stations['hallo'] = {...allThree}
        ..stations['cafe'] = {Station.words};
      await openCourse(tester, source: source, course: false);
      expect(find.byType(StationMarks), findsNothing);
      expect(find.text(TopicCard.upNextLabel), findsNothing);
      expect(find.text(TopicCard.upNextLabelEn), findsNothing);
      expect(upNextOn(tester), isEmpty);
      expect(find.text(TopicsScreen.subtitle), findsOneWidget);
      expect(find.text(TopicsScreen.courseSubtitle), findsNothing);
      expect(shownOrder(tester), unitsOf('A0').reversed);
      // A finished topic still has its check.
      expect(find.byType(TopicCheck), findsOneWidget);
    });

    testWidgets('a screen reader hears no stations and no "Als Nächstes"', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final source = FakeTopics()..stations['hallo'] = {Station.words};
      final page = await openCourse(tester, source: source, course: false);
      final hallo = page.store.topicOf('hallo')!;
      expect(
        spokenOf(tester, 'hallo'),
        '${hallo.titleDe}. ${hallo.blurbDe}. A0, ${hallo.minutes} Minuten',
      );
      expect(find.bySemanticsLabel(RegExp('Stationen')), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp(TopicCard.upNextLabel)),
        findsNothing,
      );
      handle.dispose();
    });

    testWidgets('a tap opens the training as before, not as a unit\'s', (
      tester,
    ) async {
      await openCourse(tester, course: false);
      await openUnit(tester, 'hallo');
      expect(training(tester).course, isFalse);
    });

    testWidgets('a B1 learner\'s page, even if asked as the course, opens a '
        'preparation as no unit (it has no place in the course)', (
      tester,
    ) async {
      await openCourse(tester, level: CefrLevel.b1);
      await openUnit(tester, 'homeoffice');
      expect(find.byType(TrainingView), findsOneWidget);
      expect(training(tester).course, isFalse);
    });
  });
}
