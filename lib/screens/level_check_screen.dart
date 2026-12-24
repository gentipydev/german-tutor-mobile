import 'dart:async';

import 'package:flutter/material.dart';

import '../course/level_check.dart';
import '../grammar/grammar.dart';
import '../learner/learner_profile.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/continue_button.dart';
import '../widgets/course/course_page.dart';
import '../widgets/light.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/spoken_language.dart';
import '../widgets/topics/single_step.dart';
import '../widgets/topics/step_cues.dart';
import '../widgets/topics/topic_card.dart';
import 'review_screen.dart' show SessionLine;

enum _Phase { intro, items, passed, notYet }

/// The Stufen-Check's page (the course, phase 4): what it is, its exercises
/// (the level's core rules, words, listening), then either the next level, which
/// the learner takes or leaves for later, or the rules and units worth another
/// look. No score, no grade.
class LevelCheckScreen extends StatefulWidget {
  const LevelCheckScreen({
    super.key,
    required this.level,
    required this.items,
    required this.titleOf,
    required this.help,
    required this.onResult,
    required this.onNextLevel,
    required this.onTopic,
    required this.onClose,
    this.grammar,
    this.onRule,
    this.onRuleAnswered,
    this.passedBefore = false,
    this.tutor,
    this.fromCard = false,
    this.seed = 1,
  });

  final CefrLevel level;
  final List<CheckItem> items;
  final String Function(String topicId) titleOf;

  /// English under the German (A0–A1).
  final bool help;

  /// The last exercise was answered: passed or not.
  final ValueChanged<bool> onResult;

  /// "Weiter mit A2": the learner takes the next level.
  final ValueChanged<CefrLevel> onNextLevel;

  /// A unit worth another look was tapped.
  final ValueChanged<String> onTopic;

  /// The grammar cards, for the names of the rules worth another look, and what
  /// opens one ([onRule], by its pattern). Null: the units alone are named.
  final GrammarSet? grammar;
  final ValueChanged<String>? onRule;

  /// An exercise that tests a rule was answered: it counts for the rule.
  final void Function(String rule, bool right)? onRuleAnswered;
  final VoidCallback onClose;

  /// Passed another day: the page opens at the next level's offer.
  final bool passedBefore;
  final String? tutor;
  final bool fromCard;
  final int seed;

  static const heading = 'Stufen-Check';
  static const start = 'Los geht\'s';
  static const later = 'Später';
  static const laterEn = 'Later';
  static const notYet = 'Noch ein bisschen Übung';
  static const notYetEn = 'A little more practice';
  static const lookAgain = 'Diese Themen helfen dir dabei:';
  static const lookAgainEn = 'These topics will help you:';
  static const anytime = 'Den Check gibt es jederzeit wieder.';
  static const anytimeEn = 'You can take the check again at any time.';

  static String intro(int count) =>
      '$count kurze Übungen aus allen deinen Themen. '
      'Danach kannst du auf die nächste Stufe.';
  static String introEn(int count) =>
      '$count short exercises from all your topics. '
      'Then the next level is open to you.';
  static String introWithRules(int count, int minutes) =>
      '$count kurze Übungen zu den wichtigsten Regeln, zu Wörtern und zum '
      'Hören, etwa $minutes Minuten. Danach kannst du auf die nächste Stufe.';
  static String introWithRulesEn(int count, int minutes) =>
      '$count short exercises on the most important rules, on words and on '
      'listening, about $minutes minutes. Then the next level is open to you.';
  static String passedLine(CefrLevel level) => 'Geschafft: ${level.code}!';
  static String passedEn(CefrLevel level) => 'You have done ${level.code}!';
  static String next(CefrLevel level) => 'Weiter mit ${level.code}';

  @override
  State<LevelCheckScreen> createState() => _LevelCheckScreenState();
}

class _LevelCheckScreenState extends State<LevelCheckScreen>
    with SingleTickerProviderStateMixin {
  late var _phase = widget.passedBefore ? _Phase.passed : _Phase.intro;
  int _at = 0;
  final _score = CheckScore();

  /// The rules missed, as they came.
  final _rules = <String>[];

  /// Whether it asks the level's core rules: then each area needs its half.
  /// Without them it is the check it was.
  late final bool _withRules = widget.items.any((i) => i.core);
  final _entered = <int>{};
  final _answered = <int>{};
  final _missed = <String, int>{};
  late final _check = AnimationController(
    vsync: this,
    duration: TopicCheck.draw,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_phase == _Phase.passed && _check.value == 0) _draw();
  }

  @override
  void dispose() {
    _check.dispose();
    super.dispose();
  }

  void _draw() {
    if (context.reduceMotion) {
      _check.value = 1;
    } else {
      unawaited(_check.forward(from: 0));
    }
  }

  void _answer(int at, bool right) {
    if (!_answered.add(at)) return;
    final CheckItem(:topicId, :area, :rule) = widget.items[at];
    _score.add(area, right: right);
    if (rule != null) widget.onRuleAnswered?.call(rule, right);
    if (right) return;
    if (area == CheckArea.grammar && _cardOf(rule) != null) {
      _rules.add(rule!);
    } else {
      _missed[topicId] = (_missed[topicId] ?? 0) + 1;
    }
  }

  GrammarCard? _cardOf(String? rule) =>
      widget.onRule == null ? null : widget.grammar?[rule];

  void _next(int from) {
    if (!mounted || from != _at || _phase != _Phase.items) return;
    if (_at + 1 < widget.items.length) {
      setState(() => _at++);
      return;
    }
    final passed = _score.passes(eachArea: _withRules);
    setState(() => _phase = passed ? _Phase.passed : _Phase.notYet);
    widget.onResult(passed);
    if (passed) _draw();
  }

  @override
  Widget build(BuildContext context) => CoursePageFrame(
    onClose: widget.onClose,
    fromCard: widget.fromCard,
    closeLabel: 'Beenden',
    middle: _phase == _Phase.items
        ? SessionLine(at: _at, of: widget.items.length)
        : null,
    child: AnimatedSwitcher(
      duration: context.motion(AppMotion.standard),
      switchInCurve: AppMotion.curveEnter,
      switchOutCurve: Curves.easeOut,
      layoutBuilder: (current, before) =>
          Stack(fit: StackFit.expand, children: [...before, ?current]),
      child: KeyedSubtree(
        key: ValueKey((_phase, _phase == _Phase.items ? _at : 0)),
        child: switch (_phase) {
          _Phase.intro => _intro(context),
          _Phase.items => _item(_at),
          _Phase.passed => _passed(context),
          _Phase.notYet => _notYet(context),
        },
      ),
    ),
  );

  Widget _item(int at) => SingleStepView(
    step: widget.items[at].step,
    help: widget.help,
    seed: widget.seed + 41 * at,
    tutor: widget.tutor,
    rule: widget.items[at].rule,
    explains: _withRules,
    cues: StepCues(
      active: at == _at,
      entered: _entered.contains(at),
      onEntered: () => _entered.add(at),
      onNext: () => _next(at),
    ),
    onAnswer: (right) => _answer(at, right),
  );

  Widget _page(BuildContext context, List<Widget> children) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );

  Widget _title(BuildContext context, String text, String en) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(
        header: true,
        liveRegion: true,
        child: GermanText(
          text,
          textAlign: TextAlign.center,
          style: context.text.headlineSmall?.copyWith(
            color: context.colors.onSurface,
          ),
        ),
      ),
      if (widget.help) HelpLine(en, textAlign: TextAlign.center),
    ],
  );

  Widget _line(BuildContext context, String text, String en) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      GermanText(
        text,
        textAlign: TextAlign.center,
        style: context.text.bodyLarge?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      if (widget.help) HelpLine(en, textAlign: TextAlign.center),
    ],
  );

  /// About twelve seconds an exercise.
  static int _minutes(int count) => (count / 5).ceil();

  Widget _intro(BuildContext context) {
    final count = widget.items.length;
    return _page(context, [
      _title(
        context,
        '${LevelCheckScreen.heading} ${widget.level.code}',
        'Level check',
      ),
      const SizedBox(height: Space.sm),
      if (_withRules)
        _line(
          context,
          LevelCheckScreen.introWithRules(count, _minutes(count)),
          LevelCheckScreen.introWithRulesEn(count, _minutes(count)),
        )
      else
        _line(
          context,
          LevelCheckScreen.intro(count),
          LevelCheckScreen.introEn(count),
        ),
      const SizedBox(height: Space.lg),
      ContinueButton(
        text: LevelCheckScreen.start,
        onPressed: () => setState(() => _phase = _Phase.items),
      ),
    ]);
  }

  Widget _passed(BuildContext context) {
    final next = LevelCheck.after(widget.level);
    return _page(context, [
      LightRing(
        progress: _check,
        color: context.tutorColors.success,
        reach: 30,
        child: SizedBox.square(
          dimension: 84,
          child: Center(child: TopicCheck(progress: _check, size: 52)),
        ),
      ),
      const SizedBox(height: Space.md),
      _title(
        context,
        LevelCheckScreen.passedLine(widget.level),
        LevelCheckScreen.passedEn(widget.level),
      ),
      const SizedBox(height: Space.lg),
      if (next != null) ...[
        ContinueButton(
          text: LevelCheckScreen.next(next),
          onPressed: () => widget.onNextLevel(next),
        ),
        const SizedBox(height: Space.xs),
      ],
      TextButton(
        onPressed: widget.onClose,
        child: Semantics(
          attributedLabel: german(LevelCheckScreen.later),
          excludeSemantics: true,
          child: Column(
            children: [
              const Text(LevelCheckScreen.later),
              if (widget.help) const HelpLine(LevelCheckScreen.laterEn),
            ],
          ),
        ),
      ),
    ]);
  }

  Widget _notYet(BuildContext context) {
    final most = _missed.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return _page(context, [
      _title(context, LevelCheckScreen.notYet, LevelCheckScreen.notYetEn),
      const SizedBox(height: Space.md),
      _line(context, LevelCheckScreen.lookAgain, LevelCheckScreen.lookAgainEn),
      const SizedBox(height: Space.sm),
      // (Three at most: the rules missed first, they are what is new here.)
      for (final rule in _rules.take(most.isEmpty ? 3 : 2))
        _again(context, _cardOf(rule)!.titleDe, () => widget.onRule!(rule)),
      for (final MapEntry(:key) in most.take(_rules.isEmpty ? 2 : 1))
        _again(context, widget.titleOf(key), () => widget.onTopic(key)),
      const SizedBox(height: Space.xs),
      _line(context, LevelCheckScreen.anytime, LevelCheckScreen.anytimeEn),
      const SizedBox(height: Space.lg),
      ContinueButton(text: 'Fertig', onPressed: widget.onClose),
    ]);
  }

  /// Something worth another look, to open.
  Widget _again(BuildContext context, String title, VoidCallback onTap) =>
      Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: NotebookCard(
          onTap: onTap,
          child: Row(
            children: [
              Expanded(
                child: GermanText(
                  title,
                  style: context.text.titleMedium?.copyWith(
                    color: context.colors.onSurface,
                  ),
                ),
              ),
              ExcludeSemantics(
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 20,
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
}
