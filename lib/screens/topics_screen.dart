import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../course/level_check.dart';
import '../course/practice_time.dart';
import '../course/sprechzeit.dart';
import '../grammar/grammar_learner.dart';
import '../learner/learner_profile.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../topics/topic_models.dart';
import '../topics/topic_store.dart';
import '../widgets/above_keyboard.dart';
import '../widgets/answer_chip.dart';
import '../widgets/loose_columns.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/rise.dart';
import '../widgets/spoken_language.dart';
import '../widgets/topics/topic_card.dart';
import '../widgets/topics/topic_drawing.dart';
import '../widgets/topics/step_cues.dart';
import '../widgets/topics/step_swipe.dart';
import '../widgets/topics/topic_parts.dart';
import '../widgets/topics/training_view.dart';

/// The topics page ("Themen", 2026-12-15): short, text-only trainings for
/// everyday situations: Beim Bäcker, Beim Arzt, Dein Wochenende, Am
/// Bahnhof. No tutor here, no voice: the tutor page fades out as the page
/// fades in, and back the same way ([onClose]).
///
/// The topics are soft glass cards, loose in two columns (one with large
/// text), each with its fine line drawing, which draws itself as the page
/// opens. A tap opens the training out of its card: the card grows into the
/// page and its drawing is carried to the training's head, as the training
/// comes up in it ([TrainingView]). Leaving it, the page shrinks back into
/// the card. With reduce motion everything is in place at once.
///
/// Round 2 (2026-12-16): topics for every level, A0 to C2 (eight each since
/// 2026-12-28). A preparation's Fertig can take its topic to a call
/// ([onDiscuss]).
///
/// The polish of 2026-12-17: the page shows the learner's own level alone
/// ([level], its cards; another level is a change of level, in the
/// settings). A finished topic has a small check in its card's corner, no
/// score; the first time the page shows it, the check draws itself with a
/// faint ring of light ([TopicStore.marks] remembers), then it is simply
/// there.
///
/// **As the course** ([course]: the backend's switch for the learner's
/// level, A0–B1): the level's topics are its units, in course order; each
/// card shows its stations as small marks (the done ones filled), the unit
/// to do next says "Als Nächstes", and a tap opens the training where the
/// learner left it (any station is a dot of its pill away, 2026-12-18).
/// Nothing is locked. Without the switch the page is as it was.
///
/// The level's core, its first four units, comes first; under it the
/// Stufen-Check's card once it is open ([below]); and then, under a small
/// heading of their own ("Mehr Themen", 2026-12-28), the units beyond the core.
/// They are extra: in any order, so none of them says "Als Nächstes". B1 also
/// has topics to discuss, which are no units: they stand last, under "Zum
/// Diskutieren", as they are without the course.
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
    this.course = false,
    this.openTopic,
    this.showTopic,
    this.tutorName,
    this.tutorId,
    this.onDiscuss,
    this.speaking,
    this.grammar,
    this.below,
    this.onPractice,
    this.random,
    this.firstStep = 0,
    this.arrival = TopicsArrival.fade,
  });

  final TopicStore store;

  /// The learner's level (A1 while it isn't known; "C1+" is C1).
  final CefrLevel? level;

  /// The learner gets the course: their level's topics show as its units.
  final bool course;

  /// The topic the page opens by itself once its cards are in (Heute's
  /// unit): its card grows into its training as a tap would. Null, or a
  /// topic that isn't among the learner's: the list alone.
  final String? openTopic;

  /// The topic whose card the page brings into view once its cards are in,
  /// opening nothing (the unit Probe was left from, 2026-12-18): at once
  /// with reduce motion. Null, or a topic not on the page: nothing moves.
  final String? showTopic;

  /// Who "Diskutier es live mit …" names.
  final String? tutorName;

  /// The learner's tutor's id: whose recordings come first where both
  /// tutors made them.
  final String? tutorId;

  /// "Diskutier es live mit {tutor}": the page goes, and a call with this
  /// topic starts. Null: no such button.
  final ValueChanged<Topic>? onDiscuss;

  /// A unit's bridge to the tutor on its Fertig (the course): Probe and the
  /// Sprechzeit. Null: none.
  final SpeakingBridge? speaking;

  /// What the units' grammar cards know of the learner; null: nothing.
  final GrammarLearner? grammar;

  /// Under the units of the level's core, once they are in (the
  /// Stufen-Check's card); null: nothing.
  final WidgetBuilder? below;

  /// Seconds practised in a training (the daily goal); null: not counted.
  final ValueChanged<int>? onPractice;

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

  static const courseSubtitle = 'Dein Kurs, Schritt für Schritt';
  static const courseSubtitleEn = 'Your course, step by step';

  /// The topics of a level as the page shows them: as the course, its units
  /// in course order (any without a place after them, as they come).
  static List<Topic> ordered(List<Topic> topics, {required bool course}) {
    if (!course) return topics;
    final placed =
        [
          for (final (i, t) in topics.indexed)
            (t.course?.unit ?? 1000 + i, i, t),
        ]..sort(
          (a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2),
        );
    return [for (final p in placed) p.$3];
  }

  /// The unit to do next: the first of the level's core that isn't finished;
  /// null once the core is (what comes after it has no order).
  static Topic? upNext(List<Topic> units) =>
      units.where((t) => LevelCheck.isCore(t) && !t.finished).firstOrNull;

  static String ownLevel(TopicLevel level) => 'Deine Stufe · ${level.code}';
  static const ownLevelEn = 'Your level';

  /// Over the units beyond the level's core.
  static const more = 'Mehr Themen';
  static const moreEn = 'More topics';

  /// Over the topics to discuss, under a level's units.
  static const talks = 'Zum Diskutieren';
  static const talksEn = 'To discuss';
  static const noneYet = 'Für diese Stufe gibt es noch keine Themen.';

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
    duration: RiseIn.total(_turns),
  );

  /// The first four cards come in one after the other, whatever is under them
  /// with the last of those.
  static const _turns = 4;
  late final _drawn = AnimationController(
    vsync: this,
    duration: TopicsScreen.drawing,
  );

  /// The checks drawing themselves now: finished topics the page shows for
  /// the first time ([_fresh]). One not yet shown waits, undrawn.
  late final _checkIn = AnimationController(
    vsync: this,
    duration: TopicCheck.draw,
  );
  var _fresh = <String>{};

  /// The checks drawn earlier in this visit: there, whatever the phone's
  /// marks have written by now.
  final _drawnBefore = <String>{};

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
    // The store shows the course's steps (Hören, the listening exercises)
    // only to a learner with the course.
    widget.store.setCourse(widget.course, notify: false);
    // Grown: the training shows its own drawing (the carried one is gone).
    _grow.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) setState(() {});
    });
    _grow.addListener(() {
      if (!_closing && _grow.value >= _showsAt) _trainingShown.value = true;
    });
    _store.addListener(_drawNewChecks);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_store.load());
    });
  }

  /// The topic the page was asked to open ([TopicsScreen.openTopic]) opens
  /// now, once: when the list is on the page and its cards are in.
  bool _askedOpened = false;

  void _openAsked() {
    final id = widget.openTopic;
    if (id == null || _askedOpened || !mounted || _open != null || _leaving) {
      return;
    }
    if (!_begun || _cardsIn.value < 1) return;
    final list = _store.list;
    if (list == null) return;
    _askedOpened = true;
    final topic = list.at(_own).where((t) => t.id == id).firstOrNull;
    if (topic != null) _openTopic(topic);
  }

  /// The card the page was asked to show ([TopicsScreen.showTopic]) comes
  /// into view now, once: when the list is on the page and its cards are in.
  bool _askedShown = false;

  void _showAsked() {
    final id = widget.showTopic;
    if (id == null || _askedShown || !mounted || _open != null || _leaving) {
      return;
    }
    final list = _store.list;
    if (!_begun || _cardsIn.value < 1 || list == null) return;
    if (!list.at(_own).any((t) => t.id == id)) {
      _askedShown = true; // not on this page: nothing to show
      return;
    }
    final card = _cards[id]?.currentContext;
    if (card == null) {
      // The list has only just come: its cards are built in the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => _showAsked());
      return;
    }
    _askedShown = true;
    unawaited(
      Scrollable.ensureVisible(
        card,
        duration: context.motion(AppMotion.standard),
        curve: AppMotion.settle,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ),
    );
  }

  /// The finished topics of the learner's level whose check this phone
  /// hasn't shown yet draw it now, once the list is on the page (not behind
  /// an open training, not while the page comes in); from then on it is
  /// simply there.
  void _drawNewChecks() {
    _openAsked();
    _showAsked();
    if (!mounted || _open != null || _leaving) return;
    if (!_begun || _cardsIn.value < 1) return;
    final list = _store.list;
    if (list == null) return;
    final shown = _store.marks.checksShown;
    final fresh = {
      for (final t in list.at(_own))
        if (t.finished && !shown.contains(t.id)) t.id,
    };
    if (fresh.isEmpty) return;
    unawaited(_store.marks.showChecks(fresh));
    // Only the new ones draw: those drawn before stay as they are.
    setState(() {
      _drawnBefore.addAll(_fresh);
      _fresh = fresh;
    });
    if (context.reduceMotion) {
      _checkIn.value = 1;
    } else {
      unawaited(_checkIn.forward(from: 0));
    }
  }

  /// How far [topic]'s check is drawn: there, drawing itself now, or (a
  /// finish the page hasn't shown yet) still to come.
  Animation<double> _checkOf(Topic topic) {
    if (_fresh.contains(topic.id)) return _checkIn;
    return _drawnBefore.contains(topic.id) ||
            _store.marks.checksShown.contains(topic.id)
        ? kAlwaysCompleteAnimation
        : kAlwaysDismissedAnimation;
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
      _cover.value = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => _drawNewChecks());
      return;
    }
    if (_cover.value > 0) {
      unawaited(_cover.animateBack(0, curve: AppMotion.curve));
    }
    unawaited(_headIn.forward());
    _after(
      const Duration(milliseconds: 120),
      // The cards in place: the new checks draw.
      () => _cardsIn.forward().whenCompleteOrCancel(_drawNewChecks),
    );
    _after(const Duration(milliseconds: 220), () => _drawn.forward());
  }

  @override
  void didUpdateWidget(TopicsScreen old) {
    super.didUpdateWidget(old);
    widget.store.setCourse(widget.course, notify: false);
    // Another level (the settings' level row) under the open page: its
    // finished topics get their checks too.
    if (old.level != widget.level) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _drawNewChecks());
    }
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
    _store.removeListener(_drawNewChecks);
    _headIn.dispose();
    _cardsIn.dispose();
    _cover.dispose();
    _drawn.dispose();
    _checkIn.dispose();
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
    // Back on the list: a topic finished in there gets its check now.
    _drawNewChecks();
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

  /// A finger that comes in from the left edge goes back; inside a topic it
  /// first draws its steps back, as it does from anywhere else, and leaves from
  /// the first.
  bool _edgeGoes(int way) =>
      way > 0 &&
      !(_open != null && !_closing && (_inner.turns?.call() ?? false));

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
                child: RawGestureDetector(
                  behavior: HitTestBehavior.translucent,
                  excludeFromSemantics: true,
                  gestures: {
                    SwipeRecognizer: SwipeRecognizer.factory(
                      context,
                      (recognizer) => recognizer
                        ..goes = _edgeGoes
                        ..onStart = ((_) => _swipe = 0)
                        ..onUpdate = ((d) => _swipe += d.delta.dx)
                        ..onEnd = (d) {
                          if (_swipe > _edgeSwipe ||
                              (d.primaryVelocity ?? 0) > 400) {
                            _back();
                          }
                        },
                    ),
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
        widget.course ? TopicsScreen.courseSubtitle : TopicsScreen.subtitle,
        style: context.text.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      if (help)
        HelpLine(
          widget.course
              ? TopicsScreen.courseSubtitleEn
              : TopicsScreen.subtitleEn,
        ),
    ],
  );

  TopicLevel get _own => TopicLevel.ofLearner(widget.level);

  /// The unit to do next, as the list has it now.
  Topic? get _nextUnit => TopicsScreen.upNext(
    TopicsScreen.ordered(_store.list?.at(_own) ?? const [], course: true),
  );

  /// Whether [topic] shows as a unit of the course: its stations, its turn.
  bool _asUnit(Topic topic) => widget.course && topic.isUnit;

  /// Their own level's topics; as the course, its core and what is beyond it, and
  /// then what there is to discuss. (A level with nothing else has no units yet.)
  Widget _levels(BuildContext context, TopicList list) {
    final own = TopicsScreen.ordered(list.at(_own), course: widget.course);
    final talks = [
      if (own.any(_asUnit))
        for (final topic in own)
          if (!_asUnit(topic)) topic,
    ];
    final more = [
      for (final topic in own)
        if (_asUnit(topic) && !LevelCheck.isCore(topic)) topic,
    ];
    final first = [
      for (final topic in own)
        if (!more.contains(topic) && !talks.contains(topic)) topic,
    ];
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
          _cardsOf(context, first, list.help),
        if (widget.below case final below? when own.isNotEmpty) ...[
          const SizedBox(height: Space.lg),
          _in(first.length, below(context)),
        ],
        for (final (title, titleEn, topics, after) in [
          (TopicsScreen.more, TopicsScreen.moreEn, more, first.length),
          (
            TopicsScreen.talks,
            TopicsScreen.talksEn,
            talks,
            first.length + more.length,
          ),
        ])
          if (topics.isNotEmpty) ...[
            const SizedBox(height: Space.xl),
            _in(
              after,
              _SectionLabel(title, english: list.help ? titleEn : null),
            ),
            const SizedBox(height: Space.sm),
            _cardsOf(context, topics, list.help, after: after),
          ],
      ],
    );
  }

  /// [child] comes in as the page's card number [i] does.
  Widget _in(int i, Widget child) => RiseIn(
    progress: _cardsIn,
    index: math.min(i, _turns - 1),
    count: _turns,
    child: child,
  );

  /// Loose in two columns, the right one lower; with large text one column,
  /// every other card a little in ([LooseColumns]). So many cards came before
  /// these: [after].
  Widget _cardsOf(
    BuildContext context,
    List<Topic> topics,
    bool help, {
    int after = 0,
  }) {
    final next = widget.course ? TopicsScreen.upNext(topics) : null;
    Widget card(BuildContext context, int i) {
      final topic = topics[i];
      final start = 0.1 * (after + i);
      return _in(
        after + i,
        KeyedSubtree(
          key: _cardKey(topic.id),
          child: TopicCard(
            topic: topic,
            help: topic.helpWith(help),
            drawn: _drawn.drive(
              CurveTween(
                curve: Interval(
                  math.min(start, 0.6),
                  math.min(1.0, start + 0.7),
                  curve: Curves.easeInOutSine,
                ),
              ),
            ),
            check: _checkOf(topic),
            showStations: _asUnit(topic),
            upNext: topic.id == next?.id,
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
                            check: _checkOf(topic),
                            showStations: _asUnit(topic),
                            upNext: widget.course && topic.id == _nextUnit?.id,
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
          return CountsPractice(
            key: ValueKey('practice-$_visit'),
            onSeconds: widget.onPractice,
            child: TrainingView(
              key: ValueKey('training-$_visit'),
              detail: detail,
              store: _store,
              random: _visitRandom,
              drawingKey: _header,
              showDrawing: !_closing && _grow.value >= 1,
              shown: _trainingShown,
              firstStep: widget.firstStep,
              course: widget.course && topic.course != null,
              tutorName: widget.tutorName,
              tutorId: widget.tutorId,
              onDiscuss: widget.onDiscuss,
              speaking: widget.speaking,
              grammar: widget.grammar,
              back: _inner,
              onClose: () => unawaited(_closeTopic()),
            ),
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
        // (A unit's Grammatik may ask for something to write.)
        child: AboveKeyboard(child: content),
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
