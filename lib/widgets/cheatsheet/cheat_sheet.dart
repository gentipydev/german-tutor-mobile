import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../cheatsheet/cheat_sheet_items.dart';
import '../../cheatsheet/help_words.dart';
import '../../live/call_help.dart';
import '../answer_chip.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';
import '../topics/topic_parts.dart';
import 'cheat_sheet_drawings.dart';
import 'cheat_sheet_tile.dart';
import 'live_help.dart';

/// The Spickzettel's chip (2026-12-16): small, under the orb while a call
/// runs, for a learner whose Spickzettel is on ("Spickzettel im Gespräch":
/// by default up to B1). A tap opens the [CheatSheet].
///
/// In a call with help for the moment ([CallHelp]) it is "Hilfe" ([live]), for
/// everyone.
class CheatSheetChip extends StatelessWidget {
  const CheatSheetChip({
    super.key,
    required this.onPressed,
    this.help = false,
    this.live = false,
  });

  final VoidCallback onPressed;

  /// "Hilfe", with a lifebelt.
  final bool live;

  /// Its English for a screen reader (A0–A1).
  final bool help;

  static const label = 'Spickzettel';
  static const labelEn = 'Cheat sheet';

  /// The pill's height; to a finger it is [tapHeight].
  static const height = 30.0;
  static const tapHeight = 44.0;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    final said = live ? HelpWords.help : const Said(label, labelEn);
    return Semantics(
      button: true,
      attributedLabel: help
          ? german(said.de) + english(', ${said.en}')
          : german(said.de),
      excludeSemantics: true,
      onTap: onPressed,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () {
          unawaited(HapticFeedback.selectionClick());
          onPressed();
        },
        child: SizedBox(
          height: tapHeight,
          child: Center(
            widthFactor: 1,
            child: Container(
              height: height,
              padding: const EdgeInsets.symmetric(horizontal: Space.sm + 4),
              decoration: ShapeDecoration(
                color: glass.fill,
                shape: const StadiumBorder(),
              ),
              foregroundDecoration: ShapeDecoration(
                shape: StadiumBorder(
                  side: BorderSide(color: glass.edge, width: glass.edgeWidth),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 16,
                    child: SheetDrawingView(
                      drawing: live ? SheetDrawing.help : SheetDrawing.sheet,
                      stroke: 1.2,
                    ),
                  ),
                  const SizedBox(width: Space.xs + 2),
                  Text(
                    said.de,
                    style: context.text.labelMedium?.copyWith(
                      color: context.colors.onSurface,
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

/// The Spickzettel (2026-12-16): help within reach during a call. A sheet
/// slides up over the lower half of the page: what the call puts first, the
/// first sentence, the Rettungssätze, then the level's other tiles
/// ([CheatSheetPlan.sheet]); a tap turns one.
///
/// It never covers the tutor's face: it is half the page high at most, and
/// never starts above [top] (the page says where the chin ends). It knows
/// nothing of the call, which goes on: the tutor just keeps talking. A swipe
/// down closes it, as does a tap above it or its "×" ([onClosed] once it has
/// gone). With reduce motion it is there, and gone, at once.
///
/// With [live], the help for this moment stands above all that, and the sheet
/// is called "Hilfe" ([LiveHelp]).
///
/// Fill the page with it.
class CheatSheet extends StatefulWidget {
  const CheatSheet({
    super.key,
    required this.plan,
    required this.top,
    required this.onClosed,
    this.clear = 0,
    this.live,
    this.tutor = '',
  });

  final CheatSheetPlan plan;

  /// The call's help for this moment; null: it has none.
  final CallHelp? live;

  /// The tutor's name, for what [live] says of them.
  final String tutor;

  /// The sheet never starts above this (from the page's top): the end of
  /// the tutor's face.
  final double top;

  /// A tap above the sheet closes it, but not in the first [clear] from the
  /// top: the call's own buttons stay within reach.
  final double clear;

  /// It has closed and gone.
  final VoidCallback onClosed;

  /// Its share of the page's height, at most.
  static const share = 0.5;

  /// The sheet's height on a page [page] high, with [top] as its limit.
  static double heightFor(double page, double top) =>
      math.max(0, math.min(page * share, page - top));

  static const slide = AppMotion.enter;

  /// Pulled down this share of its height, or flung faster than
  /// [flingSpeed] (px a second), it closes.
  static const closeShare = 0.25;
  static const flingSpeed = 700.0;

  @override
  State<CheatSheet> createState() => CheatSheetState();
}

class CheatSheetState extends State<CheatSheet>
    with SingleTickerProviderStateMixin {
  late final _open = AnimationController(
    vsync: this,
    duration: CheatSheet.slide,
  );
  bool _started = false, _closing = false;
  double _drag = 0, _pulled = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (context.reduceMotion) {
      _open.value = 1;
    } else {
      unawaited(_open.animateTo(1, curve: AppMotion.settle));
    }
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  /// It slides back down, then tells the page.
  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    if (!context.reduceMotion) {
      try {
        await _open
            .animateBack(
              0,
              duration: AppMotion.standard,
              curve: AppMotion.curve,
            )
            .orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (mounted) widget.onClosed();
  }

  void _dragBy(double dy) => setState(() => _drag = math.max(0, _drag + dy));

  void _dragEnd(double height, double velocity) {
    if (_drag > height * CheatSheet.closeShare ||
        velocity > CheatSheet.flingSpeed) {
      // From where the finger left it.
      _open.value = (1 - _drag / height).clamp(0.0, 1.0);
      _drag = 0;
      unawaited(close());
    } else {
      setState(() => _drag = 0);
    }
  }

  /// A pull down past the top of the list moves the sheet, as a drag on its
  /// heading does.
  bool _onScroll(ScrollNotification n, double height) {
    if (_closing) return false;
    if (n is OverscrollNotification &&
        n.dragDetails != null &&
        n.overscroll < 0) {
      _pulled -= n.overscroll;
      _dragBy(-n.overscroll);
    } else if (n is ScrollEndNotification && _pulled > 0) {
      _pulled = 0;
      _dragEnd(height, n.dragDetails?.primaryVelocity ?? 0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final page = media.size.height;
    final height = CheatSheet.heightFor(page, widget.top);
    final plan = widget.plan;
    final items = plan.sheet;
    final live = widget.live;
    final name = live == null
        ? const Said(CheatSheetChip.label, CheatSheetChip.labelEn)
        : HelpWords.help;
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    final sheet = Semantics(
      container: true,
      explicitChildNodes: true,
      attributedLabel: german(name.de),
      onDismiss: close,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: solidGlass(context),
          borderRadius: const BorderRadius.vertical(top: Radii.lg),
          border: Border(
            top: BorderSide(color: glass.edge, width: glass.edgeWidth),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onVerticalDragUpdate: (d) => _dragBy(d.primaryDelta ?? 0),
              onVerticalDragEnd: (d) =>
                  _dragEnd(height, d.primaryVelocity ?? 0),
              onVerticalDragCancel: () => _dragEnd(height, 0),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.sm,
                  Space.sm,
                  0,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Semantics(
                            header: true,
                            child: GermanText(
                              name.de,
                              style: context.text.titleMedium?.copyWith(
                                color: context.colors.onSurface,
                              ),
                            ),
                          ),
                          if (plan.help) HelpLine(name.en!),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Schließen',
                      onPressed: close,
                      icon: const Icon(Icons.close_rounded),
                      color: context.colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) => _onScroll(n, height),
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    Space.lg,
                    Space.xs,
                    Space.lg,
                    Space.md + media.padding.bottom,
                  ),
                  itemCount: items.length + (live == null ? 0 : 1),
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: Space.sm + 2),
                  itemBuilder: (context, i) {
                    if (live != null && i == 0) {
                      return LiveHelp(
                        help: live,
                        tutor: widget.tutor,
                        english: plan.help,
                        onDone: close,
                      );
                    }
                    final item = items[live == null ? i : i - 1];
                    return CheatSheetTile(
                      key: ValueKey(item.id),
                      item: item,
                      english: plan.english,
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        // A tap above it closes it (the call's buttons at the top stay free).
        Positioned(
          left: 0,
          right: 0,
          top: widget.clear,
          bottom: height,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: close,
          ),
        ),
        AnimatedBuilder(
          animation: _open,
          child: sheet,
          builder: (context, child) => Positioned(
            left: 0,
            right: 0,
            height: height,
            bottom: -(1 - _open.value) * height - _drag,
            child: child!,
          ),
        ),
      ],
    );
  }
}
