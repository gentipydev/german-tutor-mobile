import 'dart:async';

import 'package:flutter/material.dart';

import '../grammar/grammar.dart';
import '../grammar/grammar_learner.dart';
import '../grammar/next_rule.dart';
import '../grammar/path.dart';
import '../grammar/practice.dart';
import '../grammar/rule_motion.dart';
import '../learner/learner_profile.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../topics/topic_models.dart';
import '../widgets/course/course_page.dart';
import '../widgets/grammar/answer_parts.dart';
import '../widgets/grammar/grammar_card_view.dart';
import '../widgets/grammar/motion_glyph.dart';
import '../widgets/grammar/practice_ring.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/topics/step_cues.dart';
import '../widgets/topics/topic_parts.dart';

/// Grammatik (the course, phase 4): the rules as a list, the learner's own
/// level first and in the path's order ([GrammarSet.listFor]), the next one
/// marked ([NextRule]), each with a small drawing of how it
/// moves, a sentence of it, and a fine ring of how much of it is practised
/// (since 2026-12-21). One opens in place. Opened at a card ([openAt]: from
/// the notebook's Üben, a review card, Heute), it shows that card alone, and
/// leaves from there.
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

  /// The pattern whose card to open; null: the list.
  final String? openAt;
  final VoidCallback onClose;

  /// It comes out of the menu's card (its cover dissolves).
  final bool fromCard;

  static const heading = 'Grammatik';
  static const headingEn = 'Grammar';
  static const subtitle = 'Regeln zum Ausprobieren und Üben';
  static const subtitleEn = 'Rules to try out and practise';

  /// The same for cards that are no sentences to play with (an older
  /// backend's set).
  static const subtitlePlain = 'Eine Regel, zwei Beispiele, ein paar Übungen';
  static const subtitlePlainEn = 'One rule, two examples, a few exercises';

  /// Over the rules of each level: the learner's own, what came before it,
  /// what comes after.
  static ({String de, String en}) headingOf(TopicLevel at, TopicLevel own) {
    final code = at.code;
    if (at == own) return (de: 'Deine Stufe: $code', en: 'Your level: $code');
    return at.index < own.index
        ? (de: 'Davor: $code', en: 'Before that: $code')
        : (de: 'Danach: $code', en: 'After that: $code');
  }

  /// On the next rule of the path (A0 to A2).
  static const nextUp = 'Als Nächstes';
  static const nextUpEn = 'Next';

  /// On a card that came up in the learner's own conversations.
  static const cameUp = 'Kam in deinen Gesprächen vor';
  static const cameUpEn = 'Came up in your conversations';

  @override
  State<GrammarScreen> createState() => _GrammarScreenState();
}

class _GrammarScreenState extends State<GrammarScreen>
    with SingleTickerProviderStateMixin {
  String? _open;

  /// Opened at a card: there is no list behind it.
  bool _alone = false;
  final _inner = InnerBack();
  final _scroll = ScrollController();
  int _visit = 0;
  bool _entered = false;

  late final TopicLevel _level = TopicLevel.ofLearner(widget.level);
  late final _groups = widget.cards.listFor(_level);

  /// How each rule moves; null: no scene to read it from.
  late final _motions = {
    for (final card in widget.cards.cards)
      if (card.scene case final scene?) card.key: RuleMotion.of(scene),
  };
  late final _in = AnimationController(vsync: this, duration: RiseIn.total(8));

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
    _scroll.dispose();
    super.dispose();
  }

  void _show(String key) => setState(() {
    _open = key;
    _visit++;
    _entered = false;
  });

  /// The card closes: back to the list, or (opened alone) the page leaves.
  void _leaveCard() {
    if (_alone) {
      widget.onClose();
    } else {
      setState(() => _open = null);
    }
  }

  bool _back() {
    if (_open == null) return false;
    if (_inner.pop()) return true;
    if (_alone) return false;
    setState(() => _open = null);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.cards[_open];
    return CoursePageFrame(
      onClose: widget.onClose,
      onBack: _back,
      fromCard: widget.fromCard,
      toEdge: card == null,
      child: OneThenNext(
        child: card == null
            ? KeyedSubtree(key: const ValueKey('list'), child: _list(context))
            : GrammarCardView(
                key: ValueKey('card-$_visit-${card.key}'),
                card: card,
                help: _help,
                level: _level,
                learner: widget.learner,
                seed: card.key.length + 13 * _visit,
                doneText: 'Fertig',
                cues: StepCues(
                  active: true,
                  entered: _entered,
                  onEntered: () => _entered = true,
                  onNext: _leaveCard,
                  back: _inner,
                ),
                onDone: () {},
              ),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final plays = widget.cards.plays;
    final next = _next;
    var place = 0;
    Widget rise(Widget child) => RiseIn(
      progress: _in,
      index: (place++).clamp(0, 7),
      count: 8,
      child: child,
    );
    return ListView(
      key: const PageStorageKey('grammar'),
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        0,
        Space.lg,
        Space.xl + MediaQuery.paddingOf(context).bottom,
      ),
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
        const SizedBox(height: 2),
        GermanText(
          plays ? GrammarScreen.subtitle : GrammarScreen.subtitlePlain,
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        if (_help)
          HelpLine(
            plays ? GrammarScreen.subtitleEn : GrammarScreen.subtitlePlainEn,
          ),
        const SizedBox(height: Space.sm),
        for (final (i, group) in _groups.indexed) ...[
          if (_groups.length > 1) ...[
            if (i > 0) const SizedBox(height: Space.sm),
            _levelHeading(group.level),
          ],
          for (final card in group.cards)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: rise(_row(context, card, next: card.key == next)),
            ),
        ],
      ],
    );
  }

  Widget _levelHeading(TopicLevel level) {
    final (:de, :en) = GrammarScreen.headingOf(level, _level);
    return Semantics(
      header: true,
      child: SectionHeading(de, help: _help ? en : null),
    );
  }

  /// The next rule on the path; null: none is left, or there is no path.
  String? get _next =>
      GrammarPath.current.isEmpty || _level.index > TopicLevel.a2.index
      ? null
      : NextRule.of(
          widget.learner,
          cards: widget.cards,
          level: _level,
        ).next?.key;

  Widget _row(BuildContext context, GrammarCard card, {bool next = false}) {
    final learner = widget.learner;
    final mine = learner?.ownExample(card.key) != null;
    final marks = learner?.marksOf(card.key) ?? PracticeMarks.none;
    final share = PracticeRound.share(
      card.practice,
      level: _level,
      marks: marks,
    );
    final muted = context.colors.onSurfaceVariant;
    return NotebookCard(
      key: ValueKey('grammar-${card.key}'),
      onTap: () => _show(card.key),
      child: Row(
        children: [
          if (_motions[card.key] case final motion?) ...[
            MotionGlyph(motion),
            const SizedBox(width: Space.md),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GermanText(
                  card.titleDe,
                  style: context.text.titleMedium?.copyWith(
                    color: context.colors.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                GermanText(
                  card.scene?.frames.first.text ?? card.examples.first.de,
                  style: context.text.bodyMedium?.copyWith(color: muted),
                ),
                for (final (de, en) in [
                  if (next) (GrammarScreen.nextUp, GrammarScreen.nextUpEn),
                  if (mine) (GrammarScreen.cameUp, GrammarScreen.cameUpEn),
                ]) ...[
                  const SizedBox(height: Space.xs),
                  GermanText(
                    de,
                    style: context.text.labelMedium?.copyWith(
                      color: context.colors.primary,
                    ),
                  ),
                  if (_help) HelpLine(en),
                ],
              ],
            ),
          ),
          if (card.practice.isNotEmpty) ...[
            const SizedBox(width: Space.sm),
            PracticeRing(share: share),
          ] else if (marks.practised) ...[
            const SizedBox(width: Space.sm),
            PractisedMark(help: _help),
          ],
        ],
      ),
    );
  }
}
