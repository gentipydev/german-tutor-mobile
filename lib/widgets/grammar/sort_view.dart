import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../grammar/scene.dart';
import '../../grammar/word_change.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../theme/tutor_colors.dart';
import '../../topics/topic_models.dart';
import '../exercise/answer_pill.dart';
import '../exercise/exercise_metrics.dart';
import '../exercise/exercise_page.dart';
import '../exercise/exercise_parts.dart';
import '../exercise/in_hand.dart';
import '../exercise/with_paper.dart';
import '../notebook/notebook_parts.dart';
import '../placement/answer_card.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_card.dart';
import '../topics/topic_parts.dart';
import 'answer_parts.dart';
import 'rule_words.dart';
import 'stage/laid_text.dart';
import 'stage/rule_scene_view.dart';
import 'stage/stage_change.dart';
import 'stage/stage_layout.dart';
import 'stage/stage_painter.dart';

/// Sortieren (2026-12-21): one word at a time stands on the paper, on a tile,
/// and where the thumb is, two or three columns. The learner carries it into
/// the one it belongs to, throws it there or taps that column ([InHand]): the
/// word flies into its row and turns into its finished form there ("Kind",
/// "Kinder"). The next one is on the paper at once, and can be sorted while
/// others still fly. At the end the full columns stand as a small overview,
/// and on the paper, what decides.
///
/// Right: its row turns sage (in a column of der, die or das, that article's
/// colour). Wrong: the word stops at the column's door, then goes to the
/// right one, where its row stays without a fill: the ones to look at again.
/// The page waits for "Weiter". With reduce motion a word stands in its
/// column at once.
class SortStepView extends StatefulWidget {
  const SortStepView({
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

  @override
  State<SortStepView> createState() => _SortStepViewState();
}

/// A word's letters: each of its words' top left corner, from the middle of the
/// tile it stands on, and their size.
typedef _Letters = ({List<Offset> at, double size});

/// One word to sort, and its way.
class _Word {
  _Word(this.item, TickerProvider vsync)
    : body = TileBody(vsync),
      rise = AnimationController(vsync: vsync, duration: AppMotion.enter),
      lift = AnimationController(vsync: vsync, duration: AppMotion.quick),
      fill = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 240),
      ),
      turn = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 900),
      );

  final SortItem item;

  /// Its tile: on the paper as it was scrolled then ([from]), in the hand, on
  /// its way, and at last the row itself.
  final TileBody body;
  double from = 0;

  /// Up onto the paper; into the hand; its row's fill; into its finished form.
  final AnimationController rise, lift, fill, turn;
  late final Listenable moves = Listenable.merge([
    body.moves,
    rise,
    lift,
    fill,
    turn,
  ]);

  /// Its row in its own column, once it is sorted; whether it has got there.
  int? row;
  bool right = false, there = false;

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

/// The page's measures: the paper, the columns, every word's row, from the
/// room's top left corner.
class _Sheet {
  /// The words on the paper as large as they can be, those in the columns as
  /// the room allows.
  factory _Sheet.of(
    SortStep step,
    List<_Word> words, {
    required TextTheme text,
    required TextScaler scaler,
    required PageRoom room,
    required bool help,
  }) {
    late _Sheet sheet;
    for (final (size, largest) in _sizes) {
      sheet = _Sheet._(
        step,
        words,
        text: text,
        scaler: scaler,
        room: room,
        help: help,
        size: size,
        largest: largest,
      );
      final fits =
          sheet._height + sheet._paperHeight + ExerciseMetrics.last + _gap <=
          room.height - room.lead;
      final whole = sheet.fits.values.every((k) => k == 1);
      if (fits && (whole || size <= 15)) break;
    }
    return sheet;
  }

  _Sheet._(
    this.step,
    List<_Word> words, {
    required TextTheme text,
    required TextScaler scaler,
    required PageRoom room,
    required bool help,
    required double size,
    required double largest,
  }) : small = StageMeasure(
         style: RuleSceneView.styleOf(text)
             .copyWith(fontSize: size, height: 1.3),
         scaler: scaler,
       ) {
    final s = scaler.scale(1), tight = size < 14;
    final width = room.width - 2 * ExerciseMetrics.side;
    final inner = width - 2 * ExerciseMetrics.inset;
    final count = step.columns.length;
    final column = (width - _gap * (count - 1)) / count;
    final wide = column - 2 * (_inset + _pad);
    for (final word in words) {
      final layout = StageLayout.of(
        word.frames,
        measure: small,
        maxWidth: wide,
        below: 0,
      );
      inRow[word] = layout;
      turns[word] = StageChange(
        layout.frames.length > 1 ? layout.frames.first : null,
        layout.frames.last,
        small,
      );
      // (A word wider than its column is set smaller.)
      fits[word] = math.min(1, wide / layout.size.width);
    }
    rowHeight = [
      for (final word in words)
        inRow[word]!.size.height * fits[word]! + 2 * (tight ? 3 : _rowPad),
    ].reduce(math.max);

    // On the paper: all of them as large as each other, on their tiles.
    final most = inner - 2 * (_tile.width - _over);
    for (final size in [...ExerciseMetrics.sentence, 18.0, 16.0, 14.0, 12.0]) {
      if (size > largest) continue;
      big = StageMeasure(
        // (Set like the words in the columns, it only gets smaller there.)
        style: RuleSceneView.styleOf(text)
            .copyWith(fontSize: size, height: small.style.height),
        scaler: scaler,
      );
      for (final word in words) {
        onPaper[word] = StageLayout.of(
          word.frames.take(1).toList(),
          measure: big,
          maxWidth: most,
          below: 0,
        );
      }
      if (onPaper.values.any((l) => l.size.width > most + 0.5)) continue;
      if (size <= ExerciseMetrics.sentence.last) break;
      if (onPaper.values.every(
        (l) => l.frames.first.words.last.line < ExerciseMetrics.lines,
      )) {
        break;
      }
    }
    final letters = onPaper.values.map((l) => l.size.height).reduce(math.max);
    double tall(String t, TextStyle? style) =>
        ExerciseMetrics.heightOf(t, style, scaler: scaler, width: inner);
    final meaning = !help
        ? 0.0
        : [for (final w in words) tall(w.item.en, text.bodySmall)]
              .reduce(math.max);
    under = meaning == 0 ? 0 : meaning + between;
    final why = step.why;
    final whyHeight = why == null
        ? 0.0
        : tall(
                why.de,
                RuleWords.styleOf(text, large: true)?.copyWith(height: 1.4),
              ) +
              (help ? tall(why.en, text.bodySmall) + 4 : 0);
    _paperHeight =
        (math.max(letters + 2 * _tile.height + under, whyHeight) +
                SentencePaper.top +
                SentencePaper.bottom)
            .ceilToDouble();
    head = (tight ? 32 : 40) * math.min(s, 1.4);
    final rows = [
      for (var c = 0; c < count; c++)
        step.items.where((i) => i.column == c).length,
    ].reduce(math.max);
    _height = (head + rows * (rowHeight + _rowGap) + _inset).ceilToDouble();
    zones = PageZones.of(
      room,
      paper: _paperHeight,
      answers: _height,
      stay: true,
    );
    columns = [
      for (var c = 0; c < count; c++)
        Rect.fromLTWH(
          zones.answers.left + c * (column + _gap),
          zones.answers.top,
          column,
          _height,
        ),
    ];
    magnet = Magnet(columns, rest: _middle);
  }

  /// How big the words in the columns may be, and the one on the paper then.
  static const _sizes = [
    (17.0, 26.0),
    (16.0, 26.0),
    (15.0, 26.0),
    (14.0, 24.0),
    (13.0, 22.0),
    (12.0, 20.0),
    (11.0, 20.0),
    (10.0, 20.0),
  ];
  static const _gap = 8.0, _inset = 5.0, _pad = 7.0;
  static const _rowPad = 7.0, _rowGap = 5.0;

  /// A word's tile on the paper is this much wider and higher than its
  /// letters, at each side; a long one's may reach this far into the paper's
  /// edge.
  static const _tile = Size(18, 7), _over = 12.0;

  /// Between a word's tile and its English.
  static const between = 5.0;

  final SortStep step;
  final StageMeasure small;
  late StageMeasure big;
  final onPaper = <_Word, StageLayout>{};
  final inRow = <_Word, StageLayout>{};

  /// How it turns into its finished form there.
  final turns = <_Word, StageChange>{};
  final fits = <_Word, double>{};
  late final double rowHeight, head;

  /// The room for a word's English under it.
  late final double under;
  late final double _paperHeight, _height;
  late final PageZones zones;
  Rect get paper => zones.paper;
  late final List<Rect> columns;

  /// Which column draws a word in the hand.
  late final Magnet magnet;

  /// The middle of the word on the paper.
  Offset get _middle => paper.center - Offset(0, under / 2);

  /// Its tile there.
  Rect tileOf(_Word word) => Rect.fromCenter(
    center: _middle,
    width: onPaper[word]!.size.width + 2 * _tile.width,
    height: onPaper[word]!.size.height + 2 * _tile.height,
  );

  /// Its letters there.
  _Letters lettersOnPaper(_Word word) {
    final StageLayout(:size, :frames) = onPaper[word]!;
    return (
      at: [
        for (final w in frames.first.words)
          w.rect.topLeft - size.center(Offset.zero),
      ],
      size: big.style.fontSize!,
    );
  }

  /// Its row in column [column].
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
    final low = math.min(paper.bottom, zones.openEnd) + 3;
    return Rect.fromLTWH(
      box.left,
      math.max(low, columns[column].top - 7 - rowHeight),
      box.width,
      rowHeight,
    );
  }

  /// A word's letters in its row.
  _Letters lettersInRow(_Word word) {
    final layout = inRow[word]!, k = fits[word]!;
    final corner = Offset(
      _pad + _inset - columns.first.width / 2,
      -layout.size.height * k / 2,
    );
    return (
      at: [
        for (final w in layout.frames.first.words) corner + w.rect.topLeft * k,
      ],
      size: small.style.fontSize! * k,
    );
  }
}

class _SortStepViewState extends State<SortStepView>
    with TickerProviderStateMixin, StepTimers {
  late final _words = [
    for (final item in [
      ...widget.step.items,
    ]..shuffle(math.Random(widget.seed)))
      _Word(item, this),
  ];
  late final _in = AnimationController(vsync: this, duration: RiseIn.total(4));
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  late final _check = AnimationController(
    vsync: this,
    duration: TopicCheck.draw,
  );
  late final _count = List.filled(widget.step.columns.length, 0);

  /// The word on the paper; as many as there are once all are sorted.
  int _at = 0;

  /// [_ready]: an answer counts. [_done]: all are sorted. [_told]: and stand in
  /// their columns, so the paper can say what decides.
  bool _begun = false, _ready = false, _done = false, _told = false;
  final _scroll = ScrollController();

  /// The word in the learner's hand, and where it was picked up; the column
  /// that draws it now, and whether it has been carried at all.
  _Word? _held;
  Offset _heldAt = Offset.zero;
  int? _opens;
  bool _carried = false;
  late final _hand = InFinger(onTake: _take, onMove: _carry, onLet: _let);

  _Sheet? _sheet;
  (PageRoom, TextScaler)? _sheetFor;

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(SortStepView old) {
    super.didUpdateWidget(old);
    if (widget.cues.active && !old.cues.active) {
      _begin();
      resumeTimers();
    }
  }

  void _begin() {
    if (_begun || !widget.cues.active) return;
    _begun = true;
    if (context.reduceMotion || widget.cues.stands) {
      _in.value = 1;
      _words.first.rise.value = 1;
      _ready = true;
    } else {
      unawaited(_in.forward());
      after(const Duration(milliseconds: 240), () {
        unawaited(_words.first.rise.forward());
        after(AppMotion.enter * TopicTiming.ready, () => _ready = true);
      });
    }
    widget.cues.onEntered();
  }

  @override
  void dispose() {
    for (final word in _words) {
      word.dispose();
    }
    _in.dispose();
    _ring.dispose();
    _check.dispose();
    _scroll.dispose();
    super.dispose();
  }

  double get _offset => _scroll.hasClients ? _scroll.offset : 0;

  // ---- In the hand ----------------------------------------------------------

  void _take() {
    if (_done || _held != null || _words[_at].rise.value == 0) return;
    final word = _words[_at];
    InHand.felt();
    setState(() {
      _leavesPaper(word);
      word.body.hold();
      _held = word;
      _heldAt = word.body.at;
      _carried = false;
    });
    _lifts(word, 1);
  }

  void _carry(Offset way) {
    final word = _held;
    if (word == null) return;
    word.body.follow(_heldAt + way);
    // (A finger that only taps is drawn to nothing.)
    if (!_carried && way.distance < InHand.slop) return;
    _carried = true;
    final near = _sheet!.magnet.nearest(word.body.at, now: _opens);
    if (near == _opens) return;
    setState(() => _opens = near);
    if (near != null) InHand.felt();
  }

  /// The word is let go: over a column, or thrown at one; else it goes back
  /// onto the paper.
  void _let([Offset? speed]) {
    final word = _held;
    if (word == null) return;
    int? column;
    if (speed != null && _ready) {
      // (Thrown back up, it isn't for the column it is over.)
      final back = speed.dy <= -InHand.flick && -speed.dy > speed.dx.abs();
      column = _opens == null
          ? InHand.thrownTo(
              [for (final c in _sheet!.columns) c.center],
              word.body.at,
              speed,
            )
          : back
          ? null
          : _opens;
    }
    if (column != null) return _sort(column, speed: speed);
    setState(() {
      _putDown();
      word.from = _offset;
      final place = _sheet!.tileOf(word).shift(Offset(0, -_offset));
      context.reduceMotion
          ? word.body.stand(place)
          : word.body.go(place, speed: speed ?? Offset.zero);
    });
  }

  /// Nothing is in the hand any more.
  void _putDown() {
    if (_held case final word?) _lifts(word, 0);
    _held = _opens = null;
  }

  void _lifts(_Word word, double to) => context.reduceMotion
      ? word.lift.value = to
      : unawaited(word.lift.animateTo(to));

  /// It was on the paper, and went along with it: it is where it is seen now.
  void _leavesPaper(_Word word) {
    word.body.shift(Offset(0, word.from - _offset));
    word.from = _offset;
  }

  // ---- Answers --------------------------------------------------------------

  /// The word on the paper goes to [column], let go with [speed]; null: "Weiß
  /// nicht". The next one has its place at once.
  void _sort(int? column, {Offset? speed}) {
    if (!_ready || _done) return;
    final word = _words[_at];
    final right = column == word.item.column;
    final reduce = context.reduceMotion;
    setState(() {
      if (!identical(word, _held)) _leavesPaper(word);
      _putDown();
      _ready = false;
      word
        ..right = right
        ..row = _count[word.item.column]++;
      _at++;
      _done = _at == _words.length;
    });
    // (Sooner than that, a second tap is a slip.)
    after(InHand.slip, () => _ready = true);
    if (_done) {
      widget.onAnswer(_words.every((w) => w.right));
    } else if (reduce) {
      _words[_at].rise.value = 1;
    } else {
      final next = _words[_at];
      after(_clears, () => unawaited(next.rise.forward()));
    }
    if (right || column == null || reduce) {
      _goesHome(word, speed: speed);
    } else {
      word.body.go(
        _sheet!.doorOf(column),
        speed: speed,
        onDock: () => after(_atTheDoor, () => _goesHome(word)),
      );
    }
  }

  /// The word that leaves is off the paper's middle by then; a wrong one waits
  /// this long at the door.
  static const _clears = Duration(milliseconds: 90),
      _atTheDoor = Duration(milliseconds: 260);

  /// Into its own column.
  void _goesHome(_Word word, {Offset? speed}) {
    if (word.there) return;
    final row = _sheet!.rowOf(word.item.column, word.row!);
    if (context.reduceMotion) {
      word.body.stand(row);
      return _stands(word);
    }
    word.body.go(row, speed: speed, onDock: () => _stands(word));
  }

  /// It is in its row: that fills, and the word turns into its finished form.
  void _stands(_Word word) {
    if (word.there) return;
    final all = _words.every((w) => w.right);
    setState(() {
      word.there = true;
      _told = _words.every((w) => w.there);
    });
    if (_told && all) {
      InHand.right();
    } else if (word.right) {
      InHand.docked();
    }
    if (context.reduceMotion) {
      word.fill.value = word.turn.value = 1;
      if (_told) _check.value = 1;
      return;
    }
    unawaited(word.fill.forward());
    unawaited(word.turn.forward());
    if (!_told) return;
    unawaited(_check.forward());
    if (all) {
      after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
    }
  }

  PageZones _lay(BuildContext context, PageRoom room) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_sheet == null || _sheetFor != (room, scaler)) {
      _sheetFor = (room, scaler);
      _sheet = _Sheet.of(
        widget.step,
        _words,
        text: context.text,
        scaler: scaler,
        room: room,
        help: widget.help,
      );
      _settle();
    }
    return _sheet!.zones;
  }

  /// The page was measured anew: everyone is where they belong at once. (What
  /// was in the hand is on the paper again.)
  void _settle() {
    final sheet = _sheet!, flying = <_Word>[];
    if (_held case final word?) {
      word.lift.value = 0;
      _held = _opens = null;
    }
    for (final word in _words) {
      word.from = 0;
      if (word.row case final row?) {
        word.body.stand(sheet.rowOf(word.item.column, row));
        if (!word.there) flying.add(word);
      } else {
        word.body.stand(sheet.tileOf(word));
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
    answered: _done,
    zones: _lay,
    scroll: _scroll,
    carrying: _held != null,
    keepsBelow: true,
    paper: (context, zones) => RiseIn(
      progress: _in,
      index: 0,
      count: _rising,
      child: _paper(context, _sheet!),
    ),
    over: (context, zones) => _over(context, _sheet!),
    foot: PageFoot(
      step: _done ? FootStep.next : FootStep.unsure,
      onUnsure: () => _sort(null),
      onNext: widget.cues.onNext,
    ),
  );

  static const _rising = 4;

  List<Widget> _over(BuildContext context, _Sheet sheet) {
    final scheme = context.colors, tutor = context.tutorColors;
    return [
      for (final (c, rect) in sheet.columns.indexed)
        Positioned.fromRect(
          rect: rect,
          child: RiseIn(
            progress: _in,
            index: c + 1,
            count: _rising,
            child: _column(context, sheet, c),
          ),
        ),
      for (final word in _layers)
        Positioned.fill(
          key: ObjectKey(word),
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _WordPainter(
                    word: word,
                    sheet: sheet,
                    scroll: _scroll,
                    colors: StageColors.of(context),
                    look: _lookOf(word, scheme, tutor),
                    held: identical(word, _held),
                    waiting: !_begun,
                  ),
                ),
              ),
            ),
          ),
        ),
      // What a finger finds of the word on the paper.
      if (!_done) _grip(sheet, _words[_at]),
    ];
  }

  /// The words that are there, the last ones above the others: what stands in
  /// its row, what is on the paper, what flies, what is in the hand.
  List<_Word> get _layers {
    final sorted = _words.take(_at);
    return [
      for (final word in sorted)
        if (!word.body.moving) word,
      if (!_done && _held == null) _words[_at],
      for (final word in sorted)
        if (word.body.moving) word,
      ?_held,
    ];
  }

  Widget _grip(_Sheet sheet, _Word word) {
    final place = sheet
        .tileOf(word)
        .inflate(Space.md)
        .intersect(sheet.zones.paper);
    return Positioned.fromRect(
      key: const ValueKey('word'),
      rect: place,
      child: WithPaper(
        scroll: _scroll,
        window: Rect.fromLTRB(
          0,
          0,
          sheet.zones.room.width,
          sheet.zones.openEnd,
        ).shift(-place.topLeft),
        child: Grip(hand: _hand, onTap: _let, child: const SizedBox.expand()),
      ),
    );
  }

  /// How a sorted word's row looks: filled when it was right, an outline
  /// when it was shown.
  ({Color? fill, Color edge, double edgeWidth, Color ink}) _lookOf(
    _Word word,
    ColorScheme scheme,
    TutorColors tutor,
  ) {
    final article = widget.step.columns[word.item.column].article;
    if (article != null) {
      final colors = PlacementCard.articleColors(article, tutor);
      return (
        fill: word.right ? colors.fill : null,
        edge: colors.edge,
        edgeWidth: Hairline.state,
        ink: word.right ? colors.ink : scheme.onSurface,
      );
    }
    final colors = PlacementCard.colorsFor(
      word.right ? CardLook.right : CardLook.idle,
      scheme: scheme,
      tutor: tutor,
    );
    return (
      fill: word.right ? colors.fill : null,
      edge: word.right ? colors.edge : tutor.success.withValues(alpha: 0.8),
      edgeWidth: Hairline.state,
      ink: colors.ink,
    );
  }

  Widget _paper(BuildContext context, _Sheet sheet) {
    final why = widget.step.why;
    final word = _done ? null : _words[_at];
    final help = widget.help ? word?.item.en ?? '' : '';
    return PagePaper(
      height: sheet.paper.height,
      ring: _ring,
      child: SizedBox(
        height: sheet.paper.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The word itself is drawn over everything, on its way; here is
            // what a screen reader says, and what it means.
            if (word != null)
              Semantics(
                key: ValueKey(_at),
                container: true,
                liveRegion: true,
                attributedLabel: help.isEmpty
                    ? german(word.item.de)
                    : german(word.item.de) + english(', $help'),
                child: const SizedBox.expand(),
              ),
            ExcludeSemantics(
              child: AnimatedSwitcher(
                duration: context.motion(AppMotion.quick),
                child: word == null || help.isEmpty
                    ? const SizedBox.expand()
                    : Stack(
                        key: ValueKey(_at),
                        fit: StackFit.expand,
                        children: [
                          Positioned(
                            left: ExerciseMetrics.inset,
                            right: ExerciseMetrics.inset,
                            top:
                                sheet.tileOf(word).bottom -
                                sheet.paper.top +
                                _Sheet.between,
                            child: FadeTransition(
                              opacity: word.rise,
                              child: HelpLine(
                                help,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: ExerciseMetrics.inset,
              ),
              child: Center(
                child: why == null
                    ? _told
                          ? ExcludeSemantics(
                              child: TopicCheck(progress: _check, size: 30),
                            )
                          : null
                    : AnswerWords(
                        shown: _told,
                        child: RuleWords(
                          de: why.de,
                          en: why.en,
                          help: widget.help,
                          large: true,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _column(BuildContext context, _Sheet sheet, int c) {
    final column = widget.step.columns[c];
    // (Once all are sorted there is nothing to tap: a quiet frame.)
    final look = exerciseLook(
      _done ? CardLook.struck : CardLook.offered,
      scheme: context.colors,
      tutor: context.tutorColors,
    );
    final words = [
      for (final w in _words)
        if (w.item.column == c && w.row != null) w.item.then ?? w.item.de,
    ];
    final round = BorderRadius.circular(16);
    return Semantics(
      container: true,
      button: !_done,
      enabled: !_done,
      attributedLabel: german(
        words.isEmpty ? column.de : '${column.de}: ${words.join(', ')}',
      ),
      onTap: _done ? null : () => _sort(c),
      excludeSemantics: true,
      child: Pressable(
        key: ValueKey('column-$c'),
        onTap: _done ? null : () => _sort(c),
        // (It lights up for the word that is let go into it.)
        child: AnimatedContainer(
          duration: context.motion(AppMotion.quick),
          decoration: BoxDecoration(
            color: _opens == c
                ? Color.alphaBlend(
                    context.colors.primary.withValues(alpha: 0.12),
                    look.fill,
                  )
                : look.fill,
            borderRadius: round,
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: round,
            border: Border.all(
              color: look.edge,
              width: _done ? Hairline.shape : Hairline.state,
            ),
          ),
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: sheet.head,
            width: double.infinity,
            child: _name(context, c),
          ),
        ),
      ),
    );
  }

  /// What stands above column [c].
  Widget _name(BuildContext context, int c) {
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

/// One word on its tile: up onto the paper, in the hand, on its way to a
/// column; there the tile is its row, and the word turns into its finished
/// form.
class _WordPainter extends CustomPainter {
  _WordPainter({
    required this.word,
    required this.sheet,
    required this.scroll,
    required this.colors,
    required this.look,
    required this.held,
    required this.waiting,
  }) : sorted = word.row != null,
       there = word.there,
       super(repaint: Listenable.merge([word.moves, scroll]));

  final _Word word;
  final _Sheet sheet;

  /// How far the paper is scrolled, on a page that is too long for its room.
  final ScrollController scroll;
  final StageColors colors;
  final ({Color? fill, Color edge, double edgeWidth, Color ink}) look;
  final bool held, waiting, sorted, there;

  /// The corners of a row, and at most those of a tile on the paper.
  static const _row = 10.0, _round = 26.0;

  static double _settle(double t) =>
      AppMotion.settle.transform(t.clamp(0.0, 1.0)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    if (waiting || word.rise.value <= 0) return;
    final came = _settle(word.rise.value), shown = LaidText.step(came);
    final lit = _settle(word.fill.value), up = word.lift.value;
    // How far the tile has turned into its row.
    final p = sorted ? word.body.grown.clamp(0.0, 1.0) : 0.0;
    final onPaper = !sorted && !held;
    canvas.save();
    if (onPaper && sheet.zones.scrolls) {
      canvas.clipRect(Offset.zero & Size(size.width, sheet.zones.openEnd));
    }
    final along = onPaper && scroll.hasClients ? word.from - scroll.offset : 0;
    final Offset(:dx, :dy) = word.body.at;
    canvas
      ..translate(dx, dy + along + AppMotion.enterRise * (1 - came))
      ..scale(1 + (InHand.lift - 1) * up);
    final tile = Rect.fromCenter(
      center: Offset.zero,
      width: word.body.size.width,
      height: word.body.size.height,
    );
    final round = math.min(tile.height / 2, _round);
    final radius = round + (_row - round) * p;
    StagePainter.paintShadow(
      canvas,
      tile,
      colors,
      strength: up * shown,
      radius: radius,
    );
    StagePainter.paintTile(
      canvas,
      tile,
      colors,
      solid: shown * (1 - lit),
      radius: radius,
      edge: 0.8,
    );
    if (lit > 0) _paintRow(canvas, tile, radius, lit);
    _paintLetters(canvas, p, lit, shown);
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
    canvas.drawRRect(
      box.deflate(look.edgeWidth / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = look.edgeWidth
        ..color = look.edge.withValues(alpha: look.edge.a * lit),
    );
  }

  void _paintLetters(Canvas canvas, double p, double lit, double shown) {
    final a = sheet.lettersOnPaper(word), b = sheet.lettersInRow(word);
    final size = a.size + (b.size - a.size) * p;
    final ink = Color.lerp(colors.ink, look.ink, LaidText.step(lit))!;
    if (there) {
      // What it is, or on its way to what it becomes.
      final layout = sheet.inRow[word]!;
      final k = size / sheet.small.style.fontSize!;
      final first = layout.frames.first.words.first.rect.topLeft;
      final corner = Offset.lerp(a.at.first, b.at.first, p)! - first * k;
      canvas
        ..translate(corner.dx, corner.dy)
        ..scale(k);
      StagePainter(
        pose: sheet.turns[word]!.poseAt(
          layout.frames.length > 1 ? word.turn.value : 1,
        ),
        measure: sheet.small,
        colors: colors.withInk(ink),
        tag: const TextStyle(),
      ).paint(canvas, layout.size);
      return;
    }
    // (Laid out once, as large as on the paper; it is drawn smaller.)
    final big = sheet.big, k = size / big.style.fontSize!;
    final style = big.style.copyWith(
      color: ink.withValues(alpha: ink.a * shown),
    );
    for (final (i, w) in word.frames.first.words.indexed) {
      final Offset(:dx, :dy) = Offset.lerp(a.at[i], b.at[i], p)!;
      canvas
        ..save()
        ..translate(dx, dy)
        ..scale(k);
      LaidText.shared.of(w.text, style, big.scaler).paint(canvas, Offset.zero);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_WordPainter old) =>
      old.sorted != sorted ||
      old.there != there ||
      old.held != held ||
      old.waiting != waiting ||
      !identical(old.sheet, sheet) ||
      old.colors != colors ||
      old.look != look;
}
