import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/say_again.dart';
import 'package:german_tutor_mobile/course/sprechzeit.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutor_texts.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/sprechzeit/recap_card.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_placement.dart';

import '../screens/cheat_sheet_harness.dart';

const _recap = 'Wir haben über Köln geredet.';
const _recapEn = 'We talked about Cologne.';

CorrectionMark _mark(String rule, String said, String correct) =>
    CorrectionMark(
      turnSeq: 1,
      said: said,
      correct: correct,
      key: rule,
      labelDe: rule,
    );

/// The conversation as the backend has it: [status], after [turns] of the
/// learner's.
ConversationDetail _talk(
  ReviewStatus status, {
  int turns = 4,
  List<CorrectionMark> marks = const [],
}) => ConversationDetail(
  id: 'c1',
  startedAt: DateTime.utc(2026, 12, 22),
  status: status,
  recapDe: status == ReviewStatus.done ? _recap : null,
  recapEn: status == ReviewStatus.done ? _recapEn : null,
  turns: [
    for (var i = 0; i < turns; i++) ...[
      TranscriptTurn(seq: 2 * i, speaker: Speaker.tutor, text: 'Und?'),
      TranscriptTurn(seq: 2 * i + 1, speaker: Speaker.learner, text: 'Ja.'),
    ],
  ],
  marks: marks,
);

/// After a free conversation the learner sees what it was about and up to
/// three things to remember (the audit of 2026-12-22, item 7).
void main() {
  final asked = <String>[];
  late List<ConversationDetail?> answers;
  setUp(asked.clear);

  Future<ConversationDetail?> read(String id) async {
    asked.add(id);
    return answers.length > 1 ? answers.removeAt(0) : answers.single;
  }

  /// A free conversation, and how it ends ([endedBy]; null: the learner
  /// ends it).
  Future<TutorPage> talked(
    WidgetTester tester, {
    String? endedBy,
    String? topic,
    CefrLevel level = CefrLevel.a1,
    Tutor? tutor,
    Size size = const Size(402, 874),
    double textScale = 1,
    bool Function(String id)? onOpen,
    Future<SayAgainRound?> Function(
      String id, {
      required bool Function() wanted,
    })?
    sayAgain,
    bool Function(SayAgainRound round)? onSayAgain,
  }) async {
    final page = await openTutorPage(
      tester,
      level: level,
      tutor: tutor,
      size: size,
      textScale: textScale,
      onConversation: read,
      onOpenConversation: onOpen ?? (_) => true,
      sayAgain: sayAgain,
      onSayAgain: onSayAgain,
    );
    page.session.limits = LiveLimits(
      sessionId: 'c1',
      topic: topic,
      limitSeconds: 600,
    );
    page.session.show(status: LiveStatus.live);
    await frames(tester, 100);
    page.session.endedBy = endedBy;
    page.session.show(status: LiveStatus.offline);
    return page;
  }

  final card = find.byType(RecapCard);
  final pairs = find.byType(SaidAndCorrect);

  testWidgets('the card comes at once, then the recap and what to remember', (
    tester,
  ) async {
    answers = [
      _talk(ReviewStatus.reviewing),
      _talk(ReviewStatus.reviewing),
      _talk(
        ReviewStatus.done,
        marks: [
          _mark('order', 'Heute ich gehe', 'Heute gehe ich'),
          _mark('dative', 'mit meine Freundin', 'mit meiner Freundin'),
          _mark('gender', 'der Brot', 'das Brot'),
          _mark('dative', 'mit das Auto', 'mit dem Auto'),
          _mark('perfect', 'ich habe gegangen', 'ich bin gegangen'),
        ],
      ),
    ];
    await talked(tester);
    await frames(tester, 1200);
    expect(card, findsOneWidget);
    expect(find.text('Gespräch mit Nico'), findsOneWidget);
    expect(find.text('Schönes Gespräch!'), findsOneWidget);
    expect(find.text('Nice conversation!'), findsOneWidget); // A1 has help
    final small = tester.getRect(card);
    expect(find.text(Tutors.nico.stillWriting), findsOneWidget);
    expect(find.text(Tutors.nico.stillWritingEn), findsOneWidget);
    expect(pairs, findsNothing);

    await frames(tester, 6500);
    expect(find.text('Schönes Gespräch!'), findsOneWidget);
    expect(find.text(Tutors.nico.stillWriting), findsNothing);
    expect(find.text('Zum Merken:'), findsOneWidget);
    expect(find.text(_recap), findsOneWidget);
    expect(find.text(_recapEn), findsOneWidget);
    // What to remember comes first, and the card grows upward.
    expect(
      tester.getTopLeft(pairs.last).dy,
      lessThan(tester.getTopLeft(find.text(_recap)).dy),
    );
    expect(tester.getRect(card).top, lessThan(small.top));
    expect(tester.getRect(card).bottom, small.bottom);
    // Three, one for each rule, the one that came up twice first.
    expect(
      [
        for (final p in tester.widgetList<SaidAndCorrect>(pairs))
          '${p.said} → ${p.correct}',
      ],
      [
        'mit meine Freundin → mit meiner Freundin',
        'Heute ich gehe → Heute gehe ich',
        'der Brot → das Brot',
      ],
    );
    await frames(tester, 30000);
    expect(asked, ['c1', 'c1', 'c1']); // no more once it is there

    await tester.tap(find.byTooltip('Schließen'));
    await frames(tester, 400);
    expect(card, findsNothing);
    expect(orb.hitTestable(), findsOneWidget);
  });

  testWidgets('its time was up, nothing to correct, and no English from B1', (
    tester,
  ) async {
    answers = [_talk(ReviewStatus.reviewing), _talk(ReviewStatus.done)];
    await talked(
      tester,
      endedBy: 'limit',
      topic: 'baecker',
      level: CefrLevel.b1,
      tutor: Tutors.emma,
    );
    await frames(tester, 1200);
    expect(find.text('Gespräch · Beim Bäcker'), findsOneWidget);
    Finder onCard(String text) =>
        find.descendant(of: card, matching: find.text(text));
    expect(onCard(CallEndings.limit), findsOneWidget);
    expect(find.text(TalkRecap.praise.$1), findsNothing);
    expect(onCard(Tutors.emma.stillWriting), findsOneWidget);
    await frames(tester, 2500);
    expect(onCard(_recap), findsOneWidget);
    expect(find.text(_recapEn), findsNothing);
    expect(find.text(TalkRecap.remember.$1), findsNothing);
  });

  for (final (why, answer, most) in [
    ('too little was said', _talk(ReviewStatus.reviewing, turns: 1), 8),
    ('it gets no review', _talk(ReviewStatus.none), 1),
    ('nothing was said, or no network', null, 3),
  ]) {
    testWidgets('no card: $why', (tester) async {
      answers = [answer];
      await talked(tester);
      for (var i = 0; i < 12; i++) {
        await frames(tester, 5000);
        expect(card, findsNothing);
      }
      expect(asked, hasLength(most));
    });
  }

  testWidgets('a review that takes too long: the notebook will have it', (
    tester,
  ) async {
    // (An answer that is missing in between changes nothing.)
    answers = [
      _talk(ReviewStatus.reviewing),
      null,
      null,
      _talk(ReviewStatus.reviewing),
    ];
    await talked(tester);
    await frames(tester, 40000);
    expect(find.text(Tutors.nico.stillWriting), findsOneWidget);
    await frames(tester, 10000);
    expect(find.text(Tutors.nico.stillWriting), findsNothing);
    expect(find.text(TalkRecap.soon.$1), findsOneWidget);
    final requests = asked.length;
    await frames(tester, 20000);
    expect(asked, hasLength(requests));
  });

  testWidgets('a review that is given up: the card waits for nothing', (
    tester,
  ) async {
    answers = [_talk(ReviewStatus.reviewing), _talk(ReviewStatus.none)];
    await talked(tester);
    await frames(tester, 4000);
    expect(find.text(TalkRecap.praise.$1), findsOneWidget);
    expect(find.text(Tutors.nico.stillWriting), findsNothing);
    expect(find.text(TalkRecap.soon.$1), findsNothing);
  });

  testWidgets('a lost connection: the orb is there to go on, not a card', (
    tester,
  ) async {
    answers = [_talk(ReviewStatus.done)];
    await talked(tester, endedBy: LiveTutorSession.dropped);
    await frames(tester, 5000);
    expect(card, findsNothing);
    expect(asked, isEmpty);
    expect(orb.hitTestable(), findsOneWidget);
    expect(find.text(CallEndings.dropped), findsOneWidget);
  });

  testWidgets('a new conversation before it came: it never does', (
    tester,
  ) async {
    answers = [null, _talk(ReviewStatus.done)];
    final page = await talked(tester);
    await frames(tester, 1000);
    expect(asked, hasLength(1));
    await tapOrb(tester);
    page.session.show(status: LiveStatus.live);
    await frames(tester, 5000);
    page.session.limits = null; // (one without a card of its own)
    page.session.show(status: LiveStatus.offline);
    await frames(tester, 5000);
    expect(card, findsNothing);
    expect(asked, hasLength(1));
  });

  testWidgets('"Zum Notizbuch": the page clears itself, then the notebook '
      'with this conversation', (tester) async {
    final opened = <String>[];
    answers = [_talk(ReviewStatus.done)];
    await talked(
      tester,
      onOpen: (id) {
        opened.add(id);
        return false; // it can't: the page comes back as it was
      },
    );
    await frames(tester, 1500);
    double shows() => tester
        .widget<FadeTransition>(
          find.ancestor(of: card, matching: find.byType(FadeTransition)).first,
        )
        .opacity
        .value;
    expect(shows(), 1);
    await tester.tap(find.text('Zum Notizbuch'));
    await tester.pump();
    expect(opened, isEmpty); // its own things leave first
    expect(find.byTooltip('Schließen').hitTestable(), findsNothing);
    var least = 1.0;
    for (var i = 0; i < 100 && opened.isEmpty; i++) {
      await frames(tester, 16);
      // The orb doesn't show again on the way out.
      expect(orb.hitTestable(), findsNothing);
      if (opened.isEmpty) least = shows();
    }
    expect(least, lessThan(0.2));
    expect(opened, ['c1']);
    await frames(tester, 1500);
    expect(shows(), 1);
  });

  testWidgets('a small phone, large text: it scrolls, the button stays', (
    tester,
  ) async {
    answers = [
      _talk(
        ReviewStatus.done,
        marks: [
          for (final rule in ['a', 'b', 'c'])
            _mark(
              rule,
              'gestern ich habe nach Berlin gefahren',
              'gestern bin ich nach Berlin gefahren',
            ),
        ],
      ),
    ];
    await talked(tester, size: const Size(375, 667), textScale: 1.6);
    await frames(tester, 1500);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(card).height, lessThanOrEqualTo(667 * 0.6));
    expect(find.text('Zum Notizbuch').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Schließen').hitTestable(), findsOneWidget);
    final last = find.text(_recapEn);
    expect(last.hitTestable(), findsNothing);
    await tester.drag(find.text('Zum Merken:'), const Offset(0, -900));
    await frames(tester, 1500);
    expect(last.hitTestable(), findsOneWidget);
  });

  testWidgets('long notes: all three corrections in sight, his face free', (
    tester,
  ) async {
    answers = [
      ConversationDetail(
        id: 'c1',
        startedAt: DateTime.utc(2026, 12, 22),
        status: ReviewStatus.done,
        recapDe: 'Wir haben viel geredet. ' * 11, // 44 words: the most
        recapEn: 'We talked about a lot. ' * 9,
        turns: _talk(ReviewStatus.done).turns,
        marks: [
          _mark('a', 'mit meine Freundin', 'mit meiner Freundin'),
          _mark('b', 'ich habe gewandert', 'ich bin gewandert'),
          _mark('c', 'Morgen ich gehe schwimmen', 'Morgen gehe ich schwimmen'),
        ],
      ),
    ];
    await talked(tester);
    await frames(tester, 1500);
    expect(
      find.text('Morgen gehe ich schwimmen').hitTestable(),
      findsOneWidget,
    );
    final figure = tester.getRect(find.byType(TutorCharacter));
    final chin = figure.top + TutorPlacement.faceIn(figure.size).bottom;
    expect(tester.getRect(card).top, greaterThan(chin));
  });

  final round = SayAgainRound(
    talk: 'c1',
    sentences: [
      RoundSentence(
        ord: 0,
        sentence: 'Heute gehe ich ins Kino.',
        sound: SentenceSound(rate: 24000, pcm: Uint8List(2), frames: const []),
      ),
    ],
  );
  final again = find.text(RecapCard.sayAgain);

  testWidgets('"Noch einmal sagen" joins the card once the sentences are '
      'ready, and leads to them', (tester) async {
    answers = [_talk(ReviewStatus.reviewing), _talk(ReviewStatus.done)];
    final looked = <String>[], opened = <SayAgainRound>[];
    final reading = Completer<SayAgainRound?>();
    await talked(
      tester,
      sayAgain: (id, {required wanted}) {
        looked.add(id);
        return reading.future;
      },
      onSayAgain: (round) {
        opened.add(round);
        return true;
      },
    );
    await frames(tester, 1200);
    expect(looked, isEmpty); // the review isn't written yet
    await frames(tester, 2500);
    expect(looked, ['c1']);
    expect(again, findsNothing);
    reading.complete(round);
    await frames(tester, 300);
    expect(again.hitTestable(), findsOneWidget);
    expect(find.text(TalkRecap.more).hitTestable(), findsOneWidget);
    await tester.tap(again);
    await frames(tester, 2000);
    expect(opened, [round]);
  });

  testWidgets('no sentences: the card is as before', (tester) async {
    answers = [_talk(ReviewStatus.done)];
    await talked(
      tester,
      sayAgain: (id, {required wanted}) async => null,
      onSayAgain: (_) => true,
    );
    await frames(tester, 2000);
    expect(again, findsNothing);
    expect(find.text(TalkRecap.more), findsOneWidget);
  });

  testWidgets('the card is closed first: nobody waits for them any more', (
    tester,
  ) async {
    answers = [_talk(ReviewStatus.done)];
    final reading = Completer<SayAgainRound?>();
    late bool Function() still;
    await talked(
      tester,
      sayAgain: (id, {required wanted}) {
        still = wanted;
        return reading.future;
      },
      onSayAgain: (_) => true,
    );
    await frames(tester, 1500);
    expect(still(), isTrue);
    await tester.tap(find.byTooltip('Schließen'));
    await frames(tester, 300);
    expect(still(), isFalse);
    reading.complete(round);
    await frames(tester, 500);
    expect(card, findsNothing);
  });

  testWidgets('a small phone, large text: both buttons are in reach', (
    tester,
  ) async {
    answers = [_talk(ReviewStatus.done)];
    await talked(
      tester,
      size: const Size(375, 667),
      textScale: 1.6,
      sayAgain: (id, {required wanted}) async => round,
      onSayAgain: (_) => true,
    );
    await frames(tester, 1500);
    expect(tester.takeException(), isNull);
    expect(again.hitTestable(), findsOneWidget);
    expect(find.text(TalkRecap.more).hitTestable(), findsOneWidget);
  });

  test('one of each rule, the most frequent first', () {
    final talk = _talk(
      ReviewStatus.done,
      marks: [for (final r in 'abcbdc'.split('')) _mark(r, 's$r', 'c$r')],
    );
    expect([for (final m in talk.toRemember()) m.key], ['b', 'c', 'a']);
    expect(_talk(ReviewStatus.done).toRemember(), isEmpty);
  });
}
