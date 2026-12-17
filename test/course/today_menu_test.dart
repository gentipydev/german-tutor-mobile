import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/course/course_desk.dart';
import 'package:german_tutor_mobile/course/today.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/review/review_session.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/topics_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_drawings.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_entries.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_view.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/topics/topic_parts.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';
import 'package:german_tutor_mobile/widgets/tutor_placement.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

import '../screens/cheat_sheet_harness.dart';
import '../grammar/fake_grammar.dart';
import '../topics/fake_topics.dart';
import 'fake_today.dart';

/// The tutor page's microphone plugin, answered with nothing.
const _recorder = MethodChannel('com.llfbandit.record/messages');

/// Today's plan over the fixture's [level], with the stations done as said.
TodayPlan _plan(
  String level, {
  Map<String, Set<Station>> stations = const {},
}) => planOver(
  TopicsScreen.ordered(
    TopicList.fromJson(listJson(stations: stations))
        .at(TopicLevel.fromWire(level)!),
    course: true,
  ),
  level: CefrLevel.fromWire(level),
);

class _Page {
  _Page(this.presence);

  final TutorPresence presence;
  final sessions = <FakeSession>[];

  /// What the menu's cards asked for, in order.
  final opened = <String>[];

  /// What of Heute was tapped, in order.
  final items = <TodayItem?>[];

  /// How often the page took the silent reaction on.
  int moments = 0;

  /// Whether Heute and Themen open (the gate says no while signing out).
  bool opens = true;

  /// How often the page said it took the wish for its menu on.
  int taken = 0;
}

/// The tutor page on a phone (the menu tests' 440 × 956), with or without
/// Heute.
Future<_Page> _show(
  WidgetTester tester, {
  TodayPlan? today,
  TodayProgress progress = TodayProgress.none,
  MenuMoment? moment,
  bool withOnToday = true,
  bool menuOnOpen = false,
  bool startOnOpen = false,
  bool help = false,
  Tutor? tutor,
  TutorMood? handedOver,
  TutorPlace? place,
  Brightness brightness = Brightness.light,
  bool reduceMotion = false,
  double textScale = 1,
  Size size = const Size(440, 956),
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final presence = TutorPresence(tutor: tutor ?? Tutors.nico)
    ..handedOverMood = handedOver
    ..handedOverPlace = place;
  addTearDown(presence.dispose);
  final page = _Page(presence);
  bool open(String id) {
    page.opened.add(id);
    return page.opens;
  }

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
      home: LiveTutorScreen(
        presence: presence,
        help: help,
        today: today == null ? null : TodayView(today, progress: progress),
        onToday: withOnToday
            ? (item) {
                page.items.add(item);
                return open(HubEntry.todayId);
              }
            : null,
        moment: moment,
        onMomentTaken: () => page.moments++,
        menuOnOpen: menuOnOpen,
        onMenuTaken: () => page.taken++,
        startOnOpen: startOnOpen,
        onTopics: () => open('topics'),
        onNotebook: () => open('notebook'),
        onSettings: () => open('settings'),
        session: (lipSync, director) {
          final session = FakeSession(lipSync, director);
          page.sessions.add(session);
          return session;
        },
      ),
    ),
  );
  return page;
}

bool _menuOpen(WidgetTester tester) =>
    find.byTooltip(HubButton.closeLabel).evaluate().isNotEmpty;

/// The page's entrance, then its menu opened by its button.
Future<void> _openMenu(WidgetTester tester) async {
  await frames(tester, 1000);
  await tester.tap(find.byTooltip(HubButton.openLabel));
  await frames(tester, 1600);
}

/// The menu's entries, in the order the menu gives them.
List<HubEntry> _entries(WidgetTester tester) =>
    tester.widget<HubView>(find.byType(HubView)).entries;

Finder _card(String id) => menuCard(id);

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, (_) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_recorder, null);
  });

  group('Heute in the menu', () {
    testWidgets('with today\'s plan: Heute first, then Themen, Notizbuch, '
        'Einstellungen; its card says the plan\'s line', (tester) async {
      final plan = _plan('A0');
      expect(plan.line.de, 'Hallo! · Wörter');
      await _show(tester, today: plan);
      await _openMenu(tester);
      expect(_entries(tester).map((e) => e.title), [
        'Heute',
        'Themen',
        'Notizbuch',
        'Einstellungen',
      ]);
      expect(_entries(tester).first.id, HubEntry.todayId);
      expect(_entries(tester).first.drawing, HubDrawing.sunrise);
      // On the page in that order too: Heute across the top (since the
      // course's phase 4), then Themen with Notizbuch beside it.
      final cards = [
        for (final e in _entries(tester)) tester.getRect(_card(e.id)),
      ];
      expect(cards[0].bottom, lessThan(cards[1].top));
      expect(cards[0].left, cards[1].left);
      expect(cards[0].right, cards[2].right);
      expect(cards[1].left, lessThan(cards[2].left));
      expect(cards[3].left, cards[1].left);
      for (final (i, e) in _entries(tester).indexed) {
        final rise = tester.widget<RiseIn>(
          find.ancestor(of: _card(e.id), matching: find.byType(RiseIn)).first,
        );
        expect(rise.index, i, reason: e.title);
      }
      final heute = _card(HubEntry.todayId);
      expect(
        find.descendant(of: heute, matching: find.text('Heute')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: heute, matching: find.text('Hallo! · Wörter')),
        findsOneWidget,
      );
      // No English without help.
      expect(
        find.descendant(of: heute, matching: find.byType(HelpLine)),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('with help (A0–A1): "Today" and the line in English under '
        'the German', (tester) async {
      final plan = _plan(
        'A0',
        stations: {
          'hallo': {Station.words},
        },
      );
      expect(plan.line, (de: 'Hallo! · Dialog', en: 'Hello! · Dialogue'));
      await _show(tester, today: plan, help: true);
      await _openMenu(tester);
      final heute = _card(HubEntry.todayId);
      for (final (german, english) in const [
        ('Heute', 'Today'),
        ('Hallo! · Dialog', 'Hello! · Dialogue'),
      ]) {
        final de = find.descendant(of: heute, matching: find.text(german));
        final en = find.descendant(
          of: heute,
          matching: find.widgetWithText(HelpLine, english),
        );
        expect(de, findsOneWidget);
        expect(en, findsOneWidget);
        expect(
          tester.getRect(de).bottom,
          lessThanOrEqualTo(tester.getRect(en).top),
        );
      }
    });

    testWidgets('every unit done, and the plan not known yet: Heute says so', (
      tester,
    ) async {
      final done = _plan(
        'A0',
        stations: {
          for (final t in topicsAt('A0'))
            t['id'] as String: {
              Station.words,
              Station.dialogue,
              Station.exercises,
            },
        },
      );
      await _show(tester, today: done, help: true);
      await _openMenu(tester);
      // (The Stufen-Check since the course's phase 4.)
      expect(find.text('Stufen-Check A0'), findsOneWidget);
      expect(find.text('Level check A0'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await _show(tester, today: TodayPlan.unknown);
      await _openMenu(tester);
      expect(find.text('Weiter im Kurs.'), findsOneWidget);
    });

    testWidgets('without it the menu is as it was: Themen, Notizbuch, '
        'Einstellungen', (tester) async {
      await _show(tester);
      await _openMenu(tester);
      expect(_entries(tester).map((e) => e.title), [
        'Themen',
        'Notizbuch',
        'Einstellungen',
      ]);
      expect(_card(HubEntry.todayId), findsNothing);
      expect(find.text('Heute'), findsNothing);
    });

    testWidgets('a plan without a way to open it, or a way without a plan, '
        'is no card', (tester) async {
      await _show(tester, today: _plan('A0'), withOnToday: false);
      await _openMenu(tester);
      expect(_card(HubEntry.todayId), findsNothing);
      expect(_entries(tester), hasLength(3));
    });

    testWidgets('what a screen reader hears: its line, in German, a button; '
        'how far the day is', (tester) async {
      final handle = tester.ensureSemantics();
      await _show(tester, today: _plan('A0'));
      await _openMenu(tester);
      final node = tester.getSemantics(
        find
            .descendant(
              of: find.byKey(const ValueKey('today-0')),
              matching: find.byType(Semantics),
            )
            .first,
      );
      expect(node.label, 'Hallo! · Wörter');
      expect(find.bySemanticsLabel('Tagesziel: 0 Prozent'), findsOneWidget);
      expect(node.flagsCollection.isButton, isTrue);
      expect(
        node.getSemanticsData().attributedLabel.attributes,
        isNotEmpty,
        reason: 'said in German',
      );
      handle.dispose();
    });

    testWidgets('a tap grows its card into the page and asks for today, '
        'once', (tester) async {
      final page = await _show(tester, today: _plan('A0'));
      await _openMenu(tester);
      await tester.tap(_card(HubEntry.todayId));
      await tester.pump();
      // Its card is the one growing: its words are gone from the menu.
      expect(
        tester.widget<HubView>(find.byType(HubView)).growing,
        HubEntry.todayId,
      );
      expect(page.opened, isEmpty, reason: 'once the card has grown');
      await frames(tester, 300);
      // On its way: the page is under the card by now.
      expect(page.opened, isEmpty);
      await frames(tester, 600);
      expect(page.opened, [HubEntry.todayId]);
      // The page is on its way out: no second tap gets through.
      await tester.tap(_card('topics'), warnIfMissed: false);
      await tester.tap(_card(HubEntry.todayId).first, warnIfMissed: false);
      await frames(tester, 1200);
      expect(page.opened, [HubEntry.todayId]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('if today can\'t open, the menu comes back as it was, and '
        'Heute can be tapped again', (tester) async {
      final page = await _show(tester, today: _plan('A0'))
        ..opens = false;
      await _openMenu(tester);
      await tester.tap(_card(HubEntry.todayId));
      await frames(tester, 1000);
      expect(page.opened, [HubEntry.todayId]);
      expect(tester.widget<HubView>(find.byType(HubView)).growing, isNull);
      expect(_menuOpen(tester), isTrue);
      await tester.tap(_card(HubEntry.todayId));
      await frames(tester, 1000);
      expect(page.opened, [HubEntry.todayId, HubEntry.todayId]);
    });

    testWidgets('with reduce motion the tap opens today at once', (
      tester,
    ) async {
      final page = await _show(tester, today: _plan('A0'), reduceMotion: true);
      await tester.pump();
      await tester.tap(find.byTooltip(HubButton.openLabel));
      await tester.pump();
      await tester.pump();
      await tester.tap(_card(HubEntry.todayId));
      await tester.pump();
      expect(page.opened, [HubEntry.todayId]);
    });

    testWidgets('Themen still opens the topics, not today', (tester) async {
      final page = await _show(tester, today: _plan('A0'));
      await _openMenu(tester);
      await tester.tap(_card('topics'));
      await frames(tester, 1000);
      expect(page.opened, ['topics']);
    });

    testWidgets('large text: Heute first in the one column, nothing '
        'overflows', (tester) async {
      await _show(
        tester,
        today: _plan('A1'),
        help: true,
        textScale: 2,
        size: const Size(390, 844),
      );
      await _openMenu(tester);
      expect(tester.takeException(), isNull);
      final heute = tester.getRect(_card(HubEntry.todayId));
      final themen = tester.getRect(_card('topics'));
      expect(heute.bottom, lessThanOrEqualTo(themen.top));
      expect(find.text('Beim Bäcker · Wörter'), findsOneWidget);
      expect(find.text('At the bakery · Words'), findsOneWidget);
    });
  });

  group('the page that opens with its menu', () {
    testWidgets('opens on the stage, then its menu by itself once the page '
        'is in: the tutor in their portrait, Heute first', (tester) async {
      final page = await _show(tester, today: _plan('A0'), menuOnOpen: true);
      await tester.pump();
      final stage = tester.getRect(find.byType(TutorCharacter));
      // The page comes in first: the orb, the tutor on the stage.
      await frames(tester, 900);
      expect(_menuOpen(tester), isFalse);
      expect(tester.getRect(find.byType(TutorCharacter)), stage);
      expect(find.byType(TutorOrb), findsOneWidget);
      // Then the menu, its own way.
      await frames(tester, 400);
      await frames(tester, 1600);
      expect(_menuOpen(tester), isTrue);
      expect(
        tester.getRect(find.byType(TutorCharacter)).width,
        lessThan(stage.width),
      );
      expect(_entries(tester).first.id, HubEntry.todayId);
      expect(_card(HubEntry.todayId).hitTestable(), findsOneWidget);
      // No conversation was started by it.
      expect(page.sessions.single.starts, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('only once: closed, it stays closed', (tester) async {
      await _show(tester, today: _plan('A0'), menuOnOpen: true);
      await frames(tester, 3000);
      expect(_menuOpen(tester), isTrue);
      await tester.tap(find.byTooltip(HubButton.closeLabel));
      await frames(tester, 1600);
      expect(_menuOpen(tester), isFalse);
      // Long after: through the tutor's glances at the orb.
      await tester.pump(const Duration(seconds: 8));
      await frames(tester, 2000);
      expect(_menuOpen(tester), isFalse);
      // And the page rebuilt with the same wish doesn't open it again.
      await tester.pump(const Duration(seconds: 20));
      await frames(tester, 1000);
      expect(_menuOpen(tester), isFalse);
    });

    testWidgets('without the wish the page stays on the stage', (tester) async {
      await _show(tester, today: _plan('A0'));
      await frames(tester, 4000);
      expect(_menuOpen(tester), isFalse);
      expect(find.byTooltip(HubButton.openLabel), findsOneWidget);
    });

    testWidgets('not with a conversation that starts by itself: that starts, '
        'the menu stays shut', (tester) async {
      final page = await _show(
        tester,
        today: _plan('A0'),
        menuOnOpen: true,
        startOnOpen: true,
      );
      await frames(tester, 4000);
      expect(page.sessions.single.starts, 1);
      expect(_menuOpen(tester), isFalse);
      expect(find.byTooltip(HubButton.openLabel), findsNothing);
    });

    testWidgets('not over a conversation the learner started first', (
      tester,
    ) async {
      final page = await _show(tester, today: _plan('A0'), menuOnOpen: true);
      await frames(tester, 800);
      await tester.tap(find.byType(TutorOrb));
      await frames(tester, 2500);
      expect(page.sessions.single.starts, 1);
      expect(_menuOpen(tester), isFalse);
    });

    testWidgets('the smile the tutor came with is let go first: after Proud, '
        'later', (tester) async {
      await _show(
        tester,
        today: _plan('A0'),
        menuOnOpen: true,
        handedOver: TutorMood.proud,
      );
      await frames(tester, 2400);
      expect(_menuOpen(tester), isFalse);
      expect(
        tester.widget<TutorCharacter>(find.byType(TutorCharacter)).mood,
        TutorMood.proud,
      );
      await frames(tester, 400);
      expect(
        tester.widget<TutorCharacter>(find.byType(TutorCharacter)).mood,
        isNot(TutorMood.proud),
      );
      await frames(tester, 1600);
      expect(_menuOpen(tester), isTrue);
    });

    testWidgets('back from a page the menu led to, the menu is open already: '
        'nothing opens it a second time', (tester) async {
      await _show(
        tester,
        today: _plan('A0'),
        menuOnOpen: true,
        place: TutorPlace.portrait,
      );
      await tester.pump();
      expect(_menuOpen(tester), isTrue);
      await frames(tester, 1000);
      await tester.tap(find.byTooltip(HubButton.closeLabel));
      await frames(tester, 3000);
      expect(_menuOpen(tester), isFalse);
    });

    testWidgets('with reduce motion the menu is simply there after the '
        'entrance: nothing travels', (tester) async {
      await _show(
        tester,
        today: _plan('A0'),
        menuOnOpen: true,
        reduceMotion: true,
      );
      await tester.pump();
      expect(_menuOpen(tester), isFalse);
      await tester.pump(const Duration(milliseconds: 1001));
      await tester.pump();
      expect(_menuOpen(tester), isTrue);
      final there = tester.getRect(find.byType(TutorCharacter));
      await frames(tester, 600);
      expect(tester.getRect(find.byType(TutorCharacter)), there);
    });

    testWidgets('the page gone before its menu opened: nothing fires after', (
      tester,
    ) async {
      await _show(tester, today: _plan('A0'), menuOnOpen: true);
      await frames(tester, 300);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });
  });

  group('the wish for the menu is taken on by the page', () {
    testWidgets('said once, as the page starts with it; never without it', (
      tester,
    ) async {
      final page = await _show(tester, today: _plan('A0'), menuOnOpen: true);
      expect(page.taken, 1, reason: 'at its first frame, before the menu');
      expect(_menuOpen(tester), isFalse);
      await frames(tester, 3000);
      expect(_menuOpen(tester), isTrue);
      await tester.pump(const Duration(seconds: 5));
      expect(page.taken, 1);

      await tester.pumpWidget(const SizedBox());
      final plain = await _show(tester, today: _plan('A0'));
      await frames(tester, 3000);
      expect(plain.taken, 0);
    });

    testWidgets('a page that starts a conversation by itself, or has its '
        'menu open already, takes it on too (and opens nothing more)', (
      tester,
    ) async {
      final talking = await _show(
        tester,
        today: _plan('A0'),
        menuOnOpen: true,
        startOnOpen: true,
      );
      expect(talking.taken, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
      final back = await _show(
        tester,
        today: _plan('A0'),
        menuOnOpen: true,
        place: TutorPlace.portrait,
      );
      expect(back.taken, 1);
    });

    testWidgets('a wish that reaches a page already on the screen (the '
        'learner\'s level, known late) is taken on, and opens nothing', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(440, 956) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final presence = TutorPresence();
      addTearDown(presence.dispose);
      var taken = 0;
      Widget app({required bool wish}) => MaterialApp(
        theme: AppTheme.light,
        home: LiveTutorScreen(
          presence: presence,
          today: wish ? TodayView(_plan('A0')) : null,
          onToday: wish ? (_) => true : null,
          menuOnOpen: wish,
          onMenuTaken: () => taken++,
          onTopics: () => true,
          session: FakeSession.new,
        ),
      );
      await tester.pumpWidget(app(wish: false));
      await frames(tester, 3000);
      expect(taken, 0);
      await tester.pumpWidget(app(wish: true));
      expect(taken, 1);
      await frames(tester, 4000);
      expect(_menuOpen(tester), isFalse, reason: 'the page stays as it is');
      // Heute is in its menu, though.
      await tester.tap(find.byTooltip(HubButton.openLabel));
      await frames(tester, 1600);
      expect(_entries(tester).first.id, HubEntry.todayId);
      // Built again with the same wish: not said twice.
      await tester.pumpWidget(app(wish: true));
      await frames(tester, 300);
      expect(taken, 1);
    });
  });

  // (A full day: the review, the next station, a grammar card; the goal's
  // ring and the days in a row. The course's phase 4.)
  group('golden: the menu on a full day', () {
    final grammar = fixtureGrammar();
    for (final (tutor, brightness, help, scale) in [
      (Tutors.emma, Brightness.light, true, 1.0),
      (Tutors.nico, Brightness.dark, false, 1.0),
      (Tutors.emma, Brightness.light, true, 1.5),
    ]) {
      final name =
          '${tutor.id}_${brightness.name}${scale > 1 ? '_large' : ''}';
      testWidgets(name, (tester) async {
        final station = _plan(
          'A1',
          stations: {
            'baecker': {Station.words, Station.dialogue},
          },
        ).next!;
        await _show(
          tester,
          today: TodayPlan([
            const TodayReview(ReviewPlan([], due: 8, fresh: 0)),
            station,
            TodayGrammar(grammar['case.accusative']!),
          ]),
          progress: const TodayProgress(share: 0.4, streak: 5),
          menuOnOpen: true,
          help: help,
          tutor: tutor,
          brightness: brightness,
          textScale: scale,
        );
        await frames(tester, 1200);
        await frames(tester, 3000);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(LiveTutorScreen),
          matchesGoldenFile('goldens/menu_full_$name.png'),
        );
      });
    }
  });

  group('golden: the menu with Heute', () {
    for (final (tutor, brightness, help, level) in [
      (Tutors.nico, Brightness.light, true, 'A0'),
      (Tutors.emma, Brightness.dark, false, 'A2'),
    ]) {
      testWidgets('${tutor.name}, ${brightness.name}, $level', (tester) async {
        await _show(
          tester,
          today: _plan(
            level,
            stations: {
              if (level == 'A0') 'hallo': {Station.words},
            },
          ),
          menuOnOpen: true,
          help: help,
          tutor: tutor,
          brightness: brightness,
        );
        // The entrance, the menu by itself, its cards and their drawings.
        await frames(tester, 1200);
        await frames(tester, 3000);
        expect(_menuOpen(tester), isTrue);
        await expectLater(
          find.byType(LiveTutorScreen),
          matchesGoldenFile(
            'goldens/menu_today_${tutor.id}_${brightness.name}.png',
          ),
        );
      });
    }
  });
}
