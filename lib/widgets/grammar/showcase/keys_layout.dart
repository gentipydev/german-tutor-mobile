import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../../grammar/scene.dart';
import '../../../grammar/showcase.dart';
import '../stage/stage_layout.dart';
import 'press_change.dart';
import 'sentence_layout.dart';

/// Letters of a form as they stand on a key, from the form's left edge.
/// [article]: in that article's colour.
typedef FormPart = ({
  String text,
  double left,
  double width,
  bool lit,
  String? article,
});

/// What comes back to a key ("wohn[st]"), laid out in [KeysLayout.form]'s
/// size.
@immutable
class KeyForm {
  const KeyForm(this.parts, this.width);

  /// Where a part of a word lights, whole words beside it don't, nor does the
  /// word that decides: "mit de[m]". An article keeps its colour.
  factory KeyForm.of(SceneFrame frame, StateCast cast, StageMeasure measure) {
    final sentence = [for (final w in sentenceWords(frame.text)) bareWord(w)];
    final decides = {
      for (final line in cast.lines)
        if (!line.bracket) sentence[line.cause],
    };
    bool whole(String w) => RegExp(r'^\[[^\]]*\]$').hasMatch(w);
    final part = cast.form.any((w) => w.contains('[') && !whole(w));
    final out = <FormPart>[];
    var left = 0.0;
    for (final (i, word) in cast.form.indexed) {
      final plain = word.replaceAll(RegExp(r'[\[\]]'), '');
      final article = frame.show?.words
          .where((w) => w.article != null && w.bare == plain)
          .firstOrNull
          ?.article;
      final calm =
          whole(word) && article == null && (part || decides.contains(plain));
      var at = 0;
      for (final p in bracketParts(calm ? plain : word)) {
        final from = measure.before(plain, at);
        at += p.text.length;
        out.add((
          text: p.text,
          left: left + from,
          width: measure.before(plain, at) - from,
          // (Without brackets nothing lights.)
          lit: p.lit && !calm && word.contains('['),
          article: article,
        ));
      }
      left += measure.width(plain);
      if (i + 1 < cast.form.length) left += measure.space;
    }
    return KeyForm(List.unmodifiable(out), left);
  }

  final List<FormPart> parts;
  final double width;

  /// As it is read.
  static String plainOf(StateCast cast) =>
      cast.form.map((w) => w.replaceAll(RegExp(r'[\[\]]'), '')).join(' ');
}

/// A word of a key's label, from the label's left edge. [article]: it is one,
/// with its noun behind it: a thin line in its colour runs under it.
typedef LabelWord = ({String text, double left, double width, String? article});

/// One key: its box, and where its words stand in it.
@immutable
class KeyFace {
  const KeyFace({
    required this.box,
    required this.chip,
    required this.words,
    required this.form,
    required this.same,
    required this.labelScale,
    required this.seenScale,
    required this.labelAt,
    required this.labelSeenAt,
    required this.formAt,
  });

  /// From the keys' top left corner.
  final Rect box;

  /// What it says.
  final String chip;
  final List<LabelWord> words;
  final KeyForm form;

  /// Its form is its label: the label itself lights up.
  final bool same;

  /// The label's size, as a share of [KeysLayout.label]'s, before its form is
  /// there and once it is.
  final double labelScale, seenScale;

  /// The left end of the middle of its line, before and once seen; and of the
  /// form's.
  final Offset labelAt, labelSeenAt, formAt;
}

/// The keys under the sentence (2026-12-23): one for each state, two in a
/// row; three in one row, if labels and forms fit, else one under the other.
/// A form stands under its label; where the keys are one under the other
/// beside it, if there is room. All are as high, and all forms as large.
@immutable
class KeysLayout {
  const KeysLayout._({
    required this.faces,
    required this.size,
    required this.columns,
    required this.radius,
    required this.label,
    required this.form,
  });

  factory KeysLayout.of(
    RuleScene scene,
    RuleCast cast, {
    required TextStyle style,
    required TextScaler scaler,
    required double width,
    required bool small,
  }) {
    final n = scene.frames.length;
    final label = StageMeasure(
      style: style.copyWith(
        fontSize: labelSize,
        height: 1.2,
        fontWeight: FontWeight.w400,
      ),
      scaler: scaler,
    );
    StageMeasure formIn(double size) => StageMeasure(
      style: style.copyWith(
        fontSize: size,
        height: 1.25,
        fontWeight: FontWeight.w700,
      ),
      scaler: scaler,
    );
    final formMost = formIn(formSize);
    final forms = [
      for (final (i, f) in scene.frames.indexed)
        KeyForm.of(f, cast.states[i], formMost).width,
    ];
    final widestLabel = scene.frames
        .map((f) => label.width(f.chip))
        .reduce(math.max);
    final widestForm = forms.reduce(math.max);
    final gap = small ? 6.0 : 8.0;
    final scaled = scaler.scale(1);

    double columnOf(int columns) => (width - gap * (columns - 1)) / columns;
    int columnsOf() {
      if (n == 3) {
        final room = columnOf(3) - 18;
        return math.max(widestLabel, 0.9 * widestForm) <= room ? 3 : 1;
      }
      // (Large text: rather one under the other than letters that are no
      // larger than they are without.)
      final room = columnOf(2) - 16;
      final tight =
          scaled > 1.2 &&
          (scaled * room / widestLabel < 1 || scaled * room / widestForm < 0.8);
      return tight ? 1 : 2;
    }

    final columns = columnsOf();
    final column = columnOf(columns);

    // How large the forms are: all of them alike.
    final beside = small ? 32.0 : 38.0;
    final rest = column - widestLabel - beside - 16;
    final inRow = columns == 1 && rest / widestForm * formSize >= _formLeast;
    final room = inRow ? rest : column - (small ? 11 : 22);
    final most = formSize + (columns == 2 && !small ? 1 : 0);
    final form = formIn(math.min(room / widestForm * formSize, most));

    // How high they are.
    final labelSmall = seenSize / labelSize;
    final between = small ? 1.0 : 4.0;
    final least = switch (columns) {
      _ when inRow => small ? 38.0 : 50.0,
      3 => small ? 48.0 : 72.0,
      2 when n > 4 => small ? 45.0 : 58.0,
      _ => small ? 48.0 : 64.0,
    };
    final needs = inRow
        ? math.max(label.height, form.height) + 14
        : label.height * labelSmall + form.height + between + 6;
    final height = math.max(least, needs).ceilToDouble();

    final rows = (n / columns).ceil();
    final faces = <KeyFace>[];
    for (final (i, f) in scene.frames.indexed) {
      final state = cast.states[i];
      // (ich, du, er at the left; wir, ihr, sie at the right.)
      final down = cast.byColumn && columns == 2;
      final row = down ? i % rows : i ~/ columns;
      final col = down ? i ~/ rows : i % columns;
      final wide = columns == 2 && n.isOdd && i == n - 1;
      final box = Rect.fromLTWH(
        wide ? 0 : col * (column + gap),
        row * (height + gap),
        wide ? width : column,
        height,
      );
      final words = <LabelWord>[];
      final tokens = sentenceWords(f.chip);
      var left = 0.0;
      for (final (t, word) in tokens.indexed) {
        final w = label.width(word);
        words.add((
          text: word,
          left: left,
          width: w,
          article:
              t + 1 < tokens.length &&
                  const {'der', 'die', 'das'}.contains(word)
              ? word
              : null,
        ));
        left += w + (t + 1 < tokens.length ? label.space : 0);
      }
      final keyForm = KeyForm.of(f, state, form);
      final same =
          KeyForm.plainOf(state).toLowerCase() ==
          f.chip.replaceAll(RegExp(r'[?!…]+$'), '').trim().toLowerCase();
      final scale = math.min(1.0, (box.width - 16) / left);
      final seen = inRow ? scale : math.min(scale, labelSmall);
      final middle = height / 2;
      final both = label.height * labelSmall + form.height + between;
      faces.add(
        KeyFace(
          box: box,
          chip: f.chip,
          words: List.unmodifiable(words),
          form: keyForm,
          same: same,
          labelScale: scale,
          seenScale: seen,
          labelAt: inRow
              ? Offset(_side, middle)
              : Offset((box.width - left * scale) / 2, middle),
          labelSeenAt: inRow
              ? Offset(_side, middle)
              : Offset(
                  (box.width - left * seen) / 2,
                  middle - both / 2 + label.height * labelSmall / 2,
                ),
          formAt: inRow
              ? Offset(same ? _side : widestLabel + beside, middle)
              : Offset(
                  (box.width - keyForm.width) / 2,
                  same ? middle : middle + both / 2 - form.height / 2,
                ),
        ),
      );
    }
    return KeysLayout._(
      faces: List.unmodifiable(faces),
      size: Size(width, rows * height + (rows - 1) * gap),
      columns: columns,
      radius: small ? 13 : 18,
      label: label,
      form: form,
    );
  }

  final List<KeyFace> faces;
  final Size size;
  final int columns;
  final double radius;

  /// The labels' letters as they are at first, and the forms'.
  final StageMeasure label, form;

  /// A label before its form is there, and over it; the form.
  static const labelSize = 17.0, seenSize = 13.0, formSize = 17.0;

  /// A form no smaller than this may stand beside its label.
  static const _formLeast = 12.5;

  /// From a key's left edge to its words, where its form is beside its label.
  static const _side = 18.0;

  /// Where the words of key [i] stand that go into the sentence, seen from
  /// [sentenceAt]: both from the page's corner. [seen]: how far the label has
  /// made room for its form.
  List<LabelPlace> labelsOf(
    int i,
    StateCast cast, {
    required SentenceLayout sentence,
    required Offset sentenceAt,
    required Offset keysAt,
    required double seen,
  }) {
    final face = faces[i];
    final size = face.labelScale + (face.seenScale - face.labelScale) * seen;
    final at = Offset.lerp(face.labelAt, face.labelSeenAt, seen)!;
    final scale =
        size * label.style.fontSize! / sentence.measure.style.fontSize!;
    String plain(String w) =>
        w.toLowerCase().replaceAll(RegExp(r'[?!:,…]+$'), '');
    return [
      for (final g in cast.give)
        () {
          final word = face.words.firstWhere(
            (w) => plain(w.text) == plain(g.word),
            orElse: () => face.words.first,
          );
          return (
            at:
                keysAt +
                face.box.topLeft +
                at +
                Offset(word.left * size, -sentence.measure.height * scale / 2) -
                sentenceAt,
            scale: scale,
          );
        }(),
    ];
  }
}
