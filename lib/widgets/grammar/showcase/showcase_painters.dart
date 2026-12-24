import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart' show ColorScheme;
import 'package:flutter/widgets.dart';

import '../../../theme/app_tokens.dart';
import '../../../theme/tutor_colors.dart';
import '../stage/laid_text.dart';
import '../stage/stage_painter.dart';
import '../stage/stage_timing.dart';
import 'keys_layout.dart';
import 'press_change.dart';
import 'showcase_words.dart';

/// The numbers a rule's showcase is drawn with.
abstract final class ShowcaseInk {
  /// Lines under the sentence, and the point one ends in.
  static const line = 1.8, point = 3.4;

  /// A soft mark: past its letters, and its corners.
  static const reach = 3.0, markRadius = 8.0;

  /// How much of the accent an edge has: of a tile, as of everything that
  /// can be tapped (`exerciseLook`); of a key once its form is there.
  static const edge = 0.8, seenEdge = 0.7;

  /// The edge of the key that is next.
  static const next = 1.75;

  /// The light behind the picture, its strength in it: the accent's, or that
  /// of [article]. (Of its two tones the soft one; in the dark that would be
  /// darker than the paper is.) No stronger than words can be read on it.
  static Color light(ColorScheme scheme, TutorColors tutor, String? article) {
    if (article == null) return scheme.primary.withValues(alpha: 0.11);
    final tones = tutor.ofArticle(article);
    return scheme.brightness == Brightness.dark
        ? tones.edge.withValues(alpha: 0.23)
        : tones.fill.withValues(alpha: 0.26);
  }

  /// Behind the letters that light in a key's form.
  static const lit = 0.20;

  /// What is left of a label whose word is in the air.
  static const away = 0.28;
}

/// The light behind the picture, soft and round: the accent's, or where the
/// key has a noun with its article that article's colour. It goes from one to
/// the other as [progress] runs.
class LightPainter extends CustomPainter {
  LightPainter({
    required this.from,
    required this.to,
    required this.progress,
    required this.radius,
  }) : super(repaint: progress);

  /// Each with its strength in it.
  final Color from, to;
  final Animation<double> progress;

  /// The paper's corners.
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(box, Radius.circular(radius)));
    for (final (color, shows) in at(progress.value)) {
      if (shows <= 0) continue;
      final light = color.withValues(alpha: color.a * shows);
      canvas.drawRect(box, Paint()..shader = shaderOf(light, size));
    }
    canvas.restore();
  }

  /// The lights there are at [p] of a press, and how strong each is. (The old
  /// one is all but gone before the new one comes: blue and apricot at once
  /// would be grey.)
  List<(Color, double)> at(double p) => from == to
      ? [(to, 1)]
      : [
          (from, 1 - StageTiming.smooth((p - 0.06) / 0.18)),
          (to, StageTiming.smooth((p - 0.18) / 0.22)),
        ];

  /// Round, a little over the middle, one and a half times as wide as the
  /// paper, and gone well before its rim.
  static Shader shaderOf(Color color, Size size) =>
      RadialGradient(
        colors: [color, color.withValues(alpha: 0)],
        stops: const [0, 0.78],
      ).createShader(
        Rect.fromCircle(
          center: Offset(size.width * 0.5, size.height * 0.34),
          radius: size.width * 0.75,
        ),
      );

  @override
  bool shouldRepaint(LightPainter old) =>
      old.from != from ||
      old.to != to ||
      old.progress != progress ||
      old.radius != radius;
}

/// Draws a rule's sentence as one of its keys is pressed: what [change] says
/// at the moment [progress] has got to. (The words from the key are drawn by
/// [AirPainter] until they have landed: they come over everything else.)
class SentencePainter extends CustomPainter {
  SentencePainter({
    required this.change,
    required this.progress,
    required this.colors,
    required this.tag,
    this.carried = const [],
  }) : super(repaint: progress);

  final PressChange change;
  final Animation<double> progress;
  final StageColors colors;

  /// The style of what stands under a word ("2", "Ende").
  final TextStyle tag;

  /// The boxes of words that another hand brings just now (a tile's words fly
  /// into the sentence): their letters and marks are left out here.
  final List<Rect> carried;

  /// What it draws now.
  PressPose get pose => change.poseAt(progress.value);

  bool _away(Offset at) => carried.any((box) => ShowcaseWords.holds(box, at));

  @override
  void paint(Canvas canvas, Size size) {
    final pose = this.pose, measure = change.layout.measure;
    for (final tile in pose.tiles) {
      StagePainter.paintShadow(
        canvas,
        tile.box,
        colors,
        strength: 0.6 * tile.deep * tile.opacity,
        radius: PressChange.tileRadius,
      );
    }
    for (final ring in pose.rings) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(ring.box, Radius.circular(ring.radius)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = colors.line.withValues(alpha: ring.opacity),
      );
    }
    for (final tile in pose.tiles) {
      StagePainter.paintTile(
        canvas,
        tile.box,
        colors,
        solid: tile.opacity,
        radius: PressChange.tileRadius,
        edge: ShowcaseInk.edge,
      );
    }
    for (final mark in pose.marks) {
      if (carried.any((box) => box.inflate(1).contains(mark.rect.center))) {
        continue;
      }
      StagePainter.paintMark(
        canvas,
        mark,
        colors,
        reach: ShowcaseInk.reach,
        radius: ShowcaseInk.markRadius,
      );
    }
    for (final line in pose.lines) {
      StagePainter.paintLine(
        canvas,
        line,
        colors.line,
        width: ShowcaseInk.line,
        point: ShowcaseInk.point,
      );
    }
    for (final t in pose.tags) {
      final text = LaidText.shared.of(
        t.text,
        tag.copyWith(
          color: colors.line.withValues(alpha: LaidText.step(t.opacity)),
        ),
        measure.scaler,
      );
      text.paint(canvas, t.at - Offset(text.width / 2, 0));
    }
    for (final run in pose.letters) {
      if (_away(run.at)) continue;
      StagePainter.paintLetters(canvas, run, measure, colors);
    }
    for (final flight in pose.lifted) {
      StagePainter.paintShadow(
        canvas,
        flight.tile,
        colors,
        strength: flight.solid,
      );
      StagePainter.paintFlight(canvas, flight, measure, colors);
    }
  }

  @override
  bool shouldRepaint(SentencePainter old) =>
      !identical(old.change, change) ||
      old.progress != progress ||
      old.colors != colors ||
      old.tag != tag ||
      !listEquals(old.carried, carried);
}

/// The fill of the key that is shown, gliding from the last one's place to
/// [to]. It runs under the other keys, and shows where it stands.
class LensPainter extends CustomPainter {
  LensPainter({
    required this.from,
    required this.to,
    required this.progress,
    required this.color,
    required this.paper,
    required this.radius,
  }) : super(repaint: progress);

  final Rect from, to;
  final Animation<double> progress;

  /// The fill's, and that of the key it hasn't covered yet.
  final Color color, paper;
  final double radius;

  /// It is there well before the word has landed.
  static double way(double p) =>
      AppMotion.settle.transform((3.2 * p).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final at = from == to ? 1.0 : way(progress.value);
    void fill(Rect box, Color color) => canvas.drawRRect(
      RRect.fromRectAndRadius(box, Radius.circular(radius)),
      Paint()..color = color,
    );
    if (at < 1) fill(to, paper);
    fill(Rect.lerp(from, to, at)!, color);
  }

  @override
  bool shouldRepaint(LensPainter old) =>
      old.from != from ||
      old.to != to ||
      old.progress != progress ||
      old.color != color ||
      old.paper != paper ||
      old.radius != radius;
}

/// The inks of a key's words.
@immutable
class KeyInks {
  const KeyInks({
    required this.label,
    required this.seenLabel,
    required this.form,
    required this.accent,
    required this.articles,
  });

  /// The label before its form is there and over it; the form.
  final Color label, seenLabel, form;
  final Color accent;
  final StageColors articles;

  @override
  bool operator ==(Object other) =>
      other is KeyInks &&
      other.label == label &&
      other.seenLabel == seenLabel &&
      other.form == form &&
      other.accent == accent &&
      other.articles == articles;

  @override
  int get hashCode => Object.hash(label, seenLabel, form, accent, articles);
}

/// The words on a key: its label in the middle; once its form has come
/// ([form] runs 0 → 1 with it), small over it.
class KeyWordsPainter extends CustomPainter {
  KeyWordsPainter({
    required this.face,
    required this.keys,
    required this.form,
    required this.inks,
    required this.away,
    required this.glow,
  }) : super(repaint: Listenable.merge([form, away, glow]));

  final KeyFace face;
  final KeysLayout keys;
  final Animation<double> form;
  final KeyInks inks;

  /// How much of its label is left while its word is in the air (1: all).
  final Animation<double> away;

  /// Its lit letters glow once as this runs 0 → 1.
  final Animation<double> glow;

  /// How far the label has made room for the form, as that comes.
  static double seenAt(double form) => StageTiming.smooth((form - 0.1) / 0.6);

  @override
  void paint(Canvas canvas, Size size) {
    final arrived = form.value >= 1;
    final seen = face.same ? 0.0 : seenAt(form.value);
    final here = away.value;
    if (!face.same || !arrived) {
      _label(canvas, seen, face.same ? here : here * _under(form.value));
    }
    if (arrived) {
      paintForm(
        canvas,
        face.form,
        keys,
        inks,
        at: face.formAt,
        opacity: face.same ? here : 1,
        glow: glow.value,
      );
    }
  }

  /// How much of the label shows as the form falls past it: the two are never
  /// read through each other.
  static double _under(double form) =>
      1 -
      0.85 *
          (StageTiming.smooth((form - 0.25) / 0.15) -
              StageTiming.smooth((form - 0.7) / 0.2));

  void _label(Canvas canvas, double seen, double opacity) {
    final scale = lerpDouble(face.labelScale, face.seenScale, seen)!;
    final at = Offset.lerp(face.labelAt, face.labelSeenAt, seen)!;
    final ink = Color.lerp(inks.label, inks.seenLabel, seen)!;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(scale);
    final top = -keys.label.height / 2;
    for (final word in face.words) {
      if (word.article case final article?) {
        // (A thin line in the noun's colour, in the tone that can be seen on
        // the key: the fill of a mark is far too pale for a line.)
        canvas.drawRect(
          Rect.fromLTWH(word.left, keys.label.height / 2 - 2, word.width, 2),
          Paint()
            ..color = inks.articles.edgeOf(article).withValues(alpha: opacity),
        );
      }
      LaidText.shared
          .of(
            word.text,
            keys.label.style.copyWith(
              color: ink.withValues(alpha: ink.a * LaidText.step(opacity)),
            ),
            keys.label.scaler,
          )
          .paint(canvas, Offset(word.left, top));
    }
    canvas.restore();
  }

  /// Draws [form] with the left end of its line's middle [at], in [scale] of
  /// its size on the keys.
  static void paintForm(
    Canvas canvas,
    KeyForm form,
    KeysLayout keys,
    KeyInks inks, {
    required Offset at,
    double scale = 1,
    double opacity = 1,
    double glow = 0,
  }) {
    if (opacity <= 0) return;
    final height = keys.form.height;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(scale);
    RRect behind(FormPart part, double by) => RRect.fromRectAndRadius(
      Rect.fromLTWH(
        part.left,
        -height / 2,
        part.width,
        height,
      ).inflate(by).deflateVertically(1),
      Radius.circular(5 + by),
    );
    final shine = 5 * math.sin(math.pi * glow.clamp(0.0, 1.0));
    for (final part in form.parts) {
      if (!part.lit) continue;
      if (shine > 0.1) {
        canvas.drawRRect(
          behind(part, 1 + shine),
          Paint()..color = inks.accent.withValues(alpha: 0.18),
        );
      }
      final fill = part.article == null
          ? inks.accent.withValues(alpha: ShowcaseInk.lit)
          : inks.articles.fillOf(part.article);
      canvas.drawRRect(
        behind(part, 1),
        Paint()..color = fill.withValues(alpha: fill.a * opacity),
      );
    }
    for (final part in form.parts) {
      final ink = part.lit && part.article != null
          ? inks.articles.inkOf(part.article)
          : inks.form;
      LaidText.shared
          .of(
            part.text,
            keys.form.style.copyWith(
              color: ink.withValues(alpha: ink.a * LaidText.step(opacity)),
            ),
            keys.form.scaler,
          )
          .paint(canvas, Offset(part.left, -height / 2));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(KeyWordsPainter old) =>
      old.face != face ||
      old.keys != keys ||
      old.form != form ||
      old.inks != inks ||
      old.away != away ||
      old.glow != glow;
}

extension on Rect {
  Rect deflateVertically(double by) =>
      Rect.fromLTRB(left, top + by, right, bottom - by);
}

/// A form on its way down to its key.
typedef FallingForm = ({
  KeyForm form,

  /// The left end of its line's middle: in the sentence, and on its key.
  Offset from,
  Offset to,

  /// 0 → 1 as it falls.
  Animation<double> way,
  KeyInks inks,
});

/// What moves over everything else on the page of a rule: the words flying
/// from their key into the sentence, the new form falling into its key, and
/// the ring that shows a key.
class AirPainter extends CustomPainter {
  AirPainter({
    required this.change,
    required this.progress,
    required this.sentenceAt,
    required this.colors,
    required this.keys,
    required this.falling,
    required this.ring,
    required this.ringAt,
  }) : super(
         repaint: Listenable.merge([
           progress,
           ring,
           for (final f in falling) f.way,
         ]),
       );

  final PressChange change;
  final Animation<double> progress;

  /// Where the sentence begins, from this page's corner.
  final Offset sentenceAt;
  final StageColors colors;
  final KeysLayout keys;
  final List<FallingForm> falling;

  /// It runs off [ringAt] once as this runs 0 → 1.
  final Animation<double> ring;
  final Offset? ringAt;

  static const ringSize = 26.0;

  @override
  void paint(Canvas canvas, Size size) {
    _ring(canvas);
    for (final f in falling) {
      final t = f.way.value;
      if (t <= 0 || t >= 1) continue;
      final z = AppMotion.settle.transform(t);
      final measure = change.layout.measure;
      final first = measure.style.fontSize! / keys.form.style.fontSize!;
      KeyWordsPainter.paintForm(
        canvas,
        f.form,
        keys,
        f.inks,
        at: Offset(
          lerpDouble(f.from.dx, f.to.dx, z)!,
          lerpDouble(f.from.dy, f.to.dy, math.pow(z, 1.2).toDouble())!,
        ),
        scale: lerpDouble(first, 1, z)!,
        opacity: StageTiming.smooth(6 * t),
      );
    }
    final pose = change.poseAt(progress.value);
    if (pose.air.isEmpty) return;
    canvas
      ..save()
      ..translate(sentenceAt.dx, sentenceAt.dy);
    final measure = change.layout.measure;
    for (final air in pose.air) {
      final middle = air.tile.center;
      canvas
        ..save()
        ..translate(middle.dx, middle.dy)
        ..rotate(air.turn)
        ..translate(-middle.dx, -middle.dy);
      final radius = PressChange.tileRadius * air.scale;
      StagePainter.paintShadow(
        canvas,
        air.tile,
        colors,
        strength: air.solid,
        radius: radius,
      );
      StagePainter.paintTile(
        canvas,
        air.tile,
        colors,
        solid: air.solid,
        radius: radius,
        edge: ShowcaseInk.edge,
      );
      for (final l in air.letters) {
        canvas
          ..save()
          ..translate(l.at.dx, l.at.dy)
          ..scale(air.scale);
        LaidText.shared
            .of(
              l.text,
              measure.style.copyWith(
                color: colors.ink.withValues(alpha: LaidText.step(l.opacity)),
              ),
              measure.scaler,
            )
            .paint(canvas, Offset.zero);
        canvas.restore();
      }
      canvas.restore();
    }
    canvas.restore();
  }

  void _ring(Canvas canvas) {
    final t = ring.value, at = ringAt;
    if (at == null || t <= 0 || t >= 1) return;
    final shows =
        StageTiming.smooth(5 * t) *
        (1 - StageTiming.smooth((t - 0.45) / 0.55)) *
        0.9;
    canvas.drawCircle(
      at,
      ringSize * lerpDouble(0.45, 1.15, StageTiming.smooth(t))!,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = colors.line.withValues(alpha: shows),
    );
  }

  @override
  bool shouldRepaint(AirPainter old) =>
      !identical(old.change, change) ||
      old.progress != progress ||
      old.sentenceAt != sentenceAt ||
      old.colors != colors ||
      old.keys != keys ||
      old.ring != ring ||
      old.ringAt != ringAt ||
      old.falling.length != falling.length ||
      falling.isNotEmpty;
}
