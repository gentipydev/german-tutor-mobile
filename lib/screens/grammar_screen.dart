import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../grammar/grammar.dart';
import '../grammar/grammar_learner.dart';
import '../grammar/next_rule.dart';
import '../grammar/path.dart';
import '../grammar/rule_groups.dart';
import '../grammar/rule_practice.dart';
import '../learner/learner_profile.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../topics/topic_models.dart';
import '../widgets/course/course_page.dart';
import '../widgets/grammar/grammar_card_view.dart';
import '../widgets/grammar/rules/cases_view.dart';
import '../widgets/grammar/rules/glimpse_line.dart';
import '../widgets/grammar/rules/next_rule_card.dart';
import '../widgets/grammar/rules/rule_flight.dart';
import '../widgets/grammar/rules/rule_group_card.dart';
import '../widgets/grammar/rules/rule_tile.dart';
import '../widgets/grammar/rules/rules_layout.dart';
import '../widgets/grammar/stage/rule_scene_view.dart' show ShowcaseController;
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/spoken_language.dart';
import '../widgets/topics/step_cues.dart';
import '../widgets/topics/topic_parts.dart';

/// Grammatik, the page of the rules (the course, phase 4; since 2026-12-24 the
/// grammar itself is on it): the rules of the learner's level, each by its
/// smallest example ([RuleGlimpse]).
///
/// From top to bottom:
/// - the **next rule** on a card of its own, playing its scene ([NextRule];
///   once every rule is done, the one that goes worst). "Üben" starts a round
///   at once;
/// - a quiet line for what **came up in the learner's own conversations**;
/// - **six groups** ([RuleGroup]). Closed, a group shows the words of all its
///   rules; open, a tile for each ([RuleGroupCard]). Only one is open. With
///   six rules or fewer on the page (A0) there are no groups, only tiles.
///
/// **A tile becomes its rule:** the tile grows to the page, its words fly to
/// their places in the sentence of the rule's stage, and the rest of the
/// sentence comes in around them ([RuleFlight]). Closing runs it backwards,
/// and the learner is where they were. With reduce motion each is there at
/// once.
///
/// It stays the learner's own level alone ([GrammarSet.listFor]); nothing is
/// locked. Opened at a card ([openAt]: from the notebook's Üben, a review
/// card, Heute), it shows that card alone, and leaves from there.
class GrammarScreen extends StatefulWidget {
  const GrammarScreen({
    super.key,
    required this.cards,
    required this.onClose,
    this.level,
    this.learner,
    this.openAt,
    this.fromCard = false,
  });

  final GrammarSet cards;
  final CefrLevel? level;
  final GrammarLearner? learner;

  /// The pattern whose card to open; null: the page of the rules.
  final String? openAt;
  final VoidCallback onClose;

  /// It comes out of the menu's card (its cover dissolves).
  final bool fromCard;

  static const heading = 'Grammatik';
  static const headingEn = 'Grammar';

  /// On the next rule of the path (A0 to A2).
  static const nextUp = NextRuleCard.upNext;
  static const nextUpEn = NextRuleCard.upNextEn;

  /// Before the rules that came up in the learner's own conversations.
  static const cameUp = 'Kam in deinen Gesprächen vor';
  static const cameUpEn = 'Came up in your conversations';

  /// With so many rules or fewer there are no groups.
  static const ungrouped = 6;

  /// Left and right of everything.
  static const side = 20.0;

  @override
  State<GrammarScreen> createState() => _GrammarScreenState();
}

/// Where an open rule came out of: its tile, the next rule's card, a title.
class _Origin {
  const _Origin(this.anchor, {required this.radius, this.rule});

  final GlobalKey anchor;

  /// Its corners.
  final double radius;

  /// Its tile's rule, whose words fly into the sentence; null: nothing flies.
  final RuleEntry? rule;
}

class _GrammarScreenState extends State<GrammarScreen>
    with TickerProviderStateMixin {
  String? _open;

  /// Opened at a card: there is no page of the rules behind it.
  bool _alone = false;
  final _inner = InnerBack();
  final _scroll = ScrollController();
  int _visit = 0;
  bool _entered = false;

  late final TopicLevel _level = TopicLevel.ofLearner(widget.level);
  late final _cards = widget.cards.listFor(_level);

  /// Each rule's words; null: its scene has none.
  late final _glimpses = {
    for (final card in _cards) card.key: RuleGlimpse.of(card.key, card.scene),
  };
  late final _in = AnimationController(vsync: this, duration: RiseIn.total(8));

  /// The rules as the page shows them, all and by their groups: made anew
  /// only when one has come further.
  List<RuleStanding> _standings = const [];
  var _entries = <RuleEntry>[];
  var _groups = <RuleGroup, List<RuleEntry>>{};
  RuleGroup? _openGroup;

  /// The board of the cases has shown its idea in this visit.
  bool _boardShown = false;
  TilesLayout? _tiles;
  Object? _tilesFor;

  // ---- A tile becomes its rule ----

  /// How far the open rule's page has come out of where it came from, in its
  /// own time.
  late final _flight = AnimationController(
    vsync: this,
    duration: RuleFlight.opens,
    reverseDuration: RuleFlight.closes,
  );
  _Origin? _origin;
  ShowcaseController? _showcase;

  /// The open rule begins with a round; the state its stage opens at.
  bool _round = false;
  int _openAt = 0;

  /// The list goes to where a group that has opened is in sight. (By its own
  /// clock: while a scroll view moves by itself, what is in it takes no tap.)
  late final _reveals = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  )..addListener(_revealed);
  double _revealFrom = 0, _revealTo = 0;

  /// The page has arrived; it is on its way back; and its words fly back too.
  bool _landed = true, _closing = false, _wordsFly = false;

  final _area = GlobalKey(), _sheet = GlobalKey(), _nextCard = GlobalKey();
  final _anchors = <String, GlobalKey>{};
  final _groupKeys = {for (final g in RuleGroup.values) g: GlobalKey()};

  bool get _help =>
      widget.level == CefrLevel.a0 || widget.level == CefrLevel.a1;

  @override
  void initState() {
    super.initState();
    if (widget.cards.has(widget.openAt)) {
      _open = widget.openAt;
      _alone = true;
      _flight.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_in.status != AnimationStatus.dismissed) return;
    if (context.reduceMotion) {
      _in.value = 1;
    } else {
      unawaited(_in.forward());
    }
  }

  @override
  void dispose() {
    _in.dispose();
    _reveals.dispose();
    _flight.dispose();
    _scroll.dispose();
    _showcase?.dispose();
    super.dispose();
  }

  // ---- Opening and closing a rule ---------------------------------------------------

  GlobalKey _anchorOf(String key) =>
      _anchors[key] ??= GlobalKey(debugLabel: 'tile $key');

  void _openTile(RuleEntry rule, RuleTileLayout tile) => _show(
    rule.card.key,
    from: _Origin(
      _anchorOf(rule.card.key),
      radius: RuleTileLayout.radius,
      rule: rule,
    ),
  );

  /// The rule [key] opens, out of [from]; [round]: in a round at once.
  void _show(String key, {_Origin? from, bool round = false}) {
    if (_open != null) return;
    final flies = from != null && !context.reduceMotion;
    _showcase?.dispose();
    _showcase = ShowcaseController();
    setState(() {
      _open = key;
      _visit++;
      _entered = false;
      _origin = flies ? from : null;
      _round = round;
      _openAt = from?.rule?.glimpse?.state ?? 0;
      _closing = false;
      _landed = !flies;
      _wordsFly = flies && from.rule?.glimpse != null && !round;
    });
    if (!flies) {
      _flight.value = 1;
      return;
    }
    // (The sentence leaves the words out that are brought to it; it is there
    // after this frame.)
    if (_wordsFly) {
      final places = from.rule!.glimpse!.places;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_landed && _open == key) _showcase?.carry(places);
      });
    }
    unawaited(
      _flight.forward(from: 0).then((_) {
        if (!mounted || _closing || _open != key) return;
        _showcase?.setDown();
        setState(() => _landed = true);
      }),
    );
  }

  /// The card closes: back to the page of the rules, or (opened alone) the
  /// page leaves.
  void _leaveCard() {
    if (_alone) {
      widget.onClose();
    } else {
      _close();
    }
  }

  /// The open rule goes back into where it came out of.
  void _close() {
    final origin = _origin;
    if (_open == null || _closing) return;
    _showcase?.leave();
    if (origin == null ||
        context.reduceMotion ||
        _rectOf(origin.anchor) == null) {
      _flight.value = 0;
      setState(_shut);
      return;
    }
    // Its words fly back if the sentence still shows them.
    final glimpse = origin.rule?.glimpse;
    final back =
        glimpse != null &&
        !_round &&
        _showcase?.state == glimpse.state &&
        _showcase?.wordsAt(glimpse.places) != null;
    if (back) _showcase?.carry(glimpse.places);
    setState(() {
      _closing = true;
      _wordsFly = back;
    });
    unawaited(
      _flight.reverse().then((_) {
        if (mounted && _closing) setState(_shut);
      }),
    );
  }

  void _shut() {
    _open = null;
    _origin = null;
    _closing = false;
    _landed = true;
    _wordsFly = false;
  }

  bool _back() {
    if (_open == null) return false;
    if (_closing) return true;
    if (_inner.pop()) return true;
    if (_alone) return false;
    _close();
    return true;
  }

  /// Where [anchor]'s box is, from this page's top left corner; null: it
  /// isn't there.
  Rect? _rectOf(GlobalKey anchor) {
    final box = anchor.currentContext?.findRenderObject();
    final area = _area.currentContext?.findRenderObject();
    if (box is! RenderBox || area is! RenderBox) return null;
    if (!box.attached || !box.hasSize || !area.attached) return null;
    return box.localToGlobal(Offset.zero, ancestor: area) & box.size;
  }

  /// Where this page's top left corner is on the screen.
  Offset get _areaAt => switch (_area.currentContext?.findRenderObject()) {
    final RenderBox area when area.attached => area.localToGlobal(Offset.zero),
    _ => Offset.zero,
  };

  /// The rule whose words are on their way between its tile and its sentence:
  /// its tile leaves them out.
  String? get _away => _wordsFly && (!_landed || _closing) ? _open : null;

  // ---- The page ----------------------------------------------------------------------

  /// The rules with where each stands now.
  void _read() {
    final now = [
      for (final card in _cards)
        RuleStanding.of(
          widget.learner?.practiceOf(card.key) ?? RulePractice.none,
        ),
    ];
    if (_entries.length == _cards.length && listEquals(now, _standings)) {
      return;
    }
    _standings = now;
    _entries = [
      for (final (i, card) in _cards.indexed)
        (card: card, glimpse: _glimpses[card.key], standing: now[i]),
    ];
    _groups = {};
    for (final entry in _entries) {
      (_groups[RuleGroup.of(entry.card.key)] ??= []).add(entry);
    }
    _tiles = null;
  }

  @override
  Widget build(BuildContext context) {
    _read();
    final card = widget.cards[_open];
    return CoursePageFrame(
      onClose: widget.onClose,
      onBack: _back,
      fromCard: widget.fromCard,
      toEdge: true,
      leading: _alone ? null : _heading(context, shown: card == null),
      child: Stack(
        key: _area,
        fit: StackFit.expand,
        children: [
          if (!_alone)
            Offstage(
              offstage: card != null && _landed && !_closing,
              child: TickerMode(
                enabled: card == null,
                child: IgnorePointer(
                  ignoring: card != null,
                  child: ExcludeSemantics(
                    excluding: card != null,
                    child: _list(context),
                  ),
                ),
              ),
            ),
          if (card != null) _rule(context, card),
        ],
      ),
    );
  }

  /// The open rule's page, over the page of the rules: on its way out of
  /// where it came from, there, or on its way back.
  Widget _rule(BuildContext context, GrammarCard card) {
    final origin = _origin;
    final view = KeyedSubtree(
      key: _sheet,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        child: GrammarCardView(
          key: ValueKey('card-$_visit-${card.key}'),
          card: card,
          help: _help,
          level: _level,
          learner: widget.learner,
          seed: card.key.length + 13 * _visit,
          doneText: 'Fertig',
          showcase: _showcase,
          openAt: _openAt,
          held: !_landed,
          practiseAtOnce: _round,
          cues: StepCues(
            active: true,
            // (Out of its tile it is there already: nothing rises.)
            entered: _entered || origin != null,
            onEntered: () => _entered = true,
            onNext: _leaveCard,
            back: _inner,
          ),
          onDone: () {},
        ),
      ),
    );
    if (origin == null) return view;
    final ink = GlimpseInk.of(context);
    return AnimatedBuilder(
      animation: _flight,
      child: view,
      builder: (context, view) {
        final moving = !_landed || _closing;
        final e = moving
            ? RuleFlight.eased(_flight.value, closing: _closing)
            : 1.0;
        final at = _areaAt, solid = moving ? RuleFlight.solid(e) : 1.0;
        final tile = origin.rule == null
            ? null
            : _anchorOf(origin.rule!.card.key).currentWidget;
        final words = tile is RuleTile ? tile.layout : null;
        return Stack(
          fit: StackFit.expand,
          children: [
            // The page of the rules steps back.
            if (moving)
              IgnorePointer(
                child: WashCover(strength: RuleFlight.dims(e), at: at),
              ),
            ClipRRect(
              key: const ValueKey('rule-page'),
              clipper: GrowingClip(
                from: moving ? _rectOf(origin.anchor) : null,
                e: e,
                radius: origin.radius,
              ),
              clipBehavior: moving ? Clip.antiAlias : Clip.none,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (moving) WashCover(strength: solid, at: at),
                  Opacity(opacity: solid < 1 ? 0 : 1, child: view),
                  // The rest of the rule's page comes in around the words.
                  if (moving && solid >= 1)
                    IgnorePointer(
                      child: WashCover(strength: RuleFlight.covers(e), at: at),
                    ),
                ],
              ),
            ),
            // What flies stands above everything and catches no touch.
            if (moving && _wordsFly && words?.words != null)
              IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: RuleFlightPainter(
                      glimpse: origin.rule!.glimpse!,
                      tile: words!.words!,
                      tileAt: () => switch (_rectOf(origin.anchor)) {
                        final box? => box.topLeft + words.wordsAt,
                        null => null,
                      },
                      sentence: () {
                        final standing = _showcase?.wordsAt(
                          origin.rule!.glimpse!.places,
                        );
                        final area = _area.currentContext?.findRenderObject();
                        if (standing == null || area is! RenderBox) return null;
                        return (
                          words: standing,
                          at: area.globalToLocal(standing.at),
                        );
                      },
                      ink: ink,
                      e: () =>
                          RuleFlight.eased(_flight.value, closing: _closing),
                      repaint: _flight,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// "Grammatik", beside ×: it stays while the rules scroll, and steps back
  /// while one of them is open.
  Widget _heading(BuildContext context, {required bool shown}) =>
      ExcludeSemantics(
        excluding: !shown,
        child: AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: context.motion(AppMotion.standard),
          child: Padding(
            padding: const EdgeInsets.only(left: GrammarScreen.side),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: GermanText(
                    GrammarScreen.heading,
                    style: context.text.headlineSmall?.copyWith(
                      color: context.colors.onSurface,
                    ),
                  ),
                ),
                if (_help) const HelpLine(GrammarScreen.headingEn),
              ],
            ),
          ),
        ),
      );

  Widget _list(BuildContext context) {
    final next = _next;
    final own = [
      for (final card in _cards)
        if (widget.learner?.ownExample(card.key) != null) card,
    ];
    var place = 0;
    Widget rise(Widget child) => RiseIn(
      progress: _in,
      index: (place++).clamp(0, 7),
      count: 8,
      child: child,
    );
    return SingleChildScrollView(
      key: const PageStorageKey('grammar'),
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(
        GrammarScreen.side,
        Space.xs,
        GrammarScreen.side,
        Space.lg + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (next != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: rise(
                NextRuleCard(
                  key: const ValueKey('grammar-next'),
                  card: next,
                  help: _help,
                  anchor: _nextCard,
                  onPractise: () => _show(
                    next.key,
                    from: _Origin(_nextCard, radius: NextRuleCard.radius),
                    round: true,
                  ),
                ),
              ),
            ),
          if (own.isNotEmpty) rise(_cameUp(context, own.take(2).toList())),
          if (_cards.length <= GrammarScreen.ungrouped)
            rise(
              LayoutBuilder(
                builder: (context, constraints) => RuleTiles(
                  rules: _entries,
                  layout: _tilesAt(context, constraints.maxWidth),
                  help: _help,
                  anchorOf: _anchorOf,
                  onOpen: _openTile,
                  away: _away,
                ),
              ),
            )
          else
            for (final group in RuleGroup.values)
              if (_groups[group] case final rules?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: rise(
                    RuleGroupCard(
                      key: _groupKeys[group],
                      group: group,
                      rules: rules,
                      open: _openGroup == group,
                      help: _help,
                      anchorOf: _anchorOf,
                      onOpen: _openTile,
                      away: _away,
                      board: _boardOf(group),
                      onToggle: () => setState(
                        () => _openGroup = _openGroup == group ? null : group,
                      ),
                      onOpened: () => _reveal(group),
                    ),
                  ),
                ),
        ],
      ),
    );
  }

  /// "Fälle" opens with the board of the cases; "Wer sieht wen?" comes with
  /// A2.
  CasesPage? _boardOf(RuleGroup group) => group != RuleGroup.cases
      ? null
      : CasesPage(
          who: _level.index >= TopicLevel.a2.index,
          shows: !_boardShown,
          onShown: () => _boardShown = true,
        );

  TilesLayout _tilesAt(BuildContext context, double width) {
    final text = context.text, scaler = MediaQuery.textScalerOf(context);
    final key = (width, text, scaler);
    if (_tiles == null || _tilesFor != key) {
      _tilesFor = key;
      _tiles = TilesLayout.of(
        _entries,
        width: width,
        text: text,
        scaler: scaler,
      );
    }
    return _tiles!;
  }

  /// The rule to go on with: the next one on the path; once every rule is
  /// done, the one that goes worst. Null: none, or there is no path.
  GrammarCard? get _next {
    if (GrammarPath.current.isEmpty || _level.index > TopicLevel.a2.index) {
      return null;
    }
    final rules = NextRule.of(
      widget.learner,
      cards: widget.cards,
      level: _level,
    );
    return rules.next ?? rules.troubled;
  }

  /// A quiet line: what came up in the learner's own conversations, at most
  /// two rules by their titles. A title opens its rule.
  Widget _cameUp(BuildContext context, List<GrammarCard> own) => Padding(
    padding: const EdgeInsets.only(left: 2, right: 2, bottom: Space.xs),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.sm + Space.xs,
          children: [
            GermanText(
              GrammarScreen.cameUp,
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            for (final card in own)
              _OwnRule(
                key: ValueKey('grammar-own-${card.key}'),
                anchor: _anchorOf('own ${card.key}'),
                title: card.titleDe,
                onTap: () => _show(
                  card.key,
                  from: _Origin(_anchorOf('own ${card.key}'), radius: 12),
                ),
              ),
          ],
        ),
        // (Close under its line, whose height is the titles' to be tapped.)
        if (_help)
          Transform.translate(
            offset: const Offset(0, -8),
            child: const HelpLine(GrammarScreen.cameUpEn),
          ),
      ],
    ),
  );

  /// The group that has just opened stands in sight: its top, and as much of
  /// it as there is room for.
  void _reveal(RuleGroup group) {
    final box = _groupKeys[group]?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !_scroll.hasClients) return;
    final view = RenderAbstractViewport.of(box);
    final position = _scroll.position;
    final top = view.getOffsetToReveal(box, 0).offset - 8;
    final bottom = view.getOffsetToReveal(box, 1).offset + 12;
    final at = position.pixels;
    double? to;
    if (top < at) {
      to = top;
    } else if (bottom > at) {
      to = math.min(top, bottom);
    }
    if (to == null) return;
    to = to.clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((to - at).abs() < 1) return;
    if (context.reduceMotion) {
      position.jumpTo(to);
      return;
    }
    _revealFrom = at;
    _revealTo = to;
    unawaited(_reveals.forward(from: 0));
  }

  void _revealed() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    // (A finger has the list: it stays the finger's.)
    if (position.isScrollingNotifier.value) {
      _reveals.stop();
      return;
    }
    final t = AppMotion.settle.transform(_reveals.value);
    position.jumpTo(
      (_revealFrom + (_revealTo - _revealFrom) * t).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }
}

/// The title of a rule that came up in the learner's conversations: a small
/// button in its line.
class _OwnRule extends StatelessWidget {
  const _OwnRule({
    super.key,
    required this.anchor,
    required this.title,
    required this.onTap,
  });

  final GlobalKey anchor;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    attributedLabel: german(title),
    onTap: onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        key: anchor,
        constraints: const BoxConstraints(minHeight: 44),
        child: Center(
          widthFactor: 1,
          child: Text(
            title,
            style: context.text.labelMedium?.copyWith(
              color: context.colors.primary,
            ),
          ),
        ),
      ),
    ),
  );
}
