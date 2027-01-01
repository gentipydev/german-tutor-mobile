import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/appointments/appointments_words.dart';
import 'package:german_tutor_mobile/appointments/rehearsal_guide.dart';
import 'package:german_tutor_mobile/cheatsheet/cheat_sheet_items.dart';
import 'package:german_tutor_mobile/cheatsheet/cheat_sheet_setup.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/places/play_guide.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/cheatsheet/cheat_sheet_tile.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/recap_card.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';

import '../live/call_help_test.dart' show someHelp;
import '../places/fake_host.dart';
import '../screens/cheat_sheet_harness.dart';

const _phrases = [
  (
    de: 'Ich möchte meine neue Wohnung anmelden.',
    en: "I'd like to register my new home.",
  ),
  (
    de: 'Welche Unterlagen brauchen Sie von mir?',
    en: 'Which documents do you need from me?',
  ),
  (
    de: 'Können Sie das bitte langsamer sagen?',
    en: 'Could you say that more slowly, please?',
  ),
];

CallRequest _rehearsal({int? round = 1}) => CallRequest(
  play: 'appointments',
  item: 'a1',
  round: round,
  title: (
    de: 'Termin üben: Bürgeramt',
    en: 'Practising: Citizens\u2019 office',
  ),
  phrases: _phrases,
);

/// As the backend sends it (app/appointments/extra.py, `_shown`).
Map<String, dynamic> _scene({
  int round = 1,
  Map<String, Object> more = const {},
}) => {
  'round': round,
  'person': {
    'first': 'Kim',
    'family': 'Zöllner',
    'born': '14. März 1991',
    'address': 'Gartenweg 5, 12345 Musterstadt',
    'phone': '0171 39200 12',
    ...more,
  },
};

/// What the page asks of the feature, as the test answers it.
class _Guide extends PlayGuide {
  final sent = <CallRequest>[];
  final over = <(CallRequest, String)>[];
  Completer<CallRequest?> answer = Completer();

  @override
  Future<CallRequest?> sendAgain(CallRequest request) {
    sent.add(request);
    return answer.future;
  }

  @override
  Both get notThere => AppointmentWords.notThere;

  @override
  void ended(CallRequest request, String call) => over.add((request, call));
}

/// The rehearsal of an appointment as a call: what the learner has at hand in
/// it, and what happens when the backend hasn't got the appointment.
void main() {
  PlayGuide real(String _) =>
      RehearsalGuide(FakeHost(), MemoryAppointmentAlerts.new);

  /// The rehearsal running, with what the backend sent for it.
  Future<TutorPage> rehearsing(
    WidgetTester tester, {
    CefrLevel level = CefrLevel.a2,
    CallRequest? request,
    Map<String, dynamic>? scene,
    bool? sheetOn,
    Brightness brightness = Brightness.light,
    Size size = const Size(402, 874),
    double textScale = 1,
  }) async {
    final page = await openTutorPage(
      tester,
      level: level,
      request: request ?? _rehearsal(),
      guideOf: real,
      brightness: brightness,
      size: size,
      textScale: textScale,
      tutor: brightness == Brightness.dark ? Tutors.emma : null,
    );
    if (sheetOn != null) page.prefs.choose(sheetOn);
    await tapOrb(tester);
    page.session.limits = const LiveLimits(
      sessionId: 'c1',
      mode: 'mission',
      limitSeconds: 240,
    );
    if (scene != null) page.session.tellsUs('call.scene', scene);
    page.session.show(
      status: LiveStatus.live,
      tutor: 'Guten Tag! Was kann ich für Sie tun?',
    );
    await frames(tester, 400);
    return page;
  }

  List<CheatSheetItem> held(WidgetTester tester) => [
    for (final tile in tester.widgetList<CheatSheetTile>(
      find.byType(CheatSheetTile, skipOffstage: false),
    ))
      tile.item,
  ];

  group('the Spickzettel', () {
    testWidgets('round 1: the three sentences, then whom they play', (
      tester,
    ) async {
      await rehearsing(tester, scene: _scene());
      // (It never opens by itself: each opening asks the backend for help.)
      expect(sheet, findsNothing);
      await openSheet(tester);
      final [sentences as SentencesItem, part as PartItem, ...] = held(tester);
      expect(sentences.german, [for (final p in _phrases) p.de]);
      expect(
        [for (final (fact, _) in part.facts) fact],
        [
          'Kim Zöllner',
          '14. März 1991',
          'Gartenweg 5, 12345 Musterstadt',
          '0171 39200 12',
        ],
      );
      expect(find.text('Die drei Sätze').hitTestable(), findsOneWidget);
      // The tutor's "Erster Satz" is a hello to him: here he is somebody else.
      expect(held(tester).whereType<FirstLineItem>(), isEmpty);
    });

    testWidgets('rounds 2 and 3: whom they play alone', (tester) async {
      await rehearsing(
        tester,
        request: _rehearsal(round: 3),
        scene: _scene(round: 3),
      );
      await openSheet(tester);
      expect(held(tester).first, isA<PartItem>());
      expect(held(tester).whereType<SentencesItem>(), isEmpty);
      expect(find.text('Die Rolle').hitTestable(), findsOneWidget);
    });

    for (final (level, on) in [(CefrLevel.a2, false), (CefrLevel.b2, null)]) {
      testWidgets('switched off, it holds that and nothing else: '
          '${level.code}', (tester) async {
        await rehearsing(tester, level: level, scene: _scene(), sheetOn: on);
        expect(chip, findsOneWidget);
        await openSheet(tester);
        expect([for (final i in held(tester)) i.id], ['sentences', 'part']);
      });
    }

    testWidgets('a backend that sends nobody: the sentences', (tester) async {
      await rehearsing(tester, request: _rehearsal(round: null));
      expect(find.textContaining('Rolle:'), findsNothing);
      await openSheet(tester);
      expect(held(tester).first, isA<SentencesItem>());
      expect(held(tester).whereType<PartItem>(), isEmpty);
    });

    testWidgets('another conversation has nothing of it', (tester) async {
      final page = await openTutorPage(
        tester,
        level: CefrLevel.b2,
        guideOf: real,
      );
      await tapOrb(tester);
      page.session.tellsUs('call.scene', _scene());
      await goLive(tester, page);
      expect(chip, findsNothing);
      expect(find.textContaining('Rolle:'), findsNothing);
    });

    testWidgets('a tap shows what the sentences mean, and that nobody needs '
        'to say who they are', (tester) async {
      await rehearsing(tester, scene: _scene());
      await openSheet(tester);
      final english = find.text(_phrases.first.en).hitTestable();
      expect(english, findsNothing);
      await tester.tap(tileOf<SentencesItem>());
      await frames(tester, 900);
      expect(english, findsOneWidget);
      await tester.ensureVisible(tileOf<PartItem>());
      await tester.tap(tileOf<PartItem>());
      await frames(tester, 900);
      expect(
        find.text(AppointmentWords.allMadeUp.de).hitTestable(),
        findsOneWidget,
      );
    });
  });

  group('under the orb', () {
    testWidgets('stands whom they play, while the call runs', (tester) async {
      const role =
          'Rolle: Kim Zöllner · 14. März 1991\nGartenweg 5, 12345 Musterstadt';
      final page = await rehearsing(tester, scene: _scene());
      expect(find.text(role), findsOneWidget);
      page.session
        ..endedBy = 'idle'
        ..show(status: LiveStatus.offline);
      await frames(tester, 600);
      expect(find.textContaining('Rolle:'), findsNothing);
      // The next conversation is another one: nothing of it stays.
      await tester.tap(find.byIcon(Icons.close_rounded));
      await frames(tester, 600);
      await tapOrb(tester);
      page.session.limits = null;
      await goLive(tester, page);
      expect(find.textContaining('Rolle:'), findsNothing);
    });

    testWidgets('on the phone about a letter, its file number', (tester) async {
      await rehearsing(tester, scene: _scene(more: {'file': '27-418'}));
      expect(
        find.text('Rolle: Kim Zöllner · 14. März 1991\nAktenzeichen 27-418'),
        findsOneWidget,
      );
      await openSheet(tester);
      final part = held(tester).whereType<PartItem>().single;
      expect(part.german, contains('Aktenzeichen: 27-418'));
      expect(part.german, contains('Adresse: Gartenweg 5, 12345 Musterstadt'));
    });

    testWidgets('at the Kita, the child in the Spickzettel', (tester) async {
      await rehearsing(
        tester,
        scene: _scene(more: {'child': 'Mika', 'child_age': 3}),
      );
      await openSheet(tester);
      expect(
        held(tester).whereType<PartItem>().single.german.last,
        'Kind: Mika, 3 Jahre',
      );
    });

    // (The backend's longest person, on the phones most people have.)
    for (final width in [402.0, 393.0, 375.0]) {
      testWidgets('the orb keeps its place when it comes, $width wide', (
        tester,
      ) async {
        final page = await openTutorPage(
          tester,
          level: CefrLevel.a1,
          request: _rehearsal(),
          guideOf: real,
          size: Size(width, 844),
        );
        await tapOrb(tester);
        await goLive(tester, page);
        final before = tester.getCenter(find.byType(TutorOrb));
        const longest = {
          'first': 'Sascha',
          'family': 'Vogtmeyer',
          'born': '21. November 1995',
          'address': 'Schulstraße 8, 12345 Musterstadt',
        };
        page.session.tellsUs('call.scene', _scene(more: longest));
        await frames(tester, 900);
        expect(
          find.text(
            'Rolle: Sascha Vogtmeyer · 21. November 1995\n'
            'Schulstraße 8, 12345 Musterstadt',
          ),
          findsOneWidget,
        );
        expect(
          (tester.getCenter(find.byType(TutorOrb)) - before).distance,
          lessThan(1),
        );
      });
    }

    testWidgets('large text on a small phone stays in its place', (
      tester,
    ) async {
      await rehearsing(
        tester,
        level: CefrLevel.a1,
        scene: _scene(),
        size: const Size(320, 568),
        textScale: 1.6,
      );
      expect(tester.takeException(), isNull);
      await openSheet(tester);
      await tester.dragFrom(const Offset(160, 500), const Offset(0, -300));
      await frames(tester, 600);
      expect(tester.takeException(), isNull);
    });
  });

  group('the backend hasn\u2019t got the appointment', () {
    late _Guide guide;
    var told = 0;

    Future<TutorPage> refused(WidgetTester tester) async {
      guide = _Guide();
      told = 0;
      final page = await openTutorPage(
        tester,
        level: CefrLevel.a2,
        request: _rehearsal(round: 2),
        guideOf: (_) => guide,
        onCallEnded: () => told++,
      );
      await tapOrb(tester);
      page.session
        ..refused = const LiveRefused(LiveRefused.play, null)
        ..show(status: LiveStatus.offline);
      await frames(tester, 300);
      return page;
    }

    testWidgets('it is sent there again, and the call begins by itself', (
      tester,
    ) async {
      final page = await refused(tester);
      expect(guide.sent, [_rehearsal(round: 2)]);
      // Meanwhile it is still the same call to the learner.
      expect(page.session.starts, 1);
      expect(tester.widget<TutorOrb>(orb).state, OrbState.thinking);
      expect(menuButton, findsNothing);
      expect(find.text('Beenden'), findsOneWidget);
      guide.answer.complete(_rehearsal(round: 2));
      await frames(tester, 300);
      expect(page.session.requests, [
        _rehearsal(round: 2),
        _rehearsal(round: 2),
      ]);
      await goLive(tester, page);
      expect(tester.widget<TutorOrb>(orb).state, isNot(OrbState.thinking));
      expect(find.text(AppointmentWords.notThere.de), findsNothing);
      expect(told, 0);
      expect(guide.over, isEmpty);
    });

    Future<void> notThere(WidgetTester tester, TutorPage page) async {
      expect(find.text(AppointmentWords.notThere.de), findsOneWidget);
      expect(tester.widget<TutorOrb>(orb).state, OrbState.inviting);
      expect(find.byType(RecapCard), findsNothing);
      // No other conversation in its place, and no minute.
      final starts = page.session.starts;
      await frames(tester, 3000);
      expect(page.session.starts, starts);
      expect(told, 0);
    }

    testWidgets('it can\u2019t be sent: the page says so', (tester) async {
      final page = await refused(tester);
      guide.answer.complete(null);
      await frames(tester, 600);
      expect(page.session.starts, 1);
      await notThere(tester, page);
    });

    testWidgets('sent, and refused again: it isn\u2019t tried a third time', (
      tester,
    ) async {
      final page = await refused(tester);
      guide.answer.complete(_rehearsal(round: 2));
      await frames(tester, 300);
      page.session
        ..refused = const LiveRefused(LiveRefused.play, null)
        ..show(status: LiveStatus.offline);
      await frames(tester, 600);
      expect((page.session.starts, guide.sent.length), (2, 1));
      await notThere(tester, page);
    });

    testWidgets('hung up meanwhile: nothing begins', (tester) async {
      final page = await refused(tester);
      await tester.tap(find.text('Beenden'));
      await frames(tester, 300);
      expect(tester.widget<TutorOrb>(orb).state, OrbState.inviting);
      guide.answer.complete(_rehearsal(round: 2));
      await frames(tester, 600);
      expect(page.session.starts, 1);
      expect(find.text(AppointmentWords.notThere.de), findsNothing);
    });

    testWidgets('minutes that are used up are still that', (tester) async {
      guide = _Guide();
      final page = await openTutorPage(
        tester,
        level: CefrLevel.a2,
        request: _rehearsal(),
        guideOf: (_) => guide,
      );
      await tapOrb(tester);
      page.session
        ..refused = const LiveRefused('allowance', null)
        ..show(status: LiveStatus.offline);
      await frames(tester, 600);
      expect(guide.sent, isEmpty);
      expect(
        find.text(MinutesWords.usedUp(MinutesPeriod.week)),
        findsOneWidget,
      );
    });
  });

  group('afterwards', () {
    Future<TutorPage> over(
      WidgetTester tester, {
      required _Guide guide,
      String mode = 'mission',
      Map<String, dynamic>? result,
      List<(String, String?)>? back,
    }) async {
      final page = await openTutorPage(
        tester,
        level: CefrLevel.a2,
        request: _rehearsal(round: 3),
        guideOf: (_) => guide,
        onBackToPlay: (play, item) {
          back?.add((play, item));
          return true;
        },
        onCallRecord: (id) async => CallRecord.fromJson({
          'id': id,
          'mode': mode,
          'end_reason': 'idle',
          'mission': result,
          'recap_de': 'Du hast einen Termin geübt.',
        }),
      );
      await tapOrb(tester);
      page.session.limits = LiveLimits(sessionId: 'c1', mode: mode);
      page.session.show(status: LiveStatus.live, tutor: 'Guten Tag!');
      await frames(tester, 300);
      page.session
        ..endedBy = 'idle'
        ..show(status: LiveStatus.offline);
      await frames(tester, 1200);
      return page;
    }

    testWidgets('the feature hears of it, and the way back is to the '
        'appointment', (tester) async {
      final guide = _Guide(), back = <(String, String?)>[];
      await over(
        tester,
        guide: guide,
        back: back,
        result: {
          'appointment': 'a1',
          'round': 3,
          'used': [0],
          'done': true,
          'turns': 5,
          'seconds': 80,
        },
      );
      expect(guide.over, [(_rehearsal(round: 3), 'c1')]);
      expect(find.text(SprechzeitRecap.worked), findsOneWidget);
      expect(find.text(_phrases.first.de), findsOneWidget);
      await tester.tap(find.text('Zu deinen Sätzen'));
      await frames(tester, 300);
      // (The round isn't in there: the page wouldn't find the appointment.)
      expect(back, [('appointments', 'a1')]);
    });

    testWidgets('without a result the card says what there is', (tester) async {
      await over(tester, guide: _Guide());
      expect(find.byType(RecapCard), findsOneWidget);
      expect(find.text(SprechzeitRecap.worked), findsNothing);
      expect(find.text('Du hast einen Termin geübt.'), findsOneWidget);
    });

    testWidgets('an older backend began an ordinary conversation instead: it '
        'isn\u2019t called a rehearsal', (tester) async {
      final guide = _Guide();
      await over(tester, guide: guide, mode: 'free');
      expect(guide.over, isEmpty);
      expect(find.text('Termin üben: Bürgeramt'), findsNothing);
    });
  });

  group('pictures', () {
    Future<void> picture(WidgetTester tester, String name) => expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/rehearsal_$name.png'),
    );

    testWidgets('round 1 with help, in the light', (tester) async {
      final page = await rehearsing(
        tester,
        level: CefrLevel.a1,
        scene: _scene(),
      );
      await picture(tester, 'call_light');
      await openSheet(tester);
      page.session
        ..tellsUs('tutor.help', {'ready': true})
        ..tellsUs('tutor.help', someHelp(1));
      await frames(tester, 600);
      await tester.dragFrom(const Offset(200, 800), const Offset(0, -235));
      await frames(tester, 600);
      await picture(tester, 'sheet_help_light');
    });

    testWidgets('round 3, in the dark', (tester) async {
      await rehearsing(
        tester,
        level: CefrLevel.b2,
        request: _rehearsal(round: 3),
        scene: _scene(round: 3, more: {'file': '27-418'}),
        brightness: Brightness.dark,
      );
      await picture(tester, 'call_letter_dark');
      await openSheet(tester);
      await frames(tester, 300);
      await picture(tester, 'sheet_dark');
    });
  });
}
