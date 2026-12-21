import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../placement/placement_items.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../light.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import 'answer_card.dart';
import 'placement_metrics.dart';
import 'sentence_flow.dart';

/// A gap or build card's sentence: a light paper card, the same paper as
/// Nico's bubble, that closes up around the words put into it (2026-12-10).
///
/// The words themselves are the cards that fly into the slots; this draws
/// the paper, the sentence's own words and the empty slots (soft pills with
/// a thin line; dashed until 2026-12-14), each where [SentenceFlow.layout]
/// puts it for [fills], and glides them there over [move] when [fills]
/// change: the same time and curve as the card on its way, so word, slot and
/// sentence arrive together. A slot that moves to another line comes up
/// there instead of sliding across the others.
///
/// It fills the room kept for it ([SentenceFlow.reserve], times [scale]),
/// the paper top-centred in it.
class SentenceCard extends StatelessWidget {
  const SentenceCard({
    super.key,
    required this.item,
    required this.flow,
    required this.fills,
    required this.empty,
    required this.move,
    this.curve = AppMotion.settle,
    this.scale = 1,
    this.breath,
    this.expecting,
    this.ring,
    this.sign,
  });

  final PlacementItem item;
  final SentenceFlow flow;

  /// One per slot: the width of the card in it (unscaled), null if empty.
  final List<double?> fills;

  /// One per slot: whether it shows as empty (that goes as a card lands).
  final List<bool> empty;

  /// How long a change of [fills] takes.
  final Duration move;
  final Curve curve;

  /// Below 1 when the layout had to shrink the cards (large text).
  final double scale;

  /// Seconds passing: the empty slots breathe with it. Null: they're still.
  final ValueListenable<double>? breath;

  /// A word is held down: the empty slots brighten for it.
  final ValueListenable<bool>? expecting;

  /// The ring of light leaving the paper once as this runs 0 → 1 (a sentence
  /// built right); null: none.
  final Animation<double>? ring;

  /// What a rule shows in the answered sentence (a grammar card's exercises),
  /// on the paper, behind the words: as large as the paper is by then.
  final Widget? sign;

  /// The paper's corners.
  static const radius = 20.0;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final laid = flow.layout(fills);
    final reserve = flow.reserve;
    final left = (reserve.width - laid.size.width) / 2;
    final style = PlacementMetrics.sentenceStyle(context.text)
        .copyWith(color: scheme.onSurface);
    final spoken = item.sentence!
        .replaceAll(PlacementItem.slot, '…')
        .replaceAll('\u00A0', ' ');

    final paper = AnimatedPositioned.fromRect(
      key: const ValueKey('paper'),
      rect: Offset(left, 0) & laid.size,
      duration: move,
      curve: curve,
      child: LightRing(
        progress: ring ?? kAlwaysDismissedAnimation,
        color: context.tutorColors.success,
        radius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: SpeechBubble.fillFor(scheme),
            borderRadius: BorderRadius.circular(radius),
            boxShadow: SpeechBubble.shadowsFor(scheme),
          ),
        ),
      ),
    );

    return Semantics(
      container: true,
      attributedLabel: german(spoken),
      liveRegion: true,
      excludeSemantics: true,
      child: Align(
        alignment: Alignment.topCenter,
        child: SizedBox.fromSize(
          size: reserve * scale,
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox.fromSize(
              size: reserve,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  paper,
                  if (sign case final sign?)
                    Positioned.fromRect(
                      rect: Offset(left, 0) & laid.size,
                      child: sign,
                    ),
                  for (final (i, word) in flow.words.indexed)
                    AnimatedPositioned.fromRect(
                      key: ValueKey('word-$i'),
                      rect: laid.words[i].shift(Offset(left, 0)),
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
                          textScaler: flow.scaler,
                          style: style,
                        ),
                      ),
                    ),
                  for (var i = 0; i < flow.slots; i++)
                    AnimatedPositioned.fromRect(
                      key: ValueKey('slot-$i'),
                      rect: laid.slots[i].shift(Offset(left, 0)),
                      duration: move,
                      curve: curve,
                      child: AnimatedOpacity(
                        opacity: empty[i] ? 1 : 0,
                        duration: move,
                        // Out as the card lands; back in at once.
                        curve: empty[i]
                            ? const Interval(0, 0.5)
                            : const Interval(0.5, 1),
                        child: _ComesUp(
                          // Another line: it comes up there.
                          key: ValueKey(laid.slots[i].top),
                          after: move,
                          child: _Slot(
                            color: scheme.primary,
                            breath: breath,
                            expecting: expecting,
                            phase: i * 0.31,
                          ),
                        ),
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

/// Brings [child] up over the later part of [after], once, as it's put in
/// (a slot on its new line); at once if [after] is zero then.
class _ComesUp extends StatefulWidget {
  const _ComesUp({super.key, required this.after, required this.child});

  final Duration after;
  final Widget child;

  @override
  State<_ComesUp> createState() => _ComesUpState();
}

class _ComesUpState extends State<_ComesUp>
    with SingleTickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: widget.after);
  late final _shown = CurvedAnimation(
    parent: _in,
    curve: const Interval(0.4, 1, curve: Curves.easeOut),
  );

  @override
  void initState() {
    super.initState();
    if (widget.after == Duration.zero) {
      _in.value = 1;
    } else {
      _in.forward();
    }
  }

  @override
  void dispose() {
    _shown.dispose();
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _shown, child: widget.child);
}

/// An empty slot: a soft pill with a thin line, as tall as a seated card,
/// breathing a little and brighter while a word is held.
class _Slot extends StatelessWidget {
  const _Slot({
    required this.color,
    required this.breath,
    required this.expecting,
    required this.phase,
  });

  final Color color;
  final ValueListenable<double>? breath;
  final ValueListenable<bool>? expecting;
  final double phase;

  /// How full it is: at rest, breathing between the two; held; still.
  static const _low = 0.05, _high = 0.10, _held = 0.18, _still = 0.08;

  /// Its line, at rest and while a word is held.
  static const _line = 0.45, _heldLine = 0.7;
  static const _period = 2.6;

  @override
  Widget build(BuildContext context) {
    final breath = this.breath;
    final expecting = this.expecting;
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: PlacementCard.seatedInset / 2,
      ),
      child: AnimatedBuilder(
        animation: Listenable.merge([breath, expecting]),
        builder: (context, _) {
          final rest = breath == null
              ? _still
              : _low +
                    (_high - _low) *
                        (0.5 +
                            0.5 *
                                math.sin(
                                  2 *
                                      math.pi *
                                      (breath.value / _period + phase),
                                ));
          return TweenAnimationBuilder<double>(
            tween: Tween(end: expecting?.value ?? false ? 1 : 0),
            duration: context.motion(AppMotion.quick),
            builder: (context, held, child) => DecoratedBox(
              decoration: ShapeDecoration(
                color: color.withValues(alpha: rest + (_held - rest) * held),
                shape: StadiumBorder(
                  side: BorderSide(
                    color: color.withValues(
                      alpha: _line + (_heldLine - _line) * held,
                    ),
                    width: Hairline.state,
                  ),
                ),
              ),
              child: child,
            ),
            child: const SizedBox.expand(),
          );
        },
      ),
    );
  }
}
