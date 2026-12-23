import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../grammar/form_row.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import '../topics/topic_parts.dart';
import 'exercise_metrics.dart';

/// Three forms of one word side by side ([FormRow]), as wide as the paper they
/// stand under (2026-12-23): der, den, dem, and over each what it is.
///
/// A thin marker lies on the form the learner picked. Once the sentence is
/// right ([mended]) it glides to the right one, while the letters in the
/// sentence turn. A form that is two of them ("das") has a marker on both, and
/// they become one. Where the learner picked none, it lies on the right one.
/// Before it is [shown] it keeps its room.
class FormStrip extends StatefulWidget {
  const FormStrip(
    this.row, {
    super.key,
    this.shown = true,
    required this.mended,
  });

  final FormRow row;
  final bool shown, mended;

  static const gap = Space.sm, radius = 14.0;

  /// The room it takes under a paper [width] wide, so much more than what
  /// stands there without it; no [row]: none.
  static double roomOf(
    FormRow? row, {
    required TextTheme text,
    required TextScaler scaler,
    required double width,
  }) => row == null
      ? 0
      : _Sizes.of(row, text: text, scaler: scaler, width: width).height +
            2 * ExerciseMetrics.forms -
            ExerciseMetrics.under;

  /// What it says to a screen reader: "Nominativ: der; Dativ: dem".
  static String spoken(FormRow row) => [
    for (final cell in row.cells)
      cell.label.isEmpty || cell.label == cell.form
          ? cell.form
          : '${cell.label}: ${cell.form}',
  ].join('; ');

  @override
  State<FormStrip> createState() => _FormStripState();
}

/// Its cells and their text, for one width and text scale.
class _Sizes {
  const _Sizes(this.cell, this.label, this.form, this.height);

  factory _Sizes.of(
    FormRow row, {
    required TextTheme text,
    required TextScaler scaler,
    required double width,
  }) {
    final cell =
        (width - (row.cells.length - 1) * FormStrip.gap) / row.cells.length;
    // (All three as large as each other, and none cut off.)
    TextStyle fitting(Iterable<String> words, TextStyle style) {
      var widest = 0.0;
      for (final word in words) {
        final painter = TextPainter(
          text: TextSpan(text: word, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        widest = math.max(widest, painter.width);
        painter.dispose();
      }
      final room = cell - 2 * _beside;
      return widest <= room
          ? style
          : style.copyWith(fontSize: style.fontSize! * room / widest);
    }

    final names = [for (final c in row.cells) c.label];
    final label = names.every((l) => l.isEmpty)
        ? null
        : fitting(names, text.bodySmall!.copyWith(fontSize: 12, height: 1.3));
    final form = fitting([
      for (final c in row.cells) c.form,
    ], text.titleMedium!.copyWith(fontSize: 19, height: 1.4));
    double tall(TextStyle style) =>
        scaler.scale(style.fontSize!) * style.height!;
    return _Sizes(
      cell,
      label,
      form,
      math
          .max(
            _least,
            (label == null ? 0 : tall(label)) + tall(form) + 2 * _around,
          )
          .ceilToDouble(),
    );
  }

  static const _beside = 6.0, _around = 6.0, _least = ExerciseMetrics.touch;

  /// How wide a cell is, how its text is set (no [label]: a noun's article says
  /// itself what it is), and how tall all of it is.
  final double cell, height;
  final TextStyle? label;
  final TextStyle form;

  Rect rectOf(int i) =>
      Rect.fromLTWH(i * (cell + FormStrip.gap), 0, cell, height);
}

class _FormStripState extends State<FormStrip> with TickerProviderStateMixin {
  FormRow get _row => widget.row;

  late final _in = AnimationController(
    vsync: this,
    duration: RiseIn.total(_row.cells.length),
  );

  /// The marker's way to the right form.
  late final _way = AnimationController(
    vsync: this,
    duration: ExerciseTiming.way,
    value: widget.mended || _row.picked.isEmpty ? 1 : 0,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(FormStrip old) {
    super.didUpdateWidget(old);
    _begin();
  }

  void _begin() {
    if (widget.shown) _run(_in);
    if (widget.mended) _run(_way);
  }

  void _run(AnimationController c) {
    if (!c.isDismissed) return;
    context.reduceMotion ? c.value = 1 : unawaited(c.forward());
  }

  @override
  void dispose() {
    _in.dispose();
    _way.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    attributedLabel: widget.shown ? german(FormStrip.spoken(_row)) : null,
    excludeSemantics: true,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final sizes = _Sizes.of(
          _row,
          text: context.text,
          scaler: MediaQuery.textScalerOf(context),
          width: constraints.maxWidth,
        );
        return SizedBox(
          height: sizes.height,
          child: Stack(
            children: [
              for (final (i, cell) in _row.cells.indexed)
                Positioned.fromRect(
                  rect: sizes.rectOf(i),
                  child: RiseIn(
                    progress: _in,
                    index: i,
                    count: _row.cells.length,
                    child: _Cell(cell, sizes: sizes),
                  ),
                ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _MarkerPainter(
                    from: [
                      for (final i
                          in _row.picked.isEmpty ? {_row.right} : _row.picked)
                        sizes.rectOf(i),
                    ],
                    to: sizes.rectOf(_row.right),
                    way: _way,
                    come: _in,
                    color: context.colors.primary,
                    // (An article's colour says something: it stays as it is.)
                    fills: _row.cells.every((c) => c.article == null),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// A form, and over it what it is.
class _Cell extends StatelessWidget {
  const _Cell(this.cell, {required this.sizes});

  final FormCell cell;
  final _Sizes sizes;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final its = switch (cell.article) {
      final article? => context.tutorColors.ofArticle(article),
      null => null,
    };
    // (No line around it: they aren't answers to tap, and the only line is the
    // marker's.)
    return DecoratedBox(
      decoration: BoxDecoration(
        color:
            its?.fill ?? SpeechBubble.fillFor(scheme).withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(FormStrip.radius),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (sizes.label case final style?)
            Text(
              cell.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: style.copyWith(color: its?.ink ?? scheme.onSurfaceVariant),
            ),
          Text(
            cell.form,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.visible,
            style: sizes.form.copyWith(color: its?.ink ?? scheme.onSurface),
          ),
        ],
      ),
    );
  }
}

/// The marker over the cells, on its way from the learner's form to the right
/// one: two of them flow into one.
class _MarkerPainter extends CustomPainter {
  _MarkerPainter({
    required this.from,
    required this.to,
    required this.way,
    required this.come,
    required this.color,
    required this.fills,
  }) : super(repaint: Listenable.merge([way, come]));

  final List<Rect> from;
  final Rect to;
  final Animation<double> way, come;
  final Color color;

  /// It tints what it lies on; else it is a ring a little apart from it.
  final bool fills;

  static const _apart = 2.5;

  @override
  void paint(Canvas canvas, Size size) {
    final shown = const Interval(
      0.3,
      1,
      curve: Curves.easeOut,
    ).transform(come.value);
    if (shown <= 0) return;
    final p = AppMotion.settle.transform(way.value);
    final out = fills ? -Hairline.state / 2 : _apart;
    Path? all;
    for (final rect in from) {
      final box = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          lerpDouble(rect.left, to.left, p)!,
          rect.top,
          rect.width,
          rect.height,
        ).inflate(out),
        Radius.circular(FormStrip.radius + (fills ? 0 : _apart)),
      );
      final own = Path()..addRRect(box);
      all = all == null ? own : Path.combine(PathOperation.union, all, own);
    }
    if (fills) {
      canvas.drawPath(
        all!,
        Paint()..color = color.withValues(alpha: 0.10 * shown),
      );
    }
    canvas.drawPath(
      all!,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = Hairline.state
        ..color = color.withValues(alpha: shown),
    );
  }

  @override
  bool shouldRepaint(_MarkerPainter old) =>
      old.to != to ||
      old.color != color ||
      old.fills != fills ||
      old.from.length != from.length;
}
