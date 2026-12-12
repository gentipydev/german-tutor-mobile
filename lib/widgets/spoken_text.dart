import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';

/// Words Nico says, lit as he says them (2026-12-12): the whole line shows at
/// once, so it can be read ahead, its words waiting in a faint ink
/// ([waiting]); each one lights up as it's heard, and the line ends fully
/// lit. Reading along while listening is how a learner ties the sound of a
/// word to its spelling (captions in language apps work the same way).
///
/// [said] says how many of the words he has said so far (the page counts them
/// off his recording, word by word: `SpokenProgress`); null shows them all
/// lit, as plain text. Lit words ease up over [_light], one after the other
/// even when several come at once (he was cut short: the rest of the line
/// lights up in a quick sweep). With reduce motion each word lights at once.
///
/// It lays out exactly as [Text] with the same [style], [textAlign] and
/// [textWidthBasis]: only the words' ink changes, never their size or place.
/// Its plain text is [text], unchanged (screen readers, `find.text`).
class SpokenText extends StatefulWidget {
  const SpokenText(
    this.text, {
    super.key,
    this.said,
    this.style,
    this.textAlign,
    this.textWidthBasis = TextWidthBasis.parent,
  });

  final String text;

  /// How many of [words] he has said; null: all of them.
  final ValueListenable<int>? said;
  final TextStyle? style;
  final TextAlign? textAlign;
  final TextWidthBasis textWidthBasis;

  /// A word not said yet keeps this share of its ink.
  static const waiting = 0.38;

  /// How long a word takes to light up.
  static const _light = Duration(milliseconds: 160);

  static final _space = RegExp('[  ]+');

  /// The words of [text] as they're lit and timed: split at spaces and
  /// no-break spaces (a lone dash counts as a word).
  static List<String> words(String text) =>
      text.split(_space).where((w) => w.isNotEmpty).toList();

  @override
  State<SpokenText> createState() => _SpokenTextState();
}

class _SpokenTextState extends State<SpokenText>
    with SingleTickerProviderStateMixin {
  /// How many words are lit, as drawn: whole words lit, and the share of the
  /// next one on its way.
  late final AnimationController _lit = AnimationController.unbounded(
    vsync: this,
    value: _target.toDouble(),
  );

  late List<(String, bool)> _pieces = _split(widget.text);

  int get _count => _pieces.where((p) => p.$2).length;

  int get _target =>
      widget.said == null ? _count : widget.said!.value.clamp(0, _count);

  @override
  void initState() {
    super.initState();
    widget.said?.addListener(_follow);
  }

  @override
  void didUpdateWidget(SpokenText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _pieces = _split(widget.text);
    if (oldWidget.said != widget.said) {
      oldWidget.said?.removeListener(_follow);
      widget.said?.addListener(_follow);
      _lit.value = _target.toDouble();
    }
  }

  @override
  void dispose() {
    widget.said?.removeListener(_follow);
    _lit.dispose();
    super.dispose();
  }

  /// [text] as words (true) and the spaces between them (false), in order,
  /// so that joined they're [text] exactly.
  static List<(String, bool)> _split(String text) {
    final pieces = <(String, bool)>[];
    var at = 0;
    for (final gap in SpokenText._space.allMatches(text)) {
      if (gap.start > at) pieces.add((text.substring(at, gap.start), true));
      pieces.add((gap[0]!, false));
      at = gap.end;
    }
    if (at < text.length) pieces.add((text.substring(at), true));
    return pieces;
  }

  void _follow() {
    final target = _target.toDouble();
    if (target == _lit.value) return;
    if (target < _lit.value || context.reduceMotion) {
      // A line said afresh starts unlit at once.
      _lit.value = target;
      return;
    }
    // One word's light at a time; a run of them (the rest of a line cut
    // short) sweeps through quickly rather than lighting at once.
    final gap = target - _lit.value;
    final ms = SpokenText._light.inMilliseconds * (gap <= 1 ? 1 : 1 + gap / 8);
    _lit.animateTo(
      target,
      duration: Duration(milliseconds: ms.round()),
      curve: AppMotion.curveEnter,
    );
  }

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(widget.style);
    if (widget.said == null) {
      return Text(
        widget.text,
        style: widget.style,
        textAlign: widget.textAlign,
        textWidthBasis: widget.textWidthBasis,
      );
    }
    final ink = base.color ?? context.colors.onSurface;
    return AnimatedBuilder(
      animation: _lit,
      builder: (context, _) {
        final lit = _lit.value;
        var word = 0;
        Color? last;
        final spans = <TextSpan>[];
        for (final (text, isWord) in _pieces) {
          if (isWord) {
            final share = (lit - word).clamp(0.0, 1.0);
            final alpha = SpokenText.waiting + (1 - SpokenText.waiting) * share;
            last = ink.withValues(alpha: ink.a * alpha);
            word++;
          }
          spans.add(
            TextSpan(
              text: text,
              style: TextStyle(color: last),
            ),
          );
        }
        return Text.rich(
          TextSpan(children: spans),
          style: widget.style,
          textAlign: widget.textAlign,
          textWidthBasis: widget.textWidthBasis,
        );
      },
    );
  }
}
