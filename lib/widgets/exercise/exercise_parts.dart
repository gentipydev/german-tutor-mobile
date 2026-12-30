import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show AttributedString;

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
import 'verdict.dart';

/// What an exercise's page tells the paper on it ([PagePaper]): how far its
/// sheet goes past what stands on it, and how the exercise went.
///
/// The sentence, the verdict and the reason stand on one sheet (2026-12-28). The
/// view puts the sentence there, the page what comes to stand under it: so the
/// sheet reaches on under those, and its lower edge goes down as they come
/// ([said]), while the sentence stays where it is.
class PageSheet extends InheritedWidget {
  const PageSheet({
    super.key,
    required this.above,
    required this.least,
    required this.said,
    required this.verdict,
    required super.child,
  });

  /// So much of the sheet is over the sentence's own paper; and it reaches at
  /// least so far down from the top of that.
  final double above, least;

  /// How far it reaches under it for what is said there, by now. (Under 0: not to the
  /// lower edge of a paper that has just become taller.)
  final ValueListenable<double> said;
  final Verdict? verdict;

  static PageSheet? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageSheet>();

  @override
  bool updateShouldNotify(PageSheet old) =>
      old.above != above ||
      old.least != least ||
      old.said != said ||
      old.verdict != verdict;
}

/// In the middle of the sheet, wherever the paper on it stands: a question, or
/// how it all went. [least]: how tall it is in any case.
class OnSheet extends StatelessWidget {
  const OnSheet({super.key, this.least = 0, required this.child});

  final double least;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sheet = PageSheet.maybeOf(context), above = sheet?.above ?? 0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: ExerciseMetrics.inset,
          right: ExerciseMetrics.inset,
          top: -above,
          height: math.max(least, above + (sheet?.least ?? 0)),
          child: child,
        ),
      ],
    );
  }
}

/// The paper of an exercise, as wide as the page, on the page's sheet
/// ([PageSheet]). [ring]: the light that leaves it once for the learner's own
/// answer.
class PagePaper extends StatelessWidget {
  const PagePaper({
    super.key,
    required this.child,
    this.ring,
    this.height,
    this.resize = Duration.zero,
  });

  final Widget child;
  final Animation<double>? ring;

  /// Null: as tall as what stands on it. Else what stands on it begins at its
  /// top, and it comes to a new height over [resize].
  final double? height;
  final Duration resize;

  static const radius = 20.0;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors, tutor = context.tutorColors;
    final sheet = PageSheet.maybeOf(context);
    final look = sheetLook(sheet?.verdict, scheme: scheme, tutor: tutor);
    return TweenAnimationBuilder<SheetLook>(
      tween: _LookTween(end: look),
      duration: context.motion(AppMotion.standard),
      builder: (context, look, child) => CustomPaint(
        painter: _PageSheetPainter(
          look: look,
          shadows: SpeechBubble.shadowsFor(scheme),
          ring: ring,
          light: tutor.success,
          above: sheet?.above ?? 0,
          least: sheet?.least ?? 0,
          said: sheet?.said,
        ),
        child: child,
      ),
      // (As the sheet grows under it, the sentence isn't painted again.)
      child: RepaintBoundary(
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

class _LookTween extends Tween<SheetLook> {
  _LookTween({super.end});

  @override
  SheetLook lerp(double t) => (
    fill: Color.lerp(begin!.fill, end!.fill, t)!,
    edge: Color.lerp(begin!.edge, end!.edge, t)!,
  );
}

/// The sheet under a paper: past its upper and lower edge, as far as the page
/// says.
class _PageSheetPainter extends CustomPainter {
  _PageSheetPainter({
    required this.look,
    required this.shadows,
    required this.ring,
    required this.light,
    required this.above,
    required this.least,
    required this.said,
  }) : super(repaint: Listenable.merge([ring, said]));

  final SheetLook look;
  final List<BoxShadow> shadows;
  final Animation<double>? ring;
  final Color light;
  final double above, least;
  final ValueListenable<double>? said;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromLTRBR(
      0,
      -above,
      size.width,
      math.max(least, size.height + (said?.value ?? 0)),
      const Radius.circular(PagePaper.radius),
    );
    if (ring case final ring?) {
      LightRing.paint(canvas, shape, ring.value, color: light);
    }
    for (final shadow in shadows) {
      canvas.drawRRect(
        shape.shift(shadow.offset).inflate(shadow.spreadRadius),
        shadow.toPaint(),
      );
    }
    canvas.drawRRect(shape, Paint()..color = look.fill);
    paintEdge(canvas, shape, color: look.edge, width: Hairline.state);
  }

  @override
  bool shouldRepaint(_PageSheetPainter old) =>
      old.look != look ||
      old.ring != ring ||
      old.above != above ||
      old.least != least ||
      old.said != said ||
      !listEquals(old.shadows, shadows);
}

/// What a sentence means, on its paper under it, for A0 and A1.
class Meaning extends StatelessWidget {
  const Meaning(this.en, {super.key, this.centred = false});

  final String en;
  final bool centred;

  static double heightOf(
    String en, {
    required TextTheme text,
    required TextScaler scaler,
    required double width,
  }) => en.isEmpty
      ? 0
      : ExerciseMetrics.heightOf(
          '“$en”',
          text.bodySmall,
          scaler: scaler,
          width: width,
        );

  @override
  Widget build(BuildContext context) =>
      HelpLine('“$en”', textAlign: centred ? TextAlign.center : null);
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

  static const top = 14.0, bottom = 14.0;

  static double heightOf(
    ExerciseFlow flow, {
    required String meaning,
    required TextTheme text,
    required TextScaler scaler,
    double head = 0,
  }) =>
      (top +
              head +
              flow.height +
              Meaning.heightOf(
                meaning,
                text: text,
                scaler: scaler,
                width: flow.width,
              ) +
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
          if (meaning.isNotEmpty) Meaning(meaning, centred: flow.centred),
        ],
      ),
    ),
  );
}

/// Where the words of a sentence with a gap stand, and that gap, from its first
/// line's top left corner.
typedef FlowPlaces = ({List<Rect> words, Rect gap});

/// The words of a sentence with gaps where they stand, and its gaps, without
/// the learner's words ([SentencePaper]); or with [pill], the one in its only
/// gap. [from]: where all of them come from when it is first seen; null: they stand
/// at their places.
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
    this.from,
  });

  final ExerciseFlow flow;
  final List<String?> fills;
  final List<bool> empty;
  final Duration move;
  final Curve curve;
  final FlowPlaces? from;
  final ValueListenable<bool>? expecting;
  final Widget? sign, pill;

  /// Over all of it.
  final Widget? over;

  @override
  Widget build(BuildContext context) {
    final laid = flow.layout(fills);
    final style = flow.plain.style.copyWith(color: context.colors.onSurface);
    Widget goes(String key, Rect to, Rect? from, Widget child) =>
        TweenAnimationBuilder<Rect?>(
          key: ValueKey(key),
          tween: RectTween(begin: move == Duration.zero ? null : from, end: to),
          duration: move,
          curve: curve,
          builder: (context, rect, child) =>
              Positioned.fromRect(rect: rect!, child: child!),
          child: child,
        );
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
              goes(
                'word-$i',
                laid.words[i],
                from?.words[i],
                // Never wrapped by a rounding hair: it has its width.
                OverflowBox(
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
                  // (Where the words come from elsewhere they have to leave it first.)
                  child: from == null
                      ? EmptyPlace(expecting: expecting)
                      : Appears(
                          shown: true,
                          curve: Appears.after,
                          child: EmptyPlace(expecting: expecting),
                        ),
                ),
              ),
            if (pill case final pill?)
              goes('pill', laid.slots.single, from?.gap, pill),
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
  const EmptyPlace({super.key, this.expecting});

  final ValueListenable<bool>? expecting;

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
            shape: StadiumBorder(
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

/// Something on the sheet that comes in as soon as it is [shown], also where it is
/// there from its first frame on.
class Appears extends StatefulWidget {
  const Appears({
    super.key,
    required this.shown,
    this.curve = AppMotion.settle,
    required this.child,
  });

  final bool shown;
  final Curve curve;
  final Widget child;

  /// Once what stood in its place has left.
  static const after = Interval(0.35, 1, curve: AppMotion.settle);

  @override
  State<Appears> createState() => _AppearsState();
}

class _AppearsState extends State<Appears> {
  /// It has had a frame without it.
  late bool _begun = !widget.shown;

  @override
  void initState() {
    super.initState();
    if (_begun) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _begun = true);
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: widget.shown && (_begun || context.reduceMotion) ? 1 : 0,
    duration: context.motion(ExerciseTiming.words),
    curve: widget.curve,
    child: widget.child,
  );
}

/// Words that say how it was or why. They have their room from the start, come in once
/// they are [shown], and a screen reader reads them out then.
class SaidWords extends StatelessWidget {
  const SaidWords({super.key, required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    excluding: !shown,
    child: Appears(
      shown: shown,
      child: Semantics(liveRegion: shown, child: child),
    ),
  );
}

/// What stood there instead of the right words, struck through. A line can't be heard:
/// a screen reader is told of it first.
class StruckWords extends StatelessWidget {
  const StruckWords(this.text, {super.key});

  final String text;

  static AttributedString heard(String text) =>
      german('Durchgestrichen: ${text.replaceAll('\u00A0', ' ')}');

  static TextStyle styleOf(TextTheme text) => ExerciseMetrics.reasonStyle(text);

  @override
  Widget build(BuildContext context) {
    final ink = context.colors.onSurfaceVariant;
    return Semantics(
      attributedLabel: heard(text),
      excludeSemantics: true,
      child: Text(
        text,
        style: styleOf(context.text).copyWith(
          color: ink,
          decoration: TextDecoration.lineThrough,
          decorationColor: ink,
        ),
      ),
    );
  }
}

/// What an answered page says last: the rule, above all. Once it is [shown] the
/// page brings all of it into sight, if it isn't ([SaidNow]).
class SaidLast extends StatefulWidget {
  const SaidLast({super.key, required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  State<SaidLast> createState() => _SaidLastState();
}

/// [what] is said now.
class SaidNow extends Notification {
  const SaidNow(this.what);

  final RenderObject what;
}

class _SaidLastState extends State<SaidLast> {
  @override
  void initState() {
    super.initState();
    if (widget.shown) _tell();
  }

  @override
  void didUpdateWidget(SaidLast old) {
    super.didUpdateWidget(old);
    if (widget.shown && !old.shown) _tell();
  }

  /// (Once the page is laid out with it.)
  void _tell() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) SaidNow(context.findRenderObject()!).dispatch(context);
  });

  @override
  Widget build(BuildContext context) => widget.child;
}

/// What stands under an answered exercise, on the sentence's left edge: after
/// a wrong answer why it is wrong ([why]), then why the right one is right
/// ([show], in the accent as the sign over it), and at B1 and above the longer
/// [note]. The reason for a wrong one can be there first ([told]), while the
/// sentence still says it; everything has its room from the start. (But not over
/// answers that are still there: with those right under it, [why] is there [alone]
/// at first, and the sheet goes no further down than something is said.)
class PageReason extends StatelessWidget {
  const PageReason({
    super.key,
    required this.shown,
    this.told,
    this.alone = false,
    required this.help,
    this.show,
    this.why,
    this.decides,
    this.note,
  });

  final bool shown, help;

  /// Whether [why] shows; null: with the rest. [alone]: that has no room yet.
  final bool? told;
  final bool alone;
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
    Widget part(bool shown, List<Widget> words) => SaidWords(
      shown: shown,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: words,
      ),
    );
    Widget column(List<Widget> parts) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, part) in parts.indexed) ...[
          if (i > 0) const SizedBox(height: Space.sm),
          part,
        ],
      ],
    );
    final first = switch (why) {
      final why? => part(told ?? shown, [
        GermanText(why.de, style: reason),
        if (help && why.en.isNotEmpty) HelpLine(why.en),
      ]),
      null => null,
    };
    final then = [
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
    return column([
      if (first != null)
        then.isEmpty ? SaidLast(shown: told ?? shown, child: first) : first,
      if (then.isNotEmpty && !alone)
        SaidLast(shown: shown, child: column(then)),
    ]);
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

  /// One button takes another's place: the one is gone before the other can be read.
  static const comes = Interval(0.3, 1, curve: Curves.easeOut),
      goes = Interval(0.6, 1, curve: Curves.easeIn);

  @override
  State<PageFoot> createState() => _PageFootState();
}

/// Where a page has a foot of its own while it is open (the keys over a keyboard), and
/// then [PageFoot]: that takes its place as one button takes another's. The one that
/// goes takes no touch any more, and the page gets another height for its foot bit by
/// bit. (Until 2026-12-29 all of it was there within one frame.)
class FootTurn extends StatelessWidget {
  const FootTurn({super.key, required this.which, required this.child});

  /// Another one: another foot.
  final Object which;
  final Widget child;

  static Widget _both(Widget? now, List<Widget> before) => Stack(
    fit: StackFit.passthrough,
    clipBehavior: Clip.none,
    children: [
      for (final one in before) _foot(one, leaves: true),
      if (now != null) _foot(now, leaves: false),
    ],
  );

  /// (Built the same way as it leaves, so it stays what it is: what a finger has just
  /// pressed there fades, too, and isn't new and unpressed.)
  static Widget _foot(Widget one, {required bool leaves}) => Positioned(
    key: one.key,
    left: leaves ? 0 : null,
    right: leaves ? 0 : null,
    bottom: leaves ? 0 : null,
    child: IgnorePointer(
      ignoring: leaves,
      child: ExcludeSemantics(excluding: leaves, child: one),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final foot = AnimatedSwitcher(
      duration: context.motion(AppMotion.standard),
      switchInCurve: PageFoot.comes,
      switchOutCurve: PageFoot.goes,
      layoutBuilder: _both,
      // (Two without a key would be one to it, and the first is gone at once.)
      child: KeyedSubtree(key: ValueKey(which), child: child),
    );
    return context.reduceMotion
        ? foot
        : AnimatedSize(
            duration: AppMotion.standard,
            curve: AppMotion.settle,
            alignment: Alignment.bottomCenter,
            clipBehavior: Clip.none,
            child: foot,
          );
  }
}

class _PageFootState extends State<PageFoot> {
  /// A button here was just tapped, and "Weiter" may have come in its place: a second
  /// tap was meant for that one. (After "Weiß nicht" it would leave out what the page
  /// shows then.) Whoever answered on the page itself can go on at once.
  Timer? _slip;
  void _tapped([VoidCallback? does]) {
    _slip?.cancel();
    _slip = Timer(InHand.slip, () {});
    does?.call();
  }

  @override
  void initState() {
    super.initState();
    // (It takes the place of a foot of another kind, where one writes.)
    if (widget.step == FootStep.next) _tapped();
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
        switchInCurve: PageFoot.comes,
        switchOutCurve: PageFoot.goes,
        child: KeyedSubtree(
          key: ValueKey(widget.step),
          child: Center(child: _now),
        ),
      ),
    ),
  );

  Widget get _now => switch (widget.step) {
    FootStep.none => const SizedBox.shrink(),
    FootStep.unsure => UnsureButton(onPressed: () => _tapped(widget.onUnsure)),
    FootStep.check => AnimatedOpacity(
      opacity: widget.quiet ? 0.45 : 1,
      duration: AppMotion.quick,
      child: IgnorePointer(
        ignoring: widget.quiet,
        child: ContinueButton(
          onPressed: () => _tapped(widget.onCheck),
          text: widget.check,
        ),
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
