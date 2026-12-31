import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/hint_button.dart';
import '../widgets/page_card.dart';
import 'level_desk.dart';
import 'level_lines.dart';
import 'level_words.dart';

/// Suggests another level, over the tutor's orb: why, what it changes for this
/// learner, and two answers of the same worth. No score, and nothing that calls
/// the last conversations bad ones.
class LevelCard extends StatefulWidget {
  const LevelCard({
    super.key,
    required this.question,
    required this.tutor,
    required this.onAnswer,
    this.maxHeight = double.infinity,
  });

  final LevelQuestion question;

  /// The name of the learner's tutor.
  final String tutor;
  final void Function({required bool taken}) onAnswer;
  final double maxHeight;

  /// It comes by itself: a tap that was meant for the orb under it is no
  /// answer.
  static const settles = Duration(milliseconds: 500);

  @override
  State<LevelCard> createState() => _LevelCardState();
}

class _LevelCardState extends State<LevelCard> {
  late final Timer _settling;

  @override
  void initState() {
    super.initState();
    _settling = Timer(LevelCard.settles, () => setState(() {}));
  }

  @override
  void dispose() {
    _settling.cancel();
    super.dispose();
  }

  Widget _button(Both text, {required bool taken}) => HintButton(
    text: text.de,
    hint: text.en,
    primary: taken,
    inset: taken ? Space.md : Space.sm,
    onPressed: () {
      unawaited(HapticFeedback.selectionClick());
      widget.onAnswer(taken: taken);
    },
  );

  @override
  Widget build(BuildContext context) {
    final (:offer, :change) = widget.question;
    return IgnorePointer(
      ignoring: _settling.isActive,
      child: PageCard(
        maxHeight: widget.maxHeight,
        head: Padding(
          padding: const EdgeInsets.only(right: Space.md, bottom: Space.sm),
          child: Semantics(
            container: true,
            liveRegion: true,
            child: LevelLines([
              LevelWords.asks(offer),
            ], style: context.text.titleMedium),
          ),
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LevelLines([LevelWords.why(offer)]),
            const SizedBox(height: Space.md),
            LevelLines(LevelWords.lines(change, widget.tutor)),
          ],
        ),
        actions: Wrap(
          alignment: WrapAlignment.end,
          spacing: Space.xs,
          runSpacing: Space.xs,
          children: [
            _button(LevelWords.no(offer), taken: false),
            _button(LevelWords.yes(offer), taken: true),
          ],
        ),
      ),
    );
  }
}
