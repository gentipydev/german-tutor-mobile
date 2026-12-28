import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../course/unit_clips.dart';
import '../../course/unit_sound.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../answer_chip.dart';
import '../edge_fade.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';
import 'step_cues.dart';
import 'step_swipe.dart';
import 'topic_parts.dart';
import 'word_drawings.dart';
import 'word_field.dart';
import 'word_sort.dart';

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

/// Wörter (round 2, 2026-12-16; the field since 2026-12-27), and a preparation's
/// Ausdrücke.
///
/// The words come as a pile in the middle of the page, turned this way and
/// that, and sort themselves: der, die and das light up one after the other,
/// large, and the words of each turn its colour and glide to it ([WordSort]
/// says how). Then they rest there, der, die and das side by side, each word a
/// small card in its article's colour, and "Verben & Sätze" under them
/// ([WordField] says where). No card has its article on it: it stands over
/// them. A finger that touches the page before that sends them all home.
///
/// A tap grows the card into a [FocusPlate] (the topic card's opening motion,
/// smaller): the word's line drawing draws itself stroke by stroke as a hand
/// would, then its meaning fades in (with the plural for a noun, or the
/// dialogue's line for a verb or phrase), so the learner guesses first. ‹ ›
/// step to the neighbouring word without closing; a tap outside, "×", a swipe
/// down or back shrink it back into its card.
///
/// An opened word keeps its drawing on its card, finished and small, so the
/// field fills with pictures as the learner explores; once all are opened, the
/// groups' lights answer, one after the other. With reduce motion nothing sorts
/// itself, grows or draws in: everything is there at once (as for a screen
/// reader, which reads group by group).
///
/// The way on ([StepOn]) comes as the last word lands, and stands under the
/// field, never over it; while a word's plate is open it fades with the field
/// and takes no tap.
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

  /// The words in their groups, as the page shows them: der, die, das (each
  /// as it comes in the content), then the rest; an expressions step is one
  /// group with no head.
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

  /// Whether the learner's text is so large that the words need the room.
  static bool largeText(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) > 16 * 1.3;

  @override
  State<WordsStepView> createState() => _WordsStepViewState();
}

class _WordsStepViewState extends State<WordsStepView>
    with TickerProviderStateMixin {
  late final List<({String? article, List<PlateItem> items})> _groups =
      WordsStepView.groupsOf(widget.items, expressions: widget.expressions);

  /// Every word in the page's order: the plate steps through them so.
  late final List<PlateItem> _order = [for (final g in _groups) ...g.items];

  // How they come.
  late final _times = SortTimes([
    for (final (g, group) in _groups.indexed)
      for (final _ in group.items) g,
  ]);
  late final _comes = AnimationController(vsync: this, duration: _times.length)
    ..addListener(_came);

  /// Runs once a finger was there before they were all in their places.
  late final _hurries = AnimationController(
    vsync: this,
    duration: SortTimes.home,
  )..addListener(_came);
  late final _moves = Listenable.merge([_comes, _hurries]);

  /// The last of them has as good as landed.
  bool _landed = false;

  // Where they are, made for one window and text size.
  (Size, TextScaler)? _laidFor;
  late WordField _field;
  late WordSort _sort;

  late final _grow = AnimationController(
    vsync: this,
    duration: FocusPlate.grow,
  );
  late final _grown = CurvedAnimation(parent: _grow, curve: AppMotion.settle);

  /// All of them were opened: the groups' lights answer, one after the other.
  late final _answers = AnimationController(
    vsync: this,
    duration: AppMotion.wave,
  );
  final _scroll = ScrollController();

  /// The word open in the plate (its place in [_order]).
  int? _at;

  /// Where its card was as the plate grew out of it, or is as it goes back.
  Rect? _from;
  bool _closing = false, _begun = false, _lit = false;

  /// The words opened in this visit: each keeps its drawing on its card.
  final _opened = <int>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(WordsStepView old) {
    super.didUpdateWidget(old);
    _begin();
  }

  /// The words come the first time the step can be seen.
  void _begin() {
    if (_begun || !widget.cues.comes) return;
    _begun = true;
    if (context.reduceMotion ||
        widget.cues.entered ||
        MediaQuery.accessibleNavigationOf(context)) {
      _landed = true;
      _comes.value = 1;
    } else {
      unawaited(_comes.forward());
    }
    widget.cues.onEntered();
  }

  double get _now => _comes.value * _times.length.inMilliseconds;

  void _came() {
    if (_landed || _now < _times.landed && !_hurries.isCompleted) return;
    setState(() => _landed = true);
  }

  /// A finger touches the page: whatever is still on its way goes home.
  void _hurry() {
    if (!_begun || _comes.isCompleted || !_hurries.isDismissed) return;
    _comes.stop();
    unawaited(_hurries.forward());
  }

  /// How far they have been hurried home.
  double get _hurried => AppMotion.settle.transform(_hurries.value);

  WordPose _poseOf(int i) => _comes.isCompleted
      ? _sort.homeOf(i)
      : WordPose.lerp(_sort.poseOf(i, _now), _sort.homeOf(i), _hurried);

  /// How much of something is there: by its time [then], or more, the further
  /// they have been hurried home.
  double _byNow(double then) => then + (1 - then) * _hurried;

  @override
  void dispose() {
    widget.cues.back?.remove(_backPressed);
    _comes.dispose();
    _hurries.dispose();
    _grown.dispose();
    _grow.dispose();
    _answers.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _lay(BuildContext context, Size window) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_laidFor == (window, scaler)) return;
    _laidFor = (window, scaler);
    final text = context.text;
    _field = WordField.of(
      groups: [
        for (final group in _groups)
          (
            article: group.article,
            words: [for (final i in group.items) i.lemma],
          ),
      ],
      heads: [
        for (final group in _groups)
          widget.expressions
              ? Size.zero
              : _Head.sizeOf(context, group.article, help: widget.help),
      ],
      window: window,
      style: (size) => WordTile.styleOf(text, size),
      scaler: scaler,
      pictures: !widget.expressions,
    );
    // (They lie under der, die and das, so that each can be seen as it lights
    // up.)
    final under = [
      0.0,
      if (_field.beside)
        for (final (g, group) in _groups.indexed)
          if (group.article != null) _field.heads[g].bottom,
    ].reduce(math.max);
    _sort = WordSort(
      times: _times,
      homes: _field.cards,
      window: Rect.fromLTRB(0, under, window.width, window.height),
      seed: WordSort.seedOf([for (final item in _order) item.lemma]),
    );
  }

  double get _scrolled => _scroll.hasClients ? _scroll.offset : 0;

  /// Where card [i] is now, as the page has it.
  Rect _placeOf(int i) {
    final home = _field.cards[i], pose = _poseOf(i);
    return Rect.fromCenter(
      center: pose.centre.translate(0, -_scrolled),
      width: home.width * pose.scale,
      height: home.height * pose.scale,
    );
  }

  // ---- The plate ----------------------------------------------------------------

  void _open(int i) {
    if (_at != null || !widget.cues.active) return;
    HapticFeedback.selectionClick();
    setState(() {
      _at = i;
      _from = _placeOf(i);
      _closing = false;
      _opened.add(i);
    });
    widget.cues.onModal?.call(true);
    widget.cues.back?.add(_backPressed);
    if (context.reduceMotion) {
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

  /// ‹ › (or a fling on the plate): the neighbouring word, without closing.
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

  /// Back into its card (the one shown now, brought into view first).
  Future<void> _close() async {
    final at = _at;
    if (at == null || _closing) return;
    FocusPlate.hush(_order[at]);
    _bringIn(at);
    setState(() {
      _closing = true;
      _from = _placeOf(at);
    });
    if (context.reduceMotion) {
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
      _lit = true;
      if (!context.reduceMotion) unawaited(_answers.forward(from: 0));
    }
  }

  /// (Where the field is longer than its window.)
  void _bringIn(int i) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position, home = _field.cards[i];
    if (home.top >= position.pixels &&
        home.bottom <= position.pixels + position.viewportDimension) {
      return;
    }
    _scroll.jumpTo(
      (home.center.dy - position.viewportDimension / 2).clamp(
        0,
        position.maxScrollExtent,
      ),
    );
  }

  // ---- The page -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final hint = widget.expressions
        ? WordsStepView.expressionsHint
        : WordsStepView.hint;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _hurry(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StepHeading(
            widget.expressions ? 'Ausdrücke' : 'Wörter',
            english: widget.expressions ? 'Expressions' : 'Words',
            help: widget.help,
          ),
          // (What to do with them, once they lie still.)
          AnimatedOpacity(
            opacity: _landed ? 1 : 0,
            duration: context.motion(AppMotion.enter),
            curve: AppMotion.settle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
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
          ),
          Expanded(
            child: Stack(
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
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                _lay(context, constraints.biggest);
                                return _words(context);
                              },
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: Space.md),
                            child: Center(
                              child: StepOn(
                                shown: _landed,
                                onNext: widget.cues.onNext,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_at != null) ...[
                  // A tap outside closes it (where the way on is, too).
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
      ),
    );
  }

  /// The field: the groups' lights, and over them their heads and the words.
  Widget _words(BuildContext context) {
    final field = _field, window = _laidFor!.$1;
    // (Longer than its window: it scrolls, and fades out where it goes on.)
    final long = field.size.height > window.height;
    final words = SingleChildScrollView(
      controller: _scroll,
      clipBehavior: long ? Clip.hardEdge : Clip.none,
      child: SizedBox.fromSize(
        size: field.size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (!widget.expressions)
              for (final (g, group) in _groups.indexed)
                _headAt(context, g, group.article),
            Positioned.fill(child: _cards(context)),
          ],
        ),
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // (Part of the page, not of what scrolls: never cut off.)
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: GroupLights(
                  moves: Listenable.merge([_moves, _scroll, _answers]),
                  lights: field.lights,
                  colors: [
                    for (final group in _groups)
                      if (group.article case final article?)
                        context.tutorColors.ofArticle(article).fill
                      else
                        // (No article's colour: green would be das.)
                        context.colors.primary.withValues(alpha: 0.55),
                  ],
                  alpha: context.colors.brightness == Brightness.dark
                      ? 0.42
                      : 0.30,
                  brightness: _brightnessOf,
                  scrolled: () => _scrolled,
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(child: long ? EdgeFade(child: words) : words),
      ],
    );
  }

  /// How bright the light behind group [g] is. (Without an article it has none,
  /// but answers with the others.)
  double _brightnessOf(int g) {
    final own = _groups[g].article == null
        ? 0.0
        : _comes.isCompleted
        ? 1.0
        : _byNow(_times.lightOf(g, _now));
    final answer = SortTimes.part(_answers.value, g * 0.16, 0.52);
    return own + math.sin(math.pi * answer);
  }

  /// The words, those on their way over those that lie there.
  Widget _cards(BuildContext context) {
    final cards = [
      for (var i = 0; i < _order.length; i++) _card(context, i, _order[i]),
    ];
    return AnimatedBuilder(
      animation: _moves,
      builder: (context, _) => Stack(
        clipBehavior: Clip.none,
        children: [for (final i in _times.stackedAt(_now)) cards[i]],
      ),
    );
  }

  /// (A screen reader goes from group to group, not from row to row.)
  static OrdinalSortKey _reads(int g, int place) =>
      OrdinalSortKey(g * 100.0 + place);

  Widget _headAt(BuildContext context, int g, String? article) =>
      Positioned.fromRect(
        rect: _field.heads[g],
        child: AnimatedBuilder(
          animation: _moves,
          builder: (context, child) {
            final t = _comes.isCompleted ? 1.0 : _byNow(_times.headOf(g, _now));
            return Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, 10 * (1 - t)),
                child: Transform.scale(scale: 0.86 + 0.14 * t, child: child),
              ),
            );
          },
          child: Semantics(
            header: true,
            sortKey: _reads(g, 0),
            child: _Head(article, help: widget.help),
          ),
        ),
      );

  Widget _card(BuildContext context, int i, PlateItem item) =>
      Positioned.fromRect(
        key: ValueKey('word $i'),
        rect: _field.cards[i],
        child: AnimatedBuilder(
          animation: _moves,
          builder: (context, _) {
            final pose = _poseOf(i);
            final way = pose.centre - _field.cards[i].center;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.translationValues(way.dx, way.dy, 0)
                ..rotateZ(pose.turn)
                ..scaleByDouble(pose.scale, pose.scale, 1, 1),
              child: FadeTransition(
                opacity: AlwaysStoppedAnimation(pose.shown),
                child: WordTile(
                  item: item,
                  size: _field.text,
                  tint: pose.tint,
                  lift: pose.lift,
                  opened: _opened.contains(i),
                  hidden: _at == i,
                  sortKey: _reads(_times.groups[i], i + 1),
                  onTap: () => _open(i),
                ),
              ),
            );
          },
        ),
      );

  /// The plate on its way out of its card (or back), or there: in the room the
  /// field has with its foot (the page less its bottom margin).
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
      final card = WordTile.colorsFor(context, item.article);
      // The plate's words come in over the last of its growing, and go
      // first as it shrinks.
      final shown = _closing
          ? ((t - 0.55) / 0.45).clamp(0.0, 1.0)
          : ((t - 0.6) / 0.4).clamp(0.0, 1.0);
      final cardWords = (1 - t / 0.3).clamp(0.0, 1.0);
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
              // (Out of its article's colour into the page's light.)
              color: Color.lerp(card.fill, solidGlass(context), t),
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
                  if (cardWords > 0)
                    Positioned.fromRect(
                      rect: Rect.fromCenter(
                        center: rect.size.center(Offset.zero),
                        width: from.width,
                        height: from.height,
                      ),
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: cardWords,
                          child: ExcludeSemantics(
                            child: WordTile(
                              item: item,
                              size: _field.text,
                              opened: _closing,
                              bare: true,
                              onTap: () {},
                            ),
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
                            color: Color.lerp(card.edge, glass.edge, t)!,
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

/// The head of a group of words: der, die or das, large, in its own colour; the
/// rest are "Verben & Sätze", quiet.
class _Head extends StatelessWidget {
  const _Head(this.article, {required this.help});

  final String? article;
  final bool help;

  static TextStyle _article(BuildContext context) => context
      .text
      .headlineMedium!
      .copyWith(fontSize: 32, height: 1.2, letterSpacing: -0.2);

  static TextStyle _others(BuildContext context) => context.text.labelLarge!
      .copyWith(color: context.colors.onSurfaceVariant, height: 1.4);

  /// The room it needs.
  static Size sizeOf(
    BuildContext context,
    String? article, {
    required bool help,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    if (article != null) {
      return WordField.measure(article, _article(context), scaler: scaler);
    }
    final de = WordField.measure(
      WordsStepView.others,
      _others(context),
      scaler: scaler,
    );
    if (!help) return de;
    final en = WordField.measure(
      WordsStepView.othersEn,
      // (As its HelpLine.)
      context.text.bodySmall!,
      scaler: scaler,
    );
    return Size(math.max(de.width, en.width), de.height + en.height);
  }

  @override
  Widget build(BuildContext context) => switch (article) {
    final article? => GermanText(
      article,
      textAlign: TextAlign.center,
      style: _article(context)
          .copyWith(color: context.tutorColors.ofArticle(article).edge),
    ),
    null => Column(
      children: [
        GermanText(WordsStepView.others, style: _others(context)),
        if (help) const HelpLine(WordsStepView.othersEn),
      ],
    ),
  };
}

/// The light behind each group: its article's colour, all around it, without an
/// edge. It is behind what can be seen of the group: where the words are
/// scrolled, none stays behind the page's title.
class GroupLights extends CustomPainter {
  GroupLights({
    required Listenable moves,
    required this.lights,
    required this.colors,
    required this.alpha,
    required this.brightness,
    required this.scrolled,
  }) : super(repaint: moves);

  final List<Rect> lights;
  final List<Color> colors;
  final double alpha;
  final double Function(int g) brightness;

  /// How far the words over them are scrolled.
  final ValueGetter<double> scrolled;

  static const _soft = 30.0;

  @override
  void paint(Canvas canvas, Size size) {
    final window = Offset.zero & size, up = Offset(0, -scrolled());
    for (final (g, light) in lights.indexed) {
      final bright = alpha * brightness(g);
      final seen = light.shift(up).intersect(window);
      if (bright <= 0 || seen.isEmpty) continue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(seen, const Radius.circular(_soft)),
        Paint()
          ..color = colors[g].withValues(
            alpha: colors[g].a * math.min(1, bright),
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _soft),
      );
    }
  }

  @override
  bool shouldRepaint(GroupLights old) => true;
}

/// A word on its card, in its article's colour; once opened, with its drawing
/// over it, finished and small. As it comes it has no colour yet ([tint]) and
/// is off the page ([lift]).
class WordTile extends StatelessWidget {
  const WordTile({
    super.key,
    required this.item,
    required this.size,
    required this.onTap,
    this.opened = false,
    this.hidden = false,
    this.bare = false,
    this.tint = 1,
    this.lift = 0,
    this.sortKey,
  });

  final PlateItem item;

  /// How large the word is set.
  final double size;
  final VoidCallback onTap;

  /// It has been opened in this visit: its drawing is on it.
  final bool opened;

  /// Its plate is open over it: the card itself is the plate now.
  final bool hidden;

  /// Its word and its drawing alone (what is under them is the plate's).
  final bool bare;
  final double tint, lift;

  /// Where a screen reader reads it.
  final SemanticsSortKey? sortKey;

  static const radius = 20.0;

  static TextStyle styleOf(TextTheme text, double size) =>
      text.titleMedium!.copyWith(fontSize: size, height: 1.25);

  /// A card of [article] (null: a verb's, a phrase's): how it is filled, its
  /// edge and its word.
  static ({Color fill, Color edge, Color ink}) colorsFor(
    BuildContext context,
    String? article,
  ) {
    final page = solidGlass(context);
    if (article == null) {
      final glass = AnswerChip.colorsFor(
        selected: false,
        scheme: context.colors,
      );
      return (fill: page, edge: glass.edge, ink: context.colors.onSurface);
    }
    final dark = context.colors.brightness == Brightness.dark;
    final own = context.tutorColors.ofArticle(article);
    return (
      fill: Color.alphaBlend(
        own.fill.withValues(alpha: dark ? 0.82 : 0.46),
        page,
      ),
      edge: own.edge.withValues(alpha: 0.34),
      ink: own.ink,
    );
  }

  @override
  Widget build(BuildContext context) {
    final plain = colorsFor(context, null);
    final own = colorsFor(context, item.article);
    final ink = Color.lerp(plain.ink, own.ink, tint)!;
    final drawn = opened && WordDrawings.knows(item.drawing);
    final dark = context.colors.brightness == Brightness.dark;
    final shape = BorderRadius.circular(radius);
    final word = Padding(
      padding: EdgeInsets.symmetric(horizontal: WordField.insideOf(size)),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (drawn) ...[
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: Space.sm, bottom: 2),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: WordDrawingView(
                    drawing: item.drawing,
                    stroke: 1.2,
                    color: ink.withValues(alpha: 0.72),
                  ),
                ),
              ),
            ),
          ],
          GermanText(
            item.lemma,
            textAlign: TextAlign.center,
            style: styleOf(context.text, size).copyWith(color: ink),
          ),
          if (drawn) const SizedBox(height: Space.sm),
        ],
      ),
    );
    if (bare) return word;
    return Semantics(
      container: true,
      button: true,
      attributedLabel: german(item.full),
      attributedHint: german('Öffnen'),
      excludeSemantics: true,
      sortKey: sortKey,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        child: Opacity(
          opacity: hidden ? 0 : 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color.lerp(plain.fill, own.fill, tint),
              borderRadius: shape,
              boxShadow: lift <= 0
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: (dark ? 0.34 : 0.10) * lift,
                        ),
                        blurRadius: 18 * lift,
                        offset: Offset(0, 7 * lift),
                      ),
                    ],
            ),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: shape,
                border: Border.all(
                  color: Color.lerp(plain.edge, own.edge, tint)!,
                  width: Hairline.shape,
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  word,
                  if (opened && !drawn)
                    // Seen, with no drawing (an expression): a quiet dot.
                    Positioned(
                      top: Space.sm + 2,
                      right: Space.sm + 2,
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
                          dimension: WordsStepView.largeText(context)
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
