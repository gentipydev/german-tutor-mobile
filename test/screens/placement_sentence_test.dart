import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/viseme_track.dart';
import 'package:german_tutor_mobile/live/voice_clip.dart';
import 'package:german_tutor_mobile/placement/placement_items.dart';
import 'package:german_tutor_mobile/placement/placement_record.dart';
import 'package:german_tutor_mobile/screens/placement_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/placement/answer_card.dart';
import 'package:german_tutor_mobile/widgets/placement/sentence_card.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// Nico's recorded voice, silent: runs the cues it's given on the clock.
class _FakeVoice extends VoiceClip {
  _FakeVoice(super.asset, super.lipSync, {super.track});

  final _playing = <Timer>[];

  @override
  Future<bool> load() async => true;

  @override
  Future<void> play({List<ClipCue> cues = const []}) async {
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
  Future<void> stop() async => _quiet();

  @override
  Future<void> dispose() async => _quiet();
}

PlacementItem _bank(String id) =>
    PlacementItems.all.firstWhere((i) => i.id == id);

/// The page with only [id] to play, his offer taken, its cards up.
Future<TutorPresence> _open(
  WidgetTester tester,
  String id, {
  Size size = const Size(440, 956),
  double textScale = 1,
  bool reduceMotion = false,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final presence = TutorPresence();
  addTearDown(presence.dispose);
  presence.handedOverMood = TutorMood.attentive;
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduceMotion,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: PlacementScreen(
        key: UniqueKey(),
        presence: presence,
        level: CefrLevel.a2,
        onDone: (PlacementRecord _) {},
        random: math.Random(7),
        bank: [_bank(id)],
        voice: (asset, lipSync, {VisemeTrack? track}) =>
            _FakeVoice(asset, lipSync, track: track),
      ),
    ),
  );
  await tester.pump();
  final yes = find
      .byWidgetPredicate(
        (w) =>
            w is AnswerChip && w.text == 'Klar, gerne!' && w.onPressed != null,
      )
      .hitTestable();
  expect(await _until(tester, presence, yes), isTrue);
  tester.widget<AnswerChip>(yes).onPressed!();
  expect(await _until(tester, presence, _tappable, ms: 30000), isTrue);
  // The cards have all landed.
  await _for(tester, presence, 1200);
  return presence;
}

final _tappable = find.byWidgetPredicate(
  (w) => w is PlacementCard && w.onTap != null,
);

Future<void> _for(WidgetTester tester, TutorPresence presence, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    presence.look.advance(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<bool> _until(
  WidgetTester tester,
  TutorPresence presence,
  Finder found, {
  int ms = 20000,
}) async {
  for (var t = 0, n = 0; t < ms; t += 16, n++) {
    if (n % 4 == 0 && found.evaluate().isNotEmpty) return true;
    presence.look.advance(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
  }
  return found.evaluate().isNotEmpty;
}

Finder _card(String text) =>
    find.byWidgetPredicate((w) => w is PlacementCard && w.option?.text == text);

Future<void> _tap(WidgetTester tester, String text) async {
  tester.widget<PlacementCard>(_card(text)).onTap!();
  await tester.pump();
}

List<PlacementCard> _cards(WidgetTester tester) =>
    tester.widgetList<PlacementCard>(find.byType(PlacementCard)).toList();

/// The sentence's paper, on the page.
Rect _paper(WidgetTester tester) => tester.getRect(
  find.descendant(
    of: find.byType(SentenceCard),
    matching: find.byKey(const ValueKey('paper')),
  ),
);

/// Where [text]'s first letter sits on the page: its line box's top and
/// bottom. Two words in one style on one baseline have the same.
(double, double) _baseline(WidgetTester tester, Finder text) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)),
  );
  final box = paragraph
      .getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 1))
      .first
      .toRect();
  return (
    paragraph.localToGlobal(box.topLeft).dy,
    paragraph.localToGlobal(box.bottomLeft).dy,
  );
}

void main() {
  testWidgets('a gap answered right: the word sits in the sentence, on its '
      'line, and the paper has closed around it', (tester) async {
    final presence = await _open(tester, 'g_meiner');
    final before = _paper(tester);
    await _tap(tester, 'meiner');
    await _for(tester, presence, 1000);
    final seated = _cards(tester).where((c) => c.seated).toList();
    expect(seated.single.option!.text, 'meiner');
    expect(seated.single.look, CardLook.right);
    final card = tester.getRect(_card('meiner'));
    final paper = _paper(tester);
    expect(paper.contains(card.topLeft), isTrue);
    expect(paper.contains(card.bottomRight), isTrue);
    // Between its neighbours, not on them.
    final left = tester.getRect(find.text('schenke'));
    final right = tester.getRect(find.text('Mutter'));
    expect(card.left, greaterThan(left.right));
    expect(card.right, lessThan(right.left));
    expect(card.left - left.right, closeTo(right.left - card.right, 0.5));
    // The same baseline as the words beside it.
    final (wordTop, wordBottom) = _baseline(tester, _card('meiner'));
    final (lineTop, lineBottom) = _baseline(tester, find.text('Mutter'));
    expect(wordTop, closeTo(lineTop, 0.5));
    expect(wordBottom, closeTo(lineBottom, 0.5));
    // The empty gap was narrower than this word: the paper grew for it.
    expect(paper.width, greaterThan(before.width));
  });

  testWidgets('a gap answered wrong: the right word has the gap alone, the '
      'wrong one waits under the sentence, struck through', (tester) async {
    final presence = await _open(tester, 'g_meiner');
    await _tap(tester, 'meine');
    // In the gap first, as chosen.
    await _for(tester, presence, 400);
    expect(_cards(tester).where((c) => c.seated).single.option!.text, 'meine');
    // He reacts: the swap.
    await _for(tester, presence, 1100);
    final cards = _cards(tester);
    final seated = cards.where((c) => c.seated).toList();
    expect(seated.single.option!.text, 'meiner');
    expect(seated.single.look, CardLook.reveal);
    final wrong = cards.singleWhere((c) => c.option?.text == 'meine');
    expect(wrong.look, CardLook.struck);
    final paper = _paper(tester);
    final right = tester.getRect(_card('meiner'));
    final parked = tester.getRect(_card('meine'));
    expect(paper.contains(right.center), isTrue);
    expect(parked.overlaps(right), isFalse);
    // What is drawn of it (smaller than its tap area) is under the paper.
    final shown = Rect.fromCenter(
      center: parked.center,
      width: parked.width * PlacementCard.struckScale,
      height: parked.height * PlacementCard.struckScale,
    );
    expect(shown.top, greaterThanOrEqualTo(paper.bottom));
    expect((parked.center.dx - right.center.dx).abs(), lessThan(1));
    // The other words have gone.
    for (final other in ['mein', 'meinen']) {
      expect(
        tester
            .widget<AnimatedOpacity>(
              find
                  .ancestor(
                    of: _card(other),
                    matching: find.byType(AnimatedOpacity),
                  )
                  .first,
            )
            .opacity,
        0,
      );
    }
  });

  testWidgets('"Weiß nicht" on a gap: the right word goes in', (tester) async {
    final presence = await _open(tester, 'g_meiner');
    tester
        .widget<PlacementCard>(
          find.byWidgetPredicate((w) => w is PlacementCard && w.option == null),
        )
        .onTap!();
    await tester.pump();
    await _for(tester, presence, 1500);
    final seated = _cards(tester).where((c) => c.seated).toList();
    expect(seated.single.option!.text, 'meiner');
    expect(seated.single.look, CardLook.reveal);
    expect(
      _paper(tester).contains(tester.getRect(_card('meiner')).center),
      isTrue,
    );
  });

  testWidgets('a build: tiles sit side by side in the sentence as they go '
      'in, one sent back leaves and the rest close up, and in order it all '
      'turns right', (tester) async {
    final presence = await _open(tester, 'b_morgen');
    final item = _bank('b_morgen');
    final tiles = [for (final o in item.options) o.text];
    // The wrong first tile, then back out.
    await _tap(tester, tiles[1]);
    await _for(tester, presence, 500);
    expect(_cards(tester).where((c) => c.seated).single.option!.text, tiles[1]);
    await _tap(tester, tiles[1]);
    await _for(tester, presence, 400);
    expect(_cards(tester).where((c) => c.seated), isEmpty);
    // In order.
    await _tap(tester, tiles[0]);
    await _for(tester, presence, 200);
    await _tap(tester, tiles[1]);
    await _for(tester, presence, 500);
    final two = [
      tester.getRect(_card(tiles[0])),
      tester.getRect(_card(tiles[1])),
    ];
    final paper = _paper(tester);
    for (final r in two) {
      expect(
        paper.contains(r.topLeft) && paper.contains(r.bottomRight),
        isTrue,
      );
    }
    expect(two[0].overlaps(two[1]), isFalse);
    await _tap(tester, tiles[2]);
    await _for(tester, presence, 1500);
    final seated = _cards(tester).where((c) => c.seated).toList();
    expect(seated, hasLength(3));
    expect(seated.map((c) => c.look), everyElement(CardLook.right));
    final rects = [for (final t in tiles) tester.getRect(_card(t))];
    final after = _paper(tester);
    for (final (i, r) in rects.indexed) {
      expect(
        after.contains(r.topLeft) && after.contains(r.bottomRight),
        isTrue,
        reason: '${tiles[i]} $r in $after',
      );
      for (final other in rects.skip(i + 1)) {
        expect(r.overlaps(other), isFalse);
      }
    }
    // Reading order: each after the one before (further right, or lower).
    for (var i = 1; i < rects.length; i++) {
      expect(
        rects[i].top > rects[i - 1].top + 1 ||
            rects[i].left >= rects[i - 1].right,
        isTrue,
      );
    }
  });

  testWidgets('a build in the wrong order: the tiles go into the right one', (
    tester,
  ) async {
    final presence = await _open(tester, 'b_morgen');
    final tiles = [for (final o in _bank('b_morgen').options) o.text];
    for (final t in tiles.reversed) {
      await _tap(tester, t);
      await _for(tester, presence, 100);
    }
    await _for(tester, presence, 1800);
    final seated = _cards(tester).where((c) => c.seated).toList();
    expect(seated, hasLength(3));
    expect(seated.map((c) => c.look), everyElement(CardLook.reveal));
    final rects = [for (final t in tiles) tester.getRect(_card(t))];
    for (var i = 1; i < rects.length; i++) {
      expect(
        rects[i].top > rects[i - 1].top + 1 ||
            rects[i].left >= rects[i - 1].right,
        isTrue,
        reason: '${tiles[i]} after ${tiles[i - 1]}: $rects',
      );
    }
  });

  testWidgets('a shrunk card sets its word smaller once, not twice', (
    tester,
  ) async {
    const scale = 0.8;
    const size = Size(96, 48);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Center(
          child: PlacementCard(
            kind: PlacementKind.gap,
            option: const PlacementOption('meiner'),
            size: size * scale,
            scale: scale,
            onTap: null,
          ),
        ),
      ),
    );
    final text = find.text('meiner');
    expect(
      tester.widget<Text>(text).style!.fontSize,
      closeTo(16 * scale, 0.01),
    );
    // Drawn at the size it is laid out at: nothing shrinks it again.
    expect(
      tester.getRect(text).width,
      closeTo(tester.getSize(text).width, 0.01),
    );
  });

  // How it looks (2026-12-23): the grammar exercises were built from its cards
  // and have a page of their own since. Whatever changes there, this doesn't.
  for (final (name, id, theme, tap) in [
    ('gap_open_light', 'g_meiner', AppTheme.light, <String>[]),
    ('gap_wrong_dark', 'g_meiner', AppTheme.dark, ['meine']),
    ('build_light', 'b_morgen', AppTheme.light, ['fahre', 'ich']),
  ]) {
    testWidgets('looks: $name', (tester) async {
      final presence = await _open(
        tester,
        id,
        size: const Size(390, 844),
        theme: theme,
      );
      for (final word in tap) {
        await _tap(tester, word);
        await _for(tester, presence, 600);
      }
      await _for(tester, presence, 1500);
      await expectLater(
        find.byType(PlacementScreen),
        matchesGoldenFile('goldens/placement_$name.png'),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
