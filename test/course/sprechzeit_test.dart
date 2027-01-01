// The course, phase 3: a unit's Sprechzeit. The backend's own messages
// (its limits first, a calm end, a calm refusal); the conversation that
// asks for a mission, empties its ring and ends without an error; the
// tutor page's offer, ring, endings and recap; Fertig's two cards. Never a
// real call: stand-ins only.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/cheatsheet/cheat_sheet_items.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/sprechzeit.dart';
import 'package:german_tutor_mobile/course/station.dart';
import 'package:german_tutor_mobile/live/call_lines.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/live/call_turn.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/voice_playback.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/recap_card.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/time_ring.dart';
import 'package:german_tutor_mobile/widgets/topics/speaking_cards.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';
import 'package:german_tutor_mobile/widgets/tutor_orb.dart';

import '../screens/cheat_sheet_harness.dart';
import '../topics/fake_topics.dart';
import 'fake_sound.dart';
import 'speaking_data_test.dart' show allowanceJson;

class _Client extends GptLiveClient {
  _Client() : super(token: 'token');

  final _events = StreamController<LiveEvent>.broadcast();
  final sent = <Uint8List>[];

  @override
  Stream<LiveEvent> get events => _events.stream;
  @override
  bool get isOpen => true;
  @override
  Future<void> connect() async {}
  @override
  void appendAudio(Uint8List pcm) => sent.add(pcm);
  @override
  void setMuted(bool muted) {}
  @override
  void interrupt() {}
  @override
  Future<void> dispose() async => _events.close();

  void emit(LiveEvent event) => _events.add(event);
}

class _Playback extends VoicePlayback {
  @override
  Future<void> init() async {}
  @override
  void add(Uint8List bytes) {}
  @override
  Future<void> flush() async {}
  @override
  Future<void> dispose() async {}
}

Topic _unit(String id, {Set<Station> done = const {}}) =>
    TopicList.fromJson(listJson(stations: {id: done})).topics
        .firstWhere((t) => t.id == id);

void main() {
  final noon = DateTime.utc(2026, 12, 17, 12);

  group('the backend\'s own messages', () {
    test('its limits, a calm end and a calm refusal', () async {
      final client = GptLiveClient(
        uri: Uri.parse('ws://x/v1/live'),
        token: 't',
      );
      final got = <LiveEvent>[];
      final sub = client.events.listen(got.add);
      client
        ..debugReceive(
          '{"type":"call.limits","session_id":"c1","mode":"mission",'
          '"topic":"baecker","limit_seconds":240,"ends_by":"limit",'
          '"allowance":{"limited":true,"daily_seconds":600,'
          '"used_seconds":0,"left_seconds":600,"min_call_seconds":45,'
          '"mission_seconds":240,"free_seconds":900,'
          '"resets_at":"2026-12-18T00:00:00Z"}}',
        )
        ..debugReceive('{"type":"call.end","reason":"idle"}')
        ..debugReceive('{"type":"call.refused","reason":"allowance"}')
        ..debugReceive('{"type":"call.refused","reason":"play"}');
      await Future<void>.delayed(Duration.zero);
      final limits = got[0] as LiveLimits;
      expect(limits.sessionId, 'c1');
      expect(limits.mode, 'mission');
      expect(limits.limitSeconds, 240);
      expect(limits.allowance!.leftSeconds, 600);
      expect((got[1] as LiveCallEnd).reason, 'idle');
      expect((got[2] as LiveRefused).reason, isNot(LiveRefused.play));
      expect((got[2] as LiveRefused).allowance, isNull);
      expect((got[3] as LiveRefused).reason, LiveRefused.play);
      expect((got[3] as LiveRefused).allowance, isNull);
      await sub.cancel();
    });

    test('a Sprechzeit asks for its mode in the address', () {
      final uri = GptLiveClient.withMode(
        Uri.parse('ws://x/v1/live?topic=baecker'),
        'mission',
      );
      expect(uri.queryParameters, {'topic': 'baecker', 'mode': 'mission'});
      expect(GptLiveClient.withMode(uri, null), uri);
    });

    test('any conversation asked for is in the address, and what this app can '
        'show', () {
      final bare = Uri.parse('ws://x/v1/live?tutor=emma');
      Map<String, String> asked(CallRequest? request, [Set<String>? can]) =>
          GptLiveClient.withRequest(
            bare,
            request,
            can: can ?? const {},
          ).queryParameters;
      expect(GptLiveClient.withRequest(bare, null), bare);
      expect(GptLiveClient.withRequest(bare, const CallRequest()), bare);
      expect(asked(const CallRequest(topic: 'baecker')), {
        'tutor': 'emma',
        'topic': 'baecker',
      });
      expect(asked(const CallRequest(topic: 'baecker', mission: true)), {
        'tutor': 'emma',
        'topic': 'baecker',
        'mode': 'mission',
      });
      expect(asked(const CallRequest(play: 'exam', item: 'dtz.1')), {
        'tutor': 'emma',
        'play': 'exam',
        'item': 'dtz.1',
      });
      // Which round, beside which one: only for something that is played.
      expect(
        asked(const CallRequest(play: 'appointments', item: '7', round: 2)),
        {'tutor': 'emma', 'play': 'appointments', 'item': '7', 'round': '2'},
      );
      expect(asked(const CallRequest(topic: 'baecker', round: 2)), {
        'tutor': 'emma',
        'topic': 'baecker',
      });
      expect(asked(null, {'help', 'call'}), {
        'tutor': 'emma',
        'can': 'call,help',
      });
      // A Sprechzeit of nothing, one thing of nothing: a free conversation.
      expect(asked(const CallRequest(mission: true, item: 'x')), {
        'tutor': 'emma',
      });
    });
  });

  group('the conversation', () {
    setUp(() => dotenv.loadFromString(envString: 'BACKEND_URL=ws://x'));
    tearDown(dotenv.clean);

    late _Client client;
    late StreamController<Uint8List> mic;

    LiveTutorSession session() {
      client = _Client();
      mic = StreamController<Uint8List>();
      return LiveTutorSession(
        lipSync: TutorLipSync(),
        director: ExpressionDirector(),
        accessToken: () async => 'token',
        openMic: () async => mic.stream,
        client: ({required token, tutor, topic}) => client,
        playback: _Playback.new,
      );
    }

    /// What the app says it can show in this call.
    Set<String> can(_Client client) => {
      ...?client.uri.queryParameters['can']?.split(','),
    };

    test('a mission is asked for once, with its topic', () async {
      final s = session()
        ..request = const CallRequest(topic: 'baecker', mission: true);
      await s.start();
      expect(client.uri.queryParameters['mode'], 'mission');
      expect(s.request, isNull);
      // (Nothing here sets the tutor's next call.)
      expect(can(client), {
        ...LiveTutorSession.shows,
        ...LiveTutorSession.understands,
      });
      expect(can(client), containsAll(['scene', 'no_play']));
      expect(can(client), isNot(contains('call')));
      await s.stop();
      s
        ..request = const CallRequest(play: 'appointments', item: '7')
        ..onTutorCall = (_) {};
      final next = client = _Client();
      await s.start();
      expect(next.uri.queryParameters, containsPair('play', 'appointments'));
      expect(next.uri.queryParameters, containsPair('item', '7'));
      expect(can(next), {
        ...LiveTutorSession.shows,
        ...LiveTutorSession.understands,
        'call',
      });
      expect(next.uri.queryParameters, containsPair('can_call', '1'));
      expect(next.uri.queryParameters, isNot(contains('mode')));
      await s.stop();
      s.dispose();
    });

    test(
      'its time empties the ring; the end is calm, never an error',
      () async {
        final s = session();
        await s.start();
        client.emit(const LiveStarted('s1'));
        client.emit(
          const LiveLimits(
            sessionId: 'c1',
            mode: 'mission',
            topic: 'baecker',
            limitSeconds: 1,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(s.limits!.sessionId, 'c1');
        expect(s.timeLeft.value, lessThan(0.9));
        client.emit(const LiveCallEnd('limit'));
        await Future<void>.delayed(Duration.zero);
        // The learner's sound isn't sent any more.
        mic.add(Uint8List(480));
        await Future<void>.delayed(Duration.zero);
        expect(client.sent, isEmpty);
        client.emit(const LiveClosed('closed'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(s.status, LiveStatus.offline);
        expect(s.problem, isNull);
        expect(s.endedBy, 'limit');
        expect(s.timeLeft.value, 1);
        s.dispose();
      },
    );

    test('nor does one whose appointment the backend doesn\'t have', () async {
      final s = session();
      await s.start();
      client
        ..emit(const LiveRefused(LiveRefused.play, null))
        ..emit(const LiveClosed('refused'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(s.status, LiveStatus.offline);
      expect(s.problem, isNull);
      expect(s.refused!.reason, LiveRefused.play);
      s.dispose();
    });

    test('a refused call says nothing went wrong', () async {
      final s = session();
      await s.start();
      client.emit(
        LiveRefused(
          'allowance',
          LiveAllowance.fromJson(allowanceJson(left: 0)),
        ),
      );
      client.emit(const LiveClosed('closed'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(s.status, LiveStatus.offline);
      expect(s.problem, isNull);
      expect(s.refused!.allowance!.leftSeconds, 0);
      s.dispose();
    });

    test('a line that goes away is said as a dropped call, not as the '
        'backend\'s end', () async {
      final s = session();
      await s.start();
      client
        ..emit(const LiveStarted('s1'))
        ..emit(const LiveClosed('gone'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(s.status, LiveStatus.offline);
      expect(s.problem, isNull);
      expect(s.endedBy, LiveTutorSession.dropped);
      s.dispose();
    });
  });

  group('the tutor page', () {
    SprechzeitOffer offer() {
      useSound(clips: FakeUnitClips());
      return SprechzeitOffer(topic: _unit('baecker'), minutes: 4);
    }

    testWidgets('offers the next Sprechzeit; the orb starts it', (
      tester,
    ) async {
      final page = await openTutorPage(tester, offer: offer());
      expect(find.text('Sprechzeit: Beim Bäcker · 4 Min.'), findsOneWidget);
      expect(find.text('Frei sprechen'), findsOneWidget);
      await tester.tap(find.byType(TutorOrb));
      await frames(tester, 300);
      expect(page.session.topics, ['baecker']);
      expect(page.session.missions, [true]);
    });

    testWidgets('"Frei sprechen" starts a free conversation', (tester) async {
      final page = await openTutorPage(tester, offer: offer());
      await tester.tap(find.text('Frei sprechen'));
      await frames(tester, 300);
      expect(page.session.topics, [null]);
      expect(page.session.missions, [false]);
    });

    testWidgets('what is left is the offer under the tutor, not a '
        'line under the orb', (tester) async {
      final left = LiveAllowance.fromJson(
        allowanceJson(resets: '2999-01-01T00:00:00Z'),
      )!;
      await openTutorPage(tester, allowance: left);
      expect(find.text('6'), findsOneWidget);
      expect(find.text('deine Minuten mit Nico'), findsOneWidget);
      expect(find.text('diese Woche · ab Montag wieder 10'), findsOneWidget);
      expect(find.textContaining('Heute noch'), findsNothing);
    });

    testWidgets('used up: no Sprechzeit, a quiet orb, back on Monday', (
      tester,
    ) async {
      final none = LiveAllowance.fromJson(
        allowanceJson(used: 600, left: 0, resets: '2999-01-01T00:00:00Z'),
      )!;
      await openTutorPage(tester, allowance: none, offer: offer());
      expect(find.text('Sprechzeit: Beim Bäcker · 4 Min.'), findsNothing);
      expect(find.text('Frei sprechen'), findsNothing);
      expect(find.text('am Montag wieder da'), findsOneWidget);
      expect(tester.widget<TutorOrb>(orb).state, OrbState.resting);
    });

    testWidgets('the ring shows only while a call with a limit runs', (
      tester,
    ) async {
      final page = await openTutorPage(tester);
      final ring = find.byWidgetPredicate(
        (w) => w is TimeRing && w.left != null,
      );
      expect(ring, findsNothing);
      page.session.limits = const LiveLimits(
        sessionId: 'c1',
        mode: 'mission',
        topic: 'baecker',
        limitSeconds: 240,
      );
      page.session.show(status: LiveStatus.live);
      await frames(tester, 100);
      expect(ring, findsOneWidget);
      // Never a number while it runs.
      expect(find.textContaining('Min.'), findsNothing);
    });

    testWidgets('after a Sprechzeit: the calm end, the recap, back to Themen', (
      tester,
    ) async {
      var back = 0;
      var ended = 0;
      final page = await openTutorPage(
        tester,
        onCallEnded: () => ended++,
        onBackToTopics: () {
          back++;
          return true;
        },
        onCallRecord: (id) async => CallRecord(
          id: id,
          mode: 'mission',
          topicId: 'baecker',
          endReason: 'limit',
          mission: const MissionResult(
            used: ['Ich hätte gern …'],
            turns: 4,
            seconds: 240,
            done: true,
          ),
          recapDe: 'Brötchen und eine Brezel gekauft.',
        ),
      );
      final s = page.session;
      s.limits = const LiveLimits(
        sessionId: 'c1',
        mode: 'mission',
        topic: 'baecker',
        limitSeconds: 240,
      );
      s.show(status: LiveStatus.live);
      await frames(tester, 100);
      s.endedBy = 'limit';
      s.show(status: LiveStatus.offline);
      await frames(tester, 900);
      expect(ended, 1);
      expect(find.byType(RecapCard), findsOneWidget);
      // The calm end, said on the card; the page under it is out of sight.
      expect(
        find.descendant(
          of: find.byType(RecapCard),
          matching: find.text(CallEndings.limit),
        ),
        findsOneWidget,
      );
      expect(find.byType(TutorOrb).hitTestable(), findsNothing);
      expect(find.text('Ich hätte gern …'), findsOneWidget);
      expect(find.text('Brötchen und eine Brezel gekauft.'), findsOneWidget);
      expect(find.text('Sprechzeit · Beim Bäcker'), findsOneWidget);
      await tester.tap(find.text(SprechzeitRecap.back));
      await frames(tester, 300);
      expect(back, 1);
      expect(find.byType(RecapCard), findsNothing);
    });

    testWidgets('after a feature\'s own role play: its name, and back to it', (
      tester,
    ) async {
      final back = <(String, String?)>[];
      final page = await openTutorPage(
        tester,
        request: const CallRequest(
          play: 'appointments',
          item: 'a1',
          title: (de: 'Termin: Bürgeramt', en: 'Appointment: town hall'),
          phrases: [
            (de: 'Ich möchte meine Wohnung anmelden.', en: 'I want to …'),
            (de: 'Welche Unterlagen brauche ich?', en: 'Which papers …'),
            (de: 'Können Sie das bitte aufschreiben?', en: 'Could you …'),
          ],
        ),
        startOnOpen: true,
        onBackToTopics: () => fail('not to Themen'),
        onBackToPlay: (play, item) {
          back.add((play, item));
          return true;
        },
        onCallRecord: (id) async => CallRecord(
          id: id,
          mode: 'mission',
          endReason: 'limit',
          // As the backend sends it: the places of the sentences.
          mission: MissionResult.fromJson(const {
            'used': [0, 2, 7],
            'turns': 4,
            'seconds': 240,
            'done': true,
          }),
          recapDe: 'Ein Termin, geübt.',
        ),
      );
      await frames(tester, 1500);
      final s = page.session;
      expect(s.starts, 1);
      s.limits = const LiveLimits(
        sessionId: 'c1',
        mode: 'mission',
        limitSeconds: 240,
      );
      s.show(status: LiveStatus.live);
      await frames(tester, 100);
      s.endedBy = 'limit';
      s.show(status: LiveStatus.offline);
      await frames(tester, 900);
      expect(
        find.descendant(
          of: find.byType(RecapCard),
          matching: find.text('Termin: Bürgeramt'),
        ),
        findsOneWidget,
      );
      expect(find.text('Gespräch mit Nico'), findsNothing);
      // What worked, in the words this phone has.
      expect(find.text(SprechzeitRecap.worked), findsOneWidget);
      expect(find.text('Ich möchte meine Wohnung anmelden.'), findsOneWidget);
      expect(find.text('Können Sie das bitte aufschreiben?'), findsOneWidget);
      expect(find.text('Welche Unterlagen brauche ich?'), findsNothing);
      expect(find.text(SprechzeitRecap.practised), findsNothing);
      await tester.tap(find.text('Zu deinen Sätzen'));
      await frames(tester, 300);
      expect(back, [('appointments', 'a1')]);
      expect(find.byType(RecapCard), findsNothing);
    });

    testWidgets('a dropped call says so calmly and invites to carry on', (
      tester,
    ) async {
      var ended = 0;
      final page = await openTutorPage(tester, onCallEnded: () => ended++);
      page.session.show(status: LiveStatus.live);
      await frames(tester, 100);
      page.session.endedBy = LiveTutorSession.dropped;
      page.session.show(status: LiveStatus.offline);
      await frames(tester, 500);
      expect(ended, 1); // the day's minutes are asked for again
      expect(
        find.text('Die Verbindung ist weg. Tippe, um weiterzureden.'),
        findsOneWidget,
      );
      expect(
        find.text('The connection was lost. Tap to carry on.'),
        findsOneWidget, // A1 has the English help
      );
      expect(find.byType(TutorOrb).hitTestable(), findsOneWidget);
    });

    testWidgets('a start that takes long says that it can', (tester) async {
      final page = await openTutorPage(tester);
      page.session.show(status: LiveStatus.connecting);
      await frames(tester, 300);
      expect(find.text('Nico kommt gleich …'), findsOneWidget);
      page.session.takingLong = true;
      page.session.show(status: LiveStatus.connecting);
      await frames(tester, 500);
      expect(find.text(CallLine.takesLong.de), findsOneWidget);
      expect(find.text(CallLine.takesLong.en), findsOneWidget); // A1
    });

    testWidgets('a connection that breaks says so until it is back', (
      tester,
    ) async {
      final page = await openTutorPage(tester);
      page.session.show(status: LiveStatus.live, turn: CallTurn.learner);
      await frames(tester, 500);
      TutorOrb orb() => tester.widget<TutorOrb>(find.byType(TutorOrb));
      expect(orb().state, OrbState.listening);
      page.session.reconnecting = true;
      page.session.show(status: LiveStatus.live);
      await frames(tester, 500);
      expect(find.text(CallLine.again.de), findsOneWidget);
      expect(orb().state, OrbState.thinking);
      page.session.reconnecting = false;
      page.session.show(status: LiveStatus.live);
      await frames(tester, 500);
      expect(find.text(CallLine.again.de), findsNothing);
      expect(orb().state, OrbState.listening);
    });

    testWidgets('its Spickzettel holds the unit\'s phrases first', (
      tester,
    ) async {
      useSound(clips: FakeUnitClips());
      final items = SprechzeitOffer.sheetItems(
        _unit('baecker'),
        TopicDetail.fromJson(detailJson('baecker')),
      );
      expect(items, hasLength(3));
      final first = items.first as PhraseItem;
      expect(first.phrase.de, 'Ich hätte gern …');
      expect(first.example.de, startsWith('Guten Morgen! Ich hätte gern'));
      final page = await openTutorPage(
        tester,
        topic: 'baecker',
        mission: true,
        startOnOpen: true,
        missionSheet: (_) => items,
      );
      await frames(tester, 1500);
      expect(page.session.missions, [true]);
      page.session.show(status: LiveStatus.live);
      await frames(tester, 300);
      await tester.tap(find.text('Hilfe'));
      await frames(tester, 900);
      expect(find.text('Ich hätte gern …'), findsWidgets);
    });
  });

  group('Fertig\'s two cards', () {
    Future<List<String>> cards(
      WidgetTester tester, {
      String tutor = 'emma',
      LiveAllowance? allowance,
      bool offline = false,
    }) async {
      useSound(clips: FakeUnitClips());
      final taps = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: SpeakingCards(
                topic: _unit('baecker'),
                help: true,
                now: () => noon,
                bridge: SpeakingBridge(
                  tutorId: tutor,
                  tutorName: tutor == 'emma' ? 'Emma' : 'Nico',
                  onSprechzeit: (t) => taps.add('sprechzeit ${t.id}'),
                  onProbe: (t) => taps.add('probe ${t.id}'),
                  allowance: () => allowance,
                  offline: () => offline,
                ),
              ),
            ),
          ),
        ),
      );
      return taps;
    }

    testWidgets('Probe with Emma, and the Sprechzeit with its three', (
      tester,
    ) async {
      final taps = await cards(tester);
      expect(find.text('Probe mit Emma'), findsOneWidget);
      expect(find.text('Sprechzeit · 4 Min.'), findsOneWidget);
      expect(find.text('· Kann ich mit Karte bezahlen?'), findsOneWidget);
      await tester.tap(find.text('Probe mit Emma'));
      await tester.tap(find.text('Sprechzeit · 4 Min.'));
      expect(taps, ['probe baecker', 'sprechzeit baecker']);
    });

    testWidgets('Nico\'s learner: no Probe yet, the Sprechzeit as ever', (
      tester,
    ) async {
      await cards(tester, tutor: 'nico');
      expect(find.textContaining('Probe mit'), findsNothing);
      expect(find.textContaining('Live mit Nico'), findsOneWidget);
    });

    testWidgets('minutes used up, or no network: said calmly, not a button', (
      tester,
    ) async {
      final none = LiveAllowance.fromJson(allowanceJson(used: 600, left: 0))!;
      var taps = await cards(tester, allowance: none);
      expect(find.text(none.usedUpLine), findsOneWidget);
      await tester.tap(find.text('Sprechzeit · 4 Min.'));
      expect(taps, isEmpty);
      taps = await cards(tester, offline: true);
      expect(find.text(SpeakingCards.offlineLine), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sprechzeit-card')));
      expect(taps, isEmpty);
      expect(find.text('Probe mit Emma'), findsOneWidget);
    });
  });
}
