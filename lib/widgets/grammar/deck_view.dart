import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/in_hand.dart';
import '../rise.dart';
import '../speech_bubble.dart';
import '../topics/topic_parts.dart';
import 'sort_base.dart';
import 'stage/stage_layout.dart';

/// Wischen (2026-12-23): a sort into two columns, asked as a deck of cards that
/// lies over them. The learner swipes the first card to its side, carries it
/// into its column, or taps that.
///
/// The card follows the finger and leans, and the column on that side fills
/// with a little of the accent. Let go far enough, or thrown, it flies on as
/// fast as the finger was, shrinks into its row and turns into its finished
/// form on the way ("gehen", "ist gegangen"). The next card is up at once, and
/// no swipe is lost. At the end the rule stands where the deck was.
class SortDeck extends SortBase {
  const SortDeck({
    super.key,
    required super.step,
    required super.help,
    required super.seed,
    required super.cues,
    required super.onAnswer,
  });

  @override
  State<SortDeck> createState() => _SortDeckState();
}

/// The page's measures: the deck, and the rule's paper in its place.
class _Sheet extends SortSheet {
  /// The words on the cards as large as they can be, those in the columns as
  /// the room allows.
  factory _Sheet.of(
    SortStep step,
    List<SortWord> words, {
    required TextTheme text,
    required TextScaler scaler,
    required PageRoom room,
    required bool help,
    required bool leans,
  }) {
    late _Sheet sheet;
    for (final (i, (size, largest)) in _sizes.indexed) {
      // (On the screen they are never smaller than that: then the task goes out
      // of sight for them.)
      if (i > 0 && scaler.scale(largest) < ExerciseMetrics.sentence.last) break;
      sheet = _Sheet._(
        step,
        words,
        text: text,
        scaler: scaler,
        room: room,
        help: help,
        leans: leans,
        size: size,
        largest: largest,
      );
      if (sheet.hasRoom(sheet._deck) && (sheet.even || size <= 15)) break;
    }
    return sheet;
  }

  _Sheet._(
    super.step,
    super.words, {
    required super.text,
    required super.scaler,
    required super.room,
    required bool help,
    required this.leans,
    required super.size,
    required double largest,
  }) {
    final most = width - _beside, inner = most - 2 * _pad;
    final laid = <SortWord, StageLayout>{};
    for (final size in _larges.where((size) => size <= largest)) {
      big = StageMeasure(
        // (Set like the words in the columns, it only gets smaller there.)
        style: small.style.copyWith(fontSize: size),
        scaler: scaler,
      );
      for (final word in words) {
        laid[word] = StageLayout.of(
          word.frames.take(1).toList(),
          measure: big,
          maxWidth: inner,
          below: 0,
        );
      }
      if (laid.values.any((l) => l.size.width > inner + 0.5)) continue;
      if (size <= ExerciseMetrics.sentence.last ||
          laid.values.every((l) => l.size.height < 2.5 * big.height)) {
        break;
      }
    }
    if (help && words.any((w) => w.item.en.isNotEmpty)) {
      english = StageMeasure(style: text.bodySmall!, scaler: scaler);
    }
    var wide = 0.0, tall = 0.0;
    for (final word in words) {
      final layout = laid[word]!;
      final meaning = english == null
          ? const <String>[]
          : _linesOf(word.item.en, english!, inner);
      final under = meaning.isEmpty
          ? 0.0
          : _between + meaning.length * english!.height;
      final top = -(layout.size.height + under) / 2;
      _letters[word] = (
        at: _centred(layout, top),
        lines: [for (final w in layout.frames.first.words) w.line],
        size: big.style.fontSize!,
        height: big.height,
      );
      _meaning[word] = [
        for (final (i, line) in meaning.indexed)
          (
            line,
            Offset(
              -english!.width(line) / 2,
              top + layout.size.height + _between + i * english!.height,
            ),
          ),
      ];
      wide = [
        wide,
        layout.size.width,
        for (final line in meaning) english!.width(line),
      ].reduce(math.max);
      tall = math.max(tall, -2 * top);
    }
    _card = Size(
      (wide + 2 * _pad).clamp(math.min(_least.width, most), most),
      tight ? tall + 2 * _tightPad : math.max(tall + 2 * _pad, _least.height),
    );
    _deck =
        (_card.height +
                math.max(0, _under * (_lower - _smaller * _card.height / 2)))
            .ceilToDouble();
    end = math.max(
      _deck,
      (heightOfRule(help: help) + SentencePaper.top + SentencePaper.bottom)
          .ceilToDouble(),
    );
    // Within the thumb's reach, but with room for a word at a column's door.
    final open =
        room.height - ExerciseMetrics.last - height - SortSheet.gap - rowHeight;
    zones = PageZones.of(
      room,
      paper: _deck,
      answered: end,
      answers: height,
      stay: true,
      whole: true,
      middle: math.min(
        PageZones.inReach,
        (open - _deck / 2 - room.lead) / (room.height - room.lead),
      ),
    );
  }

  /// How big the words in the columns may be, and those on the cards then.
  static const _sizes = [
    (17.0, 30.0),
    (16.0, 30.0),
    (15.0, 30.0),
    (14.0, 28.0),
    (13.0, 26.0),
    (12.0, 24.0),
    (11.0, 22.0),
    (10.0, 20.0),
    (10.0, 16.0),
    (10.0, 14.0),
  ];
  static const _larges = [
    30.0,
    28.0,
    ...ExerciseMetrics.sentence,
    18.0,
    16.0,
    14.0,
    12.0,
  ];

  /// A card is at least this large; and beside it, all that the page is wide,
  /// is at least this much.
  static const _least = Size(230, 112), _beside = 60.0;

  /// Around its words, and where the room is little; between the word and its
  /// English.
  static const _pad = 16.0, _tightPad = 9.0, _between = 4.0;

  /// So many cards show under the first, each this much lower and smaller than
  /// the one over it.
  static const _under = 2, _lower = 9.0, _smaller = 0.05;

  /// How far a card leans, in degrees: for each point it is beside its place,
  /// and at most.
  static const _leans = 0.035, _mostLean = 6.0;

  /// How much of the accent the edge has of a card that waits under another.
  static const _waits = 0.35;

  /// With reduce motion a card is carried upright.
  final bool leans;

  @override
  late StageMeasure big;
  @override
  StageMeasure? english;
  late final Size _card;

  /// How tall the deck is, and the paper with the rule in its place.
  late final double _deck, end;
  final _letters = <SortWord, SortLetters>{};
  final _meaning = <SortWord, List<(String, Offset)>>{};
  @override
  late final PageZones zones;

  /// The middle of the first card.
  late final home = Offset(
    zones.paper.center.dx,
    zones.paper.top + _card.height / 2,
  );

  /// How far the paper has to be scrolled for all of the first card to be in
  /// sight, and at the end for all of the rule.
  double get cardShows => home.dy + _card.height / 2 - zones.openEnd;
  double get ruleShows => zones.paper.top + end - zones.openEnd;

  /// How far [word] is beside the deck.
  double asideOf(SortWord word) => word.body.at.dx - home.dx;

  @override
  Rect homeOf(SortWord word) {
    final under = math.min(word.depth, _under), near = 1 - _smaller * under;
    return Rect.fromCenter(
      center: home + Offset(0, _lower * under),
      width: _card.width * near,
      height: _card.height * near,
    );
  }

  @override
  SortLetters lettersAtHome(SortWord word) => _letters[word]!;

  @override
  List<(String, Offset)> meaningOf(SortWord word) => _meaning[word]!;

  @override
  double nearOf(SortWord word) => word.body.size.width / _card.width;

  @override
  double roundOf(Rect tile) => math.min(PagePaper.radius, tile.height / 2);

  @override
  double leanOf(SortWord word) => !leans || word.depth > 0
      ? 0
      : (asideOf(word) * _leans).clamp(-_mostLean, _mostLean) * math.pi / 180;

  @override
  double edgeOf(SortWord word) {
    if (word.row != null) return super.edgeOf(word);
    final under = ((1 - nearOf(word)) / _smaller).clamp(0.0, 1.0);
    return super.edgeOf(word) + (_waits - super.edgeOf(word)) * under;
  }

  /// The words of [layout] from the middle of their card, each line of them in
  /// its middle, the first one from [top] on.
  static List<Offset> _centred(StageLayout layout, double top) {
    final words = layout.frames.first.words;
    return [
      for (final w in words)
        Offset(
          w.rect.left - words.lastWhere((o) => o.line == w.line).rect.right / 2,
          top + w.rect.top,
        ),
    ];
  }

  /// [text] in lines that are at most [width] wide.
  static List<String> _linesOf(
    String text,
    StageMeasure measure,
    double width,
  ) {
    final lines = <String>[];
    for (final word in text.split(' ').where((w) => w.isNotEmpty)) {
      final longer = lines.isEmpty ? word : '${lines.last} $word';
      if (lines.isEmpty || measure.width(longer) > width) {
        lines.add(word);
      } else {
        lines.last = longer;
      }
    }
    return lines;
  }
}

class _SortDeckState extends SortBaseState<SortDeck, _Sheet> {
  /// The rule comes in on its paper.
  late final _rule = AnimationController(
    vsync: this,
    duration: AppMotion.enter,
  );

  /// Let go this far beside the deck, a card goes to that side.
  static const _counts = 84.0;

  /// Thrown so steeply up, it is for no column; so straight down, it isn't
  /// clear for which.
  static const _up = 2.0, _down = 0.1;

  @override
  Duration get turnTakes => const Duration(milliseconds: 520);
  @override
  bool get turnsOnItsWay => true;
  @override
  Duration get atTheDoor => const Duration(milliseconds: 300);
  @override
  double get tint => 0.16;
  @override
  bool get keeps => true;

  @override
  _Sheet measure(BuildContext context, PageRoom room, TextScaler scaler) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _show());
    return _Sheet.of(
      widget.step,
      words,
      text: context.text,
      scaler: scaler,
      room: room,
      help: widget.help,
      leans: !context.reduceMotion,
    );
  }

  /// The card that is asked is in sight, and at the end the rule: where text is
  /// large and the phone small, a long task goes out of it for that.
  void _show() {
    if (!mounted || !scroll.hasClients) return;
    final up = math.min(
      sheet.room.lead,
      told ? sheet.ruleShows : sheet.cardShows,
    );
    if (up > scroll.offset) ExercisePage.bring(context, scroll, up);
  }

  @override
  void dispose() {
    _rule.dispose();
    super.dispose();
  }

  /// The cards that show, the first one last.
  @override
  Iterable<SortWord> get waiting =>
      words.skip(now).take(_Sheet._under + 1).toList().reversed;

  /// (The deck is dealt from below, the card that is asked comes last.)
  @override
  void firstComes({required bool atOnce}) {
    for (final (i, word) in waiting.indexed) {
      atOnce
          ? word.rise.value = 1
          : after(
              TopicTiming.cardStep * i,
              () => unawaited(word.rise.forward()),
            );
    }
    if (atOnce) return;
    after(
      TopicTiming.cardStep * _Sheet._under +
          AppMotion.enter * TopicTiming.ready,
      counts,
    );
  }

  @override
  void nextComes() {
    final reduce = context.reduceMotion;
    for (final word in words.skip(now)) {
      word.depth--;
    }
    for (final word in waiting) {
      final home = sheet.homeOf(word), there = word.rise.value > 0;
      there && !reduce ? word.body.go(home) : word.body.stand(home);
      reduce ? word.rise.value = 1 : unawaited(word.rise.forward());
    }
  }

  @override
  ({int? column, double strength}) drawnTo(SortWord word) {
    final over = sheet.columns.indexWhere((c) => c.contains(word.body.at));
    if (over >= 0) return (column: over, strength: 1);
    final aside = sheet.asideOf(word);
    return (
      column: aside < 0 ? 0 : 1,
      strength: math.min(1, aside.abs() / _counts),
    );
  }

  @override
  int? goesTo(SortWord word, Offset speed) {
    final Offset(:dx, :dy) = speed;
    final aside = sheet.asideOf(word);
    if (speed.distance < InHand.flick || dx.abs() < _down * dy) return opens;
    // (Nor is it for one if it is thrown back to where it was.)
    if (dx.abs() * _up < -dy || dx * aside < 0 && aside.abs() > InHand.slop) {
      return null;
    }
    return dx < 0 ? 0 : 1;
  }

  @override
  Rect get reach {
    final card = sheet.homeOf(words[now]);
    return Rect.fromLTRB(
      card.left,
      card.top,
      card.right,
      sheet.zones.paper.bottom,
    ).inflate(Space.sm);
  }

  @override
  List<BoxShadow> shadows(BuildContext context) =>
      SpeechBubble.shadowsFor(context.colors);

  @override
  void allStand() {
    context.reduceMotion ? _rule.value = 1 : unawaited(_rule.forward());
    _show();
  }

  @override
  Widget paper(BuildContext context) => SizedBox(
    height: done ? sheet.end : sheet.zones.paper.height,
    child: !done
        ? rises(0, asked())
        // (Where there is no rule for it, the columns say it all.)
        : widget.step.why == null && !words.every((w) => w.right)
        ? null
        : Rise(
            progress: _rule.drive(CurveTween(curve: AppMotion.settle)),
            rise: AppMotion.enterRise,
            fromScale: AppMotion.enterScale,
            child: PagePaper(
              height: sheet.end,
              ring: ring,
              child: SizedBox(height: sheet.end, child: decides()),
            ),
          ),
  );
}
