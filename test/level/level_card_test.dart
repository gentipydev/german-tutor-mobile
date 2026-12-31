import 'dart:math' as math;
import 'dart:ui' show LocaleStringAttribute;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/level_check.dart';
import 'package:german_tutor_mobile/course/minutes_marks.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/level/level_card.dart';
import 'package:german_tutor_mobile/level/level_offer.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/recap_card.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_placement.dart';
import 'package:german_tutor_mobile/widgets/voice_consent_card.dart';

import '../course/minutes_test.dart' show week;
import '../data/fake_backend.dart';
import '../screens/cheat_sheet_harness.dart';
import 'fake_levels.dart';

final _card = find.byType(LevelCard);
final _recap = find.byType(RecapCard);

/// So long after all is at rest it is there, and takes a tap.
const _rest = 2300;

ConversationDetail _talk(ReviewStatus status) => ConversationDetail(
  id: 'c1',
  startedAt: DateTime.utc(2026, 12, 30),
  status: status,
  recapDe: status == ReviewStatus.done ? 'Es ging um Köln.' : null,
  turns: [
    for (var i = 0; i < 6; i++) ...[
      TranscriptTurn(seq: 2 * i, speaker: Speaker.tutor, text: 'Und?'),
      TranscriptTurn(seq: 2 * i + 1, speaker: Speaker.learner, text: 'Ja.'),
    ],
  ],
);

void main() {
  FakeLevels up() => FakeLevels('up', 'A1', 'A2');

  /// The page as [levels] has something to ask, at rest.
  Future<TutorPage> asked(
    WidgetTester tester,
    FakeLevels levels, {
    CefrLevel? level,
  }) async {
    final page = await openTutorPage(
      tester,
      level: level ?? levels.learners.offer!.level,
      levels: levels.desk,
    );
    await frames(tester, _rest);
    expect(_card, findsOneWidget);
    return page;
  }

  Finder on(String text) =>
      find.descendant(of: _card, matching: find.text(text));

  group('it comes', () {
    testWidgets('once the page has been at rest for a while, not with it', (
      tester,
    ) async {
      final levels = up();
      await openTutorPage(tester, levels: levels.desk);
      expect(_card, findsNothing);
      await frames(tester, 600);
      expect(_card, findsNothing);
      await frames(tester, 400);
      expect(_card, findsOneWidget);
      expect(on('Wie wäre es mit A2?'), findsOneWidget);
      expect(levels.learners.said, isEmpty);
    });

    testWidgets('when the backend says it only later', (tester) async {
      final levels = up();
      final offer = levels.learners.offer;
      levels.learners.offer = null;
      final page = await openTutorPage(tester, levels: levels.desk);
      await frames(tester, 6000);
      expect(_card, findsNothing);
      levels.learners.offer = offer;
      page.session.show();
      await frames(tester, 1000);
      expect(_card, findsNothing);
      await frames(tester, 1000);
      expect(_card, findsOneWidget);
    });

    testWidgets('after the menu that opened by itself has been closed', (
      tester,
    ) async {
      await openTutorPage(tester, levels: up().desk, menuOnOpen: true);
      await frames(tester, 9000);
      expect(_card, findsNothing);
      await tester.tap(menuButton);
      await frames(tester, 1600);
      expect(_card, findsNothing);
      await frames(tester, 1200);
      expect(_card, findsOneWidget);
    });

    testWidgets('right after the card of a conversation, in its place', (
      tester,
    ) async {
      final levels = up();
      final offer = levels.learners.offer;
      levels.learners.offer = null;
      final page = await openTutorPage(
        tester,
        levels: levels.desk,
        onConversation: (_) async => _talk(ReviewStatus.done),
        onOpenConversation: (_) => true,
      );
      await _converse(tester, page, levels);
      await frames(tester, 1200);
      expect(_recap, findsOneWidget);
      // The review is written: only now can it know of this conversation.
      expect(levels.learners.asked, 1);
      levels.learners.offer = offer;
      await frames(tester, 8000);
      expect(_card, findsNothing);
      await tester.tap(find.byTooltip('Schließen'));
      await tester.pump();
      expect((_recap.evaluate().length, _card.evaluate().length), (0, 1));
    });

    testWidgets('a while after it, if the backend\'s answer takes longer', (
      tester,
    ) async {
      final levels = up();
      final offer = levels.learners.offer;
      levels.learners.offer = null;
      final page = await openTutorPage(
        tester,
        levels: levels.desk,
        onConversation: (_) async => _talk(ReviewStatus.done),
        onOpenConversation: (_) => true,
      );
      await _converse(tester, page, levels);
      await frames(tester, 1200);
      await tester.tap(find.byTooltip('Schließen'));
      await frames(tester, 300);
      levels.learners.offer = offer;
      page.session.show();
      await frames(tester, 2000);
      expect(_card, findsOneWidget);
    });
  });

  group('it stays away', () {
    testWidgets('with nothing to ask', (tester) async {
      final levels = up()..learners.offer = null;
      await openTutorPage(tester, levels: levels.desk);
      await frames(tester, 9000);
      expect(_card, findsNothing);
    });

    testWidgets('while the menu is open, and is not used up there', (
      tester,
    ) async {
      final levels = up();
      await openTutorPage(tester, levels: levels.desk);
      await tester.tap(menuButton);
      await frames(tester, 9000);
      expect(_card, findsNothing);
      expect(levels.desk.mayAsk, isTrue);
      await tester.tap(menuButton);
      await frames(tester, 1000);
      expect(_card, findsNothing);
      await frames(tester, 1800);
      expect(_card, findsOneWidget);
    });

    testWidgets('under the card of a conversation, and is not used up there', (
      tester,
    ) async {
      final levels = up();
      final page = await openTutorPage(
        tester,
        levels: levels.desk,
        onConversation: (_) async => _talk(ReviewStatus.done),
        onOpenConversation: (_) => true,
      );
      await _converse(tester, page, levels);
      await frames(tester, 1200);
      // (Coming back from the menu is coming to the tutor.)
      for (var i = 0; i < 2; i++) {
        await tester.tap(menuButton);
        await frames(tester, 1200);
      }
      await frames(tester, 9000);
      expect((_recap.evaluate().length, _card.evaluate().length), (1, 0));
      expect(levels.desk.mayAsk, isTrue);
    });

    testWidgets('before a conversation, in it, and after one without a card', (
      tester,
    ) async {
      final page = await openTutorPage(tester, levels: up().desk);
      await tapOrb(tester);
      expect(page.session.starts, 1);
      await frames(tester, 3000);
      expect(_card, findsNothing);
      page.session.show(status: LiveStatus.live, tutor: 'Hallo!');
      await frames(tester, 9000);
      expect(_card, findsNothing);
      // The connection is gone: the orb is there to go on.
      page.session.show(status: LiveStatus.offline);
      await frames(tester, 9000);
      expect(_card, findsNothing);
    });

    testWidgets('when a conversation could not start', (tester) async {
      final page = await openTutorPage(tester, levels: up().desk);
      await tapOrb(tester);
      page.session.show(status: LiveStatus.error);
      await frames(tester, 9000);
      expect(_card, findsNothing);
    });

    testWidgets('while the page starts a conversation by itself', (
      tester,
    ) async {
      final page = await openTutorPage(
        tester,
        levels: up().desk,
        startOnOpen: true,
      );
      await frames(tester, 9000);
      expect(page.session.starts, 1);
      expect(_card, findsNothing);
    });

    testWidgets('while one that was asked for waits for the next tap', (
      tester,
    ) async {
      await openTutorPage(
        tester,
        levels: up().desk,
        request: const CallRequest(topic: 'baecker'),
      );
      await frames(tester, 9000);
      expect(_card, findsNothing);
    });

    testWidgets('while the learner is asked for their voice, and after', (
      tester,
    ) async {
      await openTutorPage(tester, levels: up().desk, voiceAllowed: false);
      await tapOrb(tester);
      await frames(tester, 9000);
      expect(find.byType(VoiceConsentCard), findsOneWidget);
      expect(_card, findsNothing);
      await tester.tap(find.text(VoiceConsentCard.later));
      await frames(tester, 9000);
      expect(_card, findsNothing);
    });

    testWidgets('while the tutor gives the minutes, until they are given', (
      tester,
    ) async {
      final page = await openTutorPage(
        tester,
        levels: up().desk,
        allowance: week(),
        minutes: MinutesMemory(MemoryMinutesMarks()),
      );
      await frames(tester, 1200);
      expect(page.lines, isNotEmpty, reason: 'the gift is being said');
      for (var i = 0; i < 8; i++) {
        await frames(tester, 250);
        expect(_card, findsNothing);
      }
      await frames(tester, 20000);
      expect(_card, findsOneWidget);
    });

    testWidgets('while another page lies over this one', (tester) async {
      await openTutorPage(tester, levels: up().desk);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        PageRouteBuilder<void>(
          opaque: false,
          pageBuilder: (_, _, _) => const Material(child: Text('Schreiben')),
        ),
      );
      await frames(tester, 9000);
      expect(_card, findsNothing);
      navigator.pop();
      await frames(tester, _rest);
      expect(_card, findsOneWidget);
    });

    testWidgets('for the rest of the run, once it has been there', (
      tester,
    ) async {
      final levels = up();
      await asked(tester, levels);
      // Another page of the app, and back to the tutor.
      await tester.pumpWidget(const SizedBox());
      await openTutorPage(tester, levels: levels.desk);
      await frames(tester, 9000);
      expect(_card, findsNothing);
      expect(levels.learners.said, isEmpty, reason: 'leaving is no answer');
      // Nor is the backend asked for more after a conversation.
      levels.desk.talkEnded();
      await tester.pumpWidget(const SizedBox());
      await openTutorPage(tester, levels: levels.desk);
      expect(levels.learners.asked, 0);
    });
  });

  group('the Stufen-Check comes first', () {
    for (final standing in [
      CheckStanding.open,
      CheckStanding.tried,
      CheckStanding.passed,
      null, // not known yet
    ]) {
      testWidgets('on the way up (${standing?.name ?? 'not known'})', (
        tester,
      ) async {
        final levels = up()..check = standing;
        final page = await openTutorPage(tester, levels: levels.desk);
        await frames(tester, 9000);
        expect(_card, findsNothing);
        levels.check = CheckStanding.closed;
        page.session.show();
        await frames(tester, _rest);
        expect(_card, findsOneWidget);
      });
    }

    testWidgets('on the way down it doesn\'t matter', (tester) async {
      for (final kind in ['down', 'back']) {
        final levels = FakeLevels(kind, 'A2', 'A1')..check = CheckStanding.open;
        await asked(tester, levels);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('the answer', () {
    testWidgets('yes to a higher level: it is theirs, and the tutor looks '
        'pleased for a moment', (tester) async {
      final levels = up();
      final page = await asked(tester, levels);
      final gestures = <TutorGesture>[];
      addTearDown(face(tester).gestures!.listen(gestures.add).cancel);
      await tester.tap(on('A2 ausprobieren'));
      await tester.pump();
      expect(_card, findsNothing);
      expect(levels.level, 'A2');
      expect(levels.learners.said, [
        {
          'level': 'A2',
          'level_source': 'tutor',
          'preferences': {
            'level_offer': {'offer': 'up-A1-A2-1767139200-0', 'taken': true},
          },
        },
      ]);
      expect(page.haptics, ['selectionClick']);
      expect(face(tester).mood, TutorMood.encouraging);
      await frames(tester, 3200);
      expect(face(tester).mood, TutorMood.neutral);
      expect(gestures, contains(TutorGesture.nod));
      expect(orb.hitTestable(), findsOneWidget);
    });

    testWidgets('no: nothing changes, not even his face', (tester) async {
      final levels = up();
      await asked(tester, levels);
      await tester.tap(on('Bei A1 bleiben'));
      await tester.pump();
      expect(_card, findsNothing);
      expect(levels.level, 'A1');
      expect(levels.learners.said, [
        {
          'preferences': {
            'level_offer': {'offer': 'up-A1-A2-1767139200-0', 'taken': false},
          },
        },
      ]);
      expect(face(tester).mood, TutorMood.neutral);
    });

    for (final (kind, yes) in [
      ('down', 'Zu A1 wechseln'),
      ('back', 'Zurück zu A1'),
    ]) {
      testWidgets(
        'yes to a lower one ($kind): it is theirs, and he stays calm',
        (tester) async {
          final levels = FakeLevels(kind, 'A2', 'A1');
          await asked(tester, levels);
          await tester.tap(on(yes));
          await tester.pump();
          expect(levels.level, 'A1');
          expect(face(tester).mood, TutorMood.neutral);
        },
      );
    }

    testWidgets('back is "Bei A1 bleiben", and leaves nothing else', (
      tester,
    ) async {
      final levels = up();
      await asked(tester, levels);
      final left = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') left.add(call);
          return null;
        },
      );
      await tester.binding.handlePopRoute();
      await frames(tester, 400);
      expect(_card, findsNothing);
      expect(left, isEmpty);
      expect(levels.level, 'A1');
      expect(levels.learners.said.single['preferences'], {
        'level_offer': {'offer': 'up-A1-A2-1767139200-0', 'taken': false},
      });
      // The next one leaves the app, as ever.
      await tester.binding.handlePopRoute();
      expect(left, hasLength(1));
    });

    testWidgets('two quick taps are one', (tester) async {
      final levels = up();
      await asked(tester, levels);
      await tester.tap(on('A2 ausprobieren'));
      await tester.tap(on('A2 ausprobieren'), warnIfMissed: false);
      await tester.tap(on('Bei A1 bleiben'), warnIfMissed: false);
      await frames(tester, 400);
      expect(levels.level, 'A2');
      expect(levels.learners.said, hasLength(1));
    });

    testWidgets('a tap that was on its way to the orb is none', (tester) async {
      final levels = up();
      await openTutorPage(tester, levels: levels.desk);
      while (_card.evaluate().isEmpty) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.tap(on('A2 ausprobieren'), warnIfMissed: false);
      await frames(tester, 300);
      expect(_card, findsOneWidget);
      expect(levels.learners.said, isEmpty);
      await frames(tester, 300);
      await tester.tap(on('A2 ausprobieren'));
      expect(levels.level, 'A2');
    });

    testWidgets('the level has changed since, on another phone: it goes '
        'without a word', (tester) async {
      final levels = up();
      final page = await asked(tester, levels);
      levels.learners.setLevel('B1');
      page.session.show();
      await tester.pump();
      expect(_card, findsNothing);

      // And if it changes just before the tap.
      await tester.pumpWidget(const SizedBox());
      final late = up();
      await asked(tester, late);
      late.learners.setLevel('B1');
      await tester.tap(on('A2 ausprobieren'));
      await tester.pump();
      expect(_card, findsNothing);
      expect(late.level, 'B1');
      expect(late.learners.said, isEmpty);
      expect(face(tester).mood, TutorMood.neutral);
    });

    testWidgets('another suggestion never takes its place', (tester) async {
      final levels = up();
      final page = await asked(tester, levels);
      levels.learners.offer = LevelOffer.fromJson(
        FakeBackend.levelOfferJson('up', 'A1', 'B1', noes: 1),
      );
      page.session.show();
      await frames(tester, 4000);
      expect(_card, findsNothing);
    });
  });

  testWidgets('under the menu it waits, and is there again after it', (
    tester,
  ) async {
    final levels = up();
    await asked(tester, levels);
    await tester.tap(menuButton);
    await frames(tester, 1200);
    expect(_card, findsNothing);
    expect(find.byTooltip(HubButton.closeLabel), findsOneWidget);
    // The back button closes the menu then, and says nothing.
    await tester.binding.handlePopRoute();
    await frames(tester, 1200);
    expect(levels.learners.said, isEmpty);
    expect(_card, findsOneWidget);
    await frames(tester, 600);
    await tester.tap(on('Bei A1 bleiben'));
    await tester.pump();
    expect(levels.learners.said, hasLength(1));
  });

  testWidgets('after an early "×" the next visit asks the backend again, until '
      'the review is written', (tester) async {
    final levels = up()..learners.offer = null;
    var status = ReviewStatus.reviewing;
    Future<TutorPage> visit() => openTutorPage(
      tester,
      levels: levels.desk,
      onConversation: (_) async => _talk(status),
      onOpenConversation: (_) => true,
    );
    final page = await visit();
    expect(levels.learners.asked, 0, reason: 'the start-up call has said it');
    await _converse(tester, page, levels);
    await frames(tester, 1200);
    await tester.tap(find.byTooltip('Schließen'));
    await frames(tester, 9000);
    expect(levels.learners.asked, 0);
    for (final times in [1, 2]) {
      await tester.pumpWidget(const SizedBox());
      await visit();
      expect(levels.learners.asked, times);
    }
    // One whose review is read here is the last word.
    await tester.pumpWidget(const SizedBox());
    status = ReviewStatus.done;
    final last = await visit();
    await _converse(tester, last, levels);
    await frames(tester, 1200);
    final asked = levels.learners.asked;
    await tester.pumpWidget(const SizedBox());
    await visit();
    expect(levels.learners.asked, asked);
  });

  for (final (wish, asks, yes, level) in [
    ('back A0', 'Zurück zu A0?', 'Zurück zu A0', 'A0'),
    ('up', 'Wie wäre es mit A2?', 'A2 ausprobieren', 'A2'),
  ]) {
    testWidgets('one to try out ($wish) comes whatever the backend and the '
        'check say, and its yes sets the level by hand', (tester) async {
      final levels = FakeLevels('up', 'A1', 'A2', wish: wish)
        ..learners.offer = null
        ..check = CheckStanding.open;
      await openTutorPage(tester, levels: levels.desk);
      await frames(tester, _rest);
      expect(on(asks), findsOneWidget);
      await tester.tap(on(yes));
      await tester.pump();
      expect(levels.learners.said, [
        {'level': level},
      ]);
    });
  }

  testWidgets('it is read out as it comes, each language in its own voice', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await asked(tester, up());
    final title = tester.getSemantics(on('Wie wäre es mit A2?'));
    expect(title.flagsCollection.isLiveRegion, isTrue);
    expect(title.label, contains('Wie wäre es mit A2?'));
    for (final (button, hint) in [
      ('A2 ausprobieren', 'Try A2'),
      ('Bei A1 bleiben', 'Stay at A1'),
    ]) {
      final node = tester.getSemantics(on(button));
      expect(node.flagsCollection.isButton, isTrue);
      expect((node.label, node.hint), (button, hint));
      final locale = node.attributedLabel.attributes
          .whereType<LocaleStringAttribute>()
          .single;
      expect(locale.locale, const Locale('de'));
    }
    handle.dispose();
  });

  testWidgets('without motion it is simply there, and so is his face', (
    tester,
  ) async {
    final levels = up();
    await openTutorPage(tester, levels: levels.desk, reduceMotion: true);
    await frames(tester, _rest);
    expect(_card, findsOneWidget);
    await tester.tap(on('A2 ausprobieren'));
    await tester.pump();
    expect(levels.level, 'A2');
    expect(face(tester).mood, TutorMood.neutral);
  });

  for (final (name, size, scale) in [
    ('a small phone', const Size(375, 667), 1.0),
    ('a small phone, large text', const Size(375, 667), 1.6),
    ('the smallest Android, large text', const Size(360, 640), 2.0),
    ('a large phone', const Size(440, 956), 1.0),
    ('a large phone, huge text', const Size(440, 956), 3.12),
  ]) {
    testWidgets('fits $name: every word and both answers can be reached', (
      tester,
    ) async {
      // (The most it can have to say: two levels up, where the course ends.)
      final levels = FakeLevels('up', 'A1', 'B1');
      await openTutorPage(
        tester,
        levels: levels.desk,
        size: size,
        textScale: scale,
      );
      await frames(tester, _rest);
      expect(tester.takeException(), isNull);
      final words = tester
          .widgetList<Text>(
            find.descendant(of: _card, matching: find.byType(Text)),
          )
          .map((text) => text.data ?? text.textSpan!.toPlainText())
          .toList();
      expect(words, hasLength(18)); // 9 lines, German and English
      for (final word in words) {
        final part = on(word).first;
        await tester.ensureVisible(part);
        await frames(tester, 100);
        var seen = tester.getRect(part);
        final around = find.ancestor(
          of: part,
          matching: find.byType(Scrollable),
        );
        for (var i = 0; i < around.evaluate().length; i++) {
          seen = seen.intersect(tester.getRect(around.at(i)));
        }
        expect(
          seen.height,
          greaterThan(math.min(100, tester.getSize(part).height - 1)),
          reason: word,
        );
      }
      if (scale == 1.0) {
        // His face is free: up to his chin, on a small phone to his nose.
        final figure = tester.getRect(find.byType(TutorCharacter));
        final face = TutorPlacement.faceIn(figure.size).shift(figure.topLeft);
        expect(
          tester.getRect(_card).top,
          greaterThan(face.top + face.height * (size.height > 800 ? 1 : 0.5)),
        );
      }
      await tester.ensureVisible(on('B1 ausprobieren'));
      await frames(tester, 100);
      await tester.tap(on('B1 ausprobieren'));
      expect(levels.level, 'B1');
    });
  }

  const phone = Size(402, 874), small = Size(375, 667);
  for (final (name, levels, tutor, size, scale, brightness) in [
    (
      'up_nico_light',
      FakeLevels('up', 'A1', 'A2'),
      Tutors.nico,
      phone,
      1.0,
      Brightness.light,
    ),
    (
      'up_emma_dark_small',
      FakeLevels('up', 'A1', 'A2'),
      Tutors.emma,
      small,
      1.0,
      Brightness.dark,
    ),
    (
      'up_course_ends_nico_dark',
      FakeLevels('up', 'A1', 'B1'),
      Tutors.nico,
      phone,
      1.0,
      Brightness.dark,
    ),
    (
      'down_emma_light',
      FakeLevels('down', 'A2', 'A1'),
      Tutors.emma,
      phone,
      1.0,
      Brightness.light,
    ),
    (
      'down_nico_dark_large_text',
      FakeLevels('down', 'B2', 'B1'),
      Tutors.nico,
      phone,
      1.5,
      Brightness.dark,
    ),
    (
      'back_nico_dark',
      FakeLevels('back', 'A2', 'A1'),
      Tutors.nico,
      phone,
      1.0,
      Brightness.dark,
    ),
    (
      'back_emma_light_small_large_text',
      FakeLevels('back', 'C1', 'B2'),
      Tutors.emma,
      small,
      1.5,
      Brightness.light,
    ),
  ]) {
    testWidgets('golden: $name', (tester) async {
      await openTutorPage(
        tester,
        level: levels.learners.offer!.level,
        levels: levels.desk,
        tutor: tutor,
        size: size,
        textScale: scale,
        brightness: brightness,
      );
      await frames(tester, _rest);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(LiveTutorScreen),
        matchesGoldenFile('goldens/level_card_$name.png'),
      );
    });
  }
}

/// A free conversation of the learner's, over by their own hand.
Future<void> _converse(
  WidgetTester tester,
  TutorPage page,
  FakeLevels levels,
) async {
  await tapOrb(tester);
  final session = page.sessions.last;
  session.limits = LiveLimits(sessionId: 'c1', limitSeconds: 600);
  session.show(status: LiveStatus.live);
  await frames(tester, 100);
  session.show(status: LiveStatus.offline);
  levels.desk.talkEnded(); // (the gate's part)
}
