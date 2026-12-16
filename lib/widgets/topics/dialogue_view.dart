import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../placement/placement_items.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../continue_button.dart';
import '../notebook/notebook_parts.dart';
import '../placement/answer_card.dart';
import '../placement/placement_metrics.dart';
import '../speech_bubble.dart';
import 'reply_card.dart';
import 'step_cues.dart';
import 'topic_card_layout.dart';
import 'topic_parts.dart';

/// The dialogue of a topic: the partner's lines come one after another into
/// a chat that grows from the bottom; where the learner answers, three
/// replies and "Weiß nicht" rise below it.
///
/// It starts the first time its step is shown ([StepCues.active]) and waits
/// while the learner is on another step, then resumes where it stopped;
/// each reply picked counts as it's picked ([onAnswer]).
///
/// A right pick turns sage, sends one ring of light and flies into the chat,
/// where it is the learner's line (it settles into the learner's own quiet
/// tint). A wrong one stays where it is, faded, and the right one lights up
/// where it is; a moment later that one goes into the chat, and the talk
/// goes on. With reduce motion nothing travels: each line is in its place at
/// once; the pauses stay.
class DialogueStepView extends StatefulWidget {
  const DialogueStepView({
    super.key,
    required this.step,
    required this.help,
    required this.seed,
    required this.cues,
    required this.onAnswer,
  });

  final DialogueStep step;
  final bool help;

  /// The order the replies are shown in.
  final int seed;

  /// Where it is in the training, and how to go on.
  final StepCues cues;

  /// The [q]th reply of the dialogue was picked: right at the first pick or
  /// not.
  final void Function(int q, bool right) onAnswer;

  /// Before the first line.
  static const firstLine = Duration(milliseconds: 400);

  /// After a learner's line, the partner's next.
  static const afterLearner = Duration(milliseconds: 700);

  /// A wrong pick, or "Weiß nicht": the right reply shows where it is this
  /// long before it goes into the chat.
  static const showRight = Duration(milliseconds: 1200);

  /// How long the learner may read a line of the partner's before what comes
  /// next: a beat, and a little per letter.
  static Duration readingTime(String line) =>
      Duration(milliseconds: (500 + 30 * line.length).clamp(900, 2400));

  @override
  State<DialogueStepView> createState() => _DialogueStepViewState();
}

/// A line in the chat.
class _Line {
  _Line({required this.partner, required this.de, this.en, this.label = false})
    : key = GlobalKey();

  final bool partner;
  final String de;
  final String? en;

  /// The partner's first line: their name above it.
  final bool label;
  final GlobalKey key;

  /// A learner's line on its way in: shown once its card has landed.
  bool shown = true;
  CardLook look = CardLook.chosen;
}

/// A reply card under the chat.
class _Reply {
  _Reply({required this.index, required this.reply, required this.correct});

  final int index;

  /// Null: "Weiß nicht".
  final Reply? reply;
  final bool correct;
  Rect rect = Rect.zero;

  /// Its size unshrunk (the layout may shrink it, with large text).
  Size natural = Size.zero;
  Rect? to;
  Duration move = Duration.zero;
  CardLook look = CardLook.idle;
  double opacity = 1;
  bool gone = false;

  bool get unsure => reply == null;
}

class _DialogueStepViewState extends State<DialogueStepView>
    with TickerProviderStateMixin, StepTimers {
  final _list = GlobalKey<AnimatedListState>();
  final _stack = GlobalKey();
  final _lines = <_Line>[]; // newest first
  final _answers = <bool>[];
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  AnimationController? _repliesIn;

  int _next = 0; // the next line of the step to show
  List<_Reply>? _replies;
  int _asked = 0; // choice points so far (the replies' seed)
  bool _open = false, _picked = false, _over = false, _begun = false;
  bool _shinesRight = false;

  // The reply area's layout, made for one size and text scale.
  Size? _laidFor;
  TextScaler? _scaledFor;
  double _area = 0;

  DialogueStep get _step => widget.step;

  @override
  bool get stepActive => widget.cues.active;

  @override
  void initState() {
    super.initState();
    _begin();
  }

  @override
  void didUpdateWidget(DialogueStepView old) {
    super.didUpdateWidget(old);
    if (widget.cues.active && !old.cues.active) {
      _begin();
      resumeTimers();
    }
  }

  /// The talk starts the first time the step is shown.
  void _begin() {
    if (_begun || !widget.cues.active) return;
    _begun = true;
    widget.cues.onEntered();
    _after(DialogueStepView.firstLine, _go);
  }

  @override
  void dispose() {
    _ring.dispose();
    _repliesIn?.dispose();
    super.dispose();
  }

  void _after(Duration d, VoidCallback run) => after(d, run);

  Duration _motion(Duration d) => context.motion(d);

  // ---- The talk ---------------------------------------------------------------

  /// The next line: the partner's, the learner's own, or a choice.
  void _go() {
    if (_next >= _step.lines.length) {
      setState(() => _over = true);
      return;
    }
    final line = _step.lines[_next];
    if (line.asks) {
      _ask(line);
      return;
    }
    _next++;
    final first = line.partner && !_lines.any((l) => l.partner);
    _insert(
      _Line(partner: line.partner, de: line.de!, en: line.en, label: first),
    );
    _after(
      line.partner
          ? DialogueStepView.readingTime(line.de!)
          : DialogueStepView.afterLearner,
      _go,
    );
  }

  void _insert(_Line line) {
    setState(() => _lines.insert(0, line));
    _list.currentState?.insertItem(0, duration: _motion(AppMotion.standard));
  }

  /// The replies rise under the chat, the right one first in the step, shown
  /// in an order of their own.
  void _ask(DialogueLine line) {
    final random = math.Random(widget.seed + 31 * _asked++);
    final order = [for (var i = 0; i < line.choices!.length; i++) i]
      ..shuffle(random);
    final replies = [
      for (final (n, i) in order.indexed)
        _Reply(index: n, reply: line.choices![i], correct: i == 0),
      _Reply(index: order.length, reply: null, correct: false),
    ];
    _repliesIn?.dispose();
    final rising = AnimationController(
      vsync: this,
      duration: RiseIn.total(replies.length),
    );
    _repliesIn = rising;
    setState(() {
      _replies = replies;
      _picked = false;
      _open = false;
      _shinesRight = false;
    });
    _layReplies();
    if (context.reduceMotion) {
      rising.value = 1;
      setState(() => _open = true);
    } else {
      unawaited(rising.forward());
      _after(
        Duration(
          milliseconds: (TopicTiming.cardIn.inMilliseconds * TopicTiming.ready)
              .round(),
        ),
        () => setState(() => _open = true),
      );
    }
  }

  void _pick(_Reply reply) {
    final replies = _replies;
    if (replies == null || !_open || _picked || reply.gone) return;
    _picked = true;
    final right = reply.correct;
    _answers.add(right);
    widget.onAnswer(_answers.length - 1, right);
    final correct = replies.firstWhere((r) => r.correct);
    setState(() {
      for (final other in replies) {
        if (identical(other, correct)) continue;
        if (identical(other, reply) && !reply.unsure) {
          // The wrong one stays where it is, faded.
          other.look = CardLook.dimmed;
          continue;
        }
        other
          ..opacity = 0
          ..gone = true;
      }
      correct.look = right ? CardLook.right : CardLook.reveal;
      _shinesRight = right;
    });
    if (right) {
      unawaited(HapticFeedback.lightImpact());
      if (!context.reduceMotion) {
        _after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
      }
      _after(const Duration(milliseconds: 250), () => _send(correct));
    } else {
      _after(DialogueStepView.showRight, () => _send(correct));
    }
  }

  /// [reply] goes into the chat: its line comes in at the bottom (unseen),
  /// the card flies to it, then the line shows and the card is gone.
  void _send(_Reply reply) {
    final line = _Line(partner: false, de: reply.reply!.de, en: reply.reply!.en)
      ..shown = false
      ..look = reply.look;
    setState(() {
      for (final other in _replies!) {
        if (!identical(other, reply)) {
          other
            ..opacity = 0
            ..gone = true;
        }
      }
    });
    _insert(line);
    if (context.reduceMotion) {
      _land(line);
      return;
    }
    _after(AppMotion.standard + const Duration(milliseconds: 20), () {
      final target = _rectOf(line.key);
      if (target == null) {
        _land(line);
        return;
      }
      setState(() {
        reply
          ..to = target
          ..move = TopicTiming.toPlace;
      });
      _after(TopicTiming.toPlace, () => _land(line));
    });
  }

  /// The reply has arrived: its line shows (and settles into the learner's
  /// own tint), the cards go, and the talk goes on.
  void _land(_Line line) {
    setState(() {
      line.shown = true;
      _replies = null;
      _shinesRight = false;
    });
    _next++;
    _after(_motion(const Duration(milliseconds: 600)), () {
      setState(() => line.look = CardLook.chosen);
    });
    _after(DialogueStepView.afterLearner, _go);
  }

  /// Where [key]'s widget is, in the step's own measure.
  Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    final stack = _stack.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || stack == null || !box.attached || !box.hasSize) {
      return null;
    }
    return stack.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
  }

  // ---- Layout -------------------------------------------------------------------

  /// The room under the chat: as tall as the tallest set of replies needs, so
  /// nothing moves as they come and go.
  void _measure(BuildContext context, Size size) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_laidFor == size && _scaledFor == scaler) return;
    _laidFor = size;
    _scaledFor = scaler;
    final text = context.text;
    final unsure = PlacementMetrics.unsure(text: text, scaler: scaler);
    var tallest = 0.0;
    for (final line in _step.lines) {
      final choices = line.choices;
      if (choices == null) continue;
      var height = unsure.height;
      for (final c in choices) {
        height +=
            _measureReply(c.de, size.width).height + TopicCardLayout.replyGap;
      }
      tallest = math.max(tallest, height);
    }
    // Room for the chat above, however large the text.
    _area = math.min(tallest + Space.md, math.max(0.0, size.height - 140));
    _layReplies();
  }

  Size _measureReply(String text, double width) => ReplyCard.measure(
    text,
    maxWidth: PlacementMetrics.replyMaxWidth(width),
    theme: context.text,
    scaler: MediaQuery.textScalerOf(context),
  );

  void _layReplies() {
    final replies = _replies;
    final size = _laidFor;
    if (replies == null || size == null) return;
    final scaler = _scaledFor!;
    final text = context.text;
    for (final r in replies) {
      if (!r.unsure) r.natural = _measureReply(r.reply!.de, size.width);
    }
    final layout = TopicCardLayout.layout(
      width: size.width,
      top: size.height - _area,
      bottom: size.height,
      replies: true,
      cards: [
        for (final r in replies)
          if (!r.unsure) r.natural,
      ],
      unsure: PlacementMetrics.unsure(text: text, scaler: scaler),
    );
    // Up against the chat's foot: replies stay near what they answer.
    final lift = layout.cards.first.top - (size.height - _area);
    for (final (i, r) in replies.where((r) => !r.unsure).indexed) {
      r.rect = layout.cards[i].shift(Offset(0, -lift));
    }
    replies.last.rect = layout.unsure.shift(Offset(0, -lift));
  }

  // ---- The page ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final asking = _replies != null && !_picked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading(
          asking ? 'Was passt?' : 'Gespräch',
          english: asking ? 'What fits?' : 'Conversation',
          help: widget.help,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              _measure(context, constraints.biggest);
              final replies = _replies;
              return Stack(
                key: _stack,
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    bottom: _area,
                    child: _chat(context),
                  ),
                  if (replies != null)
                    for (final r in replies) _replyView(context, r, replies),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: Space.md,
                    child: Center(
                      child: AnimatedOpacity(
                        opacity: _over ? 1 : 0,
                        duration: _motion(AppMotion.standard),
                        child: IgnorePointer(
                          ignoring: !_over,
                          child: ExcludeSemantics(
                            excluding: !_over,
                            child: ContinueButton(onPressed: _done),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  void _done() => widget.cues.onNext();

  Widget _chat(BuildContext context) => ShaderMask(
    // The oldest lines fade out at the top as the talk goes on.
    shaderCallback: (bounds) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0x00000000), Color(0xFF000000)],
      stops: [0, 0.08],
    ).createShader(bounds),
    blendMode: BlendMode.dstIn,
    child: AnimatedList(
      key: _list,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.lg,
        Space.lg,
        Space.sm,
      ),
      initialItemCount: _lines.length,
      itemBuilder: (context, i, animation) => SizeTransition(
        sizeFactor: CurvedAnimation(parent: animation, curve: AppMotion.settle),
        alignment: Alignment.topCenter,
        child: FadeTransition(
          opacity: animation,
          // The whole width: the partner's lines on the left, the
          // learner's on the right.
          child: SizedBox(
            width: double.infinity,
            child: _lineView(context, _lines[i]),
          ),
        ),
      ),
    ),
  );

  Widget _lineView(BuildContext context, _Line line) {
    final width = _laidFor?.width ?? MediaQuery.sizeOf(context).width;
    if (!line.partner) {
      final size = _measureReply(line.de, width);
      return Padding(
        padding: const EdgeInsets.only(top: Space.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Opacity(
              opacity: line.shown ? 1 : 0,
              child: KeyedSubtree(
                key: line.key,
                child: ReplyCard(text: line.de, size: size, look: line.look),
              ),
            ),
            if (widget.help && line.en != null)
              AnimatedOpacity(
                opacity: line.shown ? 1 : 0,
                duration: _motion(AppMotion.standard),
                child: Padding(
                  padding: const EdgeInsets.only(top: 2, right: Space.xs),
                  child: HelpLine(line.en!, textAlign: TextAlign.end),
                ),
              ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (line.label)
            Padding(
              padding: const EdgeInsets.only(left: Space.xs, bottom: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GermanText(
                    _step.partnerDe,
                    style: context.text.labelMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  if (widget.help && _step.partnerEn.isNotEmpty) ...[
                    const SizedBox(width: Space.xs),
                    HelpLine('· ${_step.partnerEn}'),
                  ],
                ],
              ),
            ),
          _PartnerBubble(
            de: line.de,
            en: widget.help ? line.en : null,
            maxWidth: width * 0.8,
          ),
        ],
      ),
    );
  }

  Widget _replyView(BuildContext context, _Reply r, List<_Reply> replies) {
    final tappable = _open && !_picked && !r.gone;
    final size = r.rect.size;
    return AnimatedPositioned.fromRect(
      key: ValueKey('reply-$_asked-${r.index}'),
      rect: r.to ?? r.rect,
      duration: r.move,
      curve: AppMotion.settle,
      child: RiseIn(
        progress: _repliesIn ?? kAlwaysCompleteAnimation,
        index: r.index,
        count: replies.length,
        child: IgnorePointer(
          ignoring: !tappable,
          child: AnimatedOpacity(
            opacity: r.opacity,
            duration: _motion(TopicTiming.away),
            child: r.unsure
                ? PlacementCard(
                    option: null,
                    kind: PlacementKind.talk,
                    size: size,
                    onTap: tappable ? () => _pick(r) : null,
                  )
                // Shrunk as a whole if the layout had to (large text).
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ReplyCard(
                      text: r.reply!.de,
                      size: r.natural,
                      look: r.look,
                      ring: r.correct && _shinesRight ? _ring : null,
                      onTap: tappable ? () => _pick(r) : null,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// A line of the partner's: the paper of the tutor's bubble, without its
/// tail; its corner by them a little sharper, as chats draw it.
class _PartnerBubble extends StatelessWidget {
  const _PartnerBubble({required this.de, required this.maxWidth, this.en});

  final String de;
  final String? en;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: SpeechBubble.fillFor(scheme),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(6),
            topRight: Radius.circular(SpeechBubble.radius),
            bottomLeft: Radius.circular(SpeechBubble.radius),
            bottomRight: Radius.circular(SpeechBubble.radius),
          ),
          boxShadow: SpeechBubble.shadowsFor(scheme),
        ),
        child: Padding(
          padding: PlacementMetrics.replyPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              GermanText(
                de,
                style: PlacementMetrics.replyStyle(context.text)
                    .copyWith(color: scheme.onSurface),
              ),
              if (en case final en?) ...[
                const SizedBox(height: 2),
                HelpLine(en),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
