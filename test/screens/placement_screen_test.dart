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
import 'package:german_tutor_mobile/widgets/placement/level_arc.dart';
import 'package:german_tutor_mobile/widgets/progress_dot.dart';
import 'package:german_tutor_mobile/widgets/placement/sentence_card.dart';
import 'package:german_tutor_mobile/widgets/speech_bubble.dart';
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

/// The way out of the game: only a ×.
final _stop = find.byIcon(Icons.close_rounded);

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

/// How each card looks, and where its middle is, by what it says.
Map<String, CardLook> _looks(WidgetTester tester) => {
  for (final c in tester.widgetList<PlacementCard>(find.byType(PlacementCard)))
    if (c.option != null) c.option!.text: c.look,
};

Map<String, Offset> _places(WidgetTester tester) => {
  for (final e in find.byType(PlacementCard).evaluate())
    if ((e.widget as PlacementCard).option case final option?)
      option.text: tester.getCenter(find.byWidget(e.widget)),
};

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
    tester.widget<ContinueButton>(_go).onPressed!();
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

  testWidgets('the offer\'s answer shows as picked while its words leave', (
    tester,
  ) async {
    for (final (text, other) in [
      ('Klar, gerne!', 'Lieber nicht'),
      ('Lieber nicht', 'Klar, gerne!'),
    ]) {
      final page = await _open(tester);
      expect(await _until(tester, page, _chip(text)), isTrue);
      await _for(tester, page, 600);
      await tester.tap(_chip(text));
      await _for(tester, page, 48);
      bool picked(String text) => tester
          .widget<AnswerChip>(
            find.byWidgetPredicate((w) => w is AnswerChip && w.text == text),
          )
          .selected;
      expect(picked(text), isTrue);
      expect(picked(other), isFalse);
    }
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
    tester.widget<ContinueButton>(_go).onPressed!();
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
    await tester.tap(_stop);
    await _for(tester, page, 100);
    // What's on the page fades; it doesn't vanish.
    expect(find.byType(PlacementCard), findsWidgets);
    expect(page.said(PlacementLines.decline.clip), isFalse);
    await _for(tester, page, 300);
    expect(find.byType(PlacementCard), findsNothing);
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

  testWidgets('the level reveal: the arc draws itself while he takes a '
      'moment, climbs as he starts his estimate and lands on the level as he '
      'says it, with a ring of light', (tester) async {
    final page = await _open(tester, level: CefrLevel.b1);
    final results = {
      for (final e in PlacementLines.results.entries) e.value.clip: e.key,
    };
    expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
    tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
    LevelArc arc() => tester.widget<LevelArc>(find.byType(LevelArc));
    // Every card right, until his estimate starts.
    var cards = 0;
    var drewAt = -1, drawn = 0.0;
    double? arcTop; // it stays put as his bubble above it changes
    void inPlace() {
      final top = tester.getTopLeft(find.byType(LevelArc)).dy;
      expect(top, closeTo(arcTop ??= top, 0.01));
    }

    while (!page.played.any(results.containsKey)) {
      page.presence.look.advance(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      if (find.byType(LevelArc).evaluate().isNotEmpty) {
        inPlace();
        // Not a word of the level before he says it: not on the page...
        expect(arc().landed, isFalse);
        final was = drawn;
        drawn = arc().drawn.value;
        expect(drawn, greaterThanOrEqualTo(was));
        if (was == 0 && drawn > 0) drewAt = page.played.length;
        // ...and not to a screen reader.
        expect(find.bySemanticsLabel(RegExp('^[AB][012], ')), findsNothing);
      }
      if (_open_(tester).isNotEmpty && cards < 7) {
        await _answer(tester, PlacementOutcome.right);
        cards++;
        for (var t = 0; t < 3000 && _open_(tester).isNotEmpty; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      }
    }
    expect(page.said(PlacementLines.mFertig.clip), isTrue);
    expect(drewAt, page.played.length - 1, reason: 'during "Mal sehen…"');
    expect(drawn, 1, reason: 'all there as he starts his estimate');
    final clip = page.played.lastWhere(results.containsKey);
    final estimate = results[clip]!;
    final line = PlacementLines.results[estimate]!;
    expect(arc().level, estimate);
    expect(arc().landed, isFalse);
    // Every card right from B1: an estimate he says out loud (A0's result
    // says no level).
    final levelAt = SpokenProgress.wordAt(line, estimate.code);
    expect(levelAt, isNotNull, reason: '${estimate.code}: ${line.text}');
    final land = levelAt! - SpokenProgress.leadMs;
    await _for(tester, page, land - 48);
    expect(arc().landed, isFalse, reason: 'not before he says it');
    expect(
      arc().reached!.value,
      lessThanOrEqualTo(LevelArc.placeOf(estimate) + 0.01),
      reason: 'climbed to just under it',
    );
    expect(arc().ring.value, 0);
    await _for(tester, page, 80);
    expect(arc().landed, isTrue, reason: 'as he says it');
    expect(arc().ring.value, greaterThan(0), reason: 'its ring of light');
    await _for(tester, page, 600);
    expect(arc().reached!.value, closeTo(LevelArc.placeOf(estimate) + 1, 0.01));
    inPlace();
    await _for(tester, page, 600);
    expect(arc().ring.value, 1, reason: 'once, then gone');
    // Through how it compares, to the end.
    expect(await _until(tester, page, _go), isTrue);
    inPlace();
  });

  // Every kind of card, with one item of each.
  for (final id in ['p_hund', 't_woher', 'g_meiner']) {
    testWidgets('$id, answered wrong: nothing gives the right one away until '
        'he reacts; then it lights up and the wrong one stays dimmed', (
      tester,
    ) async {
      final page = await _open(tester, bank: [PlacementItems.byId(id)]);
      expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
      tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
      expect(await _until(tester, page, _tappable, ms: 30000), isTrue);
      await _for(tester, page, 900);
      final item = PlacementItems.byId(id);
      final wrong = item.options[1].text, right = item.correct.text;
      final places = _places(tester);
      await _tapCard(tester, wrong);
      for (var t = 0; t < 380; t += 16) {
        await _for(tester, page, 16);
        final looks = _looks(tester);
        expect(looks[wrong], CardLook.chosen, reason: 'at $t ms');
        expect(
          {
            for (final o in item.options)
              if (o.text != wrong) looks[o.text],
          },
          {CardLook.dimmed},
          reason: 'all alike, at $t ms',
        );
      }
      // He reacts.
      await _for(tester, page, 900);
      final looks = _looks(tester);
      expect(looks[right], CardLook.reveal);
      if (item.kind == PlacementKind.gap) {
        expect(looks[wrong], CardLook.struck);
        return;
      }
      expect(looks[wrong], CardLook.dimmed);
      // Both where they were: nothing flew about.
      final after = _places(tester);
      expect((after[wrong]! - places[wrong]!).distance, lessThan(4));
      expect((after[right]! - places[right]!).distance, lessThan(4));
    });
  }

  testWidgets('a right answer goes to his question and sends one ring of '
      'light out, for the learner\'s own answers only', (tester) async {
    for (final how in [PlacementOutcome.right, PlacementOutcome.wrong]) {
      final page = await _open(tester, bank: [PlacementItems.byId('p_hund')]);
      expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
      tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
      expect(await _until(tester, page, _tappable, ms: 30000), isTrue);
      await _for(tester, page, 900);
      await _answer(tester, how);
      var rings = 0, shining = false;
      for (var t = 0; t < 2400; t += 16) {
        await _for(tester, page, 16);
        final now = tester
            .widgetList<PlacementCard>(find.byType(PlacementCard))
            .any((c) {
              final at = c.ring?.value ?? 0;
              return at > 0 && at < 1;
            });
        if (now && !shining) rings++;
        shining = now;
        if (t == 1200 && how == PlacementOutcome.right) {
          final card = _places(tester)['🐶']!;
          final bubble = tester.getRect(find.byType(SpeechBubble));
          expect(card.dx, closeTo(bubble.center.dx, 1));
          expect(card.dy, inInclusiveRange(bubble.bottom, bubble.bottom + 60));
        }
      }
      expect(rings, how == PlacementOutcome.right ? 1 : 0, reason: '$how');
    }
  });

  testWidgets('with reduce motion nothing floats, glides or shines: a right '
      'answer is at his question at once, the level there as he says it', (
    tester,
  ) async {
    final page = await _open(
      tester,
      bank: [PlacementItems.byId('p_hund')],
      reduceMotion: true,
    );
    expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
    tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
    expect(await _until(tester, page, _tappable, ms: 30000), isTrue);
    final places = _places(tester);
    await _for(tester, page, 1600);
    for (final MapEntry(:key, :value) in _places(tester).entries) {
      expect(value, places[key], reason: 'still');
    }
    await _answer(tester, PlacementOutcome.right);
    // He takes it in, then it is there in one frame.
    var moved = 0;
    var at = _places(tester)['🐶']!;
    for (var t = 0; t < 1500; t += 16) {
      await _for(tester, page, 16);
      final now = _places(tester)['🐶'];
      if (now == null) break;
      if (now != at) moved++;
      at = now;
      for (final c in tester.widgetList<PlacementCard>(
        find.byType(PlacementCard),
      )) {
        expect(c.ring?.value ?? 0, 0);
      }
    }
    expect(moved, 1);
    // The level: no climb, no ring.
    expect(await _until(tester, page, _go, ms: 30000), isTrue);
    final arc = tester.widget<LevelArc>(find.byType(LevelArc));
    expect(arc.landed, isTrue);
    expect(arc.ring.value, 0);
    expect(arc.reached!.value, LevelArc.placeOf(arc.level) + 1);
  });

  testWidgets('waiting, the cards breathe together, a little; a finger down '
      'eases them to rest without a jump', (tester) async {
    final page = await _open(tester, bank: [PlacementItems.byId('p_hund')]);
    expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
    tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
    expect(await _until(tester, page, _tappable, ms: 30000), isTrue);
    await _for(tester, page, 1200);
    final low = <String, double>{}, high = <String, double>{};
    var last = _places(tester);
    Future<double> step() async {
      await _for(tester, page, 16);
      final now = _places(tester);
      var most = 0.0;
      for (final MapEntry(:key, :value) in now.entries) {
        low[key] = math.min(low[key] ?? value.dy, value.dy);
        high[key] = math.max(high[key] ?? value.dy, value.dy);
        most = math.max(most, (value - last[key]!).distance);
      }
      last = now;
      return most;
    }

    for (var t = 0; t < 5600; t += 16) {
      expect(await step(), lessThan(0.35), reason: 'at $t ms');
    }
    for (final text in low.keys) {
      expect(high[text]! - low[text]!, inInclusiveRange(1.0, 5.1));
    }
    // (His eyes lift a half a little as they pass; nothing more.)
    final finger = await tester.startGesture(const Offset(220, 700));
    for (var t = 0; t < 600; t += 16) {
      expect(await step(), lessThan(0.5), reason: 'finger down, $t ms');
    }
    final rest = _places(tester);
    for (var t = 0; t < 1000; t += 16) {
      await step();
    }
    for (final text in rest.keys) {
      expect((last[text]! - rest[text]!).distance, lessThan(0.05));
    }
    await finger.up();
    for (var t = 0; t < 900; t += 16) {
      expect(await step(), lessThan(0.5), reason: 'finger up, $t ms');
    }
  });

  testWidgets('stopped while a card is on its way out: no other card comes', (
    tester,
  ) async {
    final page = await _open(tester);
    expect(await _until(tester, page, _chip('Klar, gerne!')), isTrue);
    tester.widget<AnswerChip>(_chip('Klar, gerne!')).onPressed!();
    expect(await _until(tester, page, _tappable, ms: 30000), isTrue);
    await _answer(tester, PlacementOutcome.right);
    // Until its cards fade: the next dot is the one asked.
    List<StepMark> marks() =>
        tester.widget<ProgressDots>(find.byType(ProgressDots)).marks;
    for (var t = 0; t < 6000 && marks()[1] != StepMark.current; t += 16) {
      await _for(tester, page, 16);
    }
    expect(marks()[1], StepMark.current);
    await _for(tester, page, 96);
    final played = page.played.length;
    await tester.tap(_stop);
    await _for(tester, page, 7000);
    expect(page.played.sublist(played), [PlacementLines.decline.clip]);
    expect(page.done.single.status, PlacementStatus.stopped);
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
