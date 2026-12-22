import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/sprechzeit.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/tutors/tutor_texts.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_placement.dart';
import 'package:german_tutor_mobile/widgets/voice_consent_card.dart';

import '../topics/fake_topics.dart';
import 'cheat_sheet_harness.dart';

/// Before the first conversation the learner is told that their voice goes to
/// OpenAI, and says yes or no (App Store guideline 5.1.2(i); the audit of
/// 2026-12-22, item 10).
void main() {
  final card = find.byType(VoiceConsentCard);
  final yes = find.text(VoiceConsentCard.agree);
  final no = find.text(VoiceConsentCard.later);

  testWidgets('no conversation starts before they have said yes; then the one '
      'they asked for does, at once', (tester) async {
    final page = await openTutorPage(tester, voiceAllowed: false);
    expect(card, findsNothing, reason: 'only when a conversation is to start');
    await tapOrb(tester);
    expect(card, findsOneWidget);
    expect(page.session.asked, isEmpty);
    expect(page.yeses, 0);
    await tester.tap(yes);
    await tester.tap(yes, warnIfMissed: false); // two quick taps are one yes
    await frames(tester, 400);
    expect((page.yeses, page.session.starts), (1, 1));
    expect(card, findsNothing);
  });

  testWidgets('"Nicht jetzt" starts nothing, and the next tap asks again', (
    tester,
  ) async {
    final page = await openTutorPage(tester, voiceAllowed: false);
    await tapOrb(tester);
    await tester.tap(no);
    await frames(tester, 400);
    expect(card, findsNothing);
    expect(page.session.asked, isEmpty);
    expect(page.yeses, 0);
    await tapOrb(tester);
    expect(card, findsOneWidget);
  });

  testWidgets('who has said yes is not asked', (tester) async {
    final page = await openTutorPage(tester);
    await tapOrb(tester);
    expect(card, findsNothing);
    expect((page.yeses, page.session.starts), (0, 1));
  });

  testWidgets('a conversation the page starts by itself asks first, and stays '
      'about its topic', (tester) async {
    var taken = 0;
    final page = await openTutorPage(
      tester,
      voiceAllowed: false,
      topic: 'baecker',
      mission: true,
      startOnOpen: true,
      onTopicTaken: () => taken++,
    );
    await frames(tester, 1500);
    expect(card, findsOneWidget);
    expect((page.session.starts, taken), (0, 0));
    // Not now: it waits for the next tap.
    await tester.tap(no);
    await frames(tester, 400);
    expect((page.session.starts, taken), (0, 0));
    await tapOrb(tester);
    await tester.tap(yes);
    await frames(tester, 400);
    expect(page.session.topics, ['baecker']);
    expect(page.session.missions, [true]);
    expect(taken, 1);
  });

  testWidgets('"Frei sprechen" and then "Nicht jetzt": the next tap is about '
      'what is offered again', (tester) async {
    final page = await openTutorPage(
      tester,
      voiceAllowed: false,
      offer: SprechzeitOffer(
        topic: TopicList.fromJson(listJson()).topics
            .firstWhere((t) => t.id == 'baecker'),
        minutes: 4,
      ),
    );
    await tester.tap(find.text('Frei sprechen'));
    await frames(tester, 600);
    await tester.tap(no);
    await frames(tester, 400);
    await tapOrb(tester);
    await tester.tap(yes);
    await frames(tester, 400);
    expect(page.session.topics, ['baecker']);
    expect(page.session.missions, [true]);
  });

  testWidgets('"Frei sprechen" and a yes: a free conversation', (tester) async {
    final page = await openTutorPage(
      tester,
      voiceAllowed: false,
      offer: SprechzeitOffer(
        topic: TopicList.fromJson(listJson()).topics
            .firstWhere((t) => t.id == 'baecker'),
        minutes: 4,
      ),
    );
    await tester.tap(find.text('Frei sprechen'));
    await frames(tester, 600);
    await tester.tap(yes);
    await frames(tester, 400);
    expect(page.session.topics, [null]);
    expect(page.session.missions, [false]);
  });

  testWidgets('back is "Nicht jetzt", and leaves nothing else', (tester) async {
    final page = await openTutorPage(tester, voiceAllowed: false);
    await tapOrb(tester);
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
    expect(card, findsNothing);
    expect(left, isEmpty);
    expect(page.session.asked, isEmpty);
  });

  testWidgets('it asks before the microphone does', (tester) async {
    final page = await openTutorPage(
      tester,
      voiceAllowed: false,
      mic: MicPermission.denied,
    );
    await tapOrb(tester);
    expect(card, findsOneWidget);
    expect((page.mic.reads, page.micPages), (0, 0));
    await tester.tap(yes);
    await frames(tester, 1200);
    expect(page.micPages, 1);
    expect(page.session.asked, isEmpty);
  });

  testWidgets('it takes the place of the last conversation\'s words, and the '
      'orb under it takes no taps', (tester) async {
    final page = await openTutorPage(tester, voiceAllowed: false);
    page.session.show(tutor: 'Bis bald!', status: LiveStatus.offline);
    await frames(tester, 300);
    await tapOrb(tester);
    await tester.tap(orb, warnIfMissed: false);
    await frames(tester, 300);
    expect(card, findsOneWidget);
    expect(page.session.asked, isEmpty);
  });

  for (final tutor in [Tutors.nico, Tutors.emma]) {
    testWidgets('what it says (${tutor.name}): who gets what, in German and '
        'English at every level, with neither du nor Sie', (tester) async {
      await openTutorPage(
        tester,
        voiceAllowed: false,
        tutor: tutor,
        level: CefrLevel.b1,
      );
      await tapOrb(tester);
      final said = tester
          .widgetList<Text>(
            find.descendant(of: card, matching: find.byType(Text)),
          )
          .map((t) => t.data ?? t.textSpan!.toPlainText())
          .toList();
      final all = said.join('\n');
      for (final (de, en) in [tutor.isAnAi, ...tutor.voiceGoes]) {
        expect(said, containsAll([de, en]));
      }
      for (final word in [
        'OpenAI',
        'KI',
        'AI',
        'Stimme',
        'voice',
        tutor.name,
      ]) {
        expect(all, contains(word));
      }
      final german = [
        for (final (de, _) in [tutor.isAnAi, ...tutor.voiceGoes]) de,
      ].join(' ');
      expect(
        german,
        isNot(matches(RegExp(r'\b(du|dein\w*|dich|dir|Sie|Ihr\w*)\b'))),
      );
      expect(find.text(VoiceConsentCard.agreeEn), findsOneWidget);
      expect(find.text(VoiceConsentCard.laterEn), findsOneWidget);
    });
  }

  for (final (name, size, scale) in [
    ('a small phone', const Size(375, 667), 1.0),
    ('a small phone, large text', const Size(375, 667), 1.6),
    ('a large phone', const Size(440, 956), 1.0),
    ('a large phone, large text', const Size(440, 956), 2.0),
  ]) {
    testWidgets('fits $name: both answers in reach', (tester) async {
      final page = await openTutorPage(
        tester,
        voiceAllowed: false,
        size: size,
        textScale: scale,
      );
      await tapOrb(tester);
      expect(tester.takeException(), isNull);
      expect(yes.hitTestable(), findsOneWidget);
      expect(no.hitTestable(), findsOneWidget);
      if (scale == 1) {
        // All of it in sight at once, and his face free: up to his chin, on
        // a small phone up to his mouth (as the recap card).
        final more = tester.widgetList<AnimatedOpacity>(
          find.descendant(of: card, matching: find.byType(AnimatedOpacity)),
        );
        expect(more.map((o) => o.opacity), [0], reason: 'nothing below');
        final figure = tester.getRect(find.byType(TutorCharacter));
        final face = TutorPlacement.faceIn(figure.size).shift(figure.topLeft);
        expect(
          tester.getRect(card).top,
          greaterThan(face.top + face.height * (size.height > 800 ? 1 : 0.6)),
        );
      }
      await tester.tap(yes);
      await frames(tester, 400);
      expect(page.session.starts, 1);
    });
  }

  // What the system asks for the microphone with says it too.
  test('the microphone\'s own question names OpenAI', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final why = RegExp(
      r'<key>NSMicrophoneUsageDescription</key>\s*<string>([^<]*)</string>',
    ).firstMatch(plist)!.group(1);
    expect(why, contains('OpenAI'));
  });

  for (final (name, tutor, size, scale, brightness) in [
    ('nico_light', Tutors.nico, const Size(402, 874), 1.0, Brightness.light),
    ('emma_dark', Tutors.emma, const Size(402, 874), 1.0, Brightness.dark),
    ('nico_small', Tutors.nico, const Size(375, 667), 1.0, Brightness.light),
    ('emma_large', Tutors.emma, const Size(402, 874), 1.5, Brightness.light),
  ]) {
    testWidgets('golden: $name', (tester) async {
      await openTutorPage(
        tester,
        voiceAllowed: false,
        tutor: tutor,
        size: size,
        textScale: scale,
        brightness: brightness,
      );
      await tapOrb(tester);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(LiveTutorScreen),
        matchesGoldenFile('goldens/voice_consent_$name.png'),
      );
    });
  }
}
