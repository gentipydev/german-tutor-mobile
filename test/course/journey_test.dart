// What the walk through the whole journey found (the course, phase 5,
// 2026-12-17): the app was driven on a simulator as a new A0, an A1 in the
// middle of a unit, an A2 finishing the level and an A0 with Nico, against
// a local backend. Each test holds one thing that was weak there.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/sprechzeit.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/topics/topic_run.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_entries.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/recap_card.dart';
import 'package:german_tutor_mobile/widgets/topics/choice_view.dart';
import 'package:german_tutor_mobile/widgets/topics/finish_view.dart';
import 'package:german_tutor_mobile/widgets/topics/hear_views.dart';
import 'package:german_tutor_mobile/widgets/topics/step_cues.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_card.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';

import '../screens/cheat_sheet_harness.dart' as tutor;
import '../topics/fake_topics.dart';
import '../topics/topic_harness.dart';
import 'course_harness.dart';
import 'fake_sound.dart';
import 'speaking_data_test.dart' show allowanceJson;

void main() {
  group('a finished unit opened again', () {
    Future<CoursePage> finished(
      WidgetTester tester, {
      (int, int) best = (6, 7),
      (int, int) last = (6, 7),
    }) async {
      final source = FakeTopics(help: true)
        ..stations['cafe'] = {...allThree}
        ..progress['cafe'] = {
          ...progressJson(best.$1, last.$1, total: best.$2),
          'last_total': last.$2,
        };
      final page = await openCourse(tester, source: source);
      await openUnit(tester, 'cafe');
      return page;
    }

    FinishView fertig(WidgetTester tester) =>
        tester.widget<FinishView>(find.byType(FinishView));

    testWidgets('opens at Fertig (its Sprechzeit is to do) with how it went, '
        'never "0 von 7"', (tester) async {
      await finished(tester);
      expect(find.byType(FinishView), findsOneWidget);
      expect((fertig(tester).correct, fertig(tester).total), (6, 7));
      expect(find.text('6'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      // As good as the best: no line about it.
      expect(find.textContaining('Bestes Ergebnis'), findsNothing);
    });

    testWidgets('looking at one step again leaves the score as it was; a '
        'last go below the best says the best', (tester) async {
      final page = await finished(tester, last: (4, 7));
      expect(find.text('Bestes Ergebnis: 6 von 7'), findsOneWidget);
      final gap = page.store.detailOf('cafe')!.steps.length - 1;
      await toStep(tester, gap);
      await answer(tester, page.store.detailOf('cafe')!.steps[gap]);
      await frames(tester, 2600);
      if (find.byType(FinishView).hitTestable().evaluate().isEmpty) {
        await swipe(tester);
      }
      expect((fertig(tester).correct, fertig(tester).total), (4, 7));
      expect(page.source.finished, isEmpty);
    });

    testWidgets('"Nochmal" is a go of its own: its score once it is whole', (
      tester,
    ) async {
      final page = await finished(tester, best: (5, 7), last: (5, 7));
      await tester.tap(find.text('Nochmal'));
      await frames(tester, 900);
      final steps = page.store.detailOf('cafe')!.steps;
      for (var i = 0; i < steps.length; i++) {
        await toStep(tester, i);
        await answer(tester, steps[i]);
        await frames(tester, 2600);
      }
      await frames(tester, 1500);
      expect((fertig(tester).correct, fertig(tester).total), (7, 7));
      expect(page.source.finished, [('cafe', 7, 7)]);
      expect(find.text('Neues bestes Ergebnis'), findsOneWidget);
    });
  });

  group('a unit begun on another phone', () {
    test('its go is over without the steps done there; the score is the '
        'share right of what was asked here', () {
      // Words, a dialogue of 4, gaps of 1, 1 and 4.
      final run = TopicRun([0, 4, 1, 1, 4])..show(0);
      const there = {0, 1};
      expect(run.completeWith(there), isFalse);
      run
        ..answer(2, 0, right: true)
        ..answer(3, 0, right: false);
      expect(run.completeWith(there), isFalse);
      for (var q = 0; q < 4; q++) {
        run.answer(4, q, right: q != 0);
      }
      expect(run.completeWith(there), isTrue);
      expect(run.complete, isFalse);
      // 4 of the 6 asked here: 7 of 10, not 4 of 10.
      expect((run.correct, run.correctWith(there), run.total), (4, 7, 10));
      // Everything here: as ever.
      for (var q = 0; q < 4; q++) {
        run.answer(1, q, right: true);
      }
      expect(run.correctWith(there), 8);
      expect(run.completeWith(const {}), isTrue);
      // Done there to the last step: nothing of a go here to send.
      expect(TopicRun([0, 2]).completeWith({0, 1}), isFalse);
    });

    testWidgets('finished here, its result is sent (its words reach the '
        'notebook with it), and it opens at Fertig from then on', (
      tester,
    ) async {
      final source = FakeTopics(help: true)
        ..stations['cafe'] = {Station.words, Station.dialogue};
      final page = await openCourse(tester, source: source);
      await openUnit(tester, 'cafe');
      final steps = page.store.detailOf('cafe')!.steps;
      // At its exercises.
      expect(pageOf(tester), 2);
      for (var i = 2; i < steps.length; i++) {
        await toStep(tester, i);
        await answer(tester, steps[i]);
        await frames(tester, 2600);
      }
      await frames(tester, 1500);
      expect(page.source.finished, [('cafe', 7, 7)]);
      final fertig = tester.widget<FinishView>(find.byType(FinishView));
      expect((fertig.correct, fertig.total), (7, 7));
      expect(find.textContaining('übersprungen'), findsNothing);
      await leave(tester);
      await frames(tester, 1200);
      await openUnit(tester, 'cafe');
      expect(find.byType(FinishView).hitTestable(), findsOneWidget);
      expect(page.source.finished, hasLength(1));
    });
  });

  testWidgets('a card that goes while it still plays stops its sound '
      'without touching the one that comes', (tester) async {
    final sound = useSound();
    Widget hear(String id) => HearStepView(
      key: ValueKey(id),
      step: detailOf(id).steps.whereType<HearPickStep>().first,
      help: true,
      seed: 1,
      cues: StepCues.alone(),
      onAnswer: (_) {},
    );
    Widget app(String id) => MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 100),
          child: hear(id),
        ),
      ),
    );
    await tester.pumpWidget(app('baecker'));
    for (var t = 0; t < 3000 && sound.playing.value == null; t += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(sound.playing.value, isNotNull);
    await tester.pumpWidget(app('supermarkt'));
    await frames(tester, 250);
    expect(tester.takeException(), isNull);
    expect(find.byType(HearStepView), findsOneWidget);
    await frames(tester, 6000);
    expect(sound.played, hasLength(2));
  });

  testWidgets('"Was ist richtig?" has its English for A0 and A1', (
    tester,
  ) async {
    Future<void> ask({required bool help}) => show(
      tester,
      page(
        ChoiceStepView(
          step: const ChoiceStep(
            prompt: 'Was ist richtig?',
            options: ['Ich habe einen Bruder', 'Ich habe ein Bruder'],
          ),
          seed: 1,
          help: help,
          promptAsHeading: true,
          cues: StepCues.alone(),
          onAnswer: (_) {},
        ),
      ),
    );
    await ask(help: true);
    expect(find.text(ChoiceStepView.whichEn), findsOneWidget);
    await ask(help: false);
    expect(find.text(ChoiceStepView.whichEn), findsNothing);
    await frames(tester, 1000);
  });

  group('under the orb', () {
    LiveAllowance left() =>
        LiveAllowance.fromJson(allowanceJson(resets: '2999-01-01T00:00:00Z'))!;

    double shown(WidgetTester tester, Finder finder) => tester
        .widgetList<FadeTransition>(
          find.ancestor(of: finder, matching: find.byType(FadeTransition)),
        )
        .fold(
          1,
          (least, f) => f.opacity.value < least ? f.opacity.value : least,
        );

    testWidgets('the day\'s minutes go with the orb as the menu opens, and '
        'are back with it', (tester) async {
      await tutor.openTutorPage(tester, allowance: left());
      final line = find.text('deine Minuten mit Nico');
      expect(shown(tester, line), 1);
      await tester.tap(tutor.menuButton);
      await tutor.frames(tester, 1600);
      expect(shown(tester, line), 0, reason: 'nothing behind the cards');
      await tester.tap(tutor.menuButton);
      await tutor.frames(tester, 1600);
      expect(shown(tester, line), 1);
    });

    testWidgets('its English for A0 and A1, German alone from A2', (
      tester,
    ) async {
      const english = 'your minutes with Nico · for today · 10 again tomorrow';
      await tutor.openTutorPage(tester, level: CefrLevel.a0, allowance: left());
      expect(find.text(english), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tutor.openTutorPage(tester, level: CefrLevel.a2, allowance: left());
      expect(find.text('deine Minuten mit Nico'), findsOneWidget);
      expect(find.text(english), findsNothing);
    });

    testWidgets('a call of the course has none of the lesson engine\'s '
        'stand-ins; any other call is as it was', (tester) async {
      final page = await tutor.openTutorPage(tester);
      page.session.limits = const LiveLimits(
        sessionId: 'c1',
        mode: 'free',
        limitSeconds: 600,
      );
      await tutor.goLive(tester, page);
      expect(find.text('New word'), findsNothing);
      page.session.limits = null;
      page.session.show(status: LiveStatus.live);
      await tutor.frames(tester, 100);
      expect(find.text('New word'), findsOneWidget);
    });

    testWidgets('the recap lies over a quiet page: the orb and the last '
        'words are out of sight until it goes', (tester) async {
      final page = await tutor.openTutorPage(tester);
      page.session.limits = const LiveLimits(
        sessionId: 'c1',
        mode: 'mission',
        topic: 'baecker',
        limitSeconds: 240,
      );
      await tutor.goLive(tester, page);
      page.session.endedBy = 'idle';
      page.session.show(status: LiveStatus.offline);
      await tutor.frames(tester, 900);
      double band() => tester
          .widgetList<AnimatedOpacity>(
            find.ancestor(
              of: find.byType(TutorOrb),
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .fold(1, (least, o) => o.opacity < least ? o.opacity : least);
      expect(band(), 0);
      expect(
        find.descendant(
          of: find.byType(RecapCard),
          matching: find.text(CallEndings.idle),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(RecapCard),
          matching: find.byTooltip('Schließen'),
        ),
      );
      await tutor.frames(tester, 600);
      expect(find.byType(RecapCard), findsNothing);
      expect(band(), 1);
    });
  });

  group('the words', () {
    test('a partner with the same name in both languages is named once', () {
      DialogueStep by(String de, String en) =>
          DialogueStep(partnerDe: de, partnerEn: en, lines: const []);
      expect(by('Lena', 'Lena').partnerHelp, isNull);
      expect(by('Verkäuferin', 'Shop assistant').partnerHelp, 'Shop assistant');
      expect(by('Lena', '').partnerHelp, isNull);
    });

    test('the partner is named as their voice is heard', () {
      String heard(String unit, {required bool feminine}) {
        final detail = detailOf(unit);
        return detail.topic.course!.mission.partnerHeard(
          detail.dialogue!.partnerDe,
          feminine: feminine,
        );
      }

      expect(heard('cafe', feminine: true), 'Kellnerin');
      expect(heard('cafe', feminine: false), 'Kellner');
      expect(heard('baecker', feminine: false), 'Verkäufer');
      expect(heard('bahnhof', feminine: true), 'Bahnmitarbeiterin');
      // A name, a salon: as they are.
      expect(heard('hallo', feminine: false), 'Lena');
      expect(heard('telefon', feminine: false), 'Friseursalon');
    });

    test('the menu calls Themen the course for a learner who has it', () {
      expect(
        HubEntry.topics(() {}, course: true).line,
        'Der Kurs, Schritt für Schritt.',
      );
      expect(HubEntry.topics(() {}).line, 'Kurze Trainings für den Alltag.');
    });

    testWidgets('a unit\'s minutes count what the course added; a topic\'s '
        'stay its own', (tester) async {
      Topic topic(List<Station> stations) => Topic(
        id: 'x',
        level: TopicLevel.a1,
        titleDe: 'Beim Bäcker',
        titleEn: '',
        blurbDe: '',
        blurbEn: '',
        drawing: 'bakery',
        minutes: 4,
        stepCount: 5,
        questions: 11,
        stations: stations,
      );
      expect(topic(const [Station.words]).unitMinutes, 4);
      expect(topic(const [Station.words, Station.listen]).unitMinutes, 6);
      final all = topic(const [
        Station.words,
        Station.listen,
        Station.dialogue,
        Station.exercises,
        Station.grammar,
      ]);
      expect(all.unitMinutes, 8);
      for (final (course, line) in [
        (true, 'A1 · 8 Min.'),
        (false, 'A1 · 4 Min.'),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Center(
              child: SizedBox(
                width: 190,
                child: TopicCard(
                  topic: all,
                  help: false,
                  onTap: () {},
                  showStations: course,
                ),
              ),
            ),
          ),
        );
        expect(find.text(line), findsOneWidget);
      }
    });

    testWidgets('a long word on a card never breaks in two', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Center(
            child: SizedBox(
              width: 170,
              child: TopicCard(
                topic: Topic.fromJson(
                  listJson(help: false)['topics']!.firstWhere(
                    (t) =>
                        t['id'] == 'bewerbung' ||
                        '${t['title_de']}'.contains('Bewerbung'),
                  ) as Map<String, dynamic>,
                ),
                help: false,
                onTap: () {},
              ),
            ),
          ),
        ),
      );
      final title = tester.renderObject<RenderBox>(
        find.text('Das Bewerbungsgespräch'),
      );
      final text = tester.widget<Text>(find.text('Das Bewerbungsgespräch'));
      final word = TextPainter(
        text: TextSpan(text: 'Bewerbungsgespräch', style: text.style),
        textDirection: TextDirection.ltr,
      )..layout();
      expect(word.width, lessThanOrEqualTo(title.constraints.maxWidth));
      expect(text.style!.fontSize, greaterThan(11));
      word.dispose();
    });
  });
}
