import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../grammar/grammar.dart';
import '../grammar/grammar_learner.dart';
import '../grammar/rule_groups.dart';
import '../grammar/rule_history.dart';
import '../grammar/rule_practice.dart';
import '../learner/learner_profile.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../topics/topic_models.dart';
import '../widgets/course/course_page.dart';
import '../widgets/grammar/grammar_card_view.dart';
import '../widgets/grammar/rules/example_line.dart';
import '../widgets/grammar/rules/group_page.dart';
import '../widgets/grammar/rules/rule_flight.dart';
import '../widgets/grammar/rules/rule_rows.dart';
import '../widgets/grammar/stage/rule_scene_view.dart' show ShowcaseController;
import '../widgets/grammar/stage/stage_painter.dart' show StageColors;
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/topics/step_cues.dart';
import '../widgets/topics/topic_parts.dart';

/// Grammatik, the page of the rules (the course, phase 4; in groups since
/// 2026-12-24): a quiet list of the **six groups** ([RuleGroup]), each with its
/// name, what is inside, what the learner has done of it, and a fine ring of
/// how far its rules are ([GroupRow]).
///
/// - **A group opens as a page of its own** ([GroupPage]): its rules, each with
///   its example and what it says ([RuleRow]).
/// - **A rule opens from there.** With six rules or fewer (A0) there are no
///   groups, and the list has the rules themselves.
/// - **Whether they have been there** stands on every row ([RuleHistory]): how
///   many exercises, and when last. **"Kam in deinen Gesprächen vor"** stands on
///   what came up in the learner's own conversations. Which rule comes next is
///   Heute's to say, not this page's (the user's word, 2026-12-25).
///
/// **A row becomes its page:** it grows to the screen ([GrownPage]); a rule's
/// example flies into the sentence of its stage meanwhile
/// ([RuleFlightPainter]). × and back go one page back, the same way, and the
/// learner is where they were: from a rule to its group (× also out of a
/// round), from a group to the list, and only from the list out of Grammatik.
/// With reduce motion each is there at once.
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
    this.clock,
  });

  final GrammarSet cards;
  final CefrLevel? level;
  final GrammarLearner? learner;

  /// The pattern whose card to open; null: the page of the rules.
  final String? openAt;
  final VoidCallback onClose;

  /// It comes out of the menu's card (its cover dissolves).
  final bool fromCard;

  /// The time, for "gestern"; the device's when null.
  final DateTime Function()? clock;

  static const heading = 'Grammatik';
  static const headingEn = 'Grammar';

  /// With so many rules or fewer there are no groups.
  static const ungrouped = 6;

  /// On so many rows at most stands that something came up in the learner's
  /// conversations.
  static const cameUpAtMost = 2;

  @override
  State<GrammarScreen> createState() => _GrammarScreenState();
}

/// A page over the page before it: a group's, a rule's.
class _Layer {
  _Layer(TickerProvider vsync)
    : flight = AnimationController(
        vsync: vsync,
        duration: RuleFlight.opens,
        reverseDuration: RuleFlight.closes,
      );

  /// How far it has come out of its row, in its own time.
  final AnimationController flight;

  /// The row; null: it doesn't move.
  GlobalKey? from;

  /// It has arrived; it is on its way back.
  bool landed = true, closing = false;

  bool get moving => !landed || closing;

  void rest() {
    from = null;
    landed = true;
    closing = false;
  }
}

class _GrammarScreenState extends State<GrammarScreen>
    with TickerProviderStateMixin {
  /// The group whose page is open, and the rule.
  RuleGroup? _group;
  String? _open;

  /// Opened at a card: there is no page of the rules behind it.
  bool _alone = false;
  final _inner = InnerBack();
  final _scroll = ScrollController();
  int _visit = 0;
  bool _entered = false;

  late final TopicLevel _level = TopicLevel.ofLearner(widget.level);
  late final _cards = widget.cards.listFor(_level);
  late final _grouped = _cards.length > GrammarScreen.ungrouped;

  /// Each rule's example; null: it has no scene.
  late final _examples = {
    for (final card in _cards) card.key: RuleExample.of(card.key, card.scene),
  };
  late final _in = AnimationController(vsync: this, duration: RiseIn.total(8));

  /// The rules as the pages show them, all and by their groups: made anew only
  /// when something was done.
  List<(RuleStanding, RuleHistory)> _done = const [];
  var _entries = <RuleEntry>[];
  var _groups = <RuleGroup, List<RuleEntry>>{};

  /// The rules that came up in the learner's own conversations.
  List<String> _own = const [];

  /// The board of the cases has shown its idea in this visit.
  bool _boardShown = false;

  late final _groupLayer = _Layer(this), _ruleLayer = _Layer(this);
  ShowcaseController? _showcase;

  /// The open rule's example is on its way into its stage, or back.
  bool _wordsFly = false;

  final _area = GlobalKey();
  final _rows = <Object, GlobalKey>{}, _exampleKeys = <String, GlobalKey>{};

  bool get _help =>
      widget.level == CefrLevel.a0 || widget.level == CefrLevel.a1;

  @override
  void initState() {
    super.initState();
    if (widget.cards.has(widget.openAt)) {
      _open = widget.openAt;
      _alone = true;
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
    _groupLayer.flight.dispose();
    _ruleLayer.flight.dispose();
    _scroll.dispose();
    _showcase?.dispose();
    super.dispose();
  }

  // ---- A row becomes its page, and the page its row ----------------------------------

  /// The key of the row of a group or (its key) a rule.
  GlobalKey _rowOf(Object what) =>
      _rows[what] ??= GlobalKey(debugLabel: 'row $what');
  GlobalKey _exampleOf(String rule) =>
      _exampleKeys[rule] ??= GlobalKey(debugLabel: 'example $rule');

  /// [layer] comes out of the row of [what]. (In a `setState`.)
  void _grow(_Layer layer, Object what, {VoidCallback? landed}) {
    layer.closing = false;
    if (context.reduceMotion) {
      layer.rest();
      return;
    }
    layer
      ..from = _rowOf(what)
      ..landed = false;
    unawaited(
      layer.flight.forward(from: 0).then((_) {
        if (!mounted || layer.closing) return;
        landed?.call();
        setState(() => layer.landed = true);
      }),
    );
  }

  /// [layer] goes back into its row; then it is [gone].
  void _shrink(_Layer layer, VoidCallback gone) {
    final from = layer.from;
    if (from == null || context.reduceMotion || _rectOf(from) == null) {
      setState(() {
        gone();
        layer.rest();
      });
      return;
    }
    setState(() => layer.closing = true);
    unawaited(
      layer.flight.reverse().then((_) {
        if (!mounted || !layer.closing) return;
        setState(() {
          gone();
          layer.rest();
        });
      }),
    );
  }

  void _openGroup(RuleGroup group) {
    if (_group != null || _open != null) return;
    setState(() {
      _group = group;
      _grow(_groupLayer, group);
    });
  }

  void _closeGroup() {
    if (_group == null || _groupLayer.closing) return;
    _shrink(_groupLayer, () => _group = null);
  }

  void _openRule(RuleEntry rule) {
    if (_open != null || _groupLayer.closing) return;
    final key = rule.card.key, example = rule.example;
    _showcase?.dispose();
    _showcase = ShowcaseController();
    setState(() {
      _open = key;
      _visit++;
      _entered = false;
      _grow(_ruleLayer, key, landed: _showcase!.setDown);
      _wordsFly = _ruleLayer.moving && example != null;
    });
    // (The sentence leaves the words out that are brought to it; it is there
    // after this frame.)
    if (_wordsFly) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _ruleLayer.moving && _open == key) {
          _showcase?.carry(example!.places);
        }
      });
    }
  }

  /// The open rule goes back into its row.
  void _closeRule() {
    if (_open == null || _ruleLayer.closing) return;
    _showcase?.leave();
    // Its words fly back if the sentence still shows them.
    final example = _examples[_open];
    _wordsFly =
        example != null &&
        _showcase?.state == example.state &&
        _showcase?.wordsAt(example.places) != null;
    if (_wordsFly && _ruleLayer.from != null) {
      _showcase?.carry(example!.places);
    }
    _shrink(_ruleLayer, () {
      _open = null;
      _wordsFly = false;
    });
  }

  /// The card is done: back to where it was opened, or (opened alone) the page
  /// leaves.
  void _leaveCard() => _alone ? widget.onClose() : _closeRule();

  /// One page back; false: this is the first.
  bool _cross() {
    if (_open != null) {
      if (_alone) return false;
      _closeRule();
      return true;
    }
    if (_group == null) return false;
    _closeGroup();
    return true;
  }

  /// The same, but out of a round it leads to the rule first.
  bool _back() {
    if (_open != null && !_ruleLayer.closing && _inner.pop()) return true;
    return _cross();
  }

  /// Where [key]'s box is, from this page's top left corner; null: it isn't
  /// there.
  Rect? _rectOf(GlobalKey? key) {
    final box = key?.currentContext?.findRenderObject();
    final area = _area.currentContext?.findRenderObject();
    if (box is! RenderBox || area is! RenderBox) return null;
    if (!box.attached || !box.hasSize || !area.attached) return null;
    return box.localToGlobal(Offset.zero, ancestor: area) & box.size;
  }

  /// Where this page's top left corner is on the screen.
  Offset _areaAt() => switch (_area.currentContext?.findRenderObject()) {
    final RenderBox area when area.attached => area.localToGlobal(Offset.zero),
    _ => Offset.zero,
  };

  // ---- The page ----------------------------------------------------------------------

  /// The rules with where each stands now, and what was done of them.
  void _read() {
    _own = [
      for (final card in _cards)
        if (widget.learner?.ownExample(card.key) != null) card.key,
    ];
    final now = [
      for (final card in _cards)
        (
          RuleStanding.of(
            widget.learner?.practiceOf(card.key) ?? RulePractice.none,
          ),
          RuleHistory.of(widget.learner, card.key),
        ),
    ];
    if (_entries.length == _cards.length && listEquals(now, _done)) return;
    _done = now;
    _entries = [
      for (final (i, card) in _cards.indexed)
        (
          card: card,
          example: _examples[card.key],
          standing: now[i].$1,
          history: now[i].$2,
        ),
    ];
    _groups = {};
    for (final entry in _entries) {
      (_groups[RuleGroup.of(entry.card.key)] ??= []).add(entry);
    }
  }

  @override
  Widget build(BuildContext context) {
    _read();
    final card = widget.cards[_open], group = _group;
    return CoursePageFrame(
      onClose: widget.onClose,
      onBack: _back,
      onCross: _cross,
      fromCard: widget.fromCard,
      toEdge: true,
      leading: _alone ? null : _headings(context),
      child: Stack(
        key: _area,
        fit: StackFit.expand,
        children: [
          if (!_alone)
            _Behind(
              key: const ValueKey('list'),
              open: group != null || card != null,
              covered:
                  (group != null && !_groupLayer.moving) ||
                  (card != null && !_ruleLayer.moving),
              child: _list(context),
            ),
          if (group != null)
            _Behind(
              key: const ValueKey('group'),
              open: card != null,
              covered: card != null && !_ruleLayer.moving,
              child: GrownPage(
                flight: _groupLayer.flight,
                moving: _groupLayer.moving,
                closing: _groupLayer.closing,
                from: () => _rectOf(_groupLayer.from),
                at: _areaAt,
                child: GroupPage(
                  key: ValueKey('group-${group.name}'),
                  rules: _groups[group] ?? const [],
                  rowOf: _ruleRow,
                  help: _help,
                  cases: _casesOf(group),
                ),
              ),
            ),
          if (card != null) _rule(context, card),
        ],
      ),
    );
  }

  /// The open rule's page, over the page of its group.
  Widget _rule(BuildContext context, GrammarCard card) => GrownPage(
    key: const ValueKey('rule'),
    flight: _ruleLayer.flight,
    moving: _ruleLayer.moving,
    closing: _ruleLayer.closing,
    from: () => _rectOf(_ruleLayer.from),
    at: _areaAt,
    front: _wordsFly && _ruleLayer.moving
        ? RuleFlightPainter(
            example: () => switch ((
              _rectOf(_exampleOf(card.key)),
              _exampleOf(card.key).currentWidget,
            )) {
              (final box?, final ExampleView view) => (
                line: view.line,
                at: box.topLeft,
              ),
              _ => null,
            },
            sentence: () {
              final words = _showcase?.wordsAt(_examples[card.key]!.places);
              final area = _area.currentContext?.findRenderObject();
              return words == null || area is! RenderBox
                  ? null
                  : (words: words, at: area.globalToLocal(words.at));
            },
            ink: ExampleInk.of(context),
            stage: StageColors.of(context),
            e: () => RuleFlight.eased(
              _ruleLayer.flight.value,
              closing: _ruleLayer.closing,
            ),
            repaint: _ruleLayer.flight,
          )
        : null,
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
        openAt: _alone ? 0 : _examples[card.key]?.state ?? 0,
        held: !_ruleLayer.landed,
        cues: StepCues(
          active: true,
          // (Out of its row it is there already: nothing rises.)
          entered: _entered || _ruleLayer.from != null,
          onEntered: () => _entered = true,
          onNext: _leaveCard,
          back: _inner,
        ),
        onDone: () {},
      ),
    ),
  );

  /// Beside ×, and staying while the page scrolls: "Grammatik", then the open
  /// group's name; none over a rule, which has its own.
  Widget _headings(BuildContext context) {
    final rule = _open != null && !_ruleLayer.closing;
    final group = _groupLayer.closing ? null : _group;
    final (de, en) = group == null
        ? (GrammarScreen.heading, GrammarScreen.headingEn)
        : (group.de, group.en);
    return ExcludeSemantics(
      excluding: rule,
      child: AnimatedOpacity(
        opacity: rule ? 0 : 1,
        duration: context.motion(AppMotion.standard),
        // (One leaves before the next comes: their words never mix.)
        child: AnimatedSwitcher(
          duration: context.motion(AppMotion.standard),
          switchInCurve: const Interval(0.5, 1),
          switchOutCurve: const Interval(0.5, 1),
          layoutBuilder: (current, before) => Stack(
            alignment: Alignment.centerLeft,
            children: [...before, ?current],
          ),
          child: Padding(
            key: ValueKey(de),
            padding: const EdgeInsets.only(left: Space.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: GermanText(
                    de,
                    style: context.text.headlineSmall?.copyWith(
                      color: context.colors.onSurface,
                    ),
                  ),
                ),
                if (_help) HelpLine(en),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final own = _own.take(GrammarScreen.cameUpAtMost).toSet();
    final rows = [
      if (!_grouped)
        for (final rule in _entries) _ruleRow(rule)
      else
        for (final group in RuleGroup.values)
          if (_groups[group] case final rules?)
            KeyedSubtree(
              key: ValueKey('grammar-group-${group.name}'),
              child: GroupRow(
                key: _rowOf(group),
                group: group,
                rules: rules,
                help: _help,
                cameUp: rules.any((r) => own.contains(r.card.key)),
                now: widget.clock?.call(),
                onTap: () => _openGroup(group),
              ),
            ),
    ];
    return SingleChildScrollView(
      key: const PageStorageKey('grammar'),
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        Space.xs,
        Space.lg,
        Space.lg + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.sm,
        children: [
          for (final (i, row) in rows.indexed)
            RiseIn(progress: _in, index: i.clamp(0, 7), count: 8, child: row),
        ],
      ),
    );
  }

  Widget _ruleRow(RuleEntry rule) {
    final key = rule.card.key;
    return KeyedSubtree(
      key: ValueKey('grammar-$key'),
      child: RuleRow(
        key: _rowOf(key),
        rule: rule,
        help: _help,
        exampleKey: _exampleOf(key),
        away: _open == key && _wordsFly && _ruleLayer.moving,
        cameUp: _own.contains(key),
        now: widget.clock?.call(),
        onTap: () => _openRule(rule),
      ),
    );
  }

  /// "Fälle" begins with the board of the cases; "Wer sieht wen?" comes with
  /// A2.
  CasesPage? _casesOf(RuleGroup group) => group != RuleGroup.cases
      ? null
      : CasesPage(
          who: _level.index >= TopicLevel.a2.index,
          shows: !_boardShown && !_groupLayer.moving,
          onShown: () => _boardShown = true,
        );
}

/// A page with another one [open] over it: it takes no tap and isn't read, and
/// once it is [covered] it isn't drawn either. It keeps its place.
class _Behind extends StatelessWidget {
  const _Behind({
    super.key,
    required this.open,
    required this.covered,
    required this.child,
  });

  final bool open, covered;
  final Widget child;

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: covered,
    child: TickerMode(
      enabled: !open,
      child: IgnorePointer(
        ignoring: open,
        child: ExcludeSemantics(excluding: open, child: child),
      ),
    ),
  );
}
