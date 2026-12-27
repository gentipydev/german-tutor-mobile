import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/minutes_reminder.dart';
import 'package:german_tutor_mobile/course/tutor_calls.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/screens/settings_screen.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:german_tutor_mobile/settings/settings_store.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/settings/settings_parts.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/recap_card.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

import '../screens/cheat_sheet_harness.dart' show FakeMic, FakeSession, frames;

/// The call the learner agrees on with the tutor ("Ruf mich morgen um sechs
/// an"): the notification, its tap, and the way to cancel it.

final _now = DateTime(2026, 12, 22, 15);
final _tomorrow = DateTime(2026, 12, 23, 18);

AgreedCall _call(DateTime at, {String? question, String? questionEn}) =>
    AgreedCall(
      at: at,
      tutor: 'Nico',
      question: question,
      questionEn: questionEn,
    );

LiveAllowance _week({required int left, required DateTime renews}) =>
    LiveAllowance(
      limited: true,
      period: MinutesPeriod.week,
      totalSeconds: 600,
      leftSeconds: left,
      minCallSeconds: 45,
      missionSeconds: 240,
      freeSeconds: 900,
      startsAt: renews.subtract(const Duration(days: 7)).toUtc(),
      renewsAt: renews.toUtc(),
      todaySeconds: 600 - left,
    );

(TutorCalls, MemoryCallAlerts) _calls({
  bool allowed = true,
  AgreedCall? agreed,
}) {
  final alerts = MemoryCallAlerts(allowed: allowed);
  addTearDown(alerts.tapped.close);
  return (TutorCalls(alerts: alerts, marks: MemoryCallMarks(agreed)), alerts);
}

/// The tutor page, its call tapped ([tapped]) and its minutes changeable.
class _Page {
  late FakeSession session;
  final tapped = ValueNotifier<Object?>(null);
  final request = ValueNotifier<CallRequest?>(null);
  final minutes = ValueNotifier<LiveAllowance?>(null);
  int taken = 0;
}

Future<_Page> _open(
  WidgetTester tester,
  TutorCalls? calls, {
  bool tapped = false,
  bool help = false,
  LiveAllowance? minutes,
  CallRequest? request,
  Future<KeptCall?> Function()? onNextCall,
  Future<ConversationDetail?> Function(String id)? onConversation,
  Size size = const Size(402, 874),
  double textScale = 1,
}) async {
  final page = _Page()
    ..tapped.value = tapped ? Object() : null
    ..request.value = request
    ..minutes.value = minutes;
  addTearDown(page.tapped.dispose);
  addTearDown(page.request.dispose);
  addTearDown(page.minutes.dispose);
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.view.reset);
  final presence = TutorPresence(tutor: Tutors.nico);
  addTearDown(presence.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: ListenableBuilder(
        listenable: Listenable.merge([page.tapped, page.request, page.minutes]),
        builder: (context, _) => LiveTutorScreen(
          presence: presence,
          micAccess: FakeMic(MicPermission.granted),
          onMicNeeded: () => false,
          help: help,
          calls: calls,
          onNextCall: onNextCall,
          onConversation: onConversation,
          onOpenConversation: (_) => true,
          allowance: page.minutes.value,
          tutorCall: page.tapped.value,
          request: page.request.value,
          onTutorCallTaken: () => page.taken++,
          onSettings: () => true,
          session: (lipSync, director) =>
              page.session = FakeSession(lipSync, director),
        ),
      ),
    ),
  );
  await frames(tester, 800);
  return page;
}

class _Me implements SettingsSource {
  @override
  Future<LearnerSettings> readSettings() async =>
      LearnerSettings.fromJson({'level': 'A1', 'topics': <String>[]});

  @override
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch) =>
      readSettings();
}

void main() {
  group('the agreed call', () {
    test('its question joins it, and the phone is asked once', () async {
      final (calls, alerts) = _calls();
      expect(await calls.agree(_call(_tomorrow)), isTrue);
      expect(alerts.pending, (
        at: _tomorrow,
        title: 'Nico',
        body: 'Zeit für unser Gespräch!',
      ));
      final asked = _call(
        _tomorrow,
        question: 'Wie war das Kino?',
        questionEn: 'How was the cinema?',
      );
      await calls.agree(asked);
      expect(alerts.pending!.body, 'Wie war das Kino?');
      await calls.agree(asked, help: true);
      expect(alerts.pending!.body, 'Wie war das Kino?\nHow was the cinema?');
      expect(alerts.asked, 1);
      expect(calls.pending(_now)!.question, 'Wie war das Kino?');
      expect(calls.pending(_tomorrow), isNull);
    });

    test('both words at once: the later one stays', () async {
      final (calls, alerts) = _calls();
      await Future.wait([
        calls.agree(_call(_tomorrow)),
        calls.agree(_call(_tomorrow, question: 'Wie war das Kino?')),
      ]);
      expect(alerts.asked, 1);
      expect(alerts.pending!.body, 'Wie war das Kino?');
    });

    test('a phone that may not notify: nothing is set or kept', () async {
      final (calls, alerts) = _calls(allowed: false);
      expect(await calls.agree(_call(_tomorrow)), isFalse);
      expect(alerts.pending, isNull);
      expect(calls.marks.agreed, isNull);
    });

    test('cancelled while the phone still asks: it stays cancelled', () async {
      final (calls, alerts) = _calls();
      final agreeing = calls.agree(_call(_tomorrow));
      await calls.cancel();
      await agreeing;
      expect(alerts.pending, isNull);
      expect(calls.marks.agreed, isNull);
    });

    test('the conversation at its time takes it back, an earlier one '
        'doesn\'t', () async {
      final (calls, alerts) = _calls();
      await calls.agree(_call(_tomorrow));
      await calls.callStarts(_tomorrow.subtract(const Duration(hours: 2)));
      expect(alerts.pending, isNotNull);
      await calls.callStarts(_tomorrow.subtract(const Duration(minutes: 20)));
      expect(alerts.pending, isNull);
      expect(calls.marks.agreed, isNull);
    });

    test('without minutes until Monday it moves there', () async {
      final monday = DateTime(2026, 12, 28);
      final (calls, alerts) = _calls();
      await calls.agree(_call(_tomorrow, question: 'Wie war das Kino?'));
      expect(await calls.fit(_week(left: 300, renews: monday), _now), isNull);
      final moved = await calls.fit(_week(left: 0, renews: monday), _now);
      expect(moved!.at, DateTime(2026, 12, 28, 18));
      expect(alerts.pending!.at, moved.at);
      expect(alerts.pending!.body, 'Wie war das Kino?');
      // Moved once, and one after Monday stays.
      expect(await calls.fit(_week(left: 0, renews: monday), _now), isNull);
    });

    test('is kept as it was written', () {
      final call = _call(_tomorrow, question: 'Wie war das Kino?');
      final read = AgreedCall.fromJson(call.toJson())!;
      expect(read.at.isAtSameMomentAs(call.at), isTrue);
      expect((read.tutor, read.question), ('Nico', 'Wie war das Kino?'));
      expect(AgreedCall.fromJson(null), isNull);
      expect(AgreedCall.fromJson({'at': 'x', 'tutor': 'Nico'}), isNull);
    });

    test('in words', () {
      expect(
        CallWords.agreed('Nico', _tomorrow, _now),
        'Nico meldet sich morgen um 18:00\u00a0Uhr.',
      );
      expect(
        CallWords.when(DateTime(2026, 12, 22, 20), _now),
        'heute um 20:00',
      );
      expect(
        CallWords.when(DateTime(2026, 12, 28, 9, 30), _now),
        'am Montag um 09:30',
      );
      expect(
        CallWords.when(DateTime(2027, 1, 4, 9), _now),
        'am Montag, 4.1., um 09:00',
      );
      expect(
        CallWords.whenEn(DateTime(2027, 1, 4, 9), _now),
        'on Monday, 4/1, at 09:00',
      );
    });
  });

  group('hung up on it: the phone asks the backend', () {
    // (It counts from the real clock.)
    final at = DateTime.now().add(const Duration(days: 2));

    /// Hangs up, and the backend answers one after the other with [answers].
    (List<(AgreedCall, bool)>, int) hangUp(
      TutorCalls calls,
      List<KeptCall?> answers, {
      Future<void> Function()? before,
      Future<void> Function()? meanwhile,
    }) {
      final set = <(AgreedCall, bool)>[];
      var asked = 0;
      fakeAsync((clock) {
        if (before != null) before();
        clock.flushMicrotasks();
        calls.hungUp(
          () async => answers[asked++],
          tutor: 'Nico',
          onSet: (call, ok) => set.add((call, ok)),
        );
        clock.elapse(const Duration(seconds: 1));
        if (meanwhile != null) meanwhile();
        clock.elapse(const Duration(seconds: 30));
      });
      return (set, asked);
    }

    test('it is set, and its question joins it quietly', () {
      final (calls, alerts) = _calls();
      final (set, asked) = hangUp(calls, [
        (at: at, question: null),
        (at: at, question: 'Wie war das Kino?'),
      ]);
      expect(set, hasLength(1));
      expect(set.single.$1.at, at);
      expect(asked, 2);
      expect(alerts.pending, (
        at: at,
        title: 'Nico',
        body: 'Wie war das Kino?',
      ));
      expect(alerts.asked, 1);
    });

    test('nothing was agreed on: nothing is set', () {
      final (calls, alerts) = _calls();
      expect(hangUp(calls, [null, null]).$1, isEmpty);
      expect(alerts.pending, isNull);
      expect(alerts.asked, 0);
    });

    test('its time is over by then: nothing is set', () {
      final (calls, alerts) = _calls();
      final past = DateTime.now().subtract(const Duration(minutes: 1));
      hangUp(calls, [(at: past, question: null), null]);
      expect(alerts.pending, isNull);
    });

    test('the phone knew it: nothing is said, and a call it has moved stays '
        'there', () {
      final (calls, alerts) = _calls();
      final renews = DateTime.now().add(const Duration(days: 5));
      AgreedCall? moved;
      final (set, asked) = hangUp(
        calls,
        [(at: at, question: 'Wie war das Kino?')],
        before: () async {
          await calls.agree(_call(at));
          moved = await calls.fit(
            _week(left: 0, renews: renews),
            DateTime.now(),
          );
        },
      );
      expect(set, isEmpty);
      expect(asked, 1);
      expect(moved!.at.isAfter(at), isTrue);
      expect(alerts.pending!.at, moved!.at);
      expect(alerts.pending!.body, 'Wie war das Kino?');
    });

    test('another time in the last sentence counts instead', () {
      final (calls, alerts) = _calls();
      final later = at.add(const Duration(hours: 1));
      final (set, _) = hangUp(calls, [
        (at: later, question: 'Und der Film?'),
      ], before: () => calls.agree(_call(at, question: 'Wie war das Kino?')));
      expect(set, hasLength(1));
      expect(alerts.pending!.at, later);
      expect(alerts.pending!.body, 'Und der Film?');
    });

    test(
      'cancelled on the phone, or the next conversation begun: it is over',
      () {
        for (final stop in <Future<void> Function(TutorCalls)>[
          (calls) => calls.cancel(),
          (calls) => calls.callStarts(DateTime.now()),
        ]) {
          final (calls, alerts) = _calls();
          final (_, asked) = hangUp(calls, [
            (at: at, question: null),
            (at: at, question: null),
          ], meanwhile: () => stop(calls));
          expect((asked, alerts.pending), (0, null));
        }
      },
    );

    test('what the backend answers', () {
      expect(keptCallOf({'call': null}), isNull);
      expect(keptCallOf(null), isNull);
      expect(
        keptCallOf({
          'call': {'at': 'soon'},
        }),
        isNull,
      );
      expect(
        keptCallOf({
          'call': {
            'at': '2026-12-23T17:00:00+00:00',
            'question_de': 'Wie war das Kino?',
          },
        }),
        (at: DateTime.utc(2026, 12, 23, 17), question: 'Wie war das Kino?'),
      );
    });
  });

  test('what the backend says of it, and that the app can', () async {
    final client = GptLiveClient(
      uri: Uri.parse('ws://localhost/v1/live'),
      token: 't',
      tutor: 'nico',
    );
    addTearDown(client.dispose);
    expect(GptLiveClient.withCalls(client.uri).queryParameters, {
      'tutor': 'nico',
      'can_call': '1',
    });
    final heard = <LiveTutorCall>[];
    client.events.listen((e) => heard.add(e as LiveTutorCall));
    client
      ..debugReceive(
        '{"type":"tutor.call","at":"2026-12-23T17:00:00+00:00",'
        '"question_de":"Wie war das Kino?","question_en":null}',
      )
      ..debugReceive('{"type":"tutor.call","at":null}')
      ..debugReceive('{"type":"tutor.call","at":"soon"}');
    await Future<void>.delayed(Duration.zero);
    expect(heard, hasLength(2));
    expect(heard.first.at, DateTime.utc(2026, 12, 23, 17));
    expect(heard.first.question, 'Wie war das Kino?');
    expect(heard.last.at, isNull);
  });

  test('it comes after the learner has hung up: nobody is told, and nothing '
      'breaks', () async {
    final client = GptLiveClient(
      uri: Uri.parse('ws://localhost/v1/live'),
      token: 't',
      tutor: 'nico',
    );
    final heard = <LiveEvent>[];
    client.events.listen(heard.add);
    await client.dispose();
    expect(
      () => client.debugReceive(
        '{"type":"tutor.call","at":"2026-12-23T17:00:00+00:00"}',
      ),
      returnsNormally,
    );
    expect(heard, isEmpty);
  });

  group('the tutor page', () {
    // (The page goes by the real clock.)
    final at = DateTime.now().add(const Duration(days: 2));

    testWidgets('says so in the call, and under the orb after it', (
      tester,
    ) async {
      final (calls, alerts) = _calls();
      final page = await _open(tester, calls, help: true);
      page.session.onTutorCall!(LiveTutorCall(at));
      await frames(tester, 400);
      expect(alerts.pending!.at, at);
      final line = CallWords.agreed('Nico', at, DateTime.now());
      expect(find.textContaining(line, findRichText: true), findsWidgets);
      // The question comes quietly.
      await frames(tester, 6000);
      page.session.onTutorCall!(LiveTutorCall(at, question: 'Wie war es?'));
      await frames(tester, 400);
      expect(alerts.pending!.body, startsWith('Wie war es?'));

      page.session.onTutorCall!(const LiveTutorCall(null));
      await frames(tester, 400);
      expect(alerts.pending, isNull);
      expect(find.text(CallWords.cancelled), findsOneWidget);
      await frames(tester, 6000);
    });

    testWidgets('the phone may not notify: it says where to allow it', (
      tester,
    ) async {
      final (calls, _) = _calls(allowed: false);
      final page = await _open(tester, calls);
      page.session.onTutorCall!(LiveTutorCall(at));
      await frames(tester, 400);
      expect(find.text(MinutesWords.remindOff), findsOneWidget);
      await frames(tester, 6000);
    });

    testWidgets('they hang up on it: it is set all the same, and said', (
      tester,
    ) async {
      final (calls, alerts) = _calls();
      var asked = 0;
      final page = await _open(
        tester,
        calls,
        onNextCall: () async {
          asked++;
          return (at: at, question: 'Wie war es?');
        },
      );
      page.session
        ..status = LiveStatus.live
        ..notifyListeners();
      await frames(tester, 400);
      await page.session.stop();
      await frames(tester, 2000);
      expect((asked, alerts.pending), (0, null));
      await frames(tester, 2000);
      expect(alerts.pending!.at, at);
      expect(
        find.text(CallWords.agreed('Nico', at, DateTime.now())),
        findsWidgets,
      );
      await frames(tester, 9000);
      expect(asked, 1);
    });

    testWidgets('a role play agrees on none: nobody asks', (tester) async {
      final (calls, _) = _calls();
      var asked = 0;
      final page = await _open(
        tester,
        calls,
        onNextCall: () async {
          asked++;
          return null;
        },
      );
      page.session
        ..limits = const LiveLimits(sessionId: 's', mode: 'mission')
        ..status = LiveStatus.live
        ..notifyListeners();
      await frames(tester, 400);
      await page.session.stop();
      await frames(tester, 12000);
      expect(asked, 0);
    });

    testWidgets('no calls: the session doesn\'t ask for them', (tester) async {
      final page = await _open(tester, null);
      expect(page.session.onTutorCall, isNull);
    });

    testWidgets('a tap that opened the app starts the conversation', (
      tester,
    ) async {
      final past = _call(DateTime.now().subtract(const Duration(minutes: 1)));
      final (calls, _) = _calls(agreed: past);
      final page = await _open(tester, calls, tapped: true);
      await frames(tester, 1500);
      expect(page.session.starts, 1);
      expect(page.taken, 1);
      expect(calls.marks.agreed, isNull);
    });

    testWidgets('a tap with the menu open closes it first', (tester) async {
      final (calls, _) = _calls();
      final page = await _open(tester, calls);
      expect(page.session.starts, 0);
      await tester.fling(
        find.byType(LiveTutorScreen),
        const Offset(0, -500),
        2000,
      );
      await frames(tester, 1500);
      page.tapped.value = Object();
      await frames(tester, 3500);
      expect(page.session.starts, 1);
    });

    testWidgets('a tap starts the agreed call, not what was asked for before '
        'and never begun', (tester) async {
      final (calls, _) = _calls();
      final page = await _open(
        tester,
        calls,
        request: const CallRequest(play: 'exam', item: 'dtz.1'),
      );
      // (The gate forgets it as the notification is tapped.)
      page.request.value = null;
      page.tapped.value = Object();
      await frames(tester, 2500);
      expect(page.session.requests, [null]);
    });

    testWidgets('a conversation asked for on a page over this one starts the '
        'same way', (tester) async {
      final (calls, _) = _calls();
      final page = await _open(tester, calls);
      const exam = CallRequest(play: 'exam', item: 'dtz.1');
      page.request.value = exam;
      page.tapped.value = Object();
      await frames(tester, 2500);
      expect(page.session.requests, [exam]);
    });

    testWidgets('a tap during a call changes nothing', (tester) async {
      final (calls, _) = _calls();
      final page = await _open(tester, calls);
      page.session
        ..status = LiveStatus.live
        ..notifyListeners();
      await frames(tester, 200);
      page.tapped.value = Object();
      await frames(tester, 2500);
      expect(page.session.starts, 0);
    });

    testWidgets('used up: a tap starts nothing, and the call has moved', (
      tester,
    ) async {
      final renews = DateTime.now().add(const Duration(days: 4));
      final (calls, alerts) = _calls(agreed: _call(at));
      final page = await _open(
        tester,
        calls,
        tapped: true,
        minutes: _week(left: 0, renews: renews),
      );
      await frames(tester, 2500);
      expect(page.session.starts, 0);
      expect(alerts.pending!.at.isBefore(renews), isFalse);
      expect(find.text(CallWords.moved), findsOneWidget);
      await frames(tester, 6000);
    });
  });

  group('after the conversation it was agreed on in', () {
    // (The page goes by the real clock.)
    final now = DateTime.now();
    final renews = DateTime(now.year, now.month, now.day + 4);
    final before = DateTime(now.year, now.month, now.day + 2, 17);
    final after = DateTime(now.year, now.month, now.day + 4, 17);
    const reviewing = ReviewStatus.reviewing;

    ConversationDetail talk(ReviewStatus status) => ConversationDetail(
      id: 's',
      startedAt: now.toUtc(),
      status: status,
      recapDe: status == ReviewStatus.done ? 'Wir haben geredet.' : null,
      turns: [
        for (var i = 0; i < 8; i++)
          TranscriptTurn(seq: i, speaker: Speaker.values[i % 2], text: 'Ja.'),
      ],
    );

    /// A free conversation that agreed on a call at [at] (null: on none). It is over
    /// now, with [left] seconds of the week's minutes.
    Future<_Page> talked(
      WidgetTester tester,
      TutorCalls calls, {
      required DateTime? at,
      ConversationDetail? found,
      String? endedBy = 'allowance',
      Future<KeptCall?> Function()? onNextCall,
      int left = 0,
      Size size = const Size(402, 874),
      double textScale = 1,
    }) async {
      final page = await _open(
        tester,
        calls,
        help: true,
        minutes: _week(left: 600, renews: renews),
        onConversation: (_) async => found,
        onNextCall: onNextCall,
        size: size,
        textScale: textScale,
      );
      page.session
        ..limits = const LiveLimits(sessionId: 's', limitSeconds: 600)
        ..status = LiveStatus.live
        ..notifyListeners();
      await frames(tester, 400);
      if (at != null) page.session.onTutorCall!(LiveTutorCall(at));
      await frames(tester, 6000); // what the page says of it then has gone
      expect(find.textContaining('meldet sich'), findsNothing);
      page.session
        ..endedBy = endedBy
        ..status = LiveStatus.offline
        ..notifyListeners();
      await frames(tester, 200);
      page.minutes.value = _week(left: left, renews: renews);
      await frames(tester, 1800);
      return page;
    }

    final card = find.byType(RecapCard);
    Finder onCard(String text) =>
        find.descendant(of: card, matching: find.text(text));

    testWidgets('it had to move: the card says so, and it stays there', (
      tester,
    ) async {
      final (calls, alerts) = _calls();
      await talked(tester, calls, at: before, found: talk(reviewing));
      expect(alerts.pending!.at, after);
      for (var i = 0; i < 2; i++) {
        expect(
          onCard(CallWords.movedTo('Nico', after, DateTime.now())),
          findsOneWidget,
        );
        expect(
          onCard(CallWords.movedToEn('Nico', after, DateTime.now())),
          findsOneWidget,
        );
        expect(find.text(CallWords.moved), findsNothing); // no toast besides
        await frames(tester, 25000);
      }
    });

    testWidgets('it was set for a day with minutes at once: the card says that '
        'day, and nothing of a move', (tester) async {
      final (calls, alerts) = _calls();
      await talked(tester, calls, at: after, found: talk(ReviewStatus.done));
      expect(alerts.pending!.at, after);
      expect(
        onCard(CallWords.agreed('Nico', after, DateTime.now())),
        findsOneWidget,
      );
      expect(find.text(CallWords.moved), findsNothing);
      await frames(tester, 20000);
    });

    testWidgets('none was agreed on: the card has no line for it', (
      tester,
    ) async {
      final (calls, _) = _calls();
      await talked(tester, calls, at: null, found: talk(ReviewStatus.done));
      expect(card, findsOneWidget);
      expect(find.textContaining('meldet sich'), findsNothing);
      await frames(tester, 20000);
    });

    testWidgets('they hung up on it: the line joins the card', (tester) async {
      final (calls, _) = _calls();
      await talked(
        tester,
        calls,
        at: null,
        found: talk(reviewing),
        endedBy: null,
        onNextCall: () async => (at: after, question: 'Wie war es?'),
      );
      expect(card, findsOneWidget);
      await frames(tester, 2000);
      expect(
        onCard(CallWords.agreed('Nico', after, DateTime.now())),
        findsOneWidget,
      );
      await frames(tester, 45000); // until it no longer asks for the notes
    });

    for (final (why, endedBy) in [
      ('nothing to show', 'allowance'),
      ('the connection was lost', LiveTutorSession.dropped),
    ]) {
      testWidgets('no card, $why: a message with every word of it', (
        tester,
      ) async {
        final (calls, _) = _calls();
        await talked(
          tester,
          calls,
          at: before,
          endedBy: endedBy,
          size: const Size(375, 667),
          textScale: 1.6,
        );
        for (var i = 0; i < 80; i++) {
          if (find.text(CallWords.moved).evaluate().isNotEmpty) break;
          await frames(tester, 100);
        }
        expect(card, findsNothing);
        await frames(tester, 6000); // longer than the others
        expect(find.text(CallWords.moved), findsOneWidget);
        final words = find.text(
          '${CallWords.movedTo('Nico', after, DateTime.now())}\n'
          '${CallWords.movedToEn('Nico', after, DateTime.now())}',
        );
        expect(
          tester.renderObject<RenderParagraph>(words).didExceedMaxLines,
          isFalse,
        );
        expect(tester.takeException(), isNull);
        await frames(tester, 6000);
      });
    }

    testWidgets('a small phone, large text: the line is in sight', (
      tester,
    ) async {
      final (calls, _) = _calls();
      await talked(
        tester,
        calls,
        at: before,
        found: talk(ReviewStatus.done),
        size: const Size(375, 667),
        textScale: 1.6,
      );
      expect(tester.takeException(), isNull);
      expect(
        onCard(CallWords.movedTo('Nico', after, DateTime.now())).hitTestable(),
        findsOneWidget,
      );
      await frames(tester, 20000);
    });

    testWidgets('the next conversation has its own card, without it', (
      tester,
    ) async {
      final (calls, _) = _calls();
      final page = await talked(
        tester,
        calls,
        at: after,
        found: talk(ReviewStatus.done),
        left: 300,
      );
      final line = onCard(CallWords.agreed('Nico', after, DateTime.now()));
      expect(line, findsOneWidget);
      page.tapped.value = Object();
      await frames(tester, 2500);
      expect(page.session.starts, 1);
      expect(card, findsNothing);
      for (final status in [LiveStatus.live, LiveStatus.offline]) {
        page.session
          ..endedBy = null
          ..status = status
          ..notifyListeners();
        await frames(tester, 2500);
      }
      expect(card, findsOneWidget);
      expect(line, findsNothing);
      await frames(tester, 20000);
    });
  });

  testWidgets('the settings: while one is to come, it can be cancelled', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final (calls, _) = _calls(
      agreed: _call(DateTime.now().add(const Duration(days: 1))),
    );
    final presence = TutorPresence(tutor: Tutors.emma);
    final store = SettingsStore(_Me(), ownerId: 'mia');
    addTearDown(() {
      store.dispose();
      presence.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: SettingsScreen(
          presence: presence,
          store: store,
          onClose: () {},
          calls: calls,
        ),
      ),
    );
    await frames(tester, 1400);
    final row = find.byWidgetPredicate(
      (w) => w is SettingRow && w.label == SettingsScreen.callLabel,
    );
    expect(tester.widget<SettingRow>(row).value, startsWith('morgen um'));
    await tester.ensureVisible(row);
    await tester.pump();
    await tester.tap(
      find.descendant(of: row, matching: find.text(SettingsScreen.callLabel)),
    );
    await frames(tester, 900);
    final off = find.byWidgetPredicate(
      (w) => w is SettingOption && w.text == SettingsScreen.callOff,
    );
    await tester.ensureVisible(off);
    await tester.tap(off);
    await frames(tester, 900);
    expect(calls.marks.agreed, isNull);
    expect(row, findsNothing);
  });
}
