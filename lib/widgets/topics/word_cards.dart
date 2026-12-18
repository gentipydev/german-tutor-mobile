import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../course/unit_clips.dart';
import '../../course/unit_sound.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../answer_chip.dart';
import '../continue_button.dart';
import '../light.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';
import 'step_cues.dart';
import 'topic_parts.dart';
import 'word_drawings.dart';

/// What a tile and its plate show: a topic's word (A0–A2) or a key
/// expression (B1–C2).
class PlateItem {
  const PlateItem({
    required this.lemma,
    required this.meaning,
    this.article,
    this.drawing,
    this.plural,
    this.example,
    this.exampleEn,
    this.clip,
    this.heard = false,
  });

  /// [w], with its recording ([clip]) if [topic] has one in [tutor]'s
  /// voice or another's: a word can be heard (the course, 2026-12-17).
  factory PlateItem.ofWord(TopicWord w, {String? topic, String? tutor}) =>
      PlateItem(
        lemma: w.de,
        article: w.article,
        meaning: w.en,
        drawing: w.drawing,
        plural: w.plural,
        example: w.example?.de,
        exampleEn: w.example?.en,
        clip: topic == null || w.id == null
            ? null
            : UnitClips.current.word(topic, w.id!, tutor: tutor),
        heard: true,
      );

  factory PlateItem.ofExpression(TopicExpression e) =>
      PlateItem(lemma: e.de, meaning: e.en, example: e.example);

  /// As the notebook keeps it (a noun without its article).
  final String lemma;
  final String? article;

  /// What it means (English).
  final String meaning;
  final String? drawing, plural;

  /// A verb's or phrase's line of the dialogue; an expression's sentence.
  final String? example;
  final String? exampleEn;

  /// With its article: "die Brezel".
  String get full => article == null ? lemma : '$article $lemma';

  /// Its recording (the word with its article); null: none.
  final UnitClip? clip;

  /// A word (not an expression): it can be heard, in its recording or the
  /// phone's German voice.
  final bool heard;
}

/// Wörter (round 2, 2026-12-16), and a preparation's Ausdrücke.
///
/// The words in groups: the nouns by their article (der, die, das), each
/// under a small chip in the notebook's article colour, then "Verben &
/// Sätze"; a plain two-column grid read row by row (one column at large
/// text). A tile is the word and its article chip, text first.
///
/// A tap grows the tile into a [FocusPlate] (the topic card's opening
/// motion, smaller): the word's line drawing draws itself stroke by stroke
/// as a hand would, then its meaning fades in (with the plural for a noun,
/// or the dialogue's line for a verb or phrase), so the learner guesses
/// first. ‹ › step to the neighbouring word without closing; a tap outside,
/// "×", a swipe down or back shrink it back into its tile.
///
/// An opened word keeps a small finished drawing in its tile's corner, so
/// the grid fills with drawings as the learner explores; once all are
/// opened, one ring of light passes over the grid. With reduce motion
/// nothing grows or draws in: everything is there at once.
///
/// "Weiter" (back on 2026-12-18, when the steps stopped following a finger;
/// away from 2026-12-17): the usual way on, where every step has it, there
/// from the start. The tiles end above it, never under it; while a word's
/// plate is open it fades with the grid and takes no tap.
///
/// (No "Merken" any more, here or on Fertig: a finished topic's words go
/// into the notebook by themselves.)
///
/// [WordsStepView.expressions]: the same for key expressions, one group, no
/// drawings; the plate shows the expression's example, then its meaning.
class WordsStepView extends StatefulWidget {
  /// [topic] and [tutor]: whose recordings of its words play (the topic's
  /// in the learner's tutor's voice, or another's).
  WordsStepView({
    super.key,
    required WordsStep step,
    required this.help,
    required this.cues,
    String? topic,
    String? tutor,
  }) : items = [
         for (final w in step.words)
           PlateItem.ofWord(w, topic: topic, tutor: tutor),
       ],
       expressions = false;

  WordsStepView.expressions({
    super.key,
    required ExpressionsStep step,
    required this.cues,
  }) : items = [for (final e in step.items) PlateItem.ofExpression(e)],
       help = false,
       expressions = true;

  /// In the content's order.
  final List<PlateItem> items;
  final bool help, expressions;
  final StepCues cues;

  static const hint = 'Tippe ein Wort an.';
  static const hintEn = 'Tap a word.';
  static const expressionsHint = 'Tippe einen Ausdruck an.';

  /// The group after the nouns.
  static const others = 'Verben & Sätze';
  static const othersEn = 'Verbs & phrases';

  /// The tiles in their groups, as the page shows them: der, die, das (each
  /// as it comes in the content), then the rest; an expressions step is one
  /// group with no chip.
  static List<({String? article, List<PlateItem> items})> groupsOf(
    List<PlateItem> items, {
    bool expressions = false,
  }) {
    if (expressions) return [(article: null, items: items)];
    return [
      for (final article in const ['der', 'die', 'das'])
        if (items.where((i) => i.article == article).toList() case final of
            when of.isNotEmpty)
          (article: article, items: of),
      if (items.where((i) => i.article == null).toList() case final rest
          when rest.isNotEmpty)
        (article: null, items: rest),
    ];
  }

  /// Whether the grid is one column (large text).
  static bool oneColumn(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) > 16 * 1.3;

  @override
  State<WordsStepView> createState() => _WordsStepViewState();
}

class _WordsStepViewState extends State<WordsStepView>
    with TickerProviderStateMixin {
  late final List<({String? article, List<PlateItem> items})> _groups =
      WordsStepView.groupsOf(widget.items, expressions: widget.expressions);

  /// Every tile in the page's order: the plate steps through them so.
  late final List<PlateItem> _order = [for (final g in _groups) ...g.items];

  late final _in = AnimationController(
    vsync: this,
    duration: RiseIn.total(_order.length + _groups.length),
  );
  late final _grow = AnimationController(
    vsync: this,
    duration: FocusPlate.grow,
  );
  late final _grown = CurvedAnimation(parent: _grow, curve: AppMotion.settle);
  late final _wave = AnimationController(vsync: this, duration: AppMotion.wave);

  final _stack = GlobalKey(debugLabel: 'words');
  final _tiles = <int, GlobalKey>{};
  final _scroll = ScrollController();

  /// The tile open in the plate (its place in [_order]).
  int? _at;

  /// The tile the plate grew out of, or goes back to.
  Rect? _from;
  bool _closing = false, _begun = false, _lit = false;

  /// The tiles opened in this visit: each keeps its drawing in its corner.
  final _opened = <int>{};

  GlobalKey _tileKey(int i) =>
      _tiles.putIfAbsent(i, () => GlobalKey(debugLabel: 'tile $i'));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(WordsStepView old) {
    super.didUpdateWidget(old);
    if (widget.cues.active && !old.cues.active) _begin();
  }

  /// The tiles come in the first time the step is shown.
  void _begin() {
    if (_begun || !widget.cues.active) return;
    _begun = true;
    if (context.reduceMotion || widget.cues.entered) {
      _in.value = 1;
    } else {
      unawaited(_in.forward());
    }
    widget.cues.onEntered();
  }

  @override
  void dispose() {
    widget.cues.back?.remove(_backPressed);
    _in.dispose();
    _grown.dispose();
    _grow.dispose();
    _wave.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Rect? _rectOf(GlobalKey? key) {
    final box = key?.currentContext?.findRenderObject() as RenderBox?;
    final page = _stack.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || page == null || !box.hasSize || !box.attached) {
      return null;
    }
    return page.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
  }

  // ---- The plate ----------------------------------------------------------------

  void _open(int i) {
    if (_at != null || !widget.cues.active) return;
    HapticFeedback.selectionClick();
    final from = _rectOf(_tiles[i]);
    setState(() {
      _at = i;
      _from = from;
      _closing = false;
      _opened.add(i);
    });
    widget.cues.onModal?.call(true);
    widget.cues.back?.add(_backPressed);
    if (context.reduceMotion || from == null) {
      _grow.value = 1;
    } else {
      unawaited(_grow.forward(from: 0));
    }
  }

  bool _backPressed() {
    if (_at == null) return false;
    unawaited(_close());
    return true;
  }

  /// ‹ › (or a fling on the plate): the neighbouring tile, without closing.
  void _step(int by) {
    final at = _at;
    if (at == null || _closing) return;
    final next = at + by;
    if (next < 0 || next >= _order.length) return;
    HapticFeedback.selectionClick();
    FocusPlate.hush(_order[at]);
    setState(() {
      _at = next;
      _opened.add(next);
    });
  }

  /// Back into its tile (the one shown now, brought into view first).
  Future<void> _close() async {
    final at = _at;
    if (at == null || _closing) return;
    FocusPlate.hush(_order[at]);
    setState(() => _closing = true);
    final tile = _tiles[at]?.currentContext;
    if (tile != null && tile.mounted) {
      unawaited(Scrollable.ensureVisible(tile, alignment: 0.5));
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    _from = _rectOf(_tiles[at]) ?? _from;
    if (context.reduceMotion || _from == null) {
      _grow.value = 0;
    } else {
      try {
        await _grow
            .animateBack(0, duration: FocusPlate.shrink, curve: Curves.linear)
            .orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _at = null;
      _closing = false;
    });
    widget.cues.onModal?.call(false);
    widget.cues.back?.remove(_backPressed);
    if (!_lit && _opened.length == _order.length) {
      // All opened: one ring of light over the grid.
      _lit = true;
      if (!context.reduceMotion) unawaited(_wave.forward(from: 0));
    }
  }

  // ---- The page -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final one = WordsStepView.oneColumn(context);
    final hint = widget.expressions
        ? WordsStepView.expressionsHint
        : WordsStepView.hint;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading(
          widget.expressions ? 'Ausdrücke' : 'Wörter',
          english: widget.expressions ? 'Expressions' : 'Words',
          help: widget.help,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GermanText(
                hint,
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              if (widget.help) const HelpLine(WordsStepView.hintEn),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            key: _stack,
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _grown,
                  builder: (context, child) =>
                      Opacity(opacity: 1 - 0.78 * _grown.value, child: child),
                  child: ExcludeSemantics(
                    excluding: _at != null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Stack(
                            children: [
                              Positioned.fill(child: _grid(context, one)),
                              // All opened: one ring of light passes over the
                              // grid.
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: RepaintBoundary(
                                    child: CustomPaint(
                                      painter: LightWavePainter(
                                        progress: _wave,
                                        color: context.tutorColors.success,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(
                            top: Space.sm,
                            bottom: Space.md,
                          ),
                          child: Center(
                            child: ContinueButton(
                              onPressed: widget.cues.onNext,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_at != null) ...[
                // A tap outside closes it ("Weiter" under it too).
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () => unawaited(_close()),
                  ),
                ),
                _plate(context),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _grid(BuildContext context, bool one) {
    var index = 0;
    var step = 0;
    final count = _order.length + _groups.length;
    final children = <Widget>[];
    for (final group in _groups) {
      if (group.article != null || !widget.expressions) {
        children.add(
          Padding(
            padding: EdgeInsets.only(
              top: children.isEmpty ? 0 : Space.md,
              bottom: Space.sm,
            ),
            child: RiseIn(
              progress: _in,
              index: step++,
              count: count,
              child: Align(
                alignment: Alignment.centerLeft,
                child: group.article == null
                    ? _OthersChip(help: widget.help)
                    : ArticleChip(group.article!),
              ),
            ),
          ),
        );
      }
      final tiles = <Widget>[
        for (final item in group.items)
          () {
            final i = index++;
            return RiseIn(
              progress: _in,
              index: step++,
              count: count,
              child: KeyedSubtree(
                key: _tileKey(i),
                child: WordTile(
                  item: item,
                  opened: _opened.contains(i),
                  hidden: _at == i,
                  onTap: () => _open(i),
                ),
              ),
            );
          }(),
      ];
      if (one) {
        for (final tile in tiles) {
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: tile,
            ),
          );
        }
      } else {
        for (var r = 0; r < tiles.length; r += 2) {
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: tiles[r]),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: r + 1 < tiles.length
                          ? tiles[r + 1]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
      }
    }
    return SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.xs,
        Space.lg,
        Space.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  /// The plate on its way out of its tile (or back), or there: in the room
  /// the grid had before "Weiter" came back under it (the page less its
  /// bottom margin), so it opens where it always has.
  Widget _plate(BuildContext context) => Positioned(
    left: 0,
    top: 0,
    right: 0,
    bottom: Space.md,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final area = Offset.zero & constraints.biggest;
        final plate = FocusPlate.rectIn(
          area,
          expressions: widget.expressions,
          drawing: !widget.expressions,
          textScale: MediaQuery.textScalerOf(context).scale(16) / 16,
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [_growing(context, plate)],
        );
      },
    ),
  );

  Widget _growing(BuildContext context, Rect plate) => AnimatedBuilder(
    animation: _grown,
    builder: (context, _) {
      final t = _grown.value;
      final from = _from ?? plate;
      final rect = Rect.lerp(from, plate, t)!;
      final radius =
          WordTile.radius + (FocusPlate.radius - WordTile.radius) * t;
      final at = _at!;
      final item = _order[at];
      final glass = AnswerChip.colorsFor(
        selected: false,
        scheme: context.colors,
      );
      // The plate's words come in over the last of its growing, and go
      // first as it shrinks.
      final shown = _closing
          ? ((t - 0.55) / 0.45).clamp(0.0, 1.0)
          : ((t - 0.6) / 0.4).clamp(0.0, 1.0);
      final tileWords = (1 - t / 0.3).clamp(0.0, 1.0);
      return Positioned.fromRect(
        rect: rect,
        child: GestureDetector(
          // Taps on the plate stay on it; a swipe down closes it; a
          // fling sideways steps to the neighbouring word.
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () {},
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) > 300) unawaited(_close());
          },
          onHorizontalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (v.abs() > 300) _step(v < 0 ? 1 : -1);
          },
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: solidGlass(context),
              borderRadius: BorderRadius.circular(radius),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha:
                        (context.colors.brightness == Brightness.dark
                            ? 0.32
                            : 0.08) *
                        t,
                  ),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            position: DecorationPosition.background,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: Stack(
                children: [
                  if (tileWords > 0 && _from != null)
                    Positioned(
                      left: 0,
                      top: 0,
                      width: _from!.width,
                      height: _from!.height,
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: tileWords,
                          child: ExcludeSemantics(
                            child: WordTile(item: item, onTap: () {}),
                          ),
                        ),
                      ),
                    ),
                  if (shown > 0)
                    Positioned.fill(
                      child: Opacity(
                        opacity: shown,
                        child: IgnorePointer(
                          ignoring: t < 1 || _closing,
                          child: AnimatedSwitcher(
                            duration: context.motion(
                              const Duration(milliseconds: 220),
                            ),
                            switchInCurve: AppMotion.settle,
                            switchOutCurve: AppMotion.curve,
                            child: FocusPlate(
                              key: ValueKey(at),
                              item: item,
                              help: widget.help,
                              expressions: widget.expressions,
                              place: (at: at, of: _order.length),
                              ready: t >= 1 || context.reduceMotion,
                              onClose: () => unawaited(_close()),
                              onStep: _step,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(radius),
                          border: Border.all(
                            color: glass.edge,
                            width: glass.edgeWidth,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// "Verben & Sätze": the group after the nouns, under a quiet chip of the
/// articles' kind.
class _OthersChip extends StatelessWidget {
  const _OthersChip({required this.help});

  final bool help;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.xs,
      runSpacing: 2,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.sm + 1,
            vertical: 3,
          ),
          decoration: ShapeDecoration(
            color: glass.fill,
            shape: const StadiumBorder(),
          ),
          foregroundDecoration: ShapeDecoration(
            shape: StadiumBorder(
              side: BorderSide(color: glass.edge, width: Hairline.state),
            ),
          ),
          child: GermanText(
            WordsStepView.others,
            style: context.text.labelMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
        if (help) const HelpLine(WordsStepView.othersEn),
      ],
    );
  }
}

/// A word's tile: soft glass with a hairline edge, its article chip and the
/// word, text first; once opened, its drawing, finished and small, in its
/// corner.
class WordTile extends StatelessWidget {
  const WordTile({
    super.key,
    required this.item,
    required this.onTap,
    this.opened = false,
    this.hidden = false,
  });

  final PlateItem item;
  final VoidCallback onTap;

  /// It has been opened in this visit: its drawing in the corner.
  final bool opened;

  /// Its plate is open over it: the tile itself is the plate now.
  final bool hidden;

  static const radius = 16.0;
  static const least = 56.0;

  /// The corner drawing's size.
  static const corner = 26.0;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    final drawn = opened && WordDrawings.knows(item.drawing);
    return Semantics(
      button: true,
      attributedLabel: german(item.full),
      attributedHint: german('Öffnen'),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        child: Opacity(
          opacity: hidden ? 0 : 1,
          child: Container(
            constraints: const BoxConstraints(minHeight: least),
            padding: EdgeInsets.fromLTRB(
              Space.md - 2,
              Space.sm + 2,
              drawn ? corner + Space.sm + 4 : Space.md - 2,
              Space.sm + 2,
            ),
            decoration: BoxDecoration(
              color: glass.fill,
              borderRadius: BorderRadius.circular(radius),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: glass.edge, width: glass.edgeWidth),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  // The word first, its article chip after it (under it, if
                  // the tile is too narrow for both).
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: Space.sm,
                    runSpacing: Space.xs,
                    children: [
                      GermanText(
                        item.lemma,
                        style: context.text.titleMedium?.copyWith(
                          color: context.colors.onSurface,
                        ),
                      ),
                      if (item.article case final article?)
                        ArticleChip(article),
                    ],
                  ),
                ),
                if (drawn)
                  Positioned(
                    top: -2,
                    right: -(corner + Space.sm),
                    width: corner,
                    height: corner,
                    child: WordDrawingView(
                      drawing: item.drawing,
                      stroke: 1.1,
                      color: context.colors.primary.withValues(alpha: 0.62),
                    ),
                  )
                else if (opened)
                  // Seen, with no drawing (an expression): a quiet dot.
                  Positioned(
                    top: 2,
                    right: -(Space.sm + 2),
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: context.colors.primary.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A word in focus, on its plate: its drawing draws itself stroke by stroke
/// as a hand would, then what it means fades in (with its plural, or the
/// line of the dialogue that uses it). Picture before translation, so the
/// learner guesses first. An expression shows its example, then its
/// meaning. "×", ‹ ›.
///
/// A word can be heard (3.11, 2026-12-17): a speaker in the top-right
/// corner, opposite "×" ("Anhören"), or a tap on the word itself, plays it
/// with its article, in its recording ([PlateItem.clip]) or, for a word
/// without one, in the phone's German voice; while it plays its drawing
/// pulses faintly, and a second tap stops it. Without either the speaker
/// isn't there. Stepping to another word, or closing, stops it.
class FocusPlate extends StatefulWidget {
  const FocusPlate({
    super.key,
    required this.item,
    required this.help,
    required this.expressions,
    required this.place,
    required this.ready,
    required this.onClose,
    required this.onStep,
  });

  final PlateItem item;
  final bool help, expressions;

  /// Where the item is among the tiles.
  final ({int at, int of}) place;

  /// The plate is open (grown): the drawing may draw.
  final bool ready;
  final VoidCallback onClose;
  final ValueChanged<int> onStep;

  /// Growing out of the tile, and back.
  static const grow = Duration(milliseconds: 440);
  static const shrink = Duration(milliseconds: 360);

  /// A beat between the drawing and the meaning.
  static const beat = Duration(milliseconds: 260);

  /// How long the meaning takes to fade in.
  static const meaningIn = Duration(milliseconds: 460);

  static const radius = 28.0;

  /// The speaker's label for a screen reader.
  static const hear = 'Anhören';

  /// One faint pulse of the drawing while the word plays.
  static const pulse = Duration(milliseconds: 620);

  /// Whether [item] can be heard on this phone.
  static bool hearable(PlateItem item) =>
      item.heard && (item.clip != null || UnitSound.current.canSay);

  /// Whether [item] is what plays now.
  static bool playing(PlateItem item) {
    final now = UnitSound.current.playing.value;
    return now != null && (now == item.clip || now == item.full);
  }

  /// Stops [item] if it is what plays (and nothing else).
  static void hush(PlateItem item) {
    if (playing(item)) unawaited(UnitSound.current.stop());
  }

  /// The drawing's box on the plate.
  static const drawingSide = 136.0;
  static const drawingSideLarge = 96.0;

  /// Where the plate sits in [area]: in the middle, a little up; as wide as
  /// the page allows (with its margins), as tall as it needs.
  static Rect rectIn(
    Rect area, {
    required bool expressions,
    required bool drawing,
    double textScale = 1,
  }) {
    final width = math.min(area.width - 2 * Space.lg, 420.0);
    // Its words' share grows with the learner's text (the drawing and the
    // bars keep their size), up to the page.
    final words = expressions ? 200.0 : 160.0;
    final wanted =
        (expressions ? 330.0 : 430.0) + words * math.max(0, textScale - 1);
    final height = math.min(area.height - 2 * Space.sm, wanted);
    return Rect.fromCenter(
      center: Offset(
        area.center.dx,
        area.top + math.max(height / 2 + Space.sm, area.height * 0.46),
      ),
      width: math.max(0, width),
      height: math.max(0, height),
    );
  }

  @override
  State<FocusPlate> createState() => _FocusPlateState();
}

class _FocusPlateState extends State<FocusPlate> with TickerProviderStateMixin {
  late final bool _drawn =
      !widget.expressions && WordDrawings.knows(widget.item.drawing);
  late final _draw = AnimationController(
    vsync: this,
    duration: WordDrawings.drawTime(widget.item.drawing),
  );
  late final _meaning = AnimationController(
    vsync: this,
    duration: FocusPlate.meaningIn,
  );
  bool _begun = false;
  Timer? _beat;

  /// The drawing's faint pulse while the word plays.
  late final _pulse = AnimationController(
    vsync: this,
    duration: FocusPlate.pulse,
  );
  final _sound = UnitSound.current;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _sound.playing.addListener(_soundChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(FocusPlate old) {
    super.didUpdateWidget(old);
    _begin();
  }

  void _soundChanged() {
    final now = FocusPlate.playing(widget.item);
    if (now == _playing || !mounted) return;
    setState(() => _playing = now);
    if (now && !context.reduceMotion) {
      unawaited(_pulse.repeat(reverse: true));
    } else {
      _pulse.stop();
      unawaited(
        _pulse.animateTo(0, duration: const Duration(milliseconds: 200)),
      );
    }
  }

  /// The speaker, or the word, tapped: it plays; a second tap stops it.
  void _hear() {
    final item = widget.item;
    if (!FocusPlate.hearable(item)) return;
    HapticFeedback.selectionClick();
    if (FocusPlate.playing(item)) {
      unawaited(_sound.stop());
    } else if (item.clip case final clip?) {
      unawaited(_sound.play(clip));
    } else {
      unawaited(_sound.say(item.full));
    }
  }

  void _begin() {
    if (_begun || !widget.ready) return;
    _begun = true;
    if (context.reduceMotion) {
      _draw.value = 1;
      _meaning.value = 1;
      return;
    }
    if (_drawn) {
      unawaited(
        _draw.forward().whenComplete(() {
          if (!mounted) return;
          _beat = Timer(FocusPlate.beat, () {
            if (mounted) unawaited(_meaning.forward());
          });
        }),
      );
    } else {
      _beat = Timer(FocusPlate.beat, () {
        if (mounted) unawaited(_meaning.forward());
      });
    }
  }

  @override
  void dispose() {
    _sound.playing.removeListener(_soundChanged);
    // Gone with the page (or the training): its word stops with it.
    FocusPlate.hush(widget.item);
    _beat?.cancel();
    _draw.dispose();
    _meaning.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final (:at, :of) = widget.place;
    final hearable = FocusPlate.hearable(item);
    final muted = context.colors.onSurfaceVariant;
    final meaning = Text(
      item.meaning,
      textAlign: TextAlign.center,
      style: context.text.titleMedium?.copyWith(color: context.colors.primary),
    );
    final Widget more = switch (item) {
      PlateItem(:final plural?) => Text(
        // "Plural" is the same word in both languages.
        'Plural: die $plural',
        textAlign: TextAlign.center,
        style: context.text.bodySmall?.copyWith(color: muted),
      ),
      PlateItem(:final example?) => Column(
        children: [
          GermanText(
            '„$example“',
            textAlign: TextAlign.center,
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurface,
              fontStyle: FontStyle.italic,
            ),
          ),
          if (widget.help && item.exampleEn != null)
            HelpLine(item.exampleEn!, textAlign: TextAlign.center),
        ],
      ),
      _ => const SizedBox.shrink(),
    };
    // An expression: its example first, then what it means.
    final first = widget.expressions ? more : meaning;
    final second = widget.expressions ? meaning : more;
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      attributedLabel: german(item.full),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: OrbSize.minTapTarget,
            child: Row(
              children: [
                Semantics(
                  button: true,
                  attributedLabel: german('Schließen'),
                  excludeSemantics: true,
                  onTap: widget.onClose,
                  child: IconButton(
                    onPressed: widget.onClose,
                    color: muted,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
                const Spacer(),
                if (hearable)
                  Semantics(
                    button: true,
                    selected: _playing,
                    attributedLabel: german(FocusPlate.hear),
                    excludeSemantics: true,
                    onTap: _hear,
                    child: IconButton(
                      key: const ValueKey('plate-hear'),
                      onPressed: _hear,
                      color: _playing ? context.colors.primary : muted,
                      icon: Icon(
                        _playing
                            ? Icons.volume_up_rounded
                            : Icons.volume_up_outlined,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Centred between the bars when it's shorter than the plate (an
          // expression, a word without a drawing); scrolling at large text.
          Expanded(
            child: LayoutBuilder(
              builder: (context, area) => SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: area.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_drawn)
                        SizedBox.square(
                          // At large text the words need the room.
                          dimension: WordsStepView.oneColumn(context)
                              ? FocusPlate.drawingSideLarge
                              : FocusPlate.drawingSide,
                          child: FadeTransition(
                            key: const ValueKey('plate-pulse'),
                            // Faintly, while the word plays.
                            opacity: Tween(begin: 1.0, end: 0.62).animate(
                              CurvedAnimation(
                                parent: _pulse,
                                curve: AppMotion.settle,
                              ),
                            ),
                            child: WordDrawingView(
                              drawing: item.drawing,
                              progress: _draw,
                              stroke: 1.6,
                            ),
                          ),
                        ),
                      SizedBox(height: _drawn ? Space.sm : Space.md),
                      GestureDetector(
                        // The word itself plays too (the speaker is the
                        // screen reader's way).
                        onTap: hearable ? _hear : null,
                        behavior: HitTestBehavior.opaque,
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: Space.sm,
                          children: [
                            if (item.article case final article?)
                              ArticleChip(article),
                            GermanText(
                              item.lemma,
                              textAlign: TextAlign.center,
                              style: context.text.headlineSmall?.copyWith(
                                color: context.colors.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: Space.md),
                      FadeTransition(
                        opacity: CurvedAnimation(
                          parent: _meaning,
                          curve: const Interval(
                            0,
                            0.6,
                            curve: AppMotion.settle,
                          ),
                        ),
                        child: first,
                      ),
                      const SizedBox(height: Space.xs + 2),
                      FadeTransition(
                        opacity: CurvedAnimation(
                          parent: _meaning,
                          curve: const Interval(
                            0.35,
                            1,
                            curve: AppMotion.settle,
                          ),
                        ),
                        child: second,
                      ),
                      const SizedBox(height: Space.md),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            height: OrbSize.minTapTarget + Space.xs,
            child: Row(
              children: [
                _StepButton(
                  icon: Icons.chevron_left_rounded,
                  label: 'Vorheriges',
                  onPressed: at > 0 ? () => widget.onStep(-1) : null,
                ),
                Expanded(
                  child: Text(
                    '${at + 1} von $of',
                    textAlign: TextAlign.center,
                    style: context.text.labelMedium?.copyWith(color: muted),
                  ),
                ),
                _StepButton(
                  icon: Icons.chevron_right_rounded,
                  label: 'Nächstes',
                  onPressed: at + 1 < of ? () => widget.onStep(1) : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    attributedLabel: german(label),
    excludeSemantics: true,
    onTap: onPressed,
    child: IconButton(
      onPressed: onPressed,
      color: context.colors.primary,
      icon: Icon(icon),
    ),
  );
}
