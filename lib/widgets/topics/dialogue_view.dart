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
/// a chat that grows from the bottom (theirs on the left under their name,
/// the learner's own on the right); where the learner answers, three
/// replies and "Weiß nicht" rise below it.
///
/// The replies stand on the learner's side (2026-12-18): one under the
/// other, each as wide as its words, their right edges where the learner's
/// lines in the chat end, under a small "Du" ("· You" for A0–A1) that comes
/// and goes with them, a clear gap under the chat's last line. They look
/// like choices, not like lines already said: the page's own colour with a
/// hairline in the primary ([CardLook.offered]). "Weiß nicht" comes last and
/// quietest, on the same side. The newest of the partner's lines stays whole
/// above them, however large the text (the replies shrink alike first).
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

  /// Over the replies, as the partner's name is over their lines.
  static const you = 'Du';
  static const youEn = 'You';

  /// Under the chat's last line, before the replies' label (the chat's own
  /// bottom margin, [Space.sm], makes it a large space), and under the label.
  static const gap = Space.md;
  static const labelGap = 4.0;

  /// The top of the chat that its oldest lines fade out in.
  static const fade = 0.08;

  /// How wide a line of the learner's may be, in the chat or offered: as a
  /// reply card may be, within the chat's margins (so a reply lands in the
  /// chat at exactly its size).
  static double lineMax(double width) =>
      math.min(PlacementMetrics.replyMaxWidth(width), width - 2 * Space.lg);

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
  CardLook look = CardLook.offered;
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

  /// The height of the replies' label ("Du").
  double _label = 0;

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

  /// The room under the chat: as tall as the tallest set of replies needs,
  /// with the gap over them and their label, so nothing moves as they come
  /// and go. The chat keeps room for the newest of the partner's lines (and
  /// what follows it) at any question, so it stays whole above the replies
  /// however large the text: the replies shrink first ([_layReplies]). Only
  /// where even shrunk as far as they go they wouldn't fit (the largest text
  /// with English help on the smallest phones) does the chat give way: the
  /// replies are what the learner taps, and the chat scrolls.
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
    _label = _labelHeight(text, scaler);
    final wanted =
        DialogueStepView.gap +
        _label +
        DialogueStepView.labelGap +
        tallest +
        Space.md;
    // The replies at the least they shrink to: the chat never takes that.
    final least =
        DialogueStepView.gap +
        _label +
        DialogueStepView.labelGap +
        TopicCardLayout.leastScale * tallest +
        Space.md;
    final chat = math.min(
      math.max(140.0, _newestRoom(size.width, text, scaler)),
      math.max(140.0, size.height - least),
    );
    _area = math.min(wanted, math.max(0.0, size.height - chat));
    _layReplies();
  }

  Size _measureReply(String text, double width) => ReplyCard.measure(
    text,
    maxWidth: DialogueStepView.lineMax(width),
    theme: context.text,
    scaler: MediaQuery.textScalerOf(context),
  );

  double _textHeight(
    String text,
    TextStyle? style,
    TextScaler scaler, {
    double maxWidth = double.infinity,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: maxWidth);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  /// The partner's name over their first line, and their English beside it
  /// with help: one line, or two where large text needs the room.
  double _partnerLabelHeight(double width, TextTheme text, TextScaler scaler) {
    final name = TextPainter(
      text: TextSpan(text: _step.partnerDe, style: text.labelMedium),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final help = _step.partnerHelp;
    if (!widget.help || help == null) {
      final h = name.height;
      name.dispose();
      return h;
    }
    final english = TextPainter(
      text: TextSpan(text: '· $help', style: text.bodySmall),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final room = width - 2 * Space.lg - Space.xs;
    final h = name.width + Space.xs + english.width > room
        ? name.height + english.height
        : math.max(name.height, english.height);
    name.dispose();
    english.dispose();
    return h;
  }

  /// "Du", and "· You" beside it with help: as tall as the taller.
  double _labelHeight(TextTheme text, TextScaler scaler) => math.max(
    _textHeight(DialogueStepView.you, text.labelMedium, scaler),
    widget.help
        ? _textHeight('· ${DialogueStepView.youEn}', text.bodySmall, scaler)
        : 0,
  );

  /// The chat's height that keeps the newest of the partner's lines whole
  /// at every question, with the learner's lines said after it, clear of the
  /// fade at the top of the chat.
  double _newestRoom(double width, TextTheme text, TextScaler scaler) {
    final lines = _step.lines;
    final bubbleText = width * 0.8 - PlacementMetrics.replyPadding.horizontal;
    double partner(DialogueLine line, {required bool first}) {
      var h =
          Space.sm +
          _textHeight(
            line.de!,
            PlacementMetrics.replyStyle(text),
            scaler,
            maxWidth: bubbleText,
          ) +
          PlacementMetrics.replyPadding.vertical;
      if (widget.help && line.en != null) {
        h +=
            2 +
            _textHeight(line.en!, text.bodySmall, scaler, maxWidth: bubbleText);
      }
      if (first) {
        h += 4 + _partnerLabelHeight(width, text, scaler);
      }
      return h;
    }

    double learner(DialogueLine line) {
      var h = Space.sm + _measureReply(line.de!, width).height;
      if (widget.help && line.en != null) {
        h +=
            2 +
            _textHeight(
              line.en!,
              text.bodySmall,
              scaler,
              maxWidth: DialogueStepView.lineMax(width),
            );
      }
      return h;
    }

    var most = 0.0;
    for (var i = 0; i < lines.length; i++) {
      if (!lines[i].asks) continue;
      // Back to the newest of the partner's lines before this question.
      var from = i - 1;
      while (from >= 0 && !lines[from].partner) {
        from--;
      }
      if (from < 0) continue;
      final firstPartner = !lines.take(from).any((l) => l.partner);
      var height = Space.sm; // the chat's own bottom margin
      for (var j = from; j < i; j++) {
        final line = lines[j];
        if (line.asks || line.de == null) continue;
        height += line.partner
            ? partner(line, first: firstPartner && j == from)
            : learner(line);
      }
      most = math.max(most, height / (1 - DialogueStepView.fade));
    }
    return most;
  }

  /// The replies on the learner's side, under the gap and their label.
  void _layReplies() {
    final replies = _replies;
    final size = _laidFor;
    if (replies == null || size == null) return;
    final scaler = _scaledFor!;
    final text = context.text;
    for (final r in replies) {
      if (!r.unsure) r.natural = _measureReply(r.reply!.de, size.width);
    }
    final layout = TopicCardLayout.learnerReplies(
      right: size.width - Space.lg,
      top: _labelTop(size) + _label + DialogueStepView.labelGap,
      bottom: size.height - Space.md,
      cards: [
        for (final r in replies)
          if (!r.unsure) r.natural,
      ],
      unsure: PlacementMetrics.unsure(text: text, scaler: scaler),
    );
    for (final (i, r) in replies.where((r) => !r.unsure).indexed) {
      r.rect = layout.cards[i];
    }
    replies.last.rect = layout.unsure;
  }

  /// Where the replies' label stands: the gap under the chat.
  double _labelTop(Size size) => size.height - _area + DialogueStepView.gap;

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
                  if (replies != null) ...[
                    Positioned(
                      top: _labelTop(constraints.biggest),
                      right: Space.lg + Space.xs,
                      child: _youLabel(context, replies, shown: asking),
                    ),
                    for (final r in replies) _replyView(context, r, replies),
                  ],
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

  /// "Du" over the replies (with "· You" for A0–A1), in the partner's
  /// label's style: it rises with them and leaves as one is picked.
  Widget _youLabel(
    BuildContext context,
    List<_Reply> replies, {
    required bool shown,
  }) => RiseIn(
    progress: _repliesIn ?? kAlwaysCompleteAnimation,
    index: 0,
    count: replies.length,
    child: AnimatedOpacity(
      opacity: shown ? 1 : 0,
      duration: _motion(TopicTiming.away),
      child: ExcludeSemantics(
        excluding: !shown,
        // Its own node, read once (not merged into the step's heading).
        child: Semantics(
          container: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GermanText(
                DialogueStepView.you,
                style: context.text.labelMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              if (widget.help) ...[
                const SizedBox(width: Space.xs),
                const HelpLine('· ${DialogueStepView.youEn}'),
              ],
            ],
          ),
        ),
      ),
    ),
  );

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
              // (Its English under it where large text needs the room.)
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Space.xs,
                children: [
                  GermanText(
                    _step.partnerDe,
                    style: context.text.labelMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  if (_step.partnerHelp case final en? when widget.help)
                    HelpLine('· $en'),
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
