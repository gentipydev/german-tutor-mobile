import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../answer_chip.dart';
import '../continue_button.dart';
import '../light.dart';
import '../notebook/notebook_parts.dart';
import '../placement/answer_card.dart';
import '../placement/placement_metrics.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import 'reading_view.dart';
import 'reply_card.dart';
import 'step_cues.dart';
import 'topic_parts.dart';

/// Argumente (B1–C2): six points on the topic's question, three for each
/// view.
///
/// 1. The learner picks the first view's three. Each counts once, right if
///    it came at the first try ([onAnswer] 0–2). A point of the other view
///    fades where it is.
/// 2. They put the three into a statement, after the view's connectors
///    ("Erstens …, Außerdem …, Deshalb …"): right if the point that follows
///    from the others comes last (3). Otherwise it goes there.
/// 3. The same for the other view's three (4).
///
/// Then both statements stand side by side: both sides fairly, no verdict.
class ArgueStepView extends StatefulWidget {
  const ArgueStepView({
    super.key,
    required this.step,
    required this.seed,
    required this.cues,
    required this.onAnswer,
  });

  final ArgueStep step;
  final int seed;
  final StepCues cues;

  /// Answer [q] (0–4) given: right at the first try or not.
  final void Function(int q, bool right) onAnswer;

  static const heading = 'Argumente';
  static const pickLine = 'Welche drei Punkte passen dazu?';
  static const orderLine = 'Bring sie in eine gute Reihenfolge.';
  static const otherLine = 'Und die andere Seite:';

  /// A view's statement: its connectors, each with its point after it.
  static String statement(ArgueStep step, ArgueSide side, List<String> ids) => [
    for (final (i, id) in ids.indexed)
      '${side.connectors[i]} ${step.point(id).after}',
  ].join(' ');

  @override
  State<ArgueStepView> createState() => _ArgueStepViewState();
}

enum _Phase { pick, orderFirst, orderSecond, done }

class _ArgueStepViewState extends State<ArgueStepView>
    with TickerProviderStateMixin, StepTimers {
  late final _in = AnimationController(vsync: this, duration: RiseIn.total(8));
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  final _scroll = ScrollController();

  ArgueStep get _step => widget.step;

  /// The six points as shown for the pick.
  late final List<String> _shown = [for (final p in _step.points) p.id]
    ..shuffle(math.Random(widget.seed));

  /// Each view's three in the order they're shown for the ordering.
  late final List<List<String>> _toOrder = [
    for (final (i, side) in _step.sides.indexed)
      [...side.points]..shuffle(math.Random(widget.seed + 7 * (i + 1))),
  ];

  _Phase _phase = _Phase.pick;
  final _found = <String>[];
  final _wrong = <String>{};
  bool _missed = false;

  /// What each view has in its slots, in order.
  final _placed = [<String>[], <String>[]];

  /// How each view's statement was judged; null while open.
  final _judged = <bool?>[null, null];
  String? _shining;
  bool _begun = false, _busy = false;

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(ArgueStepView old) {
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
    } else {
      unawaited(_in.forward());
    }
    widget.cues.onEntered();
  }

  @override
  void dispose() {
    _in.dispose();
    _ring.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _shine(String id) {
    _shining = id;
    if (!context.reduceMotion) {
      after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
    }
  }

  // ---- 1. The first view's points -----------------------------------------------

  void _pick(String id) {
    if (_phase != _Phase.pick || _busy) return;
    if (_found.contains(id) || _wrong.contains(id)) return;
    final mine = _step.sides.first.points.contains(id);
    if (!mine) {
      HapticFeedback.selectionClick();
      setState(() {
        _wrong.add(id);
        _missed = true;
      });
      return;
    }
    unawaited(HapticFeedback.lightImpact());
    widget.onAnswer(_found.length, !_missed);
    setState(() {
      _found.add(id);
      _missed = false;
      _shine(id);
    });
    if (_found.length == 3) {
      _busy = true;
      after(const Duration(milliseconds: 900), () {
        setState(() {
          _busy = false;
          _phase = _Phase.orderFirst;
        });
      });
    }
  }

  // ---- 2 and 3. Each view's statement ---------------------------------------------

  int get _side => _phase == _Phase.orderFirst ? 0 : 1;

  void _place(String id) {
    if (_phase != _Phase.orderFirst && _phase != _Phase.orderSecond) return;
    final s = _side;
    if (_judged[s] != null || _busy) return;
    HapticFeedback.selectionClick();
    setState(() {
      final placed = _placed[s];
      if (placed.contains(id)) {
        placed.remove(id);
      } else if (placed.length < 3) {
        placed.add(id);
      }
    });
    if (_placed[s].length == 3) {
      _busy = true;
      after(const Duration(milliseconds: 380), () => _judge(s));
    }
  }

  void _judge(int s) {
    final side = _step.sides[s];
    final placed = _placed[s];
    if (placed.length != 3) {
      _busy = false;
      return;
    }
    final right = placed.last == side.conclusion;
    widget.onAnswer(3 + s, right);
    setState(() {
      _judged[s] = right;
      if (right) {
        unawaited(HapticFeedback.lightImpact());
        _shine(side.conclusion);
      } else {
        // The point that follows from the others goes last.
        _placed[s] = [
          ...placed.where((id) => id != side.conclusion),
          side.conclusion,
        ];
      }
    });
    after(Duration(milliseconds: right ? 1100 : 1900), () {
      setState(() {
        _busy = false;
        _phase = s == 0 ? _Phase.orderSecond : _Phase.done;
      });
    });
  }

  // ---- The page -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StepHeading(
          ArgueStepView.heading,
          english: 'Arguments',
          help: false,
        ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.xs,
              Space.lg,
              Space.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RiseIn(
                  progress: _in,
                  index: 0,
                  count: 8,
                  child: GermanText(
                    _step.question,
                    style: context.text.titleMedium?.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(height: Space.md),
                // The statements made so far, side by side.
                for (final s in [0, 1])
                  if (_judged[s] != null &&
                      (s == 0
                          ? _phase != _Phase.orderFirst
                          : _phase == _Phase.done))
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.md),
                      child: _Statement(
                        view: _step.sides[s].view,
                        text: ArgueStepView.statement(
                          _step,
                          _step.sides[s],
                          _placed[s],
                        ),
                      ),
                    ),
                AnimatedSwitcher(
                  duration: context.motion(AppMotion.enter),
                  switchInCurve: AppMotion.settle,
                  switchOutCurve: AppMotion.curve,
                  transitionBuilder: (child, animation) =>
                      FadeTransition(opacity: animation, child: child),
                  child: KeyedSubtree(
                    key: ValueKey(_phase),
                    child: switch (_phase) {
                      _Phase.pick => _pickPart(context),
                      _Phase.orderFirst ||
                      _Phase.orderSecond => _orderPart(context),
                      _Phase.done => const SizedBox(width: double.infinity),
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.md, top: Space.xs),
          child: Center(
            child: AnimatedOpacity(
              opacity: _phase == _Phase.done ? 1 : 0,
              duration: context.motion(AppMotion.standard),
              child: IgnorePointer(
                ignoring: _phase != _Phase.done,
                child: ExcludeSemantics(
                  excluding: _phase != _Phase.done,
                  child: ContinueButton(onPressed: widget.cues.onNext),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _viewLabel(BuildContext context, String view) =>
      Align(alignment: Alignment.centerLeft, child: _ViewChip(view));

  Widget _pickPart(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RiseIn(
        progress: _in,
        index: 1,
        count: 8,
        child: _viewLabel(context, _step.sides.first.view),
      ),
      const SizedBox(height: Space.xs + 2),
      RiseIn(
        progress: _in,
        index: 1,
        count: 8,
        child: GermanText(
          ArgueStepView.pickLine,
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ),
      const SizedBox(height: Space.sm + 2),
      for (final (i, id) in _shown.indexed)
        RiseIn(
          progress: _in,
          index: i + 2,
          count: 8,
          child: Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: WideReplyCard(
              text: _step.point(id).de,
              look: _found.contains(id)
                  ? CardLook.right
                  : _wrong.contains(id)
                  ? CardLook.dimmed
                  : CardLook.idle,
              ring: _shining == id ? _ring : null,
              onTap: _found.contains(id) || _wrong.contains(id)
                  ? null
                  : () => _pick(id),
            ),
          ),
        ),
    ],
  );

  Widget _orderPart(BuildContext context) {
    final s = _side;
    final side = _step.sides[s];
    final placed = _placed[s];
    final judged = _judged[s];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s == 1)
          GermanText(
            ArgueStepView.otherLine,
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        if (s == 1) const SizedBox(height: Space.xs),
        _viewLabel(context, side.view),
        const SizedBox(height: Space.xs + 2),
        GermanText(
          ArgueStepView.orderLine,
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: Space.sm + 2),
        for (var k = 0; k < 3; k++)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: _Slot(
              connector: side.connectors[k],
              text: k < placed.length ? _step.point(placed[k]).after : null,
              look: k >= placed.length
                  ? CardLook.idle
                  : judged == null
                  ? CardLook.chosen
                  : judged
                  ? CardLook.right
                  : CardLook.reveal,
              ring: judged == true && k == 2 ? _ring : null,
              onTap: k < placed.length && judged == null
                  ? () => _place(placed[k])
                  : null,
            ),
          ),
        const SizedBox(height: Space.xs),
        for (final id in _toOrder[s])
          if (!placed.contains(id))
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: WideReplyCard(
                text: _step.point(id).de,
                onTap: judged == null ? () => _place(id) : null,
              ),
            ),
      ],
    );
  }
}

/// A view's name, on a quiet chip.
class _ViewChip extends StatelessWidget {
  const _ViewChip(this.view);

  final String view;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.sm + 2,
        vertical: 4,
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
        view,
        style: context.text.labelLarge?.copyWith(color: context.colors.primary),
      ),
    );
  }
}

/// One place in a view's statement: its connector, and the point put after
/// it (or a quiet line waiting for one).
class _Slot extends StatelessWidget {
  const _Slot({
    required this.connector,
    required this.text,
    required this.look,
    this.ring,
    this.onTap,
  });

  final String connector;
  final String? text;
  final CardLook look;
  final Animation<double>? ring;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = PlacementCard.colorsFor(
      look,
      scheme: context.colors,
      tutor: context.tutorColors,
    );
    final empty = text == null;
    final style = PlacementMetrics.replyStyle(context.text);
    return Semantics(
      button: onTap != null,
      attributedLabel: german(empty ? '$connector …' : '$connector $text'),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onTap,
        child: LightRing(
          progress: ring ?? kAlwaysDismissedAnimation,
          color: context.tutorColors.success,
          radius: ReplyCard.radius,
          child: AnimatedContainer(
            duration: context.motion(const Duration(milliseconds: 300)),
            curve: AppMotion.settle,
            constraints: const BoxConstraints(
              minHeight: PlacementMetrics.tapHeight,
            ),
            padding: PlacementMetrics.replyPadding,
            decoration: BoxDecoration(
              color: empty ? Colors.transparent : colors.fill,
              borderRadius: BorderRadius.circular(ReplyCard.radius),
              border: Border.all(
                color: colors.edge,
                width: empty ? Hairline.shape : colors.edgeWidth,
              ),
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: connector,
                    style: style.copyWith(
                      color: context.colors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextSpan(
                    text: empty ? ' …' : ' $text',
                    style: style.copyWith(
                      color: empty
                          ? context.colors.onSurfaceVariant
                          : colors.ink,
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

/// A view's statement as the learner built it, on its paper.
class _Statement extends StatelessWidget {
  const _Statement({required this.view, required this.text});

  final String view, text;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: SpeechBubble.fillFor(scheme),
        borderRadius: BorderRadius.circular(SpeechBubble.radius),
        boxShadow: SpeechBubble.shadowsFor(scheme),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.md + 2,
          Space.sm + 4,
          Space.md + 2,
          Space.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ViewChip(view),
            const SizedBox(height: Space.sm),
            GermanText(
              text,
              style: context.text.bodyLarge?.copyWith(
                color: scheme.onSurface,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
