import 'dart:async';

import 'package:flutter/material.dart';

import '../grammar/grammar.dart';
import '../grammar/grammar_learner.dart';
import '../learner/learner_profile.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../topics/topic_models.dart';
import '../widgets/course/course_page.dart';
import '../widgets/grammar/grammar_card_view.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/topics/step_cues.dart';
import '../widgets/topics/topic_parts.dart';

/// Grammatik (the course, phase 4): the grammar cards as a list, by level
/// (A1's for a beginner, A2's after them), each with its quiet "geübt";
/// one opens in place. Opened at a card ([openAt]: from the notebook's Üben,
/// a review card, Heute), it shows that card alone, and leaves from there.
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
  static const subtitle = 'Eine Regel, zwei Beispiele, ein paar Übungen';
  static const subtitleEn = 'One rule, two examples, a few exercises';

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

  late final List<GrammarCard> _cards = widget.cards.upTo(
    TopicLevel.ofLearner(widget.level),
  );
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
      child: AnimatedSwitcher(
        duration: context.motion(AppMotion.standard),
        switchInCurve: AppMotion.curveEnter,
        switchOutCurve: Curves.easeOut,
        layoutBuilder: (current, before) =>
            Stack(fit: StackFit.expand, children: [...before, ?current]),
        child: card == null
            ? KeyedSubtree(key: const ValueKey('list'), child: _list(context))
            : GrammarCardView(
                key: ValueKey('card-$_visit-${card.key}'),
                card: card,
                help: _help,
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
    final levels = {for (final c in _cards) c.level};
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
          GrammarScreen.subtitle,
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        if (_help) const HelpLine(GrammarScreen.subtitleEn),
        const SizedBox(height: Space.sm),
        for (final level in levels) ...[
          if (levels.length > 1) SectionHeading(level.code),
          for (final card in _cards)
            if (card.level == level)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: rise(_row(context, card)),
              ),
        ],
      ],
    );
  }

  Widget _row(BuildContext context, GrammarCard card) {
    final mine = widget.learner?.ownExample(card.key) != null;
    final done = widget.learner?.practised(card.key) ?? false;
    final muted = context.colors.onSurfaceVariant;
    return NotebookCard(
      key: ValueKey('grammar-${card.key}'),
      onTap: () => _show(card.key),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: GermanText(
                  card.titleDe,
                  style: context.text.titleMedium?.copyWith(
                    color: context.colors.onSurface,
                  ),
                ),
              ),
              if (done) ...[
                const SizedBox(width: Space.sm),
                PractisedMark(help: _help),
              ],
            ],
          ),
          const SizedBox(height: 2),
          GermanText(
            card.examples.first.de,
            style: context.text.bodyMedium?.copyWith(color: muted),
          ),
          if (mine) ...[
            const SizedBox(height: Space.xs),
            GermanText(
              GrammarScreen.cameUp,
              style: context.text.labelMedium?.copyWith(
                color: context.colors.primary,
              ),
            ),
            if (_help) const HelpLine(GrammarScreen.cameUpEn),
          ],
        ],
      ),
    );
  }
}
