import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../grammar/scene.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart' show RuleReason;
import '../continue_button.dart';
import '../light.dart';
import '../notebook/notebook_parts.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import '../topics/step_swipe.dart';
import 'exercise_flow.dart';
import 'exercise_metrics.dart';
import 'in_hand.dart';
import 'said_sentence.dart';

/// The paper of an exercise, as wide as the page. [sage]: what stands on it is
/// right; [ring]: the light that leaves it once for the learner's own answer.
class PagePaper extends StatelessWidget {
  const PagePaper({
    super.key,
    required this.child,
    this.sage = false,
    this.ring,
    this.height,
    this.resize = Duration.zero,
  });

  final Widget child;
  final bool sage;
  final Animation<double>? ring;

  /// Null: as tall as what stands on it. Else what stands on it begins at its
  /// top, and it comes to a new height over [resize].
  final double? height;
  final Duration resize;

  static const radius = 20.0;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors, right = context.tutorColors.success;
    final paper = SpeechBubble.fillFor(scheme);
    return LightRing(
      progress: ring ?? kAlwaysDismissedAnimation,
      color: right,
      radius: radius,
      child: AnimatedContainer(
        duration: context.motion(AppMotion.standard),
        decoration: BoxDecoration(
          color: sage
              ? Color.alphaBlend(right.withValues(alpha: 0.10), paper)
              : paper,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: SpeechBubble.shadowsFor(scheme),
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: right.withValues(alpha: sage ? 0.8 : 0),
            width: Hairline.state,
          ),
        ),
        child: height == null
            ? child
            : AnimatedContainer(
                duration: context.motion(resize),
                curve: AppMotion.settle,
                height: height,
                child: OverflowBox(
                  minHeight: 0,
                  maxHeight: double.infinity,
                  alignment: Alignment.topCenter,
                  child: child,
                ),
              ),
      ),
    );
  }
}

/// What a sentence means, on its paper under it, for A0 and A1.
class Meaning extends StatelessWidget {
  const Meaning(this.en, {super.key, this.centred = false, this.beside = 0});

  final String en;
  final bool centred;

  /// What stays free on its right, for the speaker ([SpeakerRoom]).
  final double beside;

  static double heightOf(
    String en, {
    required TextTheme text,
    required TextScaler scaler,
    required double width,
    bool centred = false,
    double beside = 0,
  }) => en.isEmpty
      ? 0
      : ExerciseMetrics.heightOf(
          '“$en”',
          text.bodySmall,
          scaler: scaler,
          width: width - (centred ? 2 * beside : beside),
        );

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: centred ? beside : 0, right: beside),
    child: HelpLine('“$en”', textAlign: centred ? TextAlign.center : null),
  );
}

/// A sentence with gaps on its paper: its own words, the places of the ones
/// that are missing, and what it means. The learner's words lie above it, on
/// their pills; as they come and go ([fills]), its own words make room on
/// their line, over [move].
class SentencePaper extends StatelessWidget {
  const SentencePaper({
    super.key,
    required this.flow,
    required this.fills,
    required this.empty,
    required this.move,
    this.curve = AppMotion.settle,
    required this.meaning,
    this.head,
    this.headHeight = 0,
    this.expecting,
    this.ring,
    this.sign,
    this.pill,
    this.over,
    this.speaker = SentenceSpeaker.none,
  });

  final ExerciseFlow flow;

  /// One per gap: the word in it, or on its way; null: none.
  final List<String?> fills;

  /// One per gap: whether it shows as empty.
  final List<bool> empty;
  final Duration move;
  final Curve curve;

  /// What it means in English; empty: nothing stands there.
  final String meaning;

  /// Over the sentence: a noun's drawing, a heard sentence's speaker.
  final Widget? head;
  final double headHeight;

  /// A word is held down: the empty places brighten for it.
  final ValueListenable<bool>? expecting;

  /// The light leaving the paper once (a sentence built right); null: none.
  final Animation<double>? ring;

  /// What the rule shows in the answered sentence, behind its words; and see
  /// [FlowSentence].
  final Widget? sign, pill, over;

  /// The room for the speaker that comes to stand in its corner.
  final SpeakerRoom speaker;

  static const top = 14.0, bottom = 14.0;

  static double heightOf(
    ExerciseFlow flow, {
    required String meaning,
    required TextTheme text,
    required TextScaler scaler,
    double head = 0,
    SpeakerRoom speaker = SentenceSpeaker.none,
  }) =>
      (top +
              head +
              flow.height +
              Meaning.heightOf(
                meaning,
                text: text,
                scaler: scaler,
                width: flow.width,
                centred: flow.centred,
                beside: speaker.beside,
              ) +
              speaker.under +
              bottom)
          .ceilToDouble();

  @override
  Widget build(BuildContext context) => PagePaper(
    ring: ring,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        ExerciseMetrics.inset,
        top,
        ExerciseMetrics.inset,
        bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (head case final head?) SizedBox(height: headHeight, child: head),
          FlowSentence(
            flow: flow,
            fills: fills,
            empty: empty,
            move: move,
            curve: curve,
            expecting: expecting,
            sign: sign,
            pill: pill,
            over: over,
          ),
          if (meaning.isNotEmpty)
            Meaning(meaning, centred: flow.centred, beside: speaker.beside),
          SizedBox(height: speaker.under),
        ],
      ),
    ),
  );
}

/// The words of a sentence with gaps where they stand, and its gaps, without
/// the learner's words ([SentencePaper]); or with [pill], the one in its only
/// gap.
class FlowSentence extends StatelessWidget {
  const FlowSentence({
    super.key,
    required this.flow,
    required this.fills,
    required this.empty,
    this.move = Duration.zero,
    this.curve = AppMotion.settle,
    this.expecting,
    this.sign,
    this.pill,
    this.over,
  });

  final ExerciseFlow flow;
  final List<String?> fills;
  final List<bool> empty;
  final Duration move;
  final Curve curve;
  final ValueListenable<bool>? expecting;
  final Widget? sign, pill;

  /// Over all of it.
  final Widget? over;

  @override
  Widget build(BuildContext context) {
    final laid = flow.layout(fills);
    final style = flow.plain.style.copyWith(color: context.colors.onSurface);
    var gap = 0;
    // (As it is read by now: with "…" where a word is missing.)
    final spoken = [
      for (final (i, run) in laid.runs.indexed)
        '${i == 0 || run.glued ? '' : ' '}'
            '${!run.card
                ? run.text
                : empty[gap++]
                ? '…'
                : run.text}',
    ].join().replaceAll('\u00A0', ' ');
    return Semantics(
      container: true,
      liveRegion: true,
      attributedLabel: german(spoken),
      excludeSemantics: true,
      child: SizedBox(
        height: flow.height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (sign case final sign?) Positioned.fill(child: sign),
            for (final (i, word) in flow.words.indexed)
              AnimatedPositioned.fromRect(
                key: ValueKey('word-$i'),
                rect: laid.words[i],
                duration: move,
                curve: curve,
                // Never wrapped by a rounding hair: it has its width.
                child: OverflowBox(
                  maxWidth: double.infinity,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    word,
                    maxLines: 1,
                    softWrap: false,
                    textScaler: flow.plain.scaler,
                    style: style,
                  ),
                ),
              ),
            for (var i = 0; i < flow.slots; i++)
              AnimatedPositioned.fromRect(
                key: ValueKey('slot-$i'),
                rect: laid.slots[i],
                duration: move,
                curve: curve,
                child: AnimatedOpacity(
                  opacity: empty[i] ? 1 : 0,
                  duration: move,
                  // Out as the word lands; back in at once.
                  curve: empty[i]
                      ? const Interval(0, 0.5)
                      : const Interval(0.5, 1),
                  child: EmptyPlace(expecting: expecting),
                ),
              ),
            if (pill case final pill?)
              AnimatedPositioned.fromRect(
                key: const ValueKey('pill'),
                rect: laid.slots.single,
                duration: move,
                curve: curve,
                child: pill,
              ),
            if (over case final over?) Positioned.fill(child: over),
          ],
        ),
      ),
    );
  }
}

/// Where something is missing: a soft place with a thin line around it, brighter
/// while a word for it is held.
class EmptyPlace extends StatelessWidget {
  const EmptyPlace({super.key, this.expecting, this.radius});

  final ValueListenable<bool>? expecting;

  /// Null: a pill.
  final double? radius;

  /// How full it is, at rest and while a word is held; and its line, which
  /// holds 3:1 on the paper.
  static const _fill = 0.08, _held = 0.18, edge = 0.68, _heldEdge = 0.8;

  /// Its fill and its line in [accent], as far as a word is [held] (0–1), when
  /// this much of it shows.
  static ({Color fill, Color line}) look(
    Color accent,
    double held, {
    double shown = 1,
  }) => (
    fill: accent.withValues(alpha: (_fill + (_held - _fill) * held) * shown),
    line: accent.withValues(alpha: (edge + (_heldEdge - edge) * held) * shown),
  );

  @override
  Widget build(BuildContext context) {
    final accent = context.colors.primary;
    Widget place(bool held) => TweenAnimationBuilder<double>(
      tween: Tween(end: held ? 1 : 0),
      duration: context.motion(AppMotion.quick),
      builder: (context, held, child) {
        final (:fill, :line) = look(accent, held);
        return DecoratedBox(
          decoration: ShapeDecoration(
            color: fill,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius ?? 999),
              side: BorderSide(color: line, width: Hairline.state),
            ),
          ),
          child: child,
        );
      },
      child: const SizedBox.expand(),
    );
    return switch (expecting) {
      final expecting? => ValueListenableBuilder(
        valueListenable: expecting,
        builder: (context, held, _) => place(held),
      ),
      null => place(false),
    };
  }
}

/// What stands under an answered exercise, on the sentence's left edge: after
/// a wrong answer why it is wrong ([why]), then why the right one is right
/// ([show], in the accent as the sign over it), and at B1 and above the longer
/// [note]. The reason for a wrong one can be there first ([told]), while the
/// sentence still says it; everything has its room from the start.
class PageReason extends StatelessWidget {
  const PageReason({
    super.key,
    required this.shown,
    this.told,
    required this.help,
    this.show,
    this.why,
    this.decides,
    this.note,
  });

  final bool shown, help;

  /// Whether [why] shows; null: with the rest.
  final bool? told;
  final RuleShow? show;
  final RuleReason? why;

  /// What decides in a whole table, said as a rule is.
  final RuleReason? decides;
  final String? note;

  /// Whether there is anything to say.
  static bool says(RuleShow? show, RuleReason? why, [String? note]) =>
      why != null || note != null || (show != null && show.de.isNotEmpty);

  static (String, String)? _ruleOf(RuleShow? show, RuleReason? decides) =>
      switch ((show, decides)) {
        (final show?, _) when show.de.isNotEmpty => (show.de, show.en),
        (_, final decides?) => (decides.de, decides.en),
        _ => null,
      };

  /// The room it takes, [width] wide.
  static double heightOf({
    RuleShow? show,
    RuleReason? why,
    RuleReason? decides,
    String? note,
    required bool help,
    required TextTheme text,
    required TextScaler scaler,
    required double width,
  }) {
    double tall(String s, TextStyle? style) =>
        ExerciseMetrics.heightOf(s, style, scaler: scaler, width: width);
    final reason = ExerciseMetrics.reasonStyle(text);
    final parts = [
      if (why != null)
        tall(why.de, reason) + (help ? tall(why.en, text.bodySmall) : 0),
      if (_ruleOf(show, decides) case (final de, final en))
        tall(de, ExerciseMetrics.ruleStyle(text)) +
            (help && en != de ? tall(en, text.bodySmall) : 0),
      if (note != null) tall(note, reason),
    ];
    return parts.fold(0.0, (sum, h) => sum + h) +
        Space.sm * math.max(0, parts.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    final ink = context.colors.onSurface;
    final reason = ExerciseMetrics.reasonStyle(context.text)
        .copyWith(color: ink);
    Widget part(bool shown, List<Widget> words) => ExcludeSemantics(
      excluding: !shown,
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: context.motion(ExerciseTiming.words),
        curve: AppMotion.settle,
        child: Semantics(
          liveRegion: shown,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: words,
          ),
        ),
      ),
    );
    final parts = [
      if (why case final why?)
        part(told ?? shown, [
          GermanText(why.de, style: reason),
          if (help && why.en.isNotEmpty) HelpLine(why.en),
        ]),
      if (_ruleOf(show, decides) case (final de, final en))
        part(shown, [
          GermanText(
            de,
            style: ExerciseMetrics.ruleStyle(context.text)
                .copyWith(color: context.colors.primary),
          ),
          // (Not twice the same: "sein: ihr seid" is both.)
          if (help && en.isNotEmpty && en != de) HelpLine(en),
        ]),
      if (note case final note?) part(shown, [GermanText(note, style: reason)]),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, part) in parts.indexed) ...[
          if (i > 0) const SizedBox(height: Space.sm),
          part,
        ],
      ],
    );
  }
}

/// What the foot of an exercise offers now.
enum FootStep {
  /// Nothing: an answer is being taken in, or the answers are the way on.
  none,

  /// "Weiß nicht": the quiet way out, while the exercise is open.
  unsure,

  /// "Prüfen", once there is something to check; "Zeigen".
  check,

  /// The way on ([StepOn]), from the moment the answer is judged.
  next,
}

/// The foot: one place at the page's lower edge, for one button at a time.
///
/// Where "Prüfen" was there is the way on a moment later: a second tap that was
/// a slip doesn't go on past the answer.
class PageFoot extends StatefulWidget {
  const PageFoot({
    super.key,
    required this.step,
    required this.onNext,
    this.onUnsure,
    this.onCheck,
    this.check = checks,
    this.quiet = false,
  });

  final FootStep step;
  final VoidCallback onNext;
  final VoidCallback? onUnsure, onCheck;

  /// What the button says that checks.
  final String check;

  /// There is nothing new to check: it is there, but pale.
  final bool quiet;

  static const unsure = 'Weiß nicht', checks = 'Prüfen';

  @override
  State<PageFoot> createState() => _PageFootState();
}

class _PageFootState extends State<PageFoot> {
  Timer? _slip;

  @override
  void didUpdateWidget(PageFoot old) {
    super.didUpdateWidget(old);
    if (old.step == FootStep.check && widget.step == FootStep.next) {
      _slip = Timer(InHand.slip, () {});
    }
  }

  @override
  void dispose() {
    _slip?.cancel();
    super.dispose();
  }

  void _next() {
    if (_slip?.isActive ?? false) return;
    widget.onNext();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.md),
    child: SizedBox(
      height: math.max(
        ExerciseMetrics.foot,
        MediaQuery.textScalerOf(context).scale(16) * 1.2 + Space.md,
      ),
      child: AnimatedSwitcher(
        duration: context.motion(AppMotion.standard),
        // (The one is gone before the other can be read.)
        switchInCurve: const Interval(0.3, 1, curve: Curves.easeOut),
        switchOutCurve: const Interval(0.6, 1, curve: Curves.easeIn),
        child: KeyedSubtree(
          key: ValueKey(widget.step),
          child: Center(child: _now),
        ),
      ),
    ),
  );

  Widget get _now => switch (widget.step) {
    FootStep.none => const SizedBox.shrink(),
    FootStep.unsure => UnsureButton(onPressed: widget.onUnsure!),
    FootStep.check => AnimatedOpacity(
      opacity: widget.quiet ? 0.45 : 1,
      duration: AppMotion.quick,
      child: IgnorePointer(
        ignoring: widget.quiet,
        child: ContinueButton(onPressed: widget.onCheck!, text: widget.check),
      ),
    ),
    FootStep.next => StepOn(onNext: _next),
  };
}

/// "Weiß nicht", the quiet way out of an exercise.
class UnsureButton extends StatelessWidget {
  const UnsureButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: context.colors.onSurfaceVariant,
      minimumSize: const Size(0, ExerciseMetrics.foot),
    ),
    child: Semantics(
      attributedLabel: german(PageFoot.unsure),
      excludeSemantics: true,
      child: const Text(PageFoot.unsure),
    ),
  );
}
