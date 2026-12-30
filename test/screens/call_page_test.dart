import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/sprechzeit.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/call_button.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_button.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/recap_card.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/time_ring.dart';
import 'package:german_tutor_mobile/widgets/voice_consent_card.dart';

import '../topics/fake_topics.dart';
import 'cheat_sheet_harness.dart';

/// The tutor page around a call (the review of 2026-12-22): giving up while it
/// connects, leaving the app in the middle of it, and what is said after it.
void main() {
  final end = find.text(CallButton.endLabel);
  final card = find.byType(RecapCard);
  Finder onCard(String text) =>
      find.descendant(of: card, matching: find.text(text));

  ConversationDetail talk(String id) => ConversationDetail(
    id: id,
    startedAt: DateTime.utc(2026, 12, 22),
    status: ReviewStatus.done,
    recapDe: 'Wir haben über Köln geredet.',
    turns: [
      for (var i = 0; i < 4; i++)
        TranscriptTurn(seq: i, speaker: Speaker.learner, text: 'Ja.'),
    ],
  );

  /// The call that runs is over, as the backend or the app has ended it.
  void over(TutorPage page, {String? endedBy}) {
    page.session.endedBy = endedBy;
    page.session.show(status: LiveStatus.offline);
  }

  testWidgets('a call that is still connecting can be given up', (
    tester,
  ) async {
    final page = await openTutorPage(tester);
    expect(end, findsNothing);
    await tapOrb(tester);
    expect(page.session.status, LiveStatus.connecting);
    expect(end.hitTestable(), findsOneWidget);
    expect(find.byType(MicSwitch), findsNothing); // nobody hears
    final place = tester.getCenter(end);
    await goLive(tester, page);
    expect(tester.getCenter(end), place); // where it is in the call, too
    over(page);
    await frames(tester, 400);

    await tapOrb(tester);
    await tester.tap(end);
    await frames(tester, 400);
    expect(page.session.asked, ['start', 'start', 'stop']);
    expect(end, findsNothing);
    expect(find.byType(HubButton), findsOneWidget);
  });

  testWidgets('what stands under the orb goes as the call starts and comes '
      'back after it, also with reduce motion', (tester) async {
    for (final still in const [false, true]) {
      final page = await openTutorPage(
        tester,
        textScale: 1.5, // more than the row's least height
        reduceMotion: still,
        offer: SprechzeitOffer(
          topic: TopicList.fromJson(listJson()).topics
              .firstWhere((t) => t.id == 'baecker'),
          minutes: 4,
        ),
      );
      final offered = find.text('Sprechzeit: Beim Bäcker · 4 Min.');
      expect(offered, findsOneWidget);
      final before = tester.getCenter(orb);
      await tapOrb(tester);
      expect(tester.takeException(), isNull);
      expect(offered, findsNothing);
      final during = tester.getCenter(orb);
      expect(during.dy, greaterThan(before.dy)); // it needed the room
      await goLive(tester, page);
      expect(tester.getCenter(orb), during);
      page.session.show(status: LiveStatus.offline);
      await frames(tester, 600);
      expect(tester.takeException(), isNull);
      expect(offered, findsOneWidget);
      expect(tester.getCenter(orb), before);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('what a call has around its orb fades in, and out again after '
      'it; what goes takes no tap, and the time stays as it was', (
    tester,
  ) async {
    double shown(Finder what) => tester
        .widgetList<FadeTransition>(
          find.ancestor(of: what, matching: find.byType(FadeTransition)),
        )
        .map((f) => f.opacity.value)
        .fold(1.0, math.min);
    final way = inExclusiveRange(0.05, 0.95);
    final ring = find.byType(TimeRing);
    final mic = find.byType(MicSwitch);

    final page = await openTutorPage(tester);
    expect(ring, findsNothing);
    await tester.tap(orb);
    await frames(tester, 100);
    expect(shown(end), way);
    await frames(tester, 400);
    expect(shown(end), 1);

    page.session.limits = const LiveLimits(sessionId: 'c1', limitSeconds: 240);
    page.session.show(status: LiveStatus.live, tutor: 'Hallo Ana!');
    await frames(tester, 100);
    for (final thing in [chip, mic, ring]) {
      expect(shown(thing), way, reason: '$thing');
    }
    await frames(tester, 400);
    for (final thing in [chip, mic, ring, end]) {
      expect(shown(thing), 1, reason: '$thing');
    }
    page.session.timeLeft.value = 0.4;
    await frames(tester, 100);

    // The session sets its time back as the call ends.
    page.session.timeLeft.value = 1;
    page.session.show(status: LiveStatus.offline);
    await frames(tester, 100);
    for (final thing in [chip, mic, ring, end]) {
      expect(shown(thing), way, reason: '$thing');
    }
    for (final button in [chip, mic, end]) {
      expect(button.hitTestable(), findsNothing);
    }
    expect(tester.widget<TimeRing>(ring).left!.value, 0.4);
    await frames(tester, 400);
    for (final thing in [chip, mic, ring, end]) {
      expect(thing, findsNothing);
    }
    expect(shown(menuButton), 1);
  });

  testWidgets('a Sprechzeit given up before it began has nothing to look back '
      'on', (tester) async {
    var ended = 0;
    final page = await openTutorPage(
      tester,
      topic: 'baecker',
      mission: true,
      onCallRecord: (_) async => null,
      onCallEnded: () => ended++,
    );
    await tapOrb(tester);
    page.session.limits = const LiveLimits(
      sessionId: 'c1',
      mode: 'mission',
      topic: 'baecker',
      limitSeconds: 240,
    );
    await tester.tap(end);
    await frames(tester, 3000);
    expect(card, findsNothing);
    expect(orb.hitTestable(), findsOneWidget);
    expect(ended, 1); // the day's minutes are looked up all the same
  });

  testWidgets('Android\'s back hangs up; only the next one leaves the app', (
    tester,
  ) async {
    final page = await openTutorPage(tester);
    final left = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') left.add(call);
        return null;
      },
    );
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await frames(tester, 700);
    }

    for (final live in const [false, true]) {
      page.session.asked.clear();
      await tapOrb(tester);
      if (live) {
        await goLive(tester, page);
        await openSheet(tester);
        await back(); // the Spickzettel over it goes first
        expect(sheet, findsNothing);
        expect(page.session.asked, ['start']);
      }
      await back();
      expect(page.session.asked, ['start', 'stop']);
      expect(left, isEmpty);
    }
    await back();
    expect(left, hasLength(1));
  });

  testWidgets('the call hears that the learner leaves the app, and that they '
      'are back', (tester) async {
    final page = await openTutorPage(tester);
    await tapOrb(tester);
    await goLive(tester, page);
    page.session.asked.clear();
    void app(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);
    addTearDown(() => app([AppLifecycleState.resumed]));

    // The system's own things over the app, a message, a question, are none.
    app([AppLifecycleState.inactive]);
    expect(page.session.asked, isEmpty);
    app([AppLifecycleState.hidden, AppLifecycleState.paused]);
    expect(page.session.asked, ['leave']);
    // The microphone can only be opened once the app is all there.
    app([AppLifecycleState.hidden, AppLifecycleState.inactive]);
    expect(page.session.asked, ['leave']);
    app([AppLifecycleState.resumed]);
    expect(page.session.asked, ['leave', 'back']);
  });

  testWidgets('away for too long: it says that the conversation is over, not '
      'that the connection was lost, and what it was about', (tester) async {
    final page = await openTutorPage(
      tester,
      onConversation: (id) async => talk(id),
    );
    page.session.limits = const LiveLimits(sessionId: 'c1', limitSeconds: 600);
    await goLive(tester, page);
    over(page, endedBy: LiveTutorSession.left);
    await frames(tester, 1200);
    expect(onCard(CallEndings.idle), findsOneWidget);
    expect(onCard(CallEndings.idleEn), findsOneWidget);
  });

  testWidgets('how the call ended stays on its card', (tester) async {
    // Where the learner's minutes are counted, the words under him make way
    // for them after a while.
    final page = await openTutorPage(
      tester,
      allowance: LiveAllowance(
        limited: true,
        period: MinutesPeriod.week,
        totalSeconds: 600,
        leftSeconds: 300,
        minCallSeconds: 45,
        missionSeconds: 240,
        freeSeconds: 600,
        startsAt: DateTime.now().subtract(const Duration(days: 2)),
        renewsAt: DateTime.now().add(const Duration(days: 5)),
        todaySeconds: 300,
      ),
      onConversation: (id) async => talk(id),
    );
    page.session.limits = const LiveLimits(sessionId: 'c1', limitSeconds: 600);
    await goLive(tester, page);
    over(page, endedBy: 'limit');
    await frames(tester, 1200);
    expect(onCard(CallEndings.limit), findsOneWidget);
    await frames(tester, 9000);
    expect(onCard(CallEndings.limit), findsOneWidget);
  });

  testWidgets('a Sprechzeit whose connection was lost: its card doesn\'t ask '
      'for a tap on the orb under it', (tester) async {
    final page = await openTutorPage(
      tester,
      topic: 'baecker',
      mission: true,
      onCallRecord: (_) async => null,
    );
    page.session.limits = const LiveLimits(
      sessionId: 'c1',
      mode: 'mission',
      topic: 'baecker',
      limitSeconds: 240,
    );
    await goLive(tester, page);
    over(page, endedBy: LiveTutorSession.dropped);
    await frames(tester, 1200);
    expect(card, findsOneWidget);
    expect(onCard('Die Verbindung ist weg.'), findsOneWidget);
    expect(onCard('The connection was lost.'), findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.textContaining('Tippe')),
      findsNothing,
    );
    await frames(tester, 28000); // (until it asks the backend no more)
  });

  testWidgets('the menu that opens by itself doesn\'t take the question about '
      'the voice away', (tester) async {
    final page = await openTutorPage(
      tester,
      menuOnOpen: true,
      voiceAllowed: false,
    );
    final question = find.byType(VoiceConsentCard);
    // They are quicker than the menu.
    await tester.tap(orb);
    await frames(tester, 100);
    expect(question, findsOneWidget);
    await frames(tester, 4000);
    expect(question, findsOneWidget);
    expect(find.byTooltip(HubButton.openLabel), findsOneWidget); // closed
    await tester.tap(find.text(VoiceConsentCard.agree));
    await frames(tester, 400);
    expect(page.session.starts, 1);
  });
}
