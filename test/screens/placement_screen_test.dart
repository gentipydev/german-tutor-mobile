import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/placement/placement_estimate.dart';
import 'package:german_tutor_mobile/placement/placement_items.dart';
import 'package:german_tutor_mobile/placement/placement_record.dart';
import 'package:german_tutor_mobile/screens/onboarding_lines.dart';
import 'package:german_tutor_mobile/screens/placement_lines.dart';
import 'package:german_tutor_mobile/screens/placement_screen.dart';
import 'package:german_tutor_mobile/screens/spoken_progress.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/continue_button.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/placement/level_badge.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:lottie/lottie.dart';
import 'package:german_tutor_mobile/widgets/placement/sentence_card.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// Nico's recorded voice, silent: notes what it's asked, and runs the cues
/// it's given on the clock as if the clip played.
class _FakeVoice extends VoiceClip {
  _FakeVoice(super.asset, super.lipSync, {super.track});

  final calls = <String>[];
  final _playing = <Timer>[];

  @override
  Future<bool> load() async {
    calls.add('load');
    return true;
  }

  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
    calls.add('play');
    for (final cue in cues) {
      _playing.add(Timer(cue.at, cue.run));
    }
  }

  void _quiet() {
    for (final timer in _playing) {
      timer.cancel();
    }
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    _quiet();
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    _quiet();
  }
}

class _Page {
  _Page(this.presence, this.voices, this.done);

  final TutorPresence presence;
  final Map<String, List<_FakeVoice>> voices;
  final List<PlacementRecord> done;

  /// The clips he has started, in order.
  final played = <String>[];

  bool said(String clip) => played.contains(clip);
}

Future<_Page> _open(
  WidgetTester tester, {
  CefrLevel level = CefrLevel.a2,
  bool reduceMotion = false,
  double textScale = 1,
  Size size = const Size(440, 956),
  List<PlacementItem> bank = PlacementItems.all,
  int seed = 7,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final presence = TutorPresence();
  addTearDown(presence.dispose);
  presence.handedOverMood = TutorMood.attentive;
  final voices = <String, List<_FakeVoice>>{};
  final done = <PlacementRecord>[];
  late _Page page;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduceMotion,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: PlacementScreen(
        // A fresh page each time, even within one test.
        key: UniqueKey(),
        presence: presence,
        level: level,
        onDone: done.add,
        random: math.Random(seed),
        bank: bank,
        voice: (asset, lipSync, {VisemeTrack? track}) {
          final clip = _Played(
            asset,
            lipSync,
            track: track,
            onPlay: () => page.played.add(asset),
          );
          (voices[asset] ??= []).add(clip);
          return clip;
        },
      ),
    ),
  );
  page = _Page(presence, voices, done);
  await tester.pump();
  return page;
}

/// A fake voice that also notes, page-wide, when it starts.
class _Played extends _FakeVoice {
  _Played(super.asset, super.lipSync, {super.track, required this.onPlay});

  final VoidCallback onPlay;

  @override
  Future<void> play({List<ClipCue> cues = const []}) {
    onPlay();
    return super.play(cues: cues);
  }
}

/// Pumps 16 ms frames for [ms], his look advanced by hand (Rive doesn't load
/// in tests, so nothing else moves it).
Future<void> _for(WidgetTester tester, _Page page, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    page.presence.look.advance(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Pumps until [found] finds something, at most [ms].
Future<bool> _until(
  WidgetTester tester,
  _Page page,
  Finder found, {
  int ms = 20000,
}) async {
  for (var t = 0, n = 0; t < ms; t += 16, n++) {
    // Looking is the costly part: every fourth frame is soon enough.
    if (n % 4 == 0 && found.evaluate().isNotEmpty) return true;
    page.presence.look.advance(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
  }
  return found.evaluate().isNotEmpty;
}

/// An answer chip that's in and takes taps.
Finder _chip(String text) => find
    .byWidgetPredicate(
      (w) => w is AnswerChip && w.text == text && w.onPressed != null,
    )
    .hitTestable();

/// "Los geht's!", in and taking taps.
final _go = find
    .byWidgetPredicate((w) => w is ContinueButton && w.text == "Los geht's!")
    .hitTestable();

/// The cards that take taps now.
List<PlacementCard> _open_(WidgetTester tester) => tester
    .widgetList<PlacementCard>(find.byType(PlacementCard))
    .where((c) => c.onTap != null)
    .toList();

final _tappable = find.byWidgetPredicate(
  (w) => w is PlacementCard && w.onTap != null,
);

/// Every card's question, as clips.
final _promptClips = {
  for (final line in [
    ...PlacementLines.prompts.values,
    ...PlacementLines.gapPrompts,
    ...PlacementLines.buildPrompts,
  ])
    line.clip,
};

/// Says yes to his offer, and pumps until he starts [prompt].
Future<void> _untilAsked(
  WidgetTester tester,
  _Page page,
  OnboardingLine prompt,
) async {
  expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
  tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
  for (var t = 0; t < 20000 && !page.said(prompt.clip); t += 16) {
    page.presence.look.advance(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
  }
  expect(page.said(prompt.clip), isTrue, reason: prompt.text);
}

/// The item whose cards are up.
PlacementItem _item(WidgetTester tester) {
  final shown = {
    for (final c in tester.widgetList<PlacementCard>(
      find.byType(PlacementCard),
    ))
      if (c.option != null) c.option!.text,
  };
  return PlacementItems.all.firstWhere(
    (i) =>
        i.options.map((o) => o.text).toSet().containsAll(shown) &&
        shown.length == i.options.length,
  );
}

Future<void> _tapCard(WidgetTester tester, String? text) async {
  final card = find.byWidgetPredicate(
    (w) => w is PlacementCard && w.option?.text == text && w.onTap != null,
  );
  expect(card, findsOneWidget, reason: 'card $text');
  tester.widget<PlacementCard>(card).onTap!();
  await tester.pump();
}

/// Answers the card that's up: right, wrong or "Weiß nicht".
Future<void> _answer(WidgetTester tester, PlacementOutcome how) async {
  final item = _item(tester);
  switch (how) {
    case PlacementOutcome.unsure:
      await _tapCard(tester, null);
    case PlacementOutcome.right when item.kind == PlacementKind.build:
      for (final tile in item.options) {
        await _tapCard(tester, tile.text);
      }
    case PlacementOutcome.wrong when item.kind == PlacementKind.build:
      for (final tile in item.options.reversed) {
        await _tapCard(tester, tile.text);
      }
    case PlacementOutcome.right:
      await _tapCard(tester, item.correct.text);
    case PlacementOutcome.wrong:
      await _tapCard(tester, item.options[1].text);
  }
}

/// Says yes to his offer and plays every card [how] until the finale.
Future<int> _play(
  WidgetTester tester,
  _Page page,
  PlacementOutcome Function(int n) how,
) async {
  expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
  tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
  var cards = 0;
  while (true) {
    final next = await _until(
      tester,
      page,
      find
          .byWidgetPredicate(
            (w) =>
                (w is PlacementCard && w.onTap != null) ||
                (w is ContinueButton && w.text == "Los geht's!"),
          )
          .hitTestable(),
      ms: 30000,
    );
    if (!next) {
      debugPrint('STUCK after $cards: played ${page.played}');
    }
    expect(next, isTrue, reason: 'stuck after $cards cards');
    if (_open_(tester).isEmpty) break;
    debugPrint('CARD $cards ${_item(tester).id} played ${page.played.length}');
    // His question has started before its cards take taps.
    expect(
      _promptClips,
      contains(page.played.last),
      reason: 'card $cards: ${page.played.last} last before its cards',
    );
    await _answer(tester, how(cards++));
    // Until the cards take no more taps (a build checks itself 350 ms after
    // its last tile).
    for (var t = 0; t < 3000 && _open_(tester).isNotEmpty; t += 16) {
      page.presence.look.advance(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await _for(tester, page, 200);
  }
  return cards;
}

void main() {
  testWidgets('"Lieber nicht": he says it\'s fine, and the page hands him on '
      'with a declined check', (tester) async {
    final page = await _open(tester);
    expect(await _until(tester, page, _chip('Lieber nicht')), isTrue);
    expect(page.said(PlacementLines.offer.clip), isTrue);
    tester.widget<AnswerChip>(_chip('Lieber nicht')).onPressed!();
    await _until(
      tester,
      page,
      find.text('Kein Problem! Dann legen wir direkt los.'),
    );
    await _for(tester, page, 6000);
    expect(page.said(PlacementLines.decline.clip), isTrue);
    expect(page.done, hasLength(1));
    expect(page.done.single.status, PlacementStatus.declined);
    expect(page.done.single.self, CefrLevel.a2);
    expect(page.done.single.answers, isEmpty);
    expect(page.presence.handedOverMood, isNotNull);
  });

  testWidgets('the game: seven cards, his estimate, and "Los geht\'s!" hands '
      'him on with what it found', (tester) async {
    final page = await _open(tester, level: CefrLevel.a1);
    final cards = await _play(tester, page, (_) => PlacementOutcome.right);
    expect(cards, PlacementEstimate.length);
    expect(page.said(PlacementLines.intro.clip), isTrue);
    expect(page.said(PlacementLines.mLetzte.clip), isTrue);
    expect(page.said(PlacementLines.mFertig.clip), isTrue);
    // He reacted to every card.
    final reactions = page.played
        .where((c) => PlacementLines.right.any((l) => l.clip == c))
        .length;
    expect(reactions, PlacementEstimate.length);
    await _for(tester, page, 6000);
    final record = page.done.isEmpty ? null : page.done.single;
    expect(record, isNull, reason: 'waits for "Los geht\'s!"');
    tester.widget<ContinueButton>(_go).onPressed();
    await _for(tester, page, 2000);
    expect(page.done, hasLength(1));
    final done = page.done.single;
    expect(done.status, PlacementStatus.done);
    expect(done.answers, hasLength(PlacementEstimate.length));
    expect(
      done.answers.every((a) => a.outcome == PlacementOutcome.right),
      isTrue,
    );
    expect(done.estimate!.index, greaterThanOrEqualTo(CefrLevel.a2.index));
    // He said his estimate and how it compares with the A1 they gave.
    expect(page.said(PlacementLines.results[done.estimate]!.clip), isTrue);
    expect(page.said(PlacementLines.higher.clip), isTrue);
  });

  testWidgets('three "Weiß nicht" in a row end it early, kindly', (
    tester,
  ) async {
    final page = await _open(tester, level: CefrLevel.a0);
    final cards = await _play(tester, page, (_) => PlacementOutcome.unsure);
    expect(cards, 3);
    expect(
      page.played.where((c) => PlacementLines.unsure.any((l) => l.clip == c)),
      hasLength(3),
    );
    await _for(tester, page, 9000);
    tester.widget<ContinueButton>(_go).onPressed();
    await _for(tester, page, 2000);
    expect(page.done.single.estimate, CefrLevel.a0);
    expect(page.said(PlacementLines.results[CefrLevel.a0]!.clip), isTrue);
    expect(page.said(PlacementLines.same.clip), isTrue);
  });

  testWidgets('a wrong answer: the right card lights up', (tester) async {
    final page = await _open(tester, level: CefrLevel.b1);
    expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
    tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
    expect(await _until(tester, page, _tappable, ms: 30000), isTrue);
    final item = _item(tester);
    await _answer(tester, PlacementOutcome.wrong);
    // A build checks itself 350 ms after its last tile; then he takes it in.
    await _for(tester, page, 1500);
    final reveal = tester
        .widgetList<PlacementCard>(find.byType(PlacementCard))
        .where((c) => c.look == CardLook.reveal)
        .toList();
    expect(reveal, isNotEmpty);
    if (item.kind != PlacementKind.build) {
      expect(reveal.single.option!.text, item.correct.text);
    }
    expect(
      page.played.any((c) => PlacementLines.wrong.any((l) => l.clip == c)),
      isTrue,
    );
  });

  testWidgets('"Beenden": he says it\'s fine and hands him on with what the '
      'cards so far found', (tester) async {
    final page = await _open(tester);
    expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
    tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
    expect(await _until(tester, page, _tappable, ms: 30000), isTrue);
    await _answer(tester, PlacementOutcome.right);
    await _for(tester, page, 600);
    await tester.tap(find.text('Beenden'));
    await _for(tester, page, 7000);
    expect(page.said(PlacementLines.decline.clip), isTrue);
    expect(page.done.single.status, PlacementStatus.stopped);
    expect(page.done.single.answers, hasLength(1));
  });

  testWidgets("Android's back: no on the offer, stop during the cards", (
    tester,
  ) async {
    var page = await _open(tester);
    expect(await _until(tester, page, _chip('Lieber nicht')), isTrue);
    await tester.binding.handlePopRoute();
    await _for(tester, page, 6000);
    expect(page.done.single.status, PlacementStatus.declined);

    page = await _open(tester, seed: 9);
    expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
    tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
    expect(await _until(tester, page, _tappable, ms: 30000), isTrue);
    await tester.binding.handlePopRoute();
    await _for(tester, page, 7000);
    expect(page.done.single.status, PlacementStatus.stopped);
  });

  testWidgets('with reduce motion, everything is in place at once and it all '
      'still plays', (tester) async {
    final page = await _open(tester, reduceMotion: true, level: CefrLevel.b1);
    final cards = await _play(
      tester,
      page,
      (n) => n.isEven ? PlacementOutcome.right : PlacementOutcome.wrong,
    );
    expect(cards, greaterThanOrEqualTo(PlacementEstimate.earliestEnd));
    expect(tester.takeException(), isNull);
  });

  for (final (size, scale) in [
    (const Size(375, 667), 1.0),
    (const Size(390, 844), 2.0),
    (const Size(440, 956), 1.6),
  ]) {
    testWidgets('no overflow on ${size.width.toInt()}×${size.height.toInt()} '
        'at text ×$scale', (tester) async {
      final page = await _open(tester, size: size, textScale: scale);
      final cards = await _play(
        tester,
        page,
        (n) => switch (n % 3) {
          0 => PlacementOutcome.right,
          1 => PlacementOutcome.wrong,
          _ => PlacementOutcome.unsure,
        },
      );
      expect(cards, greaterThan(0));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('he starts asking before his question and its cards come in', (
    tester,
  ) async {
    for (final id in ['p_hund', 'g_komme']) {
      final item = PlacementItems.byId(id);
      final prompt = PlacementLines.promptFor(item);
      final page = await _open(
        tester,
        bank: [item],
        level: CefrLevel.a0,
        seed: 3,
      );
      await _untilAsked(tester, page, prompt);
      // His voice first: nothing of the card yet.
      expect(find.byType(PlacementCard), findsNothing, reason: id);
      expect(find.byType(SentenceCard), findsNothing, reason: id);
      expect(find.text(prompt.text), findsNothing, reason: id);
      // On his first words, the card comes in and takes taps.
      await _for(tester, page, 600);
      expect(_tappable, findsWidgets, reason: id);
      if (item.kind == PlacementKind.gap) {
        expect(find.byType(SentenceCard), findsOneWidget);
      } else {
        expect(find.text(prompt.text), findsOneWidget);
      }
    }
  });

  testWidgets('the first card of a kind: he asks, then looks the cards over', (
    tester,
  ) async {
    final item = PlacementItems.byId('p_hund');
    final prompt = PlacementLines.promptFor(item);
    final page = await _open(
      tester,
      bank: [item],
      level: CefrLevel.a0,
      seed: 3,
    );
    await _untilAsked(tester, page, prompt);
    // While he asks, his eyes stay on the learner.
    final asking = <Offset>{};
    for (var t = 0; t < prompt.end; t += 16) {
      asking.add(page.presence.look.target);
      page.presence.look.advance(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(asking, {Offset.zero});
    // Then: the cards, one half, the other.
    final after = <Offset>{};
    for (var t = 0; t < 3000; t += 16) {
      after.add(page.presence.look.target);
      page.presence.look.advance(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(after.where((p) => p != Offset.zero), hasLength(3));
  });

  testWidgets('his looks depend on where the cards are, never on which one is '
      'right', (tester) async {
    // Two picture cards: the same sizes, so the same layout; other answers.
    // His questions differ in length, so his looks after them come at
    // other times: the points he looks at, in order, are compared.
    Future<List<Offset>> looks(String id) async {
      final page = await _open(
        tester,
        bank: [PlacementItems.byId(id)],
        level: CefrLevel.a0,
        seed: 3,
      );
      expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
      tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
      expect(await _until(tester, page, _tappable, ms: 30000), isTrue);
      final seen = <Offset>[];
      for (var t = 0; t < 5000; t += 16) {
        final target = page.presence.look.target;
        if (target != Offset.zero && (seen.isEmpty || seen.last != target)) {
          seen.add(target);
        }
        page.presence.look.advance(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 16));
      }
      return seen;
    }

    final kaffee = await looks('p_kaffee');
    final hund = await looks('p_hund');
    expect(kaffee, hund);
    expect(kaffee, isNotEmpty, reason: 'he did look');
  });

  testWidgets('the level reveal (2026-12-12): the gauge climbs as he starts '
      'his estimate and lands on the level as he says it, with the confetti', (
    tester,
  ) async {
    final page = await _open(tester, level: CefrLevel.b1);
    final results = {
      for (final e in PlacementLines.results.entries) e.value.clip: e.key,
    };
    expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
    tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
    // Every card right, until his estimate starts.
    var cards = 0;
    while (!page.played.any(results.containsKey)) {
      page.presence.look.advance(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      if (_open_(tester).isNotEmpty && cards < 7) {
        await _answer(tester, PlacementOutcome.right);
        cards++;
        for (var t = 0; t < 3000 && _open_(tester).isNotEmpty; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      }
    }
    final clip = page.played.lastWhere(results.containsKey);
    final estimate = results[clip]!;
    final line = PlacementLines.results[estimate]!;
    LevelBadge badge() => tester.widget<LevelBadge>(find.byType(LevelBadge));
    expect(badge().level, estimate);
    expect(badge().landed, isFalse);
    // Every card right from B1: an estimate he says out loud (A0's result
    // says no level).
    final levelAt = SpokenProgress.wordAt(line, estimate.code);
    expect(levelAt, isNotNull, reason: '${estimate.code}: ${line.text}');
    final land = levelAt! - SpokenProgress.leadMs;
    await _for(tester, page, land - 48);
    expect(badge().landed, isFalse, reason: 'not before he says it');
    expect(
      badge().reached!.value,
      lessThanOrEqualTo(LevelBadge.placeOf(estimate) + 0.01),
      reason: 'climbed to just under it',
    );
    expect(find.byType(Lottie), findsNothing);
    await _for(tester, page, 80);
    expect(badge().landed, isTrue, reason: 'as he says it');
    expect(find.byType(Lottie), findsOneWidget);
    await _for(tester, page, 600);
    expect(
      badge().reached!.value,
      closeTo(LevelBadge.placeOf(estimate) + 1, 0.01),
    );
  });

  testWidgets('the progress dots: one per card, the card asked now a pill', (
    tester,
  ) async {
    final page = await _open(tester);
    expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
    tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
    expect(await _until(tester, page, _tappable), isTrue);
    final marks = [
      for (final dot in tester.widgetList<ProgressDot>(
        find.byType(ProgressDot),
      ))
        dot.mark,
    ];
    expect(marks, hasLength(PlacementEstimate.length));
    expect(marks.first, StepMark.current);
    expect(marks.skip(1), everyElement(StepMark.waiting));
  });
}
