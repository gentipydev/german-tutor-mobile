import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../notebook/notebook_models.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../tutors/tutor.dart';
import '../../tutors/tutor_texts.dart';
import '../spoken_language.dart';
import 'notebook_parts.dart';

/// Something the learner said or wrote, with its corrections: their words on
/// the correction colour, each a tap ([onTap]). The notebook's conversations
/// and the page for writing show it the same way.
class MarkedText extends StatefulWidget {
  const MarkedText({
    super.key,
    required this.text,
    required this.marks,
    required this.onTap,
    this.style,
    this.textAlign,
    this.quiet = false,
  });

  final String text;

  /// Their words only underlined, in the correction's colour, and the text no
  /// wider than its lines: a message, with the correct form under it.
  final bool quiet;

  /// The corrections drawn in it ([MarkedText.split]).
  final List<CorrectionMark> marks;
  final ValueChanged<CorrectionMark> onTap;
  final TextStyle? style;
  final TextAlign? textAlign;

  /// Which of [marks] can be drawn in [text], in order and none overlapping
  /// (the backend already keeps them apart); the others go under it.
  static ({List<CorrectionMark> inside, List<CorrectionMark> under}) split(
    String text,
    List<CorrectionMark> marks,
  ) {
    final sorted = [...marks]
      ..sort((a, b) => (a.start ?? 0).compareTo(b.start ?? 0));
    final inside = <CorrectionMark>[], under = <CorrectionMark>[];
    var end = 0;
    for (final m in sorted) {
      if (m.placed && m.start! >= end && m.end! <= text.length) {
        inside.add(m);
        end = m.end!;
      } else {
        under.add(m);
      }
    }
    return (inside: inside, under: under);
  }

  @override
  State<MarkedText> createState() => _MarkedTextState();
}

class _MarkedTextState extends State<MarkedText> {
  var _taps = <TapGestureRecognizer>[];

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(MarkedText old) {
    super.didUpdateWidget(old);
    if (old.marks != widget.marks) {
      _drop();
      _listen();
    }
  }

  @override
  void dispose() {
    _drop();
    super.dispose();
  }

  void _listen() => _taps = [
    for (final m in widget.marks)
      TapGestureRecognizer()..onTap = () => widget.onTap(m),
  ];

  void _drop() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps = [];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tutorColors;
    final text = widget.text;
    final spans = <InlineSpan>[];
    var at = 0;
    for (final (i, m) in widget.marks.indexed) {
      if (m.start! > at) {
        spans.add(TextSpan(text: text.substring(at, m.start!)));
      }
      spans.add(
        TextSpan(
          text: text.substring(m.start!, m.end!),
          recognizer: _taps[i],
          style: widget.quiet
              ? TextStyle(
                  decoration: TextDecoration.underline,
                  decorationColor: c.correction,
                  decorationThickness: 2,
                )
              : TextStyle(
                  backgroundColor: c.correctionContainer,
                  color: c.onCorrectionContainer,
                ),
        ),
      );
      at = m.end!;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return Semantics(
      attributedLabel: german(text),
      excludeSemantics: widget.marks.isEmpty,
      child: Text.rich(
        TextSpan(style: widget.style, children: spans),
        textAlign: widget.textAlign,
        textWidthBasis: widget.quiet ? TextWidthBasis.longestLine : null,
      ),
    );
  }
}

/// A correction: the correct form on the correction colour, its name and
/// what it is about; whether the tutor recast it himself.
class MarkCard extends StatelessWidget {
  const MarkCard({
    super.key,
    required this.mark,
    required this.tutor,
    required this.help,
    this.why = false,
  });

  /// Only why: the correct form already stands above it.
  final bool why;

  final CorrectionMark mark;
  final Tutor tutor;
  final bool help;

  @override
  Widget build(BuildContext context) {
    final muted = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    return NotebookCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mark.placed) ...[
            GermanText(mark.said, style: context.text.bodyMedium),
            const SizedBox(height: 2),
          ],
          if (!why) ...[
            CorrectForm(mark.correct),
            const SizedBox(height: Space.xs),
          ],
          GermanText(mark.labelDe, style: context.text.titleMedium),
          if (mark.descriptionDe.isNotEmpty)
            GermanText(mark.descriptionDe, style: context.text.bodySmall),
          if (help && mark.descriptionEn.isNotEmpty)
            HelpLine(mark.descriptionEn),
          if (mark.tutorCorrected) ...[
            const SizedBox(height: Space.xs),
            GermanText(tutor.recast, style: muted),
            if (help) HelpLine(tutor.recastEn),
          ],
        ],
      ),
    );
  }
}

/// The correct form, on the correction colour.
class CorrectForm extends StatelessWidget {
  const CorrectForm(this.text, {super.key, this.small = false});

  final String text;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final c = context.tutorColors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.xs + 2,
        vertical: 1,
      ),
      decoration: BoxDecoration(
        color: c.correctionContainer,
        borderRadius: const BorderRadius.all(Radii.sm),
      ),
      child: GermanText(
        text,
        style: (small ? context.text.bodySmall : context.text.bodyMedium)
            ?.copyWith(color: c.onCorrectionContainer),
      ),
    );
  }
}
