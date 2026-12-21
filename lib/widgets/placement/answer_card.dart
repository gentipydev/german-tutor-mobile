import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../placement/placement_items.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../theme/tutor_colors.dart';
import '../answer_chip.dart';
import '../light.dart';
import '../spoken_language.dart';
import 'placement_metrics.dart';

/// How a placement card looks now.
enum CardLook {
  /// Waiting to be picked.
  idle,

  /// Waiting to be picked on the learner's side of a dialogue (2026-12-18):
  /// the page's own colour with a hairline in the primary, so it reads as a
  /// button to pick and never as a line already said. Only the dialogue's
  /// replies look so; once one is picked, the looks below take over.
  offered,

  /// Picked, before Nico says how it went.
  chosen,

  /// Picked, and right: sage, and a ring of light leaves it once.
  right,

  /// Faded back where it is: the cards that weren't picked, until Nico
  /// reacts (all alike: none gives the answer away), then the wrong one
  /// that was.
  dimmed,

  /// The correct one, shown after a wrong answer or "Weiß nicht": sage
  /// without the light (the light is for the learner's own right answer).
  reveal,

  /// A gap's wrong word, stepped down out of the sentence: smaller, dimmed,
  /// a line through it.
  struck,
}

/// One card of the placement check: an emoji, a word, a reply, or the quiet
/// "Weiß nicht". The app's soft glass with a hairline edge (as [AnswerChip]):
/// no shadow (on glass it reads as a smudge), no colour of its own and no
/// thick line (2026-12-14). What it says about an answer it says with its
/// fill. "Weiß nicht" is only words: a way out, not one of the cards. Drawn
/// at exactly the size [PlacementMetrics] measured.
class PlacementCard extends StatefulWidget {
  const PlacementCard({
    super.key,
    required this.kind,
    required this.size,
    required this.onTap,
    this.option,
    this.look = CardLook.idle,
    this.scale = 1,
    this.seated = false,
    this.ring,
    this.onPress,
    this.article,
  });

  /// "Weiß nicht" when null.
  final PlacementOption? option;
  final PlacementKind kind;
  final Size size;
  final CardLook look;

  /// Below 1 when the layout had to shrink the cards (large text).
  final double scale;

  /// In a slot of the sentence (gap, build): drawn [seatedInset] lower, just
  /// where the empty slot was.
  final bool seated;

  /// The ring of light leaving it once as this runs 0 → 1; null: none.
  final Animation<double>? ring;

  /// Null: it takes no taps.
  final VoidCallback? onTap;

  /// A finger came down on it (true) or left it (false).
  final ValueChanged<bool>? onPress;

  /// der, die or das: it takes that article's colour (its rule shows itself
  /// in the answered sentence). Null: [look]'s colours.
  final String? article;

  bool get unsure => option == null;

  /// A seated card is drawn this much lower than its tap area.
  static const seatedInset = 8.0;

  /// A struck word's size.
  static const struckScale = 0.86;

  /// How much of a card that's out of the running still shows.
  static const _dimmed = 0.42, _struck = 0.55;

  static const _change = Duration(milliseconds: 300);
  static const _pressed = 0.97;

  /// Sage's share of a right answer's fill, and of its edge (enough to hold
  /// 3:1 on the page, thin as it is: contrast_test.dart).
  static const _sageLight = 0.16;
  static const _sageDark = 0.22;
  static const _sageEdge = 0.80;

  /// An offered reply's hairline: the primary, a little soft (3:1 on the
  /// page all the same: contrast_test.dart).
  static const _offeredEdge = 0.8;

  /// The fill, edge and ink of a card that looks like [look]. Public so the
  /// contrast test checks exactly these.
  static ({Color fill, Color edge, double edgeWidth, Color ink}) colorsFor(
    CardLook look, {
    required ColorScheme scheme,
    required TutorColors tutor,
  }) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: scheme);
    switch (look) {
      case CardLook.idle || CardLook.dimmed:
        return glass;
      case CardLook.offered:
        return (
          // The page's colour (fully clear: it shows through, and fills
          // turn into others without passing through black).
          fill: scheme.surface.withValues(alpha: 0),
          edge: scheme.primary.withValues(alpha: _offeredEdge),
          edgeWidth: Hairline.state,
          ink: scheme.onSurface,
        );
      case CardLook.struck:
        return (
          fill: glass.fill,
          edge: glass.edge,
          edgeWidth: glass.edgeWidth,
          ink: scheme.onSurfaceVariant,
        );
      case CardLook.chosen:
        return AnswerChip.colorsFor(selected: true, scheme: scheme);
      case CardLook.right || CardLook.reveal:
        final dark = scheme.brightness == Brightness.dark;
        return (
          fill: Color.alphaBlend(
            tutor.success.withValues(alpha: dark ? _sageDark : _sageLight),
            glass.fill,
          ),
          edge: tutor.success.withValues(alpha: _sageEdge),
          edgeWidth: Hairline.state,
          ink: tutor.onSuccessContainer,
        );
    }
  }

  /// The same for one in the colour of [article] (the notebook's and the
  /// words' soft fills).
  static ({Color fill, Color edge, double edgeWidth, Color ink}) articleColors(
    String article,
    TutorColors tutor,
  ) {
    final (:fill, :ink, :edge) = tutor.ofArticle(article);
    return (fill: fill, edge: edge, edgeWidth: Hairline.state, ink: ink);
  }

  @override
  State<PlacementCard> createState() => _PlacementCardState();
}

class _PlacementCardState extends State<PlacementCard> {
  bool _down = false;

  void _press(bool down) {
    if (_down == down) return;
    setState(() => _down = down);
    widget.onPress?.call(down);
    if (down) HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final tutor = context.tutorColors;
    final colors = switch (widget.article) {
      final article? => PlacementCard.articleColors(article, tutor),
      null => PlacementCard.colorsFor(
        widget.look,
        scheme: scheme,
        tutor: tutor,
      ),
    };
    final ink = widget.unsure && widget.look != CardLook.chosen
        ? scheme.onSurfaceVariant
        : colors.ink;
    final struck = widget.look == CardLook.struck;
    final lower = widget.seated
        ? PlacementCard.seatedInset * widget.scale
        : 0.0;
    // A word is a pill, whatever its size.
    final radius = switch (widget.kind) {
      PlacementKind.picture => 20.0 * widget.scale,
      PlacementKind.talk => 16.0 * widget.scale,
      _ => (widget.size.height - lower) / 2,
    };

    // A shrunk card's words are set smaller (not painted smaller: that left
    // them their full width, and the card shrank them a second time).
    TextStyle sized(TextStyle style) => widget.scale == 1
        ? style
        : style.copyWith(fontSize: style.fontSize! * widget.scale);

    Widget face(Color ink) => switch (widget.kind) {
      _ when widget.unsure => Text(
        PlacementMetrics.unsureText,
        maxLines: 1,
        style: sized(PlacementMetrics.unsureStyle(context.text))
            .copyWith(color: ink),
      ),
      PlacementKind.picture => Text(
        widget.option!.text,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: PlacementMetrics.emojiSize(
            widget.size.height / widget.scale,
          ),
          height: 1.1,
          fontWeight: FontWeight.w800,
          color: ink,
          fontFamily: context.text.displaySmall?.fontFamily,
        ),
      ),
      PlacementKind.talk => Text(
        widget.option!.text,
        textAlign: TextAlign.center,
        textWidthBasis: TextWidthBasis.longestLine,
        style: sized(PlacementMetrics.replyStyle(context.text))
            .copyWith(color: ink),
      ),
      _ => Text(
        widget.option!.text,
        maxLines: 1,
        style: sized(PlacementMetrics.wordStyle(context.text)).copyWith(
          color: ink,
          decoration: struck ? TextDecoration.lineThrough : null,
          decorationColor: ink,
          decorationThickness: 1.6,
        ),
      ),
    };

    final padding = switch (widget.kind) {
      _ when widget.unsure => PlacementMetrics.unsurePadding,
      PlacementKind.talk => PlacementMetrics.replyPadding,
      PlacementKind.picture => EdgeInsets.zero,
      // A seated word keeps its place in a lower pill.
      _ when widget.seated => PlacementMetrics.wordPadding.copyWith(
        top: PlacementMetrics.wordPadding.top - PlacementCard.seatedInset / 2,
        bottom:
            PlacementMetrics.wordPadding.bottom - PlacementCard.seatedInset / 2,
      ),
      _ => PlacementMetrics.wordPadding,
    };
    final words = Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: padding * widget.scale,
          // Its words change colour with its fill.
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: ink),
            duration: context.motion(PlacementCard._change),
            curve: AppMotion.settle,
            builder: (context, ink, _) =>
                widget.kind == PlacementKind.picture && !widget.unsure
                ? Transform.scale(scale: widget.scale, child: face(ink!))
                : face(ink!),
          ),
        ),
      ),
    );

    // A seated word is drawn 40 tall in a 48 tall tap area.
    final Widget card = widget.unsure
        ? SizedBox.fromSize(size: widget.size, child: words)
        : AnimatedContainer(
            duration: context.motion(PlacementCard._change),
            curve: AppMotion.settle,
            width: widget.size.width,
            height: widget.size.height - lower,
            decoration: BoxDecoration(
              color: colors.fill,
              borderRadius: BorderRadius.circular(radius),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: colors.edge, width: colors.edgeWidth),
            ),
            child: words,
          );

    final label = switch (widget.option) {
      null => german('Weiß nicht'),
      final o when o.isPicture => english(o.label!),
      final o => german(o.text.replaceAll(' ', ' ')),
    };

    return Semantics(
      container: true,
      button: true,
      enabled: widget.onTap != null,
      attributedLabel: label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: Listener(
        onPointerDown: widget.onTap == null ? null : (_) => _press(true),
        onPointerUp: (_) => _press(false),
        onPointerCancel: (_) => _press(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          excludeFromSemantics: true,
          child: AnimatedScale(
            scale: _down ? PlacementCard._pressed : 1,
            duration: context.motion(AppMotion.quick),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: switch (widget.look) {
                CardLook.dimmed => PlacementCard._dimmed,
                CardLook.struck => PlacementCard._struck,
                _ => 1,
              },
              duration: context.motion(PlacementCard._change),
              curve: AppMotion.settle,
              child: AnimatedScale(
                scale: struck ? PlacementCard.struckScale : 1,
                duration: context.motion(PlacementCard._change),
                curve: AppMotion.settle,
                child: SizedBox.fromSize(
                  size: widget.size,
                  child: Center(
                    child: LightRing(
                      progress: widget.ring ?? kAlwaysDismissedAnimation,
                      color: tutor.success,
                      radius: radius,
                      child: card,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
