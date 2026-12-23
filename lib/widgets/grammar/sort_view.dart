import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

/// Sortieren (2026-12-21): one word at a time stands on the paper, and where
/// the thumb is, two or three columns. The learner taps the one it belongs to: the word
/// glides down into it and turns into its finished form there ("Kind",
/// "Kinder"), and the next one comes up. At the end the full columns stand
/// as a small overview, and on the paper, what decides.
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

/// Words where they stand: each one's top left corner, and their size.
typedef _Stand = ({List<Offset> at, double size});

/// One word to sort, and its way.
class _Word {
  _Word(this.item, TickerProvider vsync)
    : rise = AnimationController(vsync: vsync, duration: AppMotion.enter),
      door = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 380),
      ),
      home = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 460),
      ),
      fill = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 240),
      ),
      turn = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 900),
      );

  final SortItem item;

  /// Up onto the paper; to a wrong column's door; into its own; its row's
  /// fill; into its finished form.
  final AnimationController rise, door, home, fill, turn;
  List<AnimationController> get _all => [rise, door, home, fill, turn];
  Listenable get moves => Listenable.merge(_all);

  /// The column it was sent to first, if that was the wrong one.
  int? at;

  /// Its row in its own column, once it is on its way there.
  int? row;
  bool right = false;

  /// Its states in the column: as it comes, and what it turns into.
  late final List<SceneFrame> frames = _framesOf(item);

  void stand() {
    for (final c in _all) {
      c.value = 1;
    }
  }

  void dispose() {
    for (final c in _all) {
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

    // On the paper: all of them as large as each other.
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
          maxWidth: inner,
          below: 0,
        );
      }
      if (onPaper.values.any((l) => l.size.width > inner + 0.5)) continue;
      if (size <= ExerciseMetrics.sentence.last) break;
      if (onPaper.values.every(
        (l) => l.frames.first.words.last.line < ExerciseMetrics.lines,
      )) {
        break;
      }
    }
    letters = onPaper.values.map((l) => l.size.height).reduce(math.max);
    double tall(String t, TextStyle? style) =>
        ExerciseMetrics.heightOf(t, style, scaler: scaler, width: inner);
    meaning = !help
        ? 0
        : [for (final w in words) tall(w.item.en, text.bodySmall)]
              .reduce(math.max);
    final why = step.why;
    final whyHeight = why == null
        ? 0.0
        : tall(
                why.de,
                RuleWords.styleOf(text, large: true)?.copyWith(height: 1.4),
              ) +
              (help ? tall(why.en, text.bodySmall) + 4 : 0);
    _paperHeight =
        (math.max(letters + meaning, whyHeight) +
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

  final SortStep step;
  final StageMeasure small;
  late StageMeasure big;
  final onPaper = <_Word, StageLayout>{};
  final inRow = <_Word, StageLayout>{};

  /// How it turns into its finished form there.
  final turns = <_Word, StageChange>{};
  final fits = <_Word, double>{};
  late final double rowHeight, letters, meaning, head;
  late final double _paperHeight, _height;
  late final PageZones zones;
  Rect get paper => zones.paper;
  late final List<Rect> columns;

  /// A word on the paper, in its middle.
  _Stand paperStand(_Word word) {
    final layout = onPaper[word]!;
    final origin = Offset(
      paper.center.dx - layout.size.width / 2,
      paper.center.dy - meaning / 2 - layout.size.height / 2,
    );
    return (
      at: [for (final w in layout.frames.first.words) origin + w.rect.topLeft],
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

  /// The top left corner of a word's letters in its row.
  Offset originIn(Rect row, _Word word) => Offset(
    row.left + _pad,
    row.center.dy - inRow[word]!.size.height * fits[word]! / 2,
  );

  _Stand _smallAt(_Word word, Offset origin) => (
    at: [
      for (final w in inRow[word]!.frames.first.words)
        origin + w.rect.topLeft * fits[word]!,
    ],
    size: small.style.fontSize! * fits[word]!,
  );

  _Stand rowStand(_Word word) =>
      _smallAt(word, originIn(rowOf(word.item.column, word.row!), word));

  /// At the door of column [column]: just above it.
  _Stand doorStand(_Word word, int column) {
    final layout = inRow[word]!, k = fits[word]!;
    final box = columns[column];
    // (As wide as its first state is.)
    final wide = layout.frames.first.words
        .map((w) => w.rect.right)
        .reduce(math.max);
    final low = layout.frames.first.words
        .map((w) => w.rect.bottom)
        .reduce(math.max);
    return _smallAt(
      word,
      Offset(box.center.dx - wide * k / 2, box.top - 7 - low * k),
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
  bool _begun = false, _ready = false, _done = false;
  final _scroll = ScrollController();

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
    if (context.reduceMotion || widget.cues.entered) {
      _in.value = 1;
      _words.first.rise.value = 1;
      _ready = true;
    } else {
      unawaited(_in.forward());
      after(const Duration(milliseconds: 240), _rises);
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

  /// The word whose turn it is comes up onto the paper.
  void _rises() {
    unawaited(_words[_at].rise.forward());
    after(AppMotion.enter * TopicTiming.ready, () {
      setState(() => _ready = true);
    });
  }

  /// The word on the paper goes to [column]; null: "Weiß nicht".
  void _sort(int? column) {
    if (!_ready || _done) return;
    final word = _words[_at];
    final right = column == word.item.column;
    final reduce = context.reduceMotion;
    setState(() {
      _ready = false;
      word
        ..right = right
        ..at = right ? null : column
        ..row = _count[word.item.column]++;
    });
    if (right) unawaited(HapticFeedback.lightImpact());
    if (reduce) {
      word.stand();
      return _next();
    }
    if (word.at == null) return _goesHome(word);
    unawaited(word.door.forward());
    after(word.door.duration! + const Duration(milliseconds: 260), () {
      setState(() {});
      _goesHome(word);
    });
  }

  void _goesHome(_Word word) {
    unawaited(word.home.forward());
    final long = word.home.duration!;
    after(long * 0.8, () {
      unawaited(word.fill.forward());
      if (word.item.then == null) return _next();
      after(long * 0.2, () => unawaited(word.turn.forward()));
      after(long * 0.2 + const Duration(milliseconds: 420), _next);
    });
  }

  void _next() {
    setState(() => _at++);
    if (_at < _words.length) {
      if (context.reduceMotion) {
        setState(() {
          _words[_at].rise.value = 1;
          _ready = true;
        });
      } else {
        _rises();
      }
      return;
    }
    setState(() => _done = true);
    final all = _words.every((w) => w.right);
    widget.onAnswer(all);
    if (context.reduceMotion) {
      _check.value = 1;
    } else {
      unawaited(_check.forward());
      if (all) {
        after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
      }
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
    }
    return _sheet!.zones;
  }

  @override
  Widget build(BuildContext context) => ExercisePage(
    task: widget.step.prompt,
    taskEn: widget.step.en,
    help: widget.help,
    answered: _done,
    zones: _lay,
    scroll: _scroll,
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
      for (final (i, word) in _words.indexed)
        if (i <= _at)
          Positioned.fill(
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
                      waiting: !_begun,
                    ),
                  ),
                ),
              ),
            ),
          ),
      // The columns' names, over the words on their way in under them.
      for (final (c, rect) in sheet.columns.indexed)
        Positioned(
          left: rect.left,
          top: rect.top,
          width: rect.width,
          height: sheet.head,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RiseIn(
                progress: _in,
                index: c + 1,
                count: _rising,
                child: _name(context, c),
              ),
            ),
          ),
        ),
    ];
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
    final word = _at < _words.length ? _words[_at] : null;
    final gone = word == null || word.row != null;
    return PagePaper(
      height: sheet.paper.height,
      ring: _ring,
      child: SizedBox(
        height: sheet.paper.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The word itself is drawn over everything, on its way; here is
            // what it means, and what a screen reader says.
            if (word != null)
              Semantics(
                key: ValueKey(_at),
                container: true,
                liveRegion: true,
                attributedLabel: widget.help && word.item.en.isNotEmpty
                    ? german(word.item.de) + english(', ${word.item.en}')
                    : german(word.item.de),
                excludeSemantics: true,
                child: !widget.help || word.item.en.isEmpty
                    ? const SizedBox.expand()
                    : Stack(
                        children: [
                          Positioned(
                            left: ExerciseMetrics.inset,
                            right: ExerciseMetrics.inset,
                            // (Under its own last line.)
                            top:
                                (sheet.paper.height -
                                    sheet.meaning +
                                    sheet.onPaper[word]!.size.height) /
                                2,
                            child: AnimatedOpacity(
                              opacity: gone ? 0 : 1,
                              duration: context.motion(AppMotion.quick),
                              child: FadeTransition(
                                opacity: word.rise,
                                child: HelpLine(
                                  word.item.en,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: ExerciseMetrics.inset,
              ),
              child: Center(
                child: why == null
                    ? _done
                          ? ExcludeSemantics(
                              child: TopicCheck(progress: _check, size: 30),
                            )
                          : null
                    : AnswerWords(
                        shown: _done,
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
    final open = _ready && !_done;
    final words = [
      for (final w in _words)
        if (w.item.column == c && w.row != null) w.item.then ?? w.item.de,
    ];
    return Semantics(
      container: true,
      button: !_done,
      enabled: open,
      attributedLabel: german(
        words.isEmpty ? column.de : '${column.de}: ${words.join(', ')}',
      ),
      onTap: open ? () => _sort(c) : null,
      excludeSemantics: true,
      child: Pressable(
        key: ValueKey('column-$c'),
        onTap: open ? () => _sort(c) : null,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: look.fill,
            borderRadius: BorderRadius.circular(16),
          ),
          position: DecorationPosition.background,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: look.edge,
                width: _done ? Hairline.shape : Hairline.state,
              ),
            ),
            child: const SizedBox.expand(),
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
            final article? => ArticleChip(article),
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

/// One word on its way: up onto the paper, down to a column, into its row
/// and into its finished form.
class _WordPainter extends CustomPainter {
  _WordPainter({
    required this.word,
    required this.sheet,
    required this.scroll,
    required this.colors,
    required this.look,
    required this.waiting,
  }) : row = word.row,
       super(repaint: Listenable.merge([word.moves, scroll]));

  final _Word word;
  final _Sheet sheet;

  /// How far the paper is scrolled, on a page that is too long for its room.
  final ScrollController scroll;
  final StageColors colors;
  final ({Color? fill, Color edge, double edgeWidth, Color ink}) look;
  final bool waiting;
  final int? row;

  static double _settle(double t) =>
      AppMotion.settle.transform(t.clamp(0.0, 1.0)).clamp(0.0, 1.0);

  static _Stand _between(_Stand a, _Stand b, double p) => (
    at: [
      for (var i = 0; i < a.at.length; i++) Offset.lerp(a.at[i], b.at[i], p)!,
    ],
    size: a.size + (b.size - a.size) * p,
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (waiting || word.rise.value <= 0) return;
    final stand = sheet.paperStand(word);
    final up = scroll.hasClients ? Offset(0, scroll.offset) : Offset.zero;
    final paper = (at: [for (final o in stand.at) o - up], size: stand.size);
    if (row == null) {
      final p = _settle(word.rise.value);
      canvas.save();
      if (sheet.zones.scrolls) {
        canvas.clipRect(Offset.zero & Size(size.width, sheet.zones.openEnd));
      }
      _draw(
        canvas,
        paper,
        colors.ink.withValues(alpha: colors.ink.a * LaidText.step(p)),
        Offset(0, AppMotion.enterRise * (1 - p)),
      );
      canvas.restore();
      return;
    }
    final place = sheet.rowOf(word.item.column, row!);
    final lit = _settle(word.fill.value);
    if (lit > 0) {
      final box = RRect.fromRectAndRadius(place, const Radius.circular(10));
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
    final ink = Color.lerp(colors.ink, look.ink, lit)!;
    if (word.home.value < 1) {
      final from = word.at == null
          ? paper
          : _between(
              paper,
              sheet.doorStand(word, word.at!),
              _settle(word.door.value),
            );
      _draw(
        canvas,
        _between(from, sheet.rowStand(word), _settle(word.home.value)),
        ink,
      );
      return;
    }
    // In its row: what it is, or on its way to what it becomes.
    final layout = sheet.inRow[word]!, k = sheet.fits[word]!;
    final origin = sheet.originIn(place, word);
    canvas
      ..save()
      ..translate(origin.dx, origin.dy)
      ..scale(k);
    StagePainter(
      pose: sheet.turns[word]!.poseAt(
        layout.frames.length > 1 ? word.turn.value : 1,
      ),
      measure: sheet.small,
      colors: colors.withInk(ink),
      tag: const TextStyle(),
    ).paint(canvas, layout.size);
    canvas.restore();
  }

  void _draw(
    Canvas canvas,
    _Stand stand,
    Color ink, [
    Offset by = Offset.zero,
  ]) {
    // (Laid out once, as large as on the paper; it is drawn smaller.)
    final big = sheet.big, k = stand.size / big.style.fontSize!;
    final style = big.style.copyWith(color: ink);
    for (final (i, w) in word.frames.first.words.indexed) {
      final at = stand.at[i] + by;
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..scale(k);
      LaidText.shared.of(w.text, style, big.scaler).paint(canvas, Offset.zero);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_WordPainter old) =>
      old.row != row ||
      old.waiting != waiting ||
      !identical(old.sheet, sheet) ||
      old.colors != colors ||
      old.look != look;
}
