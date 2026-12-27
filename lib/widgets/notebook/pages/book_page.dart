import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../tutor_placement.dart';
import '../notebook_parts.dart';
import 'book_layer.dart';
import 'book_title.dart';

/// Where the notebook's pages stand: the portrait on them, and how far the
/// screen goes on over and under them (the system's bars).
@immutable
class BookStage {
  const BookStage({
    required this.portrait,
    required this.over,
    required this.under,
  });

  final PortraitGeometry portrait;
  final double over, under;
}

/// A page of the notebook: beside the portrait its name and a quiet line,
/// under them its own things, all of it in one scroll. As it is scrolled, the
/// portrait goes up into the bar, and the name comes there small; what goes on
/// up fades out softly under it.
class BookPage extends StatelessWidget {
  const BookPage({
    super.key,
    required this.layer,
    required this.stage,
    required this.title,
    required this.slivers,
    this.titleEn,
    this.line,
    this.foot,
    this.fresh,
    this.ahead,
  });

  final BookLayer layer;
  final BookStage stage;

  /// Its name, and the English one at A0 and A1.
  final String title;
  final String? titleEn;

  /// The quiet line under it.
  final Widget? line;

  /// Its own things; each keeps [side] free on both sides.
  final List<Widget> slivers;

  /// Its button: at the lower edge, or after its last thing on a page that is
  /// longer than the screen.
  final Widget? foot;

  /// How much of the name is seen, while it changes; null: all of it.
  final Animation<double>? fresh;

  /// How far under the screen it is laid out already; null: as any list.
  final double? ahead;

  static const side = Space.lg;

  /// From here on of its way the title is as good as there.
  static const _lands = 0.97;

  @override
  Widget build(BuildContext context) => Semantics(
    scopesRoute: true,
    explicitChildNodes: true,
    child: Stack(
      fit: StackFit.expand,
      children: [
        CustomScrollView(
          controller: layer.scroll,
          scrollCacheExtent: switch (ahead) {
            final ahead? => ScrollCacheExtent.pixels(ahead),
            null => null,
          },
          slivers: [
            SliverToBoxAdapter(child: _head(context)),
            ...slivers,
            if (foot case final foot?)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    side,
                    Space.lg,
                    side,
                    Space.lg + stage.under,
                  ),
                  child: Align(alignment: Alignment.bottomCenter, child: foot),
                ),
              )
            else
              SliverToBoxAdapter(
                child: SizedBox(height: Space.lg + stage.under),
              ),
          ],
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: _BookBar(layer: layer, stage: stage, title: title),
        ),
      ],
    ),
  );

  Widget _head(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      stage.portrait.textLeft,
      stage.portrait.slot.top,
      side,
      Space.md,
    ),
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: stage.portrait.slot.height),
      child: Align(
        alignment: Alignment.centerLeft,
        heightFactor: 1,
        child: FadeTransition(
          opacity: fresh ?? kAlwaysCompleteAnimation,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BookTitle(
                title,
                words: layer.title,
                away: layer.titleAway,
                header: true,
                style: context.text.headlineSmall?.copyWith(
                  color: context.colors.onSurface,
                ),
              ),
              // (They wait for the title: it comes from below, over them.)
              AnimatedBuilder(
                animation: layer.flight,
                builder: (context, child) => Opacity(
                  opacity: layer.titleAway
                      ? ((layer.grown - _lands) / (1 - _lands)).clamp(0.0, 1.0)
                      : 1,
                  child: child,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (titleEn case final titleEn?) HelpLine(titleEn),
                    if (line case final line?) ...[
                      const SizedBox(height: 2),
                      line,
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The bar of a page: nothing while its top shows; once it is scrolled, the
/// page's own paper, so that what goes up fades out under it, and the name
/// beside the portrait. A tap on it goes back up.
class _BookBar extends StatelessWidget {
  const _BookBar({
    required this.layer,
    required this.stage,
    required this.title,
  });

  final BookLayer layer;
  final BookStage stage;
  final String title;

  /// How far under the bar what goes up is fading.
  static const fades = 20.0;

  /// The name comes over the last part of the portrait's way up: before, there
  /// is no room for it.
  static const _named = 0.8;

  static const _goesUp = Duration(milliseconds: 450);

  @override
  Widget build(BuildContext context) {
    final colors = context.tutorColors;
    final style = context.text.titleMedium?.copyWith(
      color: context.colors.onSurface,
    );
    final screen = MediaQuery.sizeOf(context).height;
    return AnimatedBuilder(
      animation: layer.scroll,
      builder: (context, _) {
        final up = layer.scroll.hasClients ? layer.scroll.offset : 0.0;
        final c = layer.collapse(stage.portrait.slot.height);
        return CustomPaint(
          painter: _PaperPainter(
            top: colors.ambientWashTop,
            bottom: colors.ambientWashBottom,
            strength: (up / Space.md).clamp(0.0, 1.0),
            over: stage.over,
            screen: screen,
          ),
          child: SizedBox(
            height: PortraitGeometry.barHeight + fades,
            child: Padding(
              padding: EdgeInsets.only(
                left: stage.portrait.barSlot.right + Space.sm + Space.xs,
                right: OrbSize.minTapTarget + Space.md,
                bottom: fades,
              ),
              child: IgnorePointer(
                ignoring: c < 1,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTap: () => layer.scroll.animateTo(
                    0,
                    duration: context.motion(_goesUp),
                    curve: AppMotion.curve,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ExcludeSemantics(
                      child: Opacity(
                        opacity: ((c - _named) / (1 - _named)).clamp(0.0, 1.0),
                        child: BookTitle(
                          title,
                          words: layer.barTitle,
                          away: layer.titleAway,
                          maxLines: 1,
                          style: style,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The page's own paper over the bar, [strength] of it, gone [_BookBar.fades]
/// under it.
class _PaperPainter extends CustomPainter {
  const _PaperPainter({
    required this.top,
    required this.bottom,
    required this.strength,
    required this.over,
    required this.screen,
  });

  /// The screen's paper from its top to its bottom (`AmbientWash`).
  final Color top, bottom;
  final double strength;

  /// How far this box's top is under the screen's, and how high that is.
  final double over, screen;

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0) return;
    Color at(double y, double strength) {
      final paper = Color.lerp(top, bottom, (over + y) / screen)!;
      return paper.withValues(alpha: paper.a * strength);
    }

    final bar = size.height - _BookBar.fades;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0, bar / size.height, 1],
          colors: [at(0, strength), at(bar, strength), at(size.height, 0)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_PaperPainter old) =>
      old.strength != strength ||
      old.top != top ||
      old.bottom != bottom ||
      old.over != over ||
      old.screen != screen;
}
