import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../learner/learner_profile.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../topics/topic_models.dart';
import '../topics/topic_store.dart';
import '../widgets/answer_chip.dart';
import '../widgets/loose_columns.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/rise.dart';
import '../widgets/spoken_language.dart';
import '../widgets/topics/topic_card.dart';
import '../widgets/topics/topic_drawing.dart';
import '../widgets/topics/step_cues.dart';
import '../widgets/topics/topic_parts.dart';
import '../widgets/topics/training_view.dart';

/// The topics page ("Themen", 2026-12-15): short, text-only trainings for
/// everyday situations: Beim Bäcker, Beim Arzt, Dein Wochenende, Am
/// Bahnhof. No tutor here, no voice: the tutor page fades out as the page
/// fades in, and back the same way ([onClose]).
///
/// The topics are soft glass cards, loose in two columns (one with large
/// text), each with its fine line drawing, which draws itself as the page
/// opens; a done one shows the learner's best. A tap opens the training out
/// of its card: the card grows into the page and its drawing is carried to
/// the training's head, as the training comes up in it ([TrainingView]).
/// Leaving it, the page shrinks back into the card. With reduce motion
/// everything is in place at once.
///
/// Round 2 (2026-12-16): four topics for every level, A0 to C2. The
/// learner's own level comes first ([level], four cards); then "Andere
/// Stufen", the rest by level, one level at a time (the next one up to
/// start with). With a best of 80 % or more in all four of their level, a
/// quiet line suggests the next level's topics (their level itself stays in
/// the settings). A preparation's Fertig can take its topic to a call
/// ([onDiscuss]).
///
/// Back (the arrow, Android's back, a swipe from the left edge on iOS)
/// closes an open training first; otherwise it leaves the page.
///
/// From the tutor page's menu, its card has grown into the page
/// ([TopicsArrival.fromCard]): the page starts under that card's solid
/// glass ([coverOf]), which dissolves as the page comes in.
class TopicsScreen extends StatefulWidget {
  const TopicsScreen({
    super.key,
    required this.store,
    required this.onClose,
    this.level,
    this.tutorName,
    this.onDiscuss,
    this.random,
    this.firstStep = 0,
    this.arrival = TopicsArrival.fade,
  });

  final TopicStore store;

  /// The learner's level (A1 while it isn't known; "C1+" is C1).
  final CefrLevel? level;

  /// Who "Diskutier es live mit …" names.
  final String? tutorName;

  /// "Diskutier es live mit {tutor}": the page goes, and a call with this
  /// topic starts. Null: no such button.
  final ValueChanged<Topic>? onDiscuss;

  /// How the page comes in.
  final TopicsArrival arrival;

  /// The page leaves: back to the tutor page.
  final VoidCallback onClose;

  /// The trainings' draws (tests give a fixed one).
  final math.Random? random;

  /// Tests only: the step a training starts at.
  @visibleForTesting
  final int firstStep;

  static const heading = 'Themen';
  static const headingEn = 'Topics';
  static const subtitle = 'Kurze Trainings für den Alltag';
  static const subtitleEn = 'Short practice for everyday life';

  static String ownLevel(TopicLevel level) => 'Deine Stufe · ${level.code}';
  static const ownLevelEn = 'Your level';
  static const otherLevels = 'Andere Stufen';
  static const otherLevelsEn = 'Other levels';
  static const noneYet = 'Für diese Stufe gibt es noch keine Themen.';

  /// The quiet line once all four of their level have a best of 80 % or
  /// more.
  static const nextLevelLine = 'Alle vier Themen mit 80\u00a0% oder mehr.';
  static const nextLevelLineEn = 'All four topics at 80\u00a0% or more.';
  static String nextLevelButton(TopicLevel level) => 'Weiter mit ${level.code}';

  /// A best this good, in all four, suggests the next level.
  static const nextLevelShare = 0.8;

  /// How long the card takes to grow into the page, and to shrink back.
  static const grow = Duration(milliseconds: 520);
  static const shrink = Duration(milliseconds: 420);

  /// How long the drawings take to draw themselves as the page opens.
  static const drawing = Duration(milliseconds: 1600);

  /// How long the menu card's cover takes to dissolve.
  static const uncover = Duration(milliseconds: 380);

  /// A card's glass made solid over the wash: what a card growing into the
  /// page fills it with.
  static Color coverOf(BuildContext context) => solidGlass(context);

  @override
  State<TopicsScreen> createState() => _TopicsScreenState();
}

/// How the topics page comes in.
enum TopicsArrival {
  /// The gate fades it in.
  fade,

  /// Out of the tutor page's menu card, grown to fill the screen: the page
  /// starts under the card's cover, which dissolves.
  fromCard,
}

class _TopicsScreenState extends State<TopicsScreen>
    with TickerProviderStateMixin {
  /// A swipe from the left edge on iOS: how wide the edge, how far.
  static const _edge = 20.0;
  static const _edgeSwipe = 60.0;

  late final _headIn = AnimationController(
    vsync: this,
    duration: AppMotion.enter,
  );
  late final _cardsIn = AnimationController(
    vsync: this,
    duration: RiseIn.total(4),
  );
  late final _drawn = AnimationController(
    vsync: this,
    duration: TopicsScreen.drawing,
  );

  /// "Andere Stufen": its cards come in and draw themselves as a level is
  /// picked.
  late final _otherIn = AnimationController(
    vsync: this,
    duration: RiseIn.total(4),
  );
  late final _otherDrawn = AnimationController(
    vsync: this,
    duration: TopicsScreen.drawing,
  );
  TopicLevel? _other;
  final _otherKey = GlobalKey(debugLabel: 'other levels');

  /// The opening training is on the page (the card has grown far enough
  /// to show it): its first step's entrance may play.
  final _trainingShown = ValueNotifier<bool>(false);
  static const _showsAt = 0.6;

  /// Back inside the open training: a word's plate closes first.
  final _inner = InnerBack();

  /// The open visit's draws (tests give a fixed one).
  math.Random? _visitRandom;
  late final _grow = AnimationController(
    vsync: this,
    duration: TopicsScreen.grow,
  );
  late final _grown = CurvedAnimation(parent: _grow, curve: AppMotion.settle);

  /// The menu card's cover, still over the page (1) until it dissolves.
  late final _cover = AnimationController(
    vsync: this,
    duration: TopicsScreen.uncover,
    value: widget.arrival == TopicsArrival.fromCard ? 1 : 0,
  );

  final _stack = GlobalKey(debugLabel: 'topics page');
  final _cards = <String, GlobalKey>{};
  final _drawings = <String, GlobalKey>{};
  final _header = GlobalKey(debugLabel: 'training drawing');

  Topic? _open;
  int _visit = 0;

  /// The steps this visit opened with: kept for the whole visit, whatever
  /// the store reads behind it (only the kept words follow the store).
  TopicDetail? _visitDetail;
  Rect? _from, _fromDrawing, _toDrawing;
  bool _closing = false, _leaving = false, _begun = false;
  double _swipe = 0;
  final _timers = <Timer>[];

  TopicStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    // Grown: the training shows its own drawing (the carried one is gone).
    _grow.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) setState(() {});
    });
    _grow.addListener(() {
      if (!_closing && _grow.value >= _showsAt) _trainingShown.value = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_store.load());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_begun) return;
    _begun = true;
    if (context.reduceMotion) {
      _headIn.value = 1;
      _cardsIn.value = 1;
      _drawn.value = 1;
      _otherIn.value = 1;
      _otherDrawn.value = 1;
      _cover.value = 0;
      return;
    }
    if (_cover.value > 0) {
      unawaited(_cover.animateBack(0, curve: AppMotion.curve));
    }
    unawaited(_headIn.forward());
    _after(const Duration(milliseconds: 120), () => _cardsIn.forward());
    _after(const Duration(milliseconds: 220), () => _drawn.forward());
    _after(const Duration(milliseconds: 360), () => _otherIn.forward());
    _after(const Duration(milliseconds: 460), () => _otherDrawn.forward());
  }

  void _after(Duration d, VoidCallback run) {
    _timers.add(
      Timer(d, () {
        if (mounted) run();
      }),
    );
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _headIn.dispose();
    _cardsIn.dispose();
    _cover.dispose();
    _drawn.dispose();
    _otherIn.dispose();
    _otherDrawn.dispose();
    _trainingShown.dispose();
    _grown.dispose();
    _grow.dispose();
    super.dispose();
  }

  GlobalKey _cardKey(String id) =>
      _cards.putIfAbsent(id, () => GlobalKey(debugLabel: 'card $id'));
  GlobalKey _drawingKey(String id) =>
      _drawings.putIfAbsent(id, () => GlobalKey(debugLabel: 'drawing $id'));

  /// Where [key]'s widget is on the page.
  Rect? _rectOf(GlobalKey? key) {
    final box = key?.currentContext?.findRenderObject() as RenderBox?;
    final page = _stack.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || page == null || !box.hasSize || !box.attached) {
      return null;
    }
    return page.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
  }

  // ---- Opening and closing a training ----------------------------------------

  void _openTopic(Topic topic) {
    if (_open != null || _leaving) return;
    _from = _rectOf(_cards[topic.id]);
    _fromDrawing = _rectOf(_drawings[topic.id]);
    unawaited(_store.open(topic.id));
    final seeded = widget.random;
    setState(() {
      _open = topic;
      _visit++;
      _visitDetail = null;
      _visitRandom = seeded == null
          ? null
          : math.Random(seeded.nextInt(1 << 30));
      _closing = false;
      _toDrawing = null;
    });
    _trainingShown.value = context.reduceMotion || _from == null;
    if (context.reduceMotion || _from == null) {
      _grow.value = 1;
      return;
    }
    _grow.value = 0;
    // Where the training puts its drawing, once it's laid out under the card.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _toDrawing = _rectOf(_header));
    });
    unawaited(_grow.forward());
  }

  Future<void> _closeTopic() async {
    if (_open == null || _closing) return;
    setState(() => _closing = true);
    if (context.reduceMotion || _from == null) {
      _grow.value = 0;
    } else {
      // The card may sit elsewhere now (a new best on it, the text size).
      _from = _rectOf(_cards[_open!.id]) ?? _from;
      _fromDrawing = _rectOf(_drawings[_open!.id]) ?? _fromDrawing;
      _toDrawing = _rectOf(_header) ?? _toDrawing;
      try {
        await _grow
            .animateBack(0, duration: TopicsScreen.shrink, curve: Curves.linear)
            .orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _open = null;
      _closing = false;
    });
  }

  /// Back: what's open on a training's step (a word's plate) closes first,
  /// then the training; else the page leaves.
  void _back() {
    if (_leaving) return;
    if (_open != null) {
      if (!_closing && _inner.pop()) return;
      unawaited(_closeTopic());
      return;
    }
    setState(() => _leaving = true);
    widget.onClose();
  }

  // ---- The page --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final page = SafeArea(
      child: Stack(
        key: _stack,
        children: [
          AnimatedBuilder(
            animation: _grown,
            builder: (context, child) => Opacity(
              opacity: (1 - _grown.value * 1.6).clamp(0.0, 1.0),
              child: IgnorePointer(ignoring: _open != null, child: child),
            ),
            child: ListenableBuilder(
              listenable: _store,
              builder: (context, _) => _list(context),
            ),
          ),
          if (_open case final topic?) ...[
            _growing(context, topic),
            _training(context, topic),
            _carried(context, topic),
          ],
        ],
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: IgnorePointer(
        ignoring: _leaving,
        child: Stack(
          children: [
            page,
            // The menu card's cover, dissolving.
            Positioned.fill(
              child: IgnorePointer(
                child: FadeTransition(
                  opacity: _cover,
                  child: ColoredBox(color: TopicsScreen.coverOf(context)),
                ),
              ),
            ),
            if (defaultTargetPlatform == TargetPlatform.iOS)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: _edge,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  excludeFromSemantics: true,
                  onHorizontalDragStart: (_) => _swipe = 0,
                  onHorizontalDragUpdate: (d) => _swipe += d.delta.dx,
                  onHorizontalDragEnd: (d) {
                    if (_swipe > _edgeSwipe || (d.primaryVelocity ?? 0) > 400) {
                      _back();
                    }
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final list = _store.list;
    final help = _store.help;
    final Widget body;
    if (list == null) {
      body = _store.error != null && !_store.loading
          ? TopicsErrorLine(onRetry: () => unawaited(_store.load()), help: help)
          : const SizedBox(
              height: 360,
              child: NotebookPlaceholders(rows: 3, inList: true),
            );
    } else {
      body = _levels(context, list);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: OrbSize.minTapTarget,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: Space.sm),
                child: IconButton(
                  tooltip: 'Zurück',
                  onPressed: _back,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.xs,
              Space.lg,
              Space.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Rise(
                  progress: CurvedAnimation(
                    parent: _headIn,
                    curve: AppMotion.settle,
                  ),
                  rise: AppMotion.enterRise,
                  child: _heading(context, help),
                ),
                const SizedBox(height: Space.lg),
                body,
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _heading(BuildContext context, bool help) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: GermanText(
          TopicsScreen.heading,
          style: context.text.headlineSmall?.copyWith(
            color: context.colors.onSurface,
          ),
        ),
      ),
      if (help) const HelpLine(TopicsScreen.headingEn),
      const SizedBox(height: Space.xs),
      GermanText(
        TopicsScreen.subtitle,
        style: context.text.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      if (help) const HelpLine(TopicsScreen.subtitleEn),
    ],
  );

  TopicLevel get _own => TopicLevel.ofLearner(widget.level);

  /// The levels "Andere Stufen" offers: every one with topics but theirs.
  List<TopicLevel> _otherLevels(TopicList list) => [
    for (final level in TopicLevel.values)
      if (level != _own && list.at(level).isNotEmpty) level,
  ];

  /// The level "Andere Stufen" shows: as picked, else the next one up.
  TopicLevel? _otherOf(List<TopicLevel> levels) {
    if (levels.isEmpty) return null;
    if (_other case final other? when levels.contains(other)) return other;
    final next = _own.next;
    if (next != null && levels.contains(next)) return next;
    return levels.lastWhere(
      (l) => l.index < _own.index,
      orElse: () => levels.first,
    );
  }

  /// The next level, if their best is [TopicsScreen.nextLevelShare] or
  /// more in all four of theirs.
  TopicLevel? _readyFor(List<Topic> own) {
    final next = _own.next;
    if (next == null || own.isEmpty) return null;
    final all = own.every(
      (t) => (t.progress?.bestShare ?? 0) >= TopicsScreen.nextLevelShare,
    );
    return all ? next : null;
  }

  /// [level] in "Andere Stufen": its cards come in and draw themselves.
  void _pickLevel(TopicLevel level, {bool scroll = false}) {
    if (_other == level && !scroll) return;
    setState(() => _other = level);
    if (context.reduceMotion) {
      _otherIn.value = 1;
      _otherDrawn.value = 1;
    } else {
      unawaited(_otherIn.forward(from: 0));
      unawaited(_otherDrawn.forward(from: 0));
    }
    if (!scroll) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final there = _otherKey.currentContext;
      if (there == null || !there.mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          there,
          duration: context.motion(AppMotion.enter),
          curve: AppMotion.settle,
        ),
      );
    });
  }

  /// Their own level's four, then "Andere Stufen".
  Widget _levels(BuildContext context, TopicList list) {
    final own = list.at(_own);
    final levels = _otherLevels(list);
    final other = _otherOf(levels);
    final ready = _readyFor(own);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Rise(
          progress: CurvedAnimation(parent: _headIn, curve: AppMotion.settle),
          rise: AppMotion.enterRise,
          child: _SectionLabel(
            TopicsScreen.ownLevel(_own),
            english: list.help ? TopicsScreen.ownLevelEn : null,
          ),
        ),
        const SizedBox(height: Space.sm),
        if (own.isEmpty)
          GermanText(
            TopicsScreen.noneYet,
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          )
        else
          _cardsOf(context, own, list.help, progress: _cardsIn, drawn: _drawn),
        if (ready != null) ...[
          const SizedBox(height: Space.md),
          _NextLevel(
            level: ready,
            help: list.help,
            onTap: () => _pickLevel(ready, scroll: true),
          ),
        ],
        if (other != null) ...[
          const SizedBox(height: Space.xl),
          KeyedSubtree(
            key: _otherKey,
            child: _SectionLabel(
              TopicsScreen.otherLevels,
              english: list.help ? TopicsScreen.otherLevelsEn : null,
            ),
          ),
          const SizedBox(height: Space.sm),
          // The chips' own margins space them (as in the notebook's row),
          // so all six fit one line on a phone; their pills line up with
          // the text above.
          Transform.translate(
            offset: const Offset(-AnswerChip.margin, 0),
            child: Wrap(
              children: [
                for (final level in levels)
                  AnswerChip(
                    text: level.code,
                    selected: level == other,
                    exclusive: true,
                    onPressed: () => _pickLevel(level),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          AnimatedSwitcher(
            duration: context.motion(AppMotion.standard),
            switchInCurve: AppMotion.settle,
            switchOutCurve: AppMotion.curve,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            child: KeyedSubtree(
              key: ValueKey(other),
              child: _cardsOf(
                context,
                list.at(other),
                list.help,
                progress: _otherIn,
                drawn: _otherDrawn,
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Loose in two columns, the right one lower; with large text one column,
  /// every other card a little in ([LooseColumns]).
  Widget _cardsOf(
    BuildContext context,
    List<Topic> topics,
    bool help, {
    required Animation<double> progress,
    required Animation<double> drawn,
  }) {
    Widget card(BuildContext context, int i) {
      final topic = topics[i];
      final start = 0.1 * i;
      return RiseIn(
        progress: progress,
        index: i,
        count: topics.length,
        child: KeyedSubtree(
          key: _cardKey(topic.id),
          child: TopicCard(
            topic: topic,
            help: topic.helpWith(help),
            drawn: drawn.drive(
              CurveTween(
                curve: Interval(
                  math.min(start, 0.6),
                  math.min(1.0, start + 0.7),
                  curve: Curves.easeInOutSine,
                ),
              ),
            ),
            drawingKey: _drawingKey(topic.id),
            showDrawing: _open?.id != topic.id,
            onTap: () => _openTopic(topic),
          ),
        ),
      );
    }

    return LooseColumns(
      count: topics.length,
      oneColumn: LooseColumns.oneColumnFor(context),
      itemBuilder: card,
    );
  }

  /// The card on its way to fill the page (or back): the card's own glass,
  /// made solid over the wash, so it covers the page as it grows; its words
  /// fade over the first part of the way, its corners straighten, and at the
  /// end it dissolves into the page (the training is in it by then).
  Widget _growing(BuildContext context, Topic topic) => AnimatedBuilder(
    animation: _grown,
    builder: (context, _) {
      final t = _grown.value;
      final from = _from;
      if (from == null || t >= 1) return const SizedBox.shrink();
      final page = Offset.zero & (_stackSize ?? MediaQuery.sizeOf(context));
      final glass = AnswerChip.colorsFor(
        selected: false,
        scheme: context.colors,
      );
      final fill = TopicsScreen.coverOf(context);
      final radius = BorderRadius.circular(TopicCard.radius * (1 - t));
      final solid = t < 0.75 ? 1.0 : 1 - (t - 0.75) / 0.25;
      final words = (1 - t / 0.3).clamp(0.0, 1.0);
      return Positioned.fromRect(
        rect: Rect.lerp(from, page, t)!,
        child: IgnorePointer(
          child: Opacity(
            opacity: solid,
            child: ClipRRect(
              borderRadius: radius,
              child: DecoratedBox(
                decoration: BoxDecoration(color: fill, borderRadius: radius),
                position: DecorationPosition.background,
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      width: from.width,
                      height: from.height,
                      child: Opacity(
                        opacity: words,
                        child: ExcludeSemantics(
                          child: TopicCard(
                            topic: topic,
                            help: topic.helpWith(_store.help),
                            showDrawing: false,
                            onTap: () {},
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: radius,
                          border: Border.all(
                            color: glass.edge,
                            width: glass.edgeWidth,
                          ),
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
    },
  );

  Size? get _stackSize =>
      (_stack.currentContext?.findRenderObject() as RenderBox?)?.size;

  /// The drawing, carried from the card to the training's head (and back).
  Widget _carried(BuildContext context, Topic topic) => AnimatedBuilder(
    animation: _grown,
    builder: (context, _) {
      final t = _grown.value;
      final from = _fromDrawing, to = _toDrawing;
      if (from == null || t >= 1 || (t <= 0 && !_closing)) {
        return const SizedBox.shrink();
      }
      final rect = to == null ? from : Rect.lerp(from, to, t)!;
      return Positioned.fromRect(
        rect: rect,
        child: IgnorePointer(
          child: TopicDrawingView(
            drawing: topic.drawing,
            stroke: 1.4 - 0.2 * t,
          ),
        ),
      );
    },
  );

  Widget _training(BuildContext context, Topic topic) {
    final content = ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final detail = _visitDetail ??= _store.detailOf(topic.id);
        if (detail != null) {
          return TrainingView(
            key: ValueKey('training-$_visit'),
            detail: detail,
            store: _store,
            random: _visitRandom,
            drawingKey: _header,
            showDrawing: !_closing && _grow.value >= 1,
            shown: _trainingShown,
            firstStep: widget.firstStep,
            tutorName: widget.tutorName,
            onDiscuss: widget.onDiscuss,
            back: _inner,
            onClose: () => unawaited(_closeTopic()),
          );
        }
        return _Waiting(
          topic: topic,
          help: topic.helpWith(_store.help),
          failed: _store.detailError(topic.id) != null,
          drawingKey: _header,
          onRetry: () => unawaited(_store.open(topic.id)),
          onClose: () => unawaited(_closeTopic()),
        );
      },
    );
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: _grown,
        builder: (context, child) {
          final t = _grown.value;
          // In over the last part of the growing, out first when shrinking;
          // only ever inside the card as it grows or shrinks.
          final shown = _closing
              ? ((t - 0.6) / 0.4).clamp(0.0, 1.0)
              : ((t - 0.55) / 0.45).clamp(0.0, 1.0);
          final from = _from;
          final page = Offset.zero & (_stackSize ?? MediaQuery.sizeOf(context));
          final grown = from == null || t >= 1;
          // Always this one clip, whatever the moment: a widget that came
          // and went here would build the training again (its steps from
          // the start, their entrance once more) as the card finished
          // growing and as it began to shrink.
          return ClipRRect(
            clipper: _Inside(
              grown
                  ? RRect.fromRectAndRadius(page, Radius.zero)
                  : RRect.fromRectAndRadius(
                      Rect.lerp(from, page, t)!,
                      Radius.circular(TopicCard.radius * (1 - t)),
                    ),
            ),
            clipBehavior: grown ? Clip.none : Clip.antiAlias,
            child: Opacity(
              opacity: shown,
              child: IgnorePointer(ignoring: t < 1 || _closing, child: child),
            ),
          );
        },
        child: content,
      ),
    );
  }
}

/// Clips to the card on its way to fill the page.
class _Inside extends CustomClipper<RRect> {
  const _Inside(this.rrect);

  final RRect rrect;

  @override
  RRect getClip(Size size) => rrect;

  @override
  bool shouldReclip(_Inside old) => old.rrect != rrect;
}

/// A training whose steps aren't here yet: its head, quiet blocks while
/// they load, or a line and "Nochmal versuchen" if they couldn't.
class _Waiting extends StatelessWidget {
  const _Waiting({
    required this.topic,
    required this.help,
    required this.failed,
    required this.drawingKey,
    required this.onRetry,
    required this.onClose,
  });

  final Topic topic;
  final bool help, failed;
  final GlobalKey drawingKey;
  final VoidCallback onRetry, onClose;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: OrbSize.minTapTarget,
        child: Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: Space.sm),
            child: Semantics(
              button: true,
              attributedLabel: german('Beenden'),
              onTap: onClose,
              excludeSemantics: true,
              child: IconButton(
                onPressed: onClose,
                color: context.colors.onSurfaceVariant,
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Row(
          children: [
            SizedBox.fromSize(
              key: drawingKey,
              size: TrainingView.drawingSize,
              child: TopicDrawingView(drawing: topic.drawing, stroke: 1.2),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: GermanText(topic.titleDe, style: context.text.titleLarge),
            ),
          ],
        ),
      ),
      const SizedBox(height: Space.lg),
      if (failed)
        TopicsErrorLine(onRetry: onRetry, help: help, one: true)
      else
        const Expanded(child: NotebookPlaceholders(rows: 4)),
    ],
  );
}

/// A part of the page: its name, quiet, with its English for A0–A1.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.german, {this.english});

  final String german;
  final String? english;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GermanText(
          german,
          style: context.text.titleSmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        if (english case final english?) HelpLine(english),
      ],
    ),
  );
}

/// All four of their level at 80 % or more: a quiet line, and the next
/// level's topics a tap away (their level stays as it is).
class _NextLevel extends StatelessWidget {
  const _NextLevel({
    required this.level,
    required this.help,
    required this.onTap,
  });

  final TopicLevel level;
  final bool help;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GermanText(
              TopicsScreen.nextLevelLine,
              style: context.text.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            if (help) const HelpLine(TopicsScreen.nextLevelLineEn),
          ],
        ),
      ),
      TextButton(
        onPressed: onTap,
        child: Semantics(
          attributedLabel: german(TopicsScreen.nextLevelButton(level)),
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(TopicsScreen.nextLevelButton(level)),
              const SizedBox(width: 2),
              const Icon(Icons.arrow_forward_rounded, size: 18),
            ],
          ),
        ),
      ),
    ],
  );
}
