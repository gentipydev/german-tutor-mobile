import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../course/unit_sound.dart';
import '../../grammar/scene.dart' show RuleShow;
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../grammar/answer_parts.dart' show Pressable;
import '../grammar/stage/stage_layout.dart';
import '../grammar/stage/stage_painter.dart';
import '../spoken_language.dart';
import 'exercise_flow.dart';

/// The finished sentence of an exercise, for the ear (2026-12-23): the phone's
/// own German voice says it, so what can be heard is only there where the phone
/// has one.
@immutable
class SaidSentence {
  const SaidSentence._(this.text, {required this.stands, required this.active});

  /// [text] as it is said; null: there is none, or no voice for it. [stands]:
  /// it is finished; [active]: its page is the one that shows.
  static SaidSentence? maybe(
    String? text, {
    required bool stands,
    required bool active,
  }) => text == null
      ? null
      : SaidSentence._(text, stands: stands, active: active);

  final String text;
  final bool stands, active;

  /// What of [sentence] a phone can say; null: nothing. (An exercise asks once,
  /// as it opens: its paper has the room for the speaker from the start.)
  static String? of(String? sentence) =>
      sentence == null || sentence.isEmpty || !UnitSound.current.canSay
      ? null
      : sentence.replaceAll('\u00A0', ' ');

  static bool isSaid(String text) => UnitSound.current.playing.value == text;

  /// Says [text], or stops it.
  static void toggle(String text) =>
      isSaid(text) ? unawaited(UnitSound.current.stop()) : say(text);

  static void say(String text) => unawaited(UnitSound.current.say(text));

  /// Stops [text], if that is what is said. (A moment later: pages are left from
  /// within a build, and whoever listens can't be built again then. Not if
  /// something else is heard by then.)
  static void hush(String text) {
    if (!isSaid(text)) return;
    scheduleMicrotask(() {
      if (isSaid(text)) unawaited(UnitSound.current.stop());
    });
  }
}

/// The room the speaker needs on a paper: [beside] what the sentence means, on
/// that line's right; where nothing is said of that, beside the sentence's last
/// line, or, where that is too long for it, [under] it.
typedef SpeakerRoom = ({double beside, double under});

/// A small speaker: it says its sentence, and stops with a second tap.
class SentenceSpeaker extends StatelessWidget {
  const SentenceSpeaker(this.text, {super.key, required this.help});

  final String text;

  /// English for a screen reader, too (A0–A1).
  final bool help;

  static const listen = 'Satz anhören';
  static const listenEn = 'Listen to the sentence';

  static const icon = 20.0;

  /// From the paper's edges to the middle of the speaker in its corner: on the
  /// last line of what stands there.
  static const fromRight = 26.0, fromBottom = 24.0;

  static const none = (beside: 0.0, under: 0.0);

  /// The room for it on a paper whose lines are [width] wide. [meaning]: the
  /// English under the sentence; [last]: where its last line ends.
  static SpeakerRoom roomOn({
    required bool speaks,
    required String meaning,
    required double last,
    required double width,
  }) => !speaks
      ? none
      : meaning.isNotEmpty
      ? (beside: _beside, under: 0)
      : last > width - _beside
      ? (beside: 0, under: _under)
      : none;
  static const _beside = 24.0, _under = 22.0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: UnitSound.current.playing,
    builder: (context, playing, _) {
      final speaks = playing == text;
      return CornerButton(
        label: help ? german(listen) + english(', $listenEn') : german(listen),
        onTap: () => SaidSentence.toggle(text),
        child: Icon(
          speaks ? Icons.volume_up_rounded : Icons.volume_up_outlined,
          size: icon,
          color: speaks
              ? context.colors.primary
              : context.colors.onSurfaceVariant,
        ),
      );
    },
  );
}

/// Something small to tap, with the room a finger needs around it.
class CornerButton extends StatelessWidget {
  const CornerButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.toggled,
    this.alignment = Alignment.center,
  });

  /// What a screen reader calls it.
  final AttributedString label;
  final VoidCallback onTap;
  final Widget child;

  /// It is on or off; null: it isn't that kind.
  final bool? toggled;

  /// Where it stands in its room.
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    toggled: toggled,
    attributedLabel: label,
    onTap: onTap,
    excludeSemantics: true,
    child: Pressable(
      onTap: onTap,
      child: SizedBox.square(
        dimension: OrbSize.minTapTarget,
        child: Align(alignment: alignment, child: child),
      ),
    ),
  );
}

/// What a word's mark covers; [pill]: that is a pill.
typedef SaidBox = ({RRect box, bool pill});

/// The soft mark on the word of [text] that the phone says now, where its voice
/// tells which one that is. It lies over the sentence, as thin as a marker's
/// ink, on a mark of the rule as well. What has a colour of its own, a pill or
/// a noun in its gender's ([show]), only gets deeper.
class SaidMark extends StatefulWidget {
  /// Over a sentence as the stage lays it out.
  SaidMark.over(PlacedFrame frame, this.text, {super.key, this.show})
    : boxesOf = ((word) => _boxesIn(frame, word));

  /// Over one with [fills] in its gaps, and over their pills.
  SaidMark.on(
    ExerciseFlow flow,
    List<String> fills,
    this.text, {
    super.key,
    this.show,
  }) : boxesOf = ((word) => _boxesOn(flow, fills, word));

  final String text;

  /// The rule's sign in it; null: none.
  final RuleShow? show;

  /// Where a word stands, by its place in the sentence, from this one's top
  /// left corner.
  final List<SaidBox> Function(int word) boxesOf;

  /// How long a word's mark takes to come, and the one before it to go.
  static const fade = Duration(milliseconds: 140);

  /// The place of the word in [text] that has the letter [at].
  static int wordAt(String text, int at) {
    var word = -1;
    for (final m in RegExp(r'\S+').allMatches(text)) {
      if (m.start > at) break;
      word++;
    }
    return word < 0 ? 0 : word;
  }

  /// A word that stands on the paper: as the stage marks one.
  static RRect boxOf(Rect letters) => RRect.fromLTRBR(
    letters.left - StagePainter.reach,
    letters.top,
    letters.right + StagePainter.reach,
    letters.bottom,
    const Radius.circular(6),
  );

  /// (A word may be made of parts there.)
  static List<SaidBox> _boxesIn(PlacedFrame frame, int word) =>
      word >= frame.whole.length
      ? const []
      : [
          (
            box: boxOf(
              [for (final part in frame.whole[word]) frame.words[part].rect]
                  .reduce((a, b) => a.expandToInclude(b)),
            ),
            pill: false,
          ),
        ];

  static final _spoken = RegExp(r'[\p{L}\p{N}]', unicode: true);

  /// (A word alone on its pill has all of that; the full stop after it none.)
  static List<SaidBox> _boxesOn(
    ExerciseFlow flow,
    List<String> fills,
    int word,
  ) {
    final read = flow.layout(fills).read;
    return [
      if (word < read.length)
        for (final part in read[word])
          if (_spoken.hasMatch(part.text))
            (
              box: part.run.card && part.text == part.run.text
                  ? RRect.fromRectAndRadius(
                      part.run.rect,
                      Radius.circular(part.run.rect.height / 2),
                    )
                  : boxOf(flow.boxOf(part, 0, part.text.length)),
              pill: part.run.card,
            ),
    ];
  }

  @override
  State<SaidMark> createState() => _SaidMarkState();
}

/// A sentence as the stage lays it out, [frame], with the mark on the word of
/// [says] that is said; null: it can't be heard.
class Heard extends StatelessWidget {
  const Heard(
    this.frame, {
    super.key,
    required this.says,
    this.show,
    required this.child,
  });

  final PlacedFrame frame;
  final String? says;

  /// The rule's sign in it; null: none.
  final RuleShow? show;
  final Widget child;

  @override
  Widget build(BuildContext context) => switch (says) {
    final says? => Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned.fill(child: SaidMark.over(frame, says, show: show)),
      ],
    ),
    null => child,
  };
}

class _SaidMarkState extends State<SaidMark>
    with SingleTickerProviderStateMixin {
  final _sound = UnitSound.current;
  late final _fade = AnimationController(vsync: this, duration: SaidMark.fade);

  /// The word that is said, and what is marked for it; and what was before.
  int? _word;
  List<_Mark> _now = const [], _before = const [];

  @override
  void initState() {
    super.initState();
    _sound.saying.addListener(_onWord);
  }

  @override
  void dispose() {
    _sound.saying.removeListener(_onWord);
    _fade.dispose();
    super.dispose();
  }

  void _onWord() {
    final said = _sound.playing.value == widget.text
        ? _sound.saying.value
        : null;
    final word = said == null ? null : SaidMark.wordAt(widget.text, said.from);
    if (word == _word) return;
    setState(() {
      _word = word;
      _before = _now;
      _now = word == null ? const [] : _marksOn(word);
    });
    if (context.reduceMotion) {
      _fade.value = 1;
    } else {
      unawaited(_fade.forward(from: 0));
    }
  }

  List<_Mark> _marksOn(int word) {
    final scheme = context.colors;
    final dark = scheme.brightness == Brightness.dark;
    final gender =
        widget.show?.words.any((w) => w.at == word && w.article != null) ??
        false;
    return [
      for (final (:box, :pill) in widget.boxesOf(word))
        (
          box: box,
          color: pill || gender
              ? scheme.onSurface.withValues(alpha: dark ? 0.2 : 0.12)
              : scheme.primary.withValues(alpha: dark ? 0.3 : 0.18),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _MarkPainter(now: _now, before: _before, t: _fade),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

typedef _Mark = ({RRect box, Color color});

class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.now, required this.before, required this.t})
    : super(repaint: t);

  final List<_Mark> now, before;
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    void mark(List<_Mark> marks, double shown) {
      if (shown <= 0) return;
      for (final (:box, :color) in marks) {
        canvas.drawRRect(
          box,
          Paint()..color = color.withValues(alpha: color.a * shown),
        );
      }
    }

    mark(before, 1 - t.value);
    mark(now, t.value);
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      !identical(old.now, now) || !identical(old.before, before);
}
