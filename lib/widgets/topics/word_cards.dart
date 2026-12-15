import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../answer_chip.dart';
import '../continue_button.dart';
import '../notebook/notebook_parts.dart';
import '../spoken_language.dart';
import 'topic_parts.dart';

/// Wörter: a topic's key words as cards in two loose columns (the right one
/// lower by half a card, never a grid), each with its article in the
/// notebook's colour ([ArticleChip]); a tap turns one over to what it
/// means (and its plural). With large text, one column. "Weiter" goes on,
/// turned or not.
class WordsStepView extends StatefulWidget {
  const WordsStepView({
    super.key,
    required this.step,
    required this.help,
    required this.onDone,
  });

  final WordsStep step;
  final bool help;
  final VoidCallback onDone;

  static const hint = 'Zum Umdrehen antippen.';
  static const hintEn = 'Tap a card to turn it over.';

  @override
  State<WordsStepView> createState() => _WordsStepViewState();
}

class _WordsStepViewState extends State<WordsStepView>
    with SingleTickerProviderStateMixin {
  late final _in = AnimationController(
    vsync: this,
    duration: RiseIn.total(widget.step.words.length),
  );
  bool _left = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_in.value == 0 && !_in.isAnimating) {
      if (context.reduceMotion) {
        _in.value = 1;
      } else {
        unawaited(_in.forward());
      }
    }
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.step.words;
    final scaler = MediaQuery.textScalerOf(context);
    final one = scaler.scale(16) > 16 * 1.3;
    Widget card(int i) => Padding(
      padding: const EdgeInsets.only(bottom: Space.sm + 2),
      child: RiseIn(
        progress: _in,
        index: i,
        count: words.length,
        child: WordCard(word: words[i], help: widget.help),
      ),
    );
    final cards = one
        ? Column(children: [for (var i = 0; i < words.length; i++) card(i)])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [for (var i = 0; i < words.length; i += 2) card(i)],
                ),
              ),
              const SizedBox(width: Space.sm + 4),
              Expanded(
                child: Padding(
                  // Lower by half a card: loose, not a grid.
                  padding: const EdgeInsets.only(top: WordCard.least / 2),
                  child: Column(
                    children: [
                      for (var i = 1; i < words.length; i += 2) card(i),
                    ],
                  ),
                ),
              ),
            ],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading('Wörter', english: 'Words', help: widget.help, more: null),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GermanText(
                WordsStepView.hint,
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              if (widget.help) const HelpLine(WordsStepView.hintEn),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.xs,
              Space.lg,
              Space.lg,
            ),
            child: cards,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.md, top: Space.xs),
          child: Center(
            child: ContinueButton(
              onPressed: () {
                if (_left) return;
                _left = true;
                widget.onDone();
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// One word on soft glass with a hairline edge: its article chip and the
/// word; a tap turns it over (about its upright axis, on the one settling
/// curve) to what it means and, for a noun, its plural; another tap turns it
/// back. With reduce motion it changes at once.
class WordCard extends StatefulWidget {
  const WordCard({super.key, required this.word, required this.help});

  final TopicWord word;
  final bool help;

  /// The least height (a tap target and then some).
  static const least = 72.0;

  static const turn = Duration(milliseconds: 520);

  @override
  State<WordCard> createState() => _WordCardState();
}

class _WordCardState extends State<WordCard>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: WordCard.turn);
  bool _back = false;

  void _flip() {
    HapticFeedback.selectionClick();
    setState(() => _back = !_back);
    if (context.reduceMotion) {
      _turn.value = _back ? 1 : 0;
    } else {
      unawaited(
        _turn.animateTo(
          _back ? 1 : 0,
          duration: WordCard.turn,
          curve: AppMotion.settle,
        ),
      );
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.word;
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    final face = Container(
      constraints: const BoxConstraints(minHeight: WordCard.least),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md - 2,
        vertical: Space.sm + 2,
      ),
      decoration: BoxDecoration(
        color: glass.fill,
        borderRadius: const BorderRadius.all(Radii.md),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radii.md),
        border: Border.all(color: glass.edge, width: glass.edgeWidth),
      ),
      alignment: Alignment.centerLeft,
      child: null,
    );
    final front = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (w.article case final article?) ...[
          ArticleChip(article),
          const SizedBox(height: Space.xs + 2),
        ],
        Text(
          w.de,
          style: context.text.titleMedium?.copyWith(
            color: context.colors.onSurface,
          ),
        ),
      ],
    );
    final back = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          w.en,
          style: context.text.titleMedium?.copyWith(
            color: context.colors.primary,
          ),
        ),
        if (w.plural case final plural?) ...[
          const SizedBox(height: 2),
          // "Plural" is the same word in both languages.
          Text(
            'Plural: die $plural',
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
    final label = _back
        ? english(w.plural == null ? w.en : '${w.en}. Plural: die ${w.plural}')
        : german(w.full);
    return Semantics(
      button: true,
      attributedLabel: label,
      attributedHint: german('Umdrehen'),
      excludeSemantics: true,
      onTap: _flip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _flip,
        excludeFromSemantics: true,
        child: AnimatedBuilder(
          animation: _turn,
          builder: (context, _) {
            final angle = _turn.value * math.pi;
            final showsBack = angle > math.pi / 2;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0011)
                ..rotateY(angle),
              child: Stack(
                children: [
                  Positioned.fill(child: face),
                  // Both sides keep their room: the taller sets the card's.
                  Visibility(
                    visible: !showsBack,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: _Pad(child: front),
                  ),
                  Visibility(
                    visible: showsBack,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.rotationY(math.pi),
                      child: _Pad(child: back),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Pad extends StatelessWidget {
  const _Pad({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(
      minHeight: WordCard.least,
      minWidth: double.infinity,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md - 2,
        vertical: Space.sm + 2,
      ),
      child: Align(alignment: Alignment.centerLeft, child: child),
    ),
  );
}
