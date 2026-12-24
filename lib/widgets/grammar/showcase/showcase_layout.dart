import 'dart:math' as math;

import 'package:flutter/material.dart' show TextTheme;
import 'package:flutter/widgets.dart';

import '../../../grammar/scene.dart';
import '../../../grammar/showcase.dart';
import '../../../theme/app_tokens.dart';
import 'keys_layout.dart';
import 'sentence_layout.dart';

/// The words that stand under the sentence, in their styles: why it is so, and
/// behind "EN" what the sentence means and the reason in English.
@immutable
class ReasonStyles {
  const ReasonStyles({
    required this.reason,
    required this.meaning,
    required this.english,
  });

  /// [most]: none larger, where the learner's large text would else push the
  /// keys off a small screen.
  factory ReasonStyles.of(
    TextTheme text, {
    required bool small,
    double most = 16,
  }) {
    final size = math.min(small ? 15.0 : 16.0, most);
    return ReasonStyles(
      reason: text.labelLarge!.copyWith(fontSize: size, height: 1.3),
      meaning: text.bodyMedium!.copyWith(fontSize: size, height: 1.3),
      english: text.bodySmall!.copyWith(
        fontSize: size - (size < 15 ? 1 : 2),
        height: 1.3,
      ),
    );
  }

  final TextStyle reason, meaning, english;
}

/// Where everything of a rule's showcase stands (2026-12-23), from its top left
/// corner: the paper with the picture, the sentence, the reason and its two
/// small buttons; under it the keys, where the thumb is.
///
/// The keys and the words have their room from the start, the largest that any
/// state needs, so nothing ever moves away. The picture takes what is left,
/// and stays away where that is hardly any. With large text on a small phone
/// the keys scroll under the paper; where even that leaves no room for them,
/// all of it does.
@immutable
class ShowcaseLayout {
  ShowcaseLayout._({
    required this.size,
    required this.small,
    required this.paper,
    required this.picture,
    required this.sentence,
    required this.sentenceAt,
    required this.reason,
    required this.styles,
    required this.keys,
    required this.keysBox,
    required this._scaler,
  });

  factory ShowcaseLayout.of(
    RuleScene scene,
    RuleCast cast, {
    required double width,
    required double? height,
    required TextTheme text,
    required TextScaler scaler,
    required bool help,
  }) {
    final style = text.titleMedium!;
    final small = height != null && height < _roomy;
    final keys = KeysLayout.of(
      scene,
      cast,
      style: style,
      scaler: scaler,
      width: width,
      small: small,
    );
    final inset = small ? 14.0 : 18.0;
    SentenceLayout laid([double? most]) => SentenceLayout.of(
      scene,
      cast,
      style: style,
      scaler: scaler,
      width: width - 2 * inset,
      most: most,
    );
    var sentence = laid();
    var styles = ReasonStyles.of(text, small: small);
    final between = small ? 8.0 : 14.0;
    final around = small ? 22.0 : 54.0;
    // (Beside the two small buttons, as long as it may stand so low.)
    const button = OrbSize.minTapTarget;
    final beside = width - 2 * button;
    double reasonOf(ReasonStyles styles) => math.max(
      small ? 36.0 : 42.0,
      _reasonHeight(scene, styles, scaler: scaler, width: beside, help: help),
    );
    var least = reasonOf(styles);
    var needs = sentence.height + under + least;
    if (height != null) {
      // (Large text on a small phone: before the keys have to leave the
      // screen, the words on the paper step down. None of them gets smaller
      // than it is without.)
      final row = keys.faces.first.box.height;
      final enough = math.min(keys.size.height, _rows * row);
      for (final (most, reason) in _smaller) {
        if (height - between - needs - _air >= enough) break;
        if (scaler.scale(most) < _smallest) break;
        if (reason < styles.reason.fontSize!) {
          styles = ReasonStyles.of(text, small: small, most: reason);
          least = reasonOf(styles);
        }
        if (most < sentence.measure.style.fontSize!) sentence = laid(most);
        needs = sentence.height + under + least;
      }
    }

    var paper = height == null
        ? needs + (cast.picture == null ? around : around + _most(small) + 18)
        : height - keys.size.height - between;
    var room = keys.size.height;
    if (height != null && paper < needs + _air) {
      paper = needs + _air;
      room = height - between - paper;
      // (Not even one whole row and a part of the next to be seen: all of it
      // scrolls.)
      if (room < 1.3 * keys.faces.first.box.height) room = keys.size.height;
    }

    // The picture has what the words leave.
    final free = paper - needs - around;
    final drawn = cast.picture != null && free >= _least
        ? math.min(free, _most(small))
        : 0.0;
    final over = drawn == 0 ? 0.0 : drawn + (small ? 6 : 18);
    // (All of it a little over the middle.)
    final top = math.max(small ? 4.0 : 10.0, (paper - 6 - over - needs) / 2);
    final sentenceAt = Offset(inset, top + over);
    var reason = Rect.fromLTWH(
      button,
      sentenceAt.dy + sentence.height + under,
      beside,
      least,
    );
    // Where it stands clear of the buttons it has the whole width.
    if (reason.bottom <= paper - button - 8) {
      reason = Rect.fromLTRB(inset, reason.top, width - inset, reason.bottom);
    }
    return ShowcaseLayout._(
      size: Size(width, math.max(height ?? 0, paper + between + room)),
      small: small,
      paper: Rect.fromLTWH(0, 0, width, paper),
      picture: drawn == 0
          ? null
          : Rect.fromLTWH(inset, top, width - 2 * inset, drawn),
      sentence: sentence,
      sentenceAt: sentenceAt,
      reason: reason,
      styles: styles,
      keys: keys,
      keysBox: Rect.fromLTWH(0, paper + between, width, room),
      scaler: scaler,
    );
  }

  /// All of it; higher than the room it was given where it has to scroll.
  final Size size;

  /// A small phone, or little room: everything stands a little closer.
  final bool small;

  final Rect paper;

  /// Null: the rule has none, or there is no room for it.
  final Rect? picture;
  final SentenceLayout sentence;
  final Offset sentenceAt;
  final Rect reason;
  final ReasonStyles styles;
  final KeysLayout keys;

  /// The room the keys have; lower than they are where they scroll.
  final Rect keysBox;

  bool get keysScroll => keysBox.height < keys.size.height - 0.5;

  /// Under this height (paper and keys) everything stands closer.
  static const _roomy = 480.0;

  /// The least a picture needs, and the most it takes.
  static const _least = 54.0;
  static double _most(bool small) => small ? 74 : 138;

  /// Between the sentence and its reason.
  static const under = 4.0;

  /// The least over and under all of that on the paper, together.
  static const _air = 14.0;

  /// So many rows of keys shall be seen: with a part of the next one, by which
  /// one sees that it goes on. For them the words step down like this: the
  /// sentence at most so large, and the reason under it.
  static const _rows = 2.3;
  static const _smaller = [
    (26.0, 16.0),
    (24.0, 16.0),
    (22.0, 16.0),
    (20.0, 16.0),
    (20.0, 13.0),
    (18.0, 13.0),
    (16.0, 13.0),
    (16.0, 12.0),
    (14.0, 12.0),
  ];

  /// How small the sentence may get on the screen like that.
  static const _smallest = 20.0;

  final TextScaler _scaler;
  final _even = <(String, TextStyle), double>{};

  /// How wide [words] shall run under the sentence: where they take more than
  /// one line, so that all of them are about as long. (No word stands alone.)
  double evenOf(String words, TextStyle style) => _even[(words, style)] ??= () {
    final painter = TextPainter(
      text: TextSpan(text: words, style: style),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: _scaler,
    )..layout(maxWidth: reason.width);
    int lines() => painter.computeLineMetrics().length;
    final least = lines();
    var low = least == 1 ? reason.width : painter.minIntrinsicWidth;
    var high = reason.width;
    while (high - low > 1) {
      final middle = (low + high) / 2;
      painter.layout(maxWidth: middle);
      lines() > least ? low = middle : high = middle;
    }
    painter.dispose();
    return math.min(reason.width, high.ceilToDouble());
  }();

  static double _reasonHeight(
    RuleScene scene,
    ReasonStyles styles, {
    required TextScaler scaler,
    required double width,
    required bool help,
  }) {
    double heightOf(String words, TextStyle style) {
      if (words.isEmpty) return 0;
      final painter = TextPainter(
        text: TextSpan(text: tied(words), style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: width);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    var most = 0.0;
    for (final f in scene.frames) {
      most = math.max(most, heightOf(f.show?.de ?? '', styles.reason));
      if (help) {
        most = math.max(
          most,
          heightOf(quoted(f.en), styles.meaning) +
              heightOf(f.show?.en ?? '', styles.english),
        );
      }
    }
    return most.ceilToDouble();
  }

  /// What the sentence means, as it stands there.
  static String quoted(String en) => en.isEmpty ? '' : '“$en”';

  /// [words] with every ending kept whole: "-st" never breaks after its
  /// hyphen.
  static String tied(String words) =>
      words.replaceAllMapped(RegExp('-(?=[a-zäöüß])'), (_) => '-\u2060');
}
