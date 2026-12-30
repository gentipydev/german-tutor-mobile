import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../live/call_lines.dart';
import '../live/gpt_live_client.dart' show LiveWord;
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import 'notebook/notebook_parts.dart';
import 'one_after_other.dart';
import 'rolling_words.dart';
import 'spoken_language.dart';
import 'word_on_table.dart';

/// Where the words of a call stand in the room under the tutor: the tutor's
/// at its top, the learner's under them. It depends on the phone and the
/// learner's text size, never on what is said, so nothing moves during a
/// call.
@immutable
class CaptionPlaces {
  const CaptionPlaces({
    required this.tutorLines,
    required this.learnerLines,
    required this.tutorEnd,
    required this.aside,
    required this.learnerTop,
    required this.learnerEnd,
  });

  /// In a room so [high], with lines of these heights and a taught word's
  /// card so high: as many lines for the tutor (at most four) as leave the
  /// learner two and the card its room; fewer where that isn't enough.
  factory CaptionPlaces.of(
    double high, {
    required double tutorLine,
    required double learnerLine,
    required double card,
  }) {
    final cardRoom = card * WordOnTable.cardLeast;
    (int, int, double) choose() {
      for (final n in const [4, 3, 2]) {
        final under = math.max(2 * learnerLine, cardRoom);
        if (n * tutorLine + Space.sm + under <= high) return (n, 2, under);
      }
      for (final (n, m) in const [(2, 2), (2, 1)]) {
        final under = m * learnerLine;
        if (n * tutorLine + Space.xs + under <= high) return (n, m, under);
      }
      return (1, 1, learnerLine);
    }

    final (tutor, learner, under) = choose();
    final tutorEnd = tutor * tutorLine;
    final top = math.max(tutorEnd, math.min(tutorEnd + Space.lg, high - under));
    return CaptionPlaces(
      tutorLines: tutor,
      learnerLines: learner,
      tutorEnd: tutorEnd,
      aside: math.min(top, tutorEnd + Space.sm),
      learnerTop: top,
      learnerEnd: top + learner * learnerLine,
    );
  }

  /// How many lines each of them has.
  final int tutorLines, learnerLines;

  /// Where the tutor's place ends, from the room's top.
  final double tutorEnd;

  /// From here on down is what may stand in the learner's place: a word's
  /// card, a longer line of the page's own.
  final double aside;

  /// The learner's place.
  final double learnerTop, learnerEnd;
}

/// What the two of them say in a call, to read along under the tutor. Each has
/// a place of their own that is always there ([CaptionPlaces]): the tutor's
/// words right under them, the learner's above the orb. Words come in at the
/// end and nothing else moves ([RollingWords]); a new turn takes the place of
/// that speaker's last one, after it ([OneAfterOther]).
///
/// The newest words are in full ink, the other's a little quieter. What the
/// page itself has to say ([line]) stands in the learner's place, and so does
/// the card of a word the call teaches ([taught]), while they say nothing.
class LiveCaptions extends StatefulWidget {
  const LiveCaptions({
    super.key,
    required this.name,
    required this.tutor,
    required this.learner,
    required this.learnerLast,
    this.line,
    this.help = false,
    required this.taught,
    this.over = false,
  });

  /// The tutor's name, for screen readers.
  final String name;

  /// What each says in their turn, or said in their last one.
  final String tutor, learner;

  /// Whether the newest words are the learner's.
  final bool learnerLast;

  /// Instead of the learner's words; null: those.
  final CallLine? line;

  /// With its English (A0–A1).
  final bool help;

  /// The words the call teaches.
  final Stream<LiveWord> taught;

  /// The call is over, and these are its last words.
  final bool over;

  /// Wider than this, lines are hard to follow (a tablet).
  static const mostWide = 480.0;

  @override
  State<LiveCaptions> createState() => _LiveCaptionsState();
}

class _LiveCaptionsState extends State<LiveCaptions> {
  /// Which turn of theirs each speaker's words are.
  int _tutorTurn = 0, _learnerTurn = 0;

  @override
  void didUpdateWidget(LiveCaptions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.tutor.startsWith(oldWidget.tutor)) _tutorTurn++;
    if (!widget.learner.startsWith(oldWidget.learner)) _learnerTurn++;
  }

  @override
  Widget build(BuildContext context) {
    final hers = context.text.bodyLarge!, theirs = context.text.bodyMedium!;
    final tutorLine = RollingWords.lineOf(context, hers);
    final learnerLine = RollingWords.lineOf(context, theirs);
    final card = WordCard.heightOf(context);
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, room) {
          final at = CaptionPlaces.of(
            room.maxHeight,
            tutorLine: tutorLine,
            learnerLine: learnerLine,
            card: card,
          );
          final wide = math.max(
            0.0,
            math.min(room.maxWidth - 2 * Space.lg, LiveCaptions.mostWide),
          );
          final side = (room.maxWidth - wide) / 2;
          return Stack(
            children: [
              Positioned(
                left: side,
                width: wide,
                top: 0,
                height: at.tutorEnd,
                child: OneAfterOther(
                  child: _Turn(
                    key: ValueKey(_tutorTurn),
                    who: widget.name,
                    text: widget.tutor,
                    style: hers,
                    lines: at.tutorLines,
                    newest: !widget.learnerLast,
                  ),
                ),
              ),
              Positioned(
                left: side,
                width: wide,
                top: at.aside,
                bottom: 0,
                child: WordOnTable(
                  words: widget.taught,
                  taken:
                      widget.learnerLast || widget.line != null || widget.over,
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: math.max(0, room.maxHeight - at.learnerEnd),
                    ),
                    child: OneAfterOther(
                      child: switch (widget.line) {
                        final line? => _PageLine(
                          line,
                          key: ValueKey(line),
                          help: widget.help,
                          wide: wide,
                          high: at.learnerEnd - at.learnerTop,
                        ),
                        null => Padding(
                          key: ValueKey(_learnerTurn),
                          padding: EdgeInsets.only(
                            top: at.learnerTop - at.aside,
                          ),
                          child: _Turn(
                            who: 'Du',
                            text: widget.learner,
                            style: theirs,
                            lines: at.learnerLines,
                            newest: widget.learnerLast,
                          ),
                        ),
                      },
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// One turn's words in their place, as someone reads them who follows the
/// talk: the [newest] in full ink.
class _Turn extends StatelessWidget {
  const _Turn({
    super.key,
    required this.who,
    required this.text,
    required this.style,
    required this.lines,
    required this.newest,
  });

  final String who, text;
  final TextStyle style;
  final int lines;
  final bool newest;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    attributedLabel: text.isEmpty ? null : german('$who: $text'),
    excludeSemantics: true,
    child: TweenAnimationBuilder(
      tween: ColorTween(
        end: newest
            ? context.colors.onSurface
            : context.colors.onSurfaceVariant,
      ),
      duration: context.motion(AppMotion.standard),
      builder: (context, ink, _) => RollingWords(
        text,
        style: style.copyWith(color: ink),
        lines: lines,
      ),
    ),
  );
}

/// What the page says in the learner's place: it begins where their words do.
/// Where it needs more room than they have, it reaches up into the free space
/// over them. If even that isn't enough, its text is less large than the
/// learner has theirs, and only where nothing else helps drawn smaller.
class _PageLine extends StatelessWidget {
  const _PageLine(
    this.line, {
    super.key,
    required this.help,
    required this.wide,
    required this.high,
  });

  final CallLine line;
  final bool help;
  final double wide, high;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: line.aloud,
    attributedLabel: line.spoken(help: help),
    excludeSemantics: true,
    child: LayoutBuilder(
      builder: (context, room) => Align(
        alignment: Alignment.bottomLeft,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.bottomLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: wide,
              maxWidth: wide,
              minHeight: high,
            ),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: _largest(context, room.maxHeight),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    line.de,
                    style: context.text.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  if (help) HelpLine(line.en),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// How large its text can be, up to the learner's own size, to fit in a room
  /// so [high]; not under the usual size.
  double _largest(BuildContext context, double high) {
    final theirs = MediaQuery.textScalerOf(context);
    double highAt(double most) {
      var sum = 0.0;
      for (final (text, style) in [
        (line.de, context.text.bodyMedium!),
        if (help) (line.en, context.text.bodySmall!),
      ]) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
          textScaler: theirs.clamp(maxScaleFactor: most),
        )..layout(maxWidth: wide);
        sum += painter.height;
        painter.dispose();
      }
      return sum;
    }

    final size = context.text.bodyMedium!.fontSize!;
    var most = theirs.scale(size) / size;
    while (most > 1 && highAt(most) > high) {
      most -= 0.05;
    }
    return math.max(1, most);
  }
}
