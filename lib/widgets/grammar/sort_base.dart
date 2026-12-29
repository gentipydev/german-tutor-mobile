import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../grammar/scene.dart';
import '../../grammar/word_change.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../exercise/answer_pill.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/in_hand.dart';
import '../exercise/shows_once.dart';
import '../exercise/verdict.dart';
import '../exercise/with_paper.dart';
import '../notebook/notebook_parts.dart';
import '../placement/answer_card.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import 'answer_parts.dart';
import 'rule_words.dart';
import 'stage/laid_text.dart';
import 'stage/rule_scene_view.dart';
import 'stage/stage_change.dart';
import 'stage/stage_layout.dart';
import 'stage/stage_painter.dart';

/// Sorting words into columns (2026-12-21), however the words come: one by one
/// on a paper (`sort_view.dart`), or as a deck of cards (`deck_view.dart`).
/// What both have in common is here: the columns where the thumb is, what an
/// answer does, and a word's way into its row.
///
/// Right: its row turns sage (in a column of der, die or das, that article's
/// colour). Wrong: the word stops at the column's door, then goes to the right
/// one, where its row has a broken edge and is paler: the ones to look at again.
/// The next word is there at once, and can be sorted while others still fly. The
/// page waits for the learner. With reduce motion a word stands in its column at
/// once.
abstract class SortBase extends StatefulWidget {
  const SortBase({
    super.key,
    required this.step,
    required this.help,
    required this.seed,
    required this.cues,
    required this.onAnswer,
  });

  final SortStep step;
  final bool help;

  /// The order the words come in.
  final int seed;
  final StepCues cues;

  /// The learner sorted the last word: every one right at the first try or
  /// not.
  final ValueChanged<bool> onAnswer;
}

/// A word's letters: each of its words' top left corner, from the middle of the
/// tile it stands on, the line it is on, and how large the letters and their
/// lines are.
typedef SortLetters = ({
  List<Offset> at,
  List<int> lines,
  double size,
  double height,
});

/// One word to sort, and its way.
class SortWord {
  SortWord(this.item, TickerProvider vsync, {required this.depth})
    : body = TileBody(vsync),
      rise = AnimationController(vsync: vsync, duration: AppMotion.enter),
      lift = AnimationController(vsync: vsync, duration: AppMotion.quick),
      fill = AnimationController(vsync: vsync, duration: ExerciseTiming.joins),
      turn = AnimationController(vsync: vsync, duration: ExerciseTiming.turns);

  final SortItem item;

  /// Its tile: over the columns as the paper was scrolled then ([from]), in the
  /// hand, on its way, and at last the row itself.
  final TileBody body;
  double from = 0;

  /// It comes in; into the hand; its row's fill; into its finished form.
  final AnimationController rise, lift, fill, turn;
  late final Listenable moves = Listenable.merge([
    body.moves,
    rise,
    lift,
    fill,
    turn,
  ]);

  /// How many are before it.
  int depth;

  /// Its row in its own column, once it is sorted, and how far it leaned as it
  /// set off; whether it has got there, and has begun to turn.
  int? row;
  double lean = 0;

  /// How far beside its place it had gone by itself as a hand took it (it shows once
  /// what can be done with it): that is no part of the learner's way.
  double shown = 0;
  bool right = false, there = false, turning = false;

  /// Its states in the column: as it comes, and what it turns into.
  late final List<SceneFrame> frames = _framesOf(item);

  void dispose() {
    body.dispose();
    for (final c in [rise, lift, fill, turn]) {
      c.dispose();
    }
  }

  static List<SceneFrame> _framesOf(SortItem item) {
    final before = sentenceWords(item.de);
    final from = SceneFrame(
      words: [for (final (i, w) in before.indexed) SceneWord('w$i', w)],
    );
    final then = item.then;
    if (then == null) return [from];
    // A word of the finished form that was there before, as it is or in
    // another form, stays the same word; the others come in.
    final left = {for (final (i, w) in before.indexed) i: bareWord(w)};
    int? of(bool Function(String) like) =>
        left.entries.where((e) => like(e.value)).firstOrNull?.key;
    final ids = <int, String>{};
    final after = sentenceWords(then);
    void match(bool Function(String was, String now) like) {
      for (final (n, w) in after.indexed) {
        if (ids.containsKey(n)) continue;
        final i = of((was) => like(was, bareWord(w)));
        if (i != null) {
          ids[n] = 'w$i';
          left.remove(i);
        }
      }
    }

    match((was, now) => was.toLowerCase() == now.toLowerCase());
    match((was, now) => WordChange.of(was, now).kept.any((k) => k.length > 1));
    return [
      from,
      SceneFrame(
        words: [
          for (final (n, w) in after.indexed) SceneWord(ids[n] ?? 'n$n', w),
        ],
      ),
    ];
  }
}

/// The words to sort, all set at one size.
typedef SortWords = ({StageMeasure measure, Map<SortWord, StageLayout> words});

/// A sort's measures, from the room's top left corner: its columns and every
/// word's row in them. What stands over them, each page measures itself.
abstract class SortSheet {
  /// [size]: how large the words are in the columns.
  SortSheet(
    this.step,
    this.words, {
    required this.text,
    required this.scaler,
    required this.room,
    required double size,
  }) : tight = size < 14,
       width = room.width - 2 * ExerciseMetrics.side,
       small = StageMeasure(
         style: RuleSceneView.styleOf(text)
             .copyWith(fontSize: size, height: 1.3),
         scaler: scaler,
       ) {
    final count = step.columns.length;
    _column = (width - gap * (count - 1)) / count;
    final wide = _column - 2 * (_inset + _pad);
    for (final word in words) {
      final layout = inRow[word] = StageLayout.of(
        word.frames,
        measure: small,
        maxWidth: wide,
        below: 0,
      );
      // (A word wider than its column is set smaller.)
      fits[word] = math.min(1, wide / layout.size.width);
    }
    rowHeight = [
      for (final word in words)
        inRow[word]!.size.height * fits[word]! + 2 * (tight ? 3 : _rowPad),
    ].reduce(math.max);
    head = (tight ? 32 : 40) * math.min(scaler.scale(1), 1.4);
    final rows = [
      for (var c = 0; c < count; c++)
        step.items.where((i) => i.column == c).length,
    ].reduce(math.max);
    height = (head + rows * (rowHeight + _rowGap) + _inset).ceilToDouble();
  }

  /// Between two columns, and at least between them and what is over them.
  static const gap = 8.0;
  static const _inset = 5.0, _pad = 7.0, _rowPad = 7.0, _rowGap = 5.0;

  final SortStep step;
  final List<SortWord> words;
  final TextTheme text;
  final TextScaler scaler;
  final PageRoom room;

  /// The words are set so small that everything stands closer.
  final bool tight;

  /// How wide the page is between its edges.
  final double width;
  final StageMeasure small;
  final inRow = <SortWord, StageLayout>{};
  final fits = <SortWord, double>{};
  late final double rowHeight, head, height, _column;

  /// Whether no word is set smaller than the others.
  bool get even => fits.values.every((k) => k == 1);

  /// Whether the columns have their room, and [over] them what else there is.
  bool hasRoom(double over) =>
      height + over + ExerciseMetrics.last + gap <= room.height - room.lead;

  /// At the end the verdict stands on the paper as large as a word did, where
  /// there is the room. (With large text it is that large in one line.)
  bool get large => room.tall && scaler.scale(1) < 1.3;

  /// How tall the paper is for that.
  double get heightOfEnd;

  /// How tall it is there, with what decides under it; [help]: and with their
  /// English.
  double heightOfRule({required bool help}) {
    final inner = width - 2 * ExerciseMetrics.inset;
    final verdict = VerdictLine.heightOf(
      help: help,
      text: text,
      scaler: scaler,
      width: inner,
      verdicts: const [Verdict.right, Verdict.some],
      large: large,
    );
    double tall(String t, TextStyle? style) =>
        ExerciseMetrics.heightOf(t, style, scaler: scaler, width: inner);
    return switch (step.why) {
      null => verdict,
      final why =>
        verdict +
            ExerciseMetrics.forms +
            tall(
              why.de,
              RuleWords.styleOf(text, large: true)?.copyWith(height: 1.4),
            ) +
            (help ? tall(why.en, text.bodySmall) + 4 : 0),
    };
  }

  /// All the words as they are asked, as large as each other, in lines at most
  /// [width] long: the largest of [sizes] at which none needs more than two of
  /// them; and where the page has the height, the largest of [larger] at which
  /// none needs more than then. (Set like the words in the columns, they only
  /// get smaller there.)
  SortWords setAll(
    Iterable<double> sizes, {
    required double width,
    required List<double> larger,
  }) {
    SortWords at(double size) {
      final measure = StageMeasure(
        style: small.style.copyWith(fontSize: size),
        scaler: scaler,
      );
      return (
        measure: measure,
        words: {
          for (final word in words)
            word: StageLayout.of(
              word.frames.take(1).toList(),
              measure: measure,
              maxWidth: width,
              below: 0,
            ),
        },
      );
    }

    int? lines(SortWords set) =>
        set.words.values.any((l) => l.size.width > width + 0.5)
        ? null
        : set.words.values
              .map((l) => l.frames.first.words.last.line + 1)
              .reduce(math.max);

    late SortWords set;
    for (final size in sizes) {
      set = at(size);
      final needs = lines(set);
      if (needs == null) continue;
      if (size <= ExerciseMetrics.sentence.last) break;
      if (needs <= ExerciseMetrics.lines) break;
    }
    return set.measure.style.fontSize! < ExerciseMetrics.sentence.first
        ? set
        : ExerciseMetrics.grown(
            set,
            ExerciseMetrics.larger(scaler, tall: room.tall, sizes: larger),
            at: at,
            lines: lines,
          );
  }

  PageZones get zones;
  late final List<Rect> columns = [
    for (var c = 0; c < step.columns.length; c++)
      Rect.fromLTWH(
        zones.answers.left + c * (_column + gap),
        zones.answers.top,
        _column,
        height,
      ),
  ];

  // ---- Over the columns: each page's own ------------------------------------

  /// The tile a word stands on until it is sorted, its letters on that, and
  /// how round its corners are.
  Rect homeOf(SortWord word);
  SortLetters lettersAtHome(SortWord word);
  double roundOf(Rect tile);

  /// The measure those letters are laid out with.
  StageMeasure get big;

  /// How far it leans, and how much of the accent its edge has.
  double leanOf(SortWord word) => 0;
  double edgeOf(SortWord word) => 0.8;

  /// How large it is there, against the one that is asked.
  double nearOf(SortWord word) => 1;

  /// What else stands on its tile: its lines, each with its top left corner from
  /// the tile's middle, and the measure they are laid out with.
  List<(String, Offset)> meaningOf(SortWord word) => const [];
  StageMeasure? get english => null;

  // ---- In the columns -------------------------------------------------------

  /// Row [row] of column [column].
  Rect rowOf(int column, int row) => Rect.fromLTWH(
    columns[column].left + _inset,
    columns[column].top + head + row * (rowHeight + _rowGap),
    columns[column].width - 2 * _inset,
    rowHeight,
  );

  /// At the door of column [column]: just above it, or on its name where there
  /// is no room over that.
  Rect doorOf(int column) {
    final box = rowOf(column, 0);
    final low = math.min(zones.paper.bottom, zones.openEnd) + 3;
    return Rect.fromLTWH(
      box.left,
      math.max(low, columns[column].top - 7 - rowHeight),
      box.width,
      rowHeight,
    );
  }

  /// Where a word's lines begin in its row.
  Offset _corner(SortWord word) => Offset(
    _pad + _inset - _column / 2,
    -inRow[word]!.size.height * fits[word]! / 2,
  );

  /// A word's letters in its row.
  SortLetters lettersInRow(SortWord word) {
    final k = fits[word]!, corner = _corner(word);
    final words = inRow[word]!.frames.first.words;
    return (
      at: [for (final w in words) corner + w.rect.topLeft * k],
      lines: [for (final w in words) w.line],
      size: small.style.fontSize! * k,
      height: small.height * k,
    );
  }

  /// How far [word] has come from its tile to its row, and how large its letters
  /// are by then.
  static double wayOf(SortWord word) => word.body.grown.clamp(0.0, 1.0);
  double sizeAt(SortWord word, double way) =>
      lerpDouble(lettersAtHome(word).size, lettersInRow(word).size, way)!;

  /// How much of the way a word needs to leave its line, and from where on it
  /// comes in on another one, until where.
  static const _leaves = 0.3, _comes = 0.75, _come = 0.95;

  /// Where each of [word]'s words is, [way] from its tile to its row, and how
  /// much of it shows. One that has another line there doesn't go through the
  /// others to it: it leaves, and comes in where it belongs, next to the one
  /// that stays on that line.
  List<({int word, Offset at, double seen})> lettersAt(
    SortWord word,
    double way,
  ) {
    final a = lettersAtHome(word), b = lettersInRow(word);
    final size = sizeAt(word, way);
    // (The lines go as a whole.)
    double lineAt(int line) => lerpDouble(
      a.at.first.dy + line * a.height,
      b.at.first.dy + line * b.height,
      way,
    )!;
    bool stays(int i) => a.lines[i] == b.lines[i];
    double leftOf(int i) => lerpDouble(a.at[i].dx, b.at[i].dx, way)!;
    // (The words of a line that stay on it stand next to each other.)
    double nextTo(SortLetters its, int i) {
      double own(int n) => its.at[n].dx * size / its.size;
      final near = [
        for (final (n, line) in its.lines.indexed)
          if (line == its.lines[i] && stays(n)) n,
      ]..sort((x, y) => (x - i).abs().compareTo((y - i).abs()));
      return near.isEmpty
          ? own(i)
          : leftOf(near.first) + own(i) - own(near.first);
    }

    return [
      for (final (i, line) in a.lines.indexed)
        if (stays(i))
          (word: i, at: Offset(leftOf(i), lineAt(line)), seen: 1.0)
        else
          for (final (its, seen) in [
            (a, 1 - way / _leaves),
            (b, (way - _comes) / (_come - _comes)),
          ])
            if (seen > 0)
              (
                word: i,
                at: Offset(nextTo(its, i), lineAt(its.lines[i])),
                seen: math.min(1.0, seen),
              ),
    ];
  }

  final _turns = <SortWord, SortTurn>{};

  /// How [word] turns into its finished form, its letters being where they are
  /// in its row, or where they were as it began to ([begins]).
  SortTurn turnOf(SortWord word) =>
      _turns[word] ??= _turnFrom(word, lettersInRow(word));
  void begins(SortWord word, SortLetters from) =>
      _turns[word] = _turnFrom(word, from);

  /// (Its places are from the tile's middle, as if the letters were as large as
  /// in the row.)
  SortTurn _turnFrom(SortWord word, SortLetters from) {
    final frames = inRow[word]!.frames;
    final corner = _corner(word) / fits[word]!;
    final k = from.size / small.style.fontSize!;
    // (The letters stay on their line, which each size has elsewhere.)
    final on = big.baseline * from.size / big.style.fontSize! / k;
    final down =
        from.at.first.dy / k +
        on -
        small.baseline -
        corner.dy -
        frames.last.words.first.rect.top;
    return (
      change: StageChange(
        PlacedFrame([
          for (final (i, w) in frames.first.words.indexed)
            PlacedWord(
              w.word,
              Offset(
                    from.at[i].dx / k,
                    corner.dy +
                        frames.last.words.first.rect.top +
                        from.lines[i] * small.height,
                  ) &
                  w.rect.size,
              from.lines[i],
            ),
        ], null),
        PlacedFrame([
          for (final w in frames.last.words)
            PlacedWord(w.word, w.rect.shift(corner), w.line),
        ], null),
        small,
      ),
      down: down,
    );
  }
}

/// A word's turn into its finished form, its lines where they are in the row;
/// and how much further [down] they stand as it begins.
typedef SortTurn = ({StageChange change, double down});

/// What a sort does, however its words come.
abstract class SortBaseState<T extends SortBase, S extends SortSheet>
    extends State<T>
    with TickerProviderStateMixin, StepTimers {
  late final words = [
    for (final (i, item) in ([
      ...widget.step.items,
    ]..shuffle(math.Random(widget.seed))).indexed)
      SortWord(item, this, depth: i),
  ];
  late final comes = AnimationController(
    vsync: this,
    duration: RiseIn.total(_rising),
  );
  late final ring = AnimationController(vsync: this, duration: AppMotion.ring);
  late final _count = List.filled(widget.step.columns.length, 0);

  /// What is over the columns comes in first, then these.
  int get _rising => widget.step.columns.length + 1;

  /// The word that is asked now; as many as there are once all are sorted.
  int now = 0;

  /// [ready]: an answer counts. [done]: all are sorted. [told]: and stand in
  /// their columns, so the page can say what decides.
  bool begun = false, ready = false, done = false, told = false;
  final scroll = ScrollController();

  /// The word in the learner's hand, where it was picked up, and whether it has
  /// been carried at all.
  SortWord? held;
  Offset _heldAt = Offset.zero;
  bool _carried = false;
  late final hand = InFinger(onTake: _take, onMove: _carry, onLet: _let);

  /// The column that draws the word in the hand, and how strongly: at 1 it
  /// would go there.
  final _drawn = ValueNotifier<({int? column, double strength})>((
    column: null,
    strength: 0,
  ));

  /// What the hand has let go too soon after the last answer: it counts then.
  VoidCallback? _kept;

  S? _sheet;
  (PageRoom, TextScaler)? _sheetFor;
  S get sheet => _sheet!;

  // ---- What each page has of its own ----------------------------------------

  /// Whether a word turns into its finished form on its way to its row; else it
  /// begins to once it is there.
  bool get turnsOnItsWay => false;

  /// How much of the accent a column takes that draws a word.
  double get tint;

  S measure(BuildContext context, PageRoom room, TextScaler scaler);

  /// The first word comes in; [atOnce]: it is there.
  void firstComes({required bool atOnce});

  /// The one before it has left: the next word comes.
  void nextComes();

  /// Which column draws [word] where it is now.
  ({int? column, double strength}) drawnTo(SortWord word);

  /// Let go with [speed]: the column it goes to; null: back to its place.
  int? goesTo(SortWord word, Offset speed);

  /// Whether a word that is let go before an answer counts waits for that.
  bool get keeps => false;

  /// What stands over the columns, for the paper's zone; and those of the words
  /// that are not sorted yet, the last ones above the others.
  Widget paper(BuildContext context);
  Iterable<SortWord> get waiting;

  /// What a finger finds of the word that is asked.
  Rect get reach;

  /// All of them stand in their columns.
  void allStand() {}

  /// What can be done with a word shows itself once; null: it is plain to see.
  GestureShow? get shows => null;

  /// Under a word that lies there, until it is lifted.
  List<BoxShadow> shadows(BuildContext context) => const [];

  // ---------------------------------------------------------------------------

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    _begin();
    if (widget.cues.active && !oldWidget.cues.active) {
      resumeTimers();
    }
  }

  void _begin() {
    if (begun || !widget.cues.comes) return;
    begun = true;
    final atOnce = context.reduceMotion || widget.cues.stands;
    if (atOnce) {
      comes.value = 1;
      ready = true;
    } else {
      unawaited(comes.forward());
    }
    firstComes(atOnce: atOnce);
    widget.cues.onEntered();
  }

  /// An answer counts from now on.
  void counts() {
    ready = true;
    final kept = _kept;
    _kept = null;
    kept?.call();
  }

  @override
  void dispose() {
    for (final word in words) {
      word.dispose();
    }
    comes.dispose();
    ring.dispose();
    scroll.dispose();
    _drawn.dispose();
    super.dispose();
  }

  double get _offset => scroll.hasClients ? scroll.offset : 0;

  // ---- In the hand ----------------------------------------------------------

  void _take() {
    if (done || held != null || words[now].rise.value == 0) return;
    final word = words[now];
    InHand.felt();
    setState(() {
      _leavesPaper(word);
      word.body.hold();
      held = word;
      _heldAt = word.body.at;
      _carried = false;
      word.shown = identical(word, _aside) || identical(word, _returns)
          ? _heldAt.dx - sheet.homeOf(word).center.dx
          : 0;
      _returns = null;
    });
    _lifts(word, 1);
  }

  void _carry(Offset way) {
    final word = held;
    if (word == null || _kept != null) return;
    word.body.follow(_heldAt + way);
    // (A finger that only taps is drawn to nothing.)
    if (!_carried && way.distance < InHand.slop) return;
    _carried = true;
    if (shows case GestureShow(:final gesture)) {
      KnownGestures.current.add(gesture);
    }
    final before = opens;
    _drawn.value = drawnTo(word);
    if (opens != null && opens != before) InHand.felt();
  }

  /// The column the word would go to if it were let go now.
  int? get opens => _drawn.value.strength >= 1 ? _drawn.value.column : null;

  /// The word is let go: into a column, or back to its place.
  void _let([Offset? speed]) {
    final word = held;
    if (word == null || _kept != null) return;
    final column = speed == null ? null : goesTo(word, speed);
    if (column != null && ready) return sort(column, speed: speed);
    if (column != null && keeps) {
      _kept = () => sort(column, speed: speed);
      return;
    }
    setState(() {
      _putDown();
      word.from = _offset;
      final home = sheet.homeOf(word).shift(Offset(0, -_offset));
      context.reduceMotion
          ? word.body.stand(home)
          : word.body.go(home, speed: speed ?? Offset.zero);
    });
  }

  /// The word that is asked goes so far beside its place, as if a hand had it, and
  /// the column on that side is drawn to it.
  void goesAside(double by) {
    final word = words[now];
    if (_aside == null) {
      _leavesPaper(word);
      _lifts(word, 1);
      word.body.moves.addListener(_draws);
      _aside = word;
    }
    final to = sheet.homeOf(word).shift(Offset(by, -_offset));
    context.reduceMotion ? word.body.stand(to) : word.body.go(to);
  }

  /// The one that does; and the one that is on its way back from there. (Unless a
  /// hand took it meanwhile, or an answer.)
  SortWord? _aside, _returns;
  void goesBack() {
    final word = _aside;
    if (word == null) return;
    _aside = null;
    word.body.moves.removeListener(_draws);
    if (identical(word, held)) return;
    _lifts(word, 0);
    _drawn.value = (column: null, strength: 0);
    if (word.row != null) return;
    final home = sheet.homeOf(word).shift(Offset(0, -_offset));
    if (context.reduceMotion) return word.body.stand(home);
    _returns = word;
    word.body.go(home, onDock: () => _returns = null);
  }

  void _draws() => _drawn.value = drawnTo(_aside!);

  /// Nothing is in the hand any more.
  void _putDown() {
    if (held case final word?) _lifts(word, 0);
    held = null;
    _drawn.value = (column: null, strength: 0);
  }

  void _lifts(SortWord word, double to) => context.reduceMotion
      ? word.lift.value = to
      : unawaited(word.lift.animateTo(to));

  /// It was on the paper, and went along with it: it is where it is seen now.
  void _leavesPaper(SortWord word) {
    word.body.shift(Offset(0, word.from - _offset));
    word.from = _offset;
  }

  // ---- Answers --------------------------------------------------------------

  /// The word that is asked goes to [column], let go with [speed]; null: "Weiß
  /// nicht". The next one has its place at once.
  void sort(int? column, {Offset? speed}) {
    if (!ready || done) return;
    final word = words[now];
    final right = column == word.item.column;
    setState(() {
      word.lean = sheet.leanOf(word);
      if (!identical(word, held)) _leavesPaper(word);
      _putDown();
      ready = false;
      word
        ..right = right
        ..row = _count[word.item.column]++;
      now++;
      done = now == words.length;
    });
    // (Sooner than that, a second tap is a slip.)
    after(InHand.slip, counts);
    done ? widget.onAnswer(words.every((w) => w.right)) : nextComes();
    if (right || column == null || context.reduceMotion) {
      _goesHome(word, speed: speed);
    } else {
      word.body.go(
        sheet.doorOf(column),
        speed: speed,
        onDock: () => after(ExerciseTiming.seesWrong, () => _goesHome(word)),
      );
    }
  }

  /// Into its own column.
  void _goesHome(SortWord word, {Offset? speed}) {
    if (word.there) return;
    final row = sheet.rowOf(word.item.column, word.row!);
    if (context.reduceMotion) {
      word.body.stand(row);
      return _stands(word);
    }
    word.body.go(row, speed: speed, onDock: () => _stands(word));
    if (turnsOnItsWay) _turn(word);
  }

  /// It begins to turn into its finished form.
  void _turn(SortWord word) {
    if (word.turning) return;
    setState(() {
      word.turning = true;
      // (It just left its tile, or it is as small as its row already.)
      sheet.begins(
        word,
        SortSheet.wayOf(word) < 0.5
            ? sheet.lettersAtHome(word)
            : sheet.lettersInRow(word),
      );
    });
    context.reduceMotion ? word.turn.value = 1 : unawaited(word.turn.forward());
  }

  /// It is in its row: that fills.
  void _stands(SortWord word) {
    if (word.there) return;
    final all = words.every((w) => w.right);
    setState(() {
      word.there = true;
      told = words.every((w) => w.there);
    });
    if (told && all) {
      InHand.right();
    } else if (word.right) {
      InHand.docked();
    }
    _turn(word);
    if (told) allStand();
    if (context.reduceMotion) {
      word.fill.value = 1;
      return;
    }
    unawaited(word.fill.forward());
    if (told && all) {
      after(TopicTiming.ringAfter, () => unawaited(ring.forward(from: 0)));
    }
  }

  PageZones _lay(BuildContext context, PageRoom room) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_sheet == null || _sheetFor != (room, scaler)) {
      _sheetFor = (room, scaler);
      _sheet = measure(context, room, scaler);
      _settle();
    }
    return sheet.zones;
  }

  /// The page was measured anew: everyone is where they belong at once. (What
  /// was in the hand is on the paper again.)
  void _settle() {
    final flying = <SortWord>[];
    if (held case final word?) {
      word.lift.value = 0;
      held = _kept = null;
      // (Not while the page is being built.)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && held == null) {
          _drawn.value = (column: null, strength: 0);
        }
      });
    }
    for (final word in words) {
      word.from = 0;
      if (word.row case final row?) {
        word.body.stand(sheet.rowOf(word.item.column, row));
        if (!word.there) flying.add(word);
      } else {
        word.body.stand(sheet.homeOf(word));
      }
    }
    if (flying.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) flying.forEach(_goesHome);
    });
  }

  @override
  Widget build(BuildContext context) => ExercisePage(
    task: widget.step.prompt,
    taskEn: widget.step.en,
    help: widget.help,
    answered: done,
    zones: _lay,
    scroll: scroll,
    carrying: held != null,
    keepsBelow: true,
    shows: shows,
    verdict: _verdict,
    verdicts: const [],
    paper: (context, zones) => paper(context),
    over: (context, zones) => _over(context),
    foot: PageFoot(
      step: done ? FootStep.next : FootStep.unsure,
      onUnsure: () => sort(null),
      onNext: widget.cues.onNext,
    ),
  );

  /// The [index]th thing on the page that comes in.
  Widget rises(int index, Widget child) =>
      RiseIn(progress: comes, index: index, count: _rising, child: child);

  List<Widget> _over(BuildContext context) {
    final colors = StageColors.of(context), rest = shadows(context);
    return [
      for (final (c, rect) in sheet.columns.indexed)
        Positioned.fromRect(rect: rect, child: rises(c + 1, _column(c))),
      for (final word in _layers)
        Positioned.fill(
          key: ObjectKey(word),
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: SortWordPainter(
                    word: word,
                    cover: _coverOf(word),
                    sheet: sheet,
                    scroll: scroll,
                    colors: colors,
                    muted: context.colors.onSurfaceVariant,
                    rest: rest,
                    look: _lookOf(word),
                    held: identical(word, held),
                    shown: begun,
                  ),
                ),
              ),
            ),
          ),
        ),
      if (!done) _grip(),
    ];
  }

  /// The words that are there, the last ones above the others: what stands in
  /// its row, what is still to be sorted, what flies, what is in the hand.
  List<SortWord> get _layers {
    final sorted = words.take(now);
    return [
      for (final word in sorted)
        if (!word.body.moving) word,
      for (final word in waiting)
        if (!identical(word, held)) word,
      for (final word in sorted)
        if (word.body.moving) word,
      ?held,
    ];
  }

  /// The card that lies over [word] in the deck; null: it is the first one, or
  /// sorted.
  SortWord? _coverOf(SortWord word) {
    final i = words.indexOf(word);
    return i > now ? words[i - 1] : null;
  }

  Widget _grip() {
    final place = reach;
    return Positioned.fromRect(
      key: const ValueKey('word'),
      rect: place,
      child: WithPaper(
        scroll: scroll,
        window: Rect.fromLTRB(
          0,
          0,
          sheet.zones.room.width,
          sheet.zones.openEnd,
        ).shift(-place.topLeft),
        child: Grip(hand: hand, onTap: _let, child: const SizedBox.expand()),
      ),
    );
  }

  /// How a sorted word's row looks: as every answer does, in its article's colour in
  /// a column of der, die or das. (Until 2026-12-29 one that was missed had no fill
  /// there, and with that lost the very colour that was missed.)
  SortLook _lookOf(SortWord word) {
    final colors = exerciseLook(
      word.right ? CardLook.right : CardLook.reveal,
      scheme: context.colors,
      tutor: context.tutorColors,
      article: widget.step.columns[word.item.column].article,
    );
    return (
      fill: colors.fill,
      edge: colors.edge,
      broken: !word.right,
      ink: colors.ink,
    );
  }

  /// The word that is asked as a screen reader says it, and what it means; and
  /// first how the one before it went.
  Widget asked() {
    final item = words[now].item, help = widget.help ? item.en : '';
    final before = switch (now == 0 ? null : words[now - 1]) {
      SortWord(:final right, :final item) => Verdict.before(
        right: right,
        its: item.then ?? '${item.de}, ${widget.step.columns[item.column].de}',
      ),
      null => '',
    };
    final asks = german('$before${item.de}');
    return Semantics(
      key: ValueKey(now),
      container: true,
      liveRegion: true,
      attributedLabel: help.isEmpty ? asks : asks + english(', $help'),
      child: const SizedBox.expand(),
    );
  }

  /// How it went, once all of them stand in their columns.
  Verdict? get _verdict =>
      told ? Verdict.ofAll([for (final w in words) w.right]) : null;

  /// That, and what decides: in the sheet's middle, where the words were.
  Widget decides() {
    final verdict = switch (_verdict) {
      final verdict? => VerdictLine(
        verdict,
        help: widget.help,
        centred: true,
        large: sheet.large,
      ),
      null => null,
    };
    return OnSheet(
      least: sheet.heightOfEnd,
      child: Center(
        child: switch (widget.step.why) {
          null => SaidLast(shown: told, child: verdict ?? const SizedBox()),
          final why => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ?verdict,
              const SizedBox(height: ExerciseMetrics.forms),
              SaidLast(
                shown: told,
                child: SaidWords(
                  shown: told,
                  child: RuleWords(
                    de: why.de,
                    en: why.en,
                    help: widget.help,
                    large: true,
                  ),
                ),
              ),
            ],
          ),
        },
      ),
    );
  }

  Widget _column(int c) {
    final column = widget.step.columns[c];
    // (Once all are sorted there is nothing to tap: a quiet frame.)
    final look = exerciseLook(
      done ? CardLook.struck : CardLook.offered,
      scheme: context.colors,
      tutor: context.tutorColors,
    );
    String holds({required bool right}) => [
      for (final w in words)
        if (w.item.column == c && w.row != null && w.right == right)
          w.item.then ?? w.item.de,
    ].join(', ');
    final knew = holds(right: true), missed = holds(right: false);
    final round = BorderRadius.circular(16);
    return Semantics(
      container: true,
      button: !done,
      enabled: !done,
      attributedLabel: german(
        [
          knew.isEmpty ? column.de : '${column.de}: $knew',
          if (missed.isNotEmpty) '${Verdict.missed.de}: $missed',
        ].join('. '),
      ),
      onTap: done ? null : () => sort(c),
      excludeSemantics: true,
      child: Pressable(
        key: ValueKey('column-$c'),
        onTap: done ? null : () => sort(c),
        // (It lights up for the word that is let go into it.)
        child: ValueListenableBuilder(
          valueListenable: _drawn,
          builder: (context, drawn, child) => AnimatedContainer(
            duration: context.motion(AppMotion.quick),
            decoration: BoxDecoration(
              color: drawn.column == c
                  ? Color.alphaBlend(
                      context.colors.primary.withValues(
                        alpha: tint * drawn.strength,
                      ),
                      look.fill,
                    )
                  : look.fill,
              borderRadius: round,
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: round,
              border: Border.all(
                color: look.edge,
                width: done ? Hairline.shape : Hairline.state,
              ),
            ),
            alignment: Alignment.topCenter,
            child: child,
          ),
          child: SizedBox(
            height: sheet.head,
            width: double.infinity,
            child: _name(c),
          ),
        ),
      ),
    );
  }

  /// What stands above column [c].
  Widget _name(int c) {
    final column = widget.step.columns[c];
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.sm),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: switch (column.article) {
            final article? => ArticleChip(article, text: column.de),
            null => Text(
              column.de,
              maxLines: 1,
              style: context.text.labelLarge?.copyWith(
                color: context.colors.onSurface,
              ),
            ),
          },
        ),
      ),
    );
  }
}

/// A sorted word's row.
typedef SortLook = ({Color? fill, Color edge, bool broken, Color ink});

/// One word on its tile, or its card: as it comes in, in the hand, on its way
/// to a column; there the tile is its row, and the word turns into its finished
/// form.
class SortWordPainter extends CustomPainter {
  SortWordPainter({
    required this.word,
    required this.cover,
    required this.sheet,
    required this.scroll,
    required this.colors,
    required this.muted,
    required this.rest,
    required this.look,
    required this.held,
    required this.shown,
  }) : sorted = word.row != null,
       turning = word.turning,
       super(repaint: Listenable.merge([word.moves, cover?.rise, scroll]));

  final SortWord word;
  final SortSheet sheet;

  /// The card that lies over this one ([_shinesThrough]).
  final SortWord? cover;

  /// How far the paper is scrolled, on a page that is too long for its room.
  final ScrollController scroll;
  final StageColors colors;

  /// The ink of what the word means; the shadow under a card that lies there.
  final Color muted;
  final List<BoxShadow> rest;
  final SortLook look;

  /// [shown]: the page has begun.
  final bool held, shown, sorted, turning;

  /// The corners of a row.
  static const _row = 10.0;

  static double _settle(double t) =>
      AppMotion.settle.transform(t.clamp(0.0, 1.0)).clamp(0.0, 1.0);

  /// How much of [word] is there as it comes in.
  static double _seen(SortWord word) => LaidText.step(_settle(word.rise.value));

  /// A deck is dealt from below: until the card over this one is all there, one
  /// would read the two words through each other. So this one has none yet
  /// (2026-12-29).
  bool get _shinesThrough => cover != null && _seen(cover!) < 1;

  @override
  void paint(Canvas canvas, Size size) {
    if (!shown || word.rise.value <= 0) return;
    final came = _settle(word.rise.value), seen = _seen(word);
    final lit = _settle(word.fill.value), up = word.lift.value;
    // How far the tile has turned into its row.
    final p = sorted ? SortSheet.wayOf(word) : 0.0;
    final waits = !sorted && !held;
    canvas.save();
    if (waits && sheet.zones.scrolls) {
      canvas.clipRect(Offset.zero & Size(size.width, sheet.zones.openEnd));
    }
    final along = waits && scroll.hasClients ? word.from - scroll.offset : 0;
    final Offset(:dx, :dy) = word.body.at;
    canvas.translate(dx, dy + along + AppMotion.enterRise * (1 - came));
    final lean = sorted ? word.lean * (1 - p) : sheet.leanOf(word);
    if (lean != 0) canvas.rotate(lean);
    canvas.scale(1 + (InHand.lift - 1) * up);
    final tile = Rect.fromCenter(
      center: Offset.zero,
      width: word.body.size.width,
      height: word.body.size.height,
    );
    final round = sheet.roundOf(tile);
    final radius = round + (_row - round) * p;
    if (rest.isNotEmpty && p < 1) {
      StagePainter.paintShadow(
        canvas,
        tile,
        colors,
        shadows: rest,
        strength: (1 - up) * (1 - p) * seen,
        radius: radius,
      );
    }
    StagePainter.paintShadow(
      canvas,
      tile,
      colors,
      strength: up * seen,
      radius: radius,
    );
    StagePainter.paintTile(
      canvas,
      tile,
      colors,
      solid: seen * (1 - lit),
      radius: radius,
      edge: sheet.edgeOf(word),
    );
    if (lit > 0) _paintRow(canvas, tile, radius, lit);
    if (!_shinesThrough) {
      _paintMeaning(canvas, p, seen);
      _paintLetters(canvas, tile, p, lit, seen);
    }
    canvas.restore();
  }

  void _paintRow(Canvas canvas, Rect row, double radius, double lit) {
    final box = RRect.fromRectAndRadius(row, Radius.circular(radius));
    if (look.fill case final fill?) {
      canvas.drawRRect(
        box,
        Paint()..color = fill.withValues(alpha: fill.a * lit),
      );
    }
    paintEdge(
      canvas,
      box,
      color: look.edge.withValues(alpha: look.edge.a * lit),
      width: LookEdge.widthOf(look.broken ? CardLook.reveal : CardLook.right),
      gaps: look.broken ? 1 : 0,
    );
  }

  /// (It is gone before the card is as small as a row.)
  void _paintMeaning(Canvas canvas, double p, double seen) {
    final measure = sheet.english, left = LaidText.step(seen * (1 - 3 * p));
    if (measure == null || left <= 0) return;
    final style = measure.style.copyWith(
      color: muted.withValues(alpha: muted.a * left),
    );
    canvas
      ..save()
      ..scale(sorted ? 1 : sheet.nearOf(word));
    for (final (text, at) in sheet.meaningOf(word)) {
      LaidText.shared.of(text, style, measure.scaler).paint(canvas, at);
    }
    canvas.restore();
  }

  void _paintLetters(
    Canvas canvas,
    Rect tile,
    double p,
    double lit,
    double seen,
  ) {
    final size = sheet.sizeAt(word, p);
    final ink = Color.lerp(colors.ink, look.ink, LaidText.step(lit))!;
    if (turning) {
      // What it is, or on its way to what it becomes.
      final (:change, :down) = sheet.turnOf(word);
      canvas
        ..scale(size / sheet.small.style.fontSize!)
        ..translate(0, down * (1 - p));
      StagePainter(
        pose: change.poseAt(word.turn.value),
        measure: sheet.small,
        colors: colors.withInk(ink),
        tag: const TextStyle(),
      ).paint(canvas, tile.size);
      return;
    }
    // (Laid out once, as large as it is before; it is drawn smaller.)
    final big = sheet.big, k = size / big.style.fontSize!;
    canvas
      ..save()
      ..scale(sorted ? 1 : sheet.nearOf(word));
    for (final l in sheet.lettersAt(word, p)) {
      final shows = LaidText.step(seen * l.seen);
      if (shows <= 0) continue;
      final style = big.style.copyWith(
        color: ink.withValues(alpha: ink.a * shows),
      );
      canvas
        ..save()
        ..translate(l.at.dx, l.at.dy)
        ..scale(k);
      LaidText.shared
          .of(word.frames.first.words[l.word].text, style, big.scaler)
          .paint(canvas, Offset.zero);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SortWordPainter old) =>
      old.sorted != sorted ||
      old.turning != turning ||
      old.held != held ||
      old.shown != shown ||
      !identical(old.cover, cover) ||
      !identical(old.sheet, sheet) ||
      old.colors != colors ||
      old.muted != muted ||
      old.look != look;
}
