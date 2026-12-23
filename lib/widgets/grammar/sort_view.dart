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
import '../light.dart';
import '../notebook/notebook_parts.dart';
import '../placement/answer_card.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import '../topics/step_cues.dart';
import '../topics/topic_card.dart';
import '../topics/topic_parts.dart';
import 'answer_parts.dart';
import 'rule_words.dart';
import 'stage/rule_scene_view.dart';
import 'stage/stage_change.dart';
import 'stage/stage_layout.dart';
import 'stage/stage_painter.dart';

/// Sortieren (2026-12-21): one word at a time stands on the paper, and under
/// it two or three columns. The learner taps the one it belongs to: the word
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

/// The page's measures: the paper, the columns, every word's row.
class _Sheet {
  _Sheet(
    this.step,
    List<_Word> words, {
    required TextTheme text,
    required TextScaler scaler,
    required this.width,
    required bool help,
  }) : big = StageMeasure(style: RuleSceneView.styleOf(text), scaler: scaler),
       small = StageMeasure(
         style: RuleSceneView.styleOf(text).copyWith(fontSize: 15, height: 1.3),
         scaler: scaler,
       ) {
    final s = scaler.scale(1);
    final count = step.columns.length;
    final column = (width - _gap * (count - 1)) / count;
    final room = column - 2 * (_inset + _pad);
    for (final word in words) {
      onPaper[word] = StageLayout.of(
        word.frames.take(1).toList(),
        measure: big,
        maxWidth: double.infinity,
        below: 0,
      );
      final layout = StageLayout.of(
        word.frames,
        measure: small,
        maxWidth: room,
        below: 0,
      );
      inRow[word] = layout;
      turns[word] = StageChange(
        layout.frames.length > 1 ? layout.frames.first : null,
        layout.frames.last,
        small,
      );
      // (A word wider than its column is set smaller.)
      fits[word] = math.min(1, room / layout.size.width);
    }
    rowHeight = [
      for (final word in words)
        inRow[word]!.size.height * fits[word]! + 2 * _rowPad,
    ].reduce(math.max);

    double lines(String t, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: t, style: style),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        textScaler: scaler,
      )..layout(maxWidth: width - 2 * _paperPad);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    meaning = help ? 20 * s : 0;
    final why = step.why;
    final whyHeight = why == null
        ? 0.0
        : lines(
                why.de,
                RuleWords.styleOf(text, large: true)?.copyWith(height: 1.4),
              ) +
              (help ? lines(why.en, text.bodySmall) + 4 : 0);
    paper = Rect.fromLTWH(
      0,
      0,
      width,
      math.max(big.height + meaning, whyHeight) + 2 * _paperPad,
    );
    head = 40 * s;
    final rows = [
      for (var c = 0; c < count; c++)
        step.items.where((i) => i.column == c).length,
    ].reduce(math.max);
    final top = paper.bottom + _door * s;
    columns = [
      for (var c = 0; c < count; c++)
        Rect.fromLTWH(
          c * (column + _gap),
          top,
          column,
          head + rows * (rowHeight + _rowGap) + _inset,
        ),
    ];
    height = columns.first.bottom + Space.xs + 48 * s;
  }

  static const _gap = 8.0, _inset = 5.0, _pad = 7.0, _paperPad = 18.0;
  static const _rowPad = 7.0, _rowGap = 5.0;

  /// Between the paper and the columns: where a word waits at the wrong one.
  static const _door = 36.0;

  final SortStep step;
  final double width;
  final StageMeasure big, small;
  final onPaper = <_Word, StageLayout>{};
  final inRow = <_Word, StageLayout>{};

  /// How it turns into its finished form there.
  final turns = <_Word, StageChange>{};
  final fits = <_Word, double>{};
  late final double rowHeight, meaning, head, height;
  late final Rect paper;
  late final List<Rect> columns;

  /// A word on the paper, in its middle.
  _Stand paperStand(_Word word) {
    final layout = onPaper[word]!;
    // (Wider than the paper: smaller.)
    final k = math.min(1.0, (width - 2 * _paperPad) / layout.size.width);
    final origin = Offset(
      paper.center.dx - layout.size.width * k / 2,
      paper.center.dy - (big.height * k + meaning) / 2,
    );
    return (
      at: [
        for (final w in layout.frames.first.words) origin + w.rect.topLeft * k,
      ],
      size: big.style.fontSize! * k,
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
  bool _begun = false, _ready = false, _done = false, _waiting = false;

  _Sheet? _sheet;
  (double, TextScaler)? _sheetFor;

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
    after(
      context.reduceMotion ? Duration.zero : AppMotion.enter,
      () => setState(() => _waiting = true),
    );
  }

  _Sheet _lay(BuildContext context, double width) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_sheet == null || _sheetFor != (width, scaler)) {
      _sheetFor = (width, scaler);
      _sheet = _Sheet(
        widget.step,
        _words,
        text: context.text,
        scaler: scaler,
        width: width,
        help: widget.help,
      );
    }
    return _sheet!;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StepHeading(
        widget.step.prompt,
        english: widget.step.en,
        help: widget.help,
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final sheet = _lay(context, constraints.maxWidth);
              final free = constraints.maxHeight - sheet.height;
              return Padding(
                padding: EdgeInsets.only(
                  top: free > 0 ? math.min(Space.lg, free * 0.3) : 0,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: sheet.width,
                    height: sheet.height,
                    child: _stack(context, sheet),
                  ),
                ),
              );
            },
          ),
        ),
      ),
      WaitingButton(shown: _waiting, onPressed: widget.cues.onNext),
    ],
  );

  Widget _stack(BuildContext context, _Sheet sheet) {
    final scheme = context.colors, tutor = context.tutorColors;
    const count = 4;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: sheet.paper,
          child: RiseIn(
            progress: _in,
            index: 0,
            count: count,
            child: _paper(context, sheet),
          ),
        ),
        for (final (c, rect) in sheet.columns.indexed)
          Positioned.fromRect(
            rect: rect,
            child: RiseIn(
              progress: _in,
              index: c + 1,
              count: count,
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
                  count: count,
                  child: _name(context, c),
                ),
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          top: sheet.columns.first.bottom + Space.xs,
          child: RiseIn(
            progress: _in,
            index: count - 1,
            count: count,
            child: Center(
              child: UnsureButton(shown: !_done, onPressed: () => _sort(null)),
            ),
          ),
        ),
      ],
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
    final scheme = context.colors;
    final why = widget.step.why;
    final word = _at < _words.length ? _words[_at] : null;
    final gone = word == null || word.row != null;
    return LightRing(
      progress: _ring,
      color: context.tutorColors.success,
      radius: 20,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: SpeechBubble.fillFor(scheme),
          borderRadius: BorderRadius.circular(20),
          boxShadow: SpeechBubble.shadowsFor(scheme),
        ),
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
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: _Sheet._paperPad,
                      right: _Sheet._paperPad,
                      bottom:
                          (sheet.paper.height -
                              sheet.big.height -
                              sheet.meaning) /
                          2,
                    ),
                    child: !widget.help || word.item.en.isEmpty
                        ? null
                        : AnimatedOpacity(
                            opacity: gone ? 0 : 1,
                            duration: context.motion(AppMotion.quick),
                            child: FadeTransition(
                              opacity: word.rise,
                              child: HelpLine(
                                word.item.en,
                                maxLines: 1,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: _Sheet._paperPad),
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
    final scheme = context.colors;
    final glass = PlacementCard.colorsFor(
      CardLook.idle,
      scheme: scheme,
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
            color: glass.fill,
            borderRadius: BorderRadius.circular(16),
          ),
          position: DecorationPosition.background,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _done
                    ? glass.edge
                    : scheme.primary.withValues(alpha: 0.55),
                width: _done ? glass.edgeWidth : Hairline.state,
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
    required this.colors,
    required this.look,
    required this.waiting,
  }) : row = word.row,
       super(repaint: word.moves);

  final _Word word;
  final _Sheet sheet;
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
    final paper = sheet.paperStand(word);
    if (row == null) {
      final p = _settle(word.rise.value);
      _draw(
        canvas,
        paper,
        colors.ink.withValues(alpha: colors.ink.a * p),
        Offset(0, AppMotion.enterRise * (1 - p)),
      );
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
    final style = sheet.big.style.copyWith(
      fontSize: stand.size,
      height: sheet.small.style.height,
      color: ink,
    );
    for (final (i, w) in word.frames.first.words.indexed) {
      final painter = TextPainter(
        text: TextSpan(text: w.text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: sheet.big.scaler,
        maxLines: 1,
      )..layout();
      painter
        ..paint(canvas, stand.at[i] + by)
        ..dispose();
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
