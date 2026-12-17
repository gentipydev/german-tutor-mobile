import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../course/unit_clips.dart';
import '../../review/review_cards.dart';
import '../../review/review_scheduler.dart';
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../answer_chip.dart';
import '../continue_button.dart';
import '../light.dart';
import '../notebook/notebook_parts.dart';
import '../rise.dart';
import '../speech_bubble.dart';
import '../topics/hear_views.dart';
import '../topics/step_cues.dart';
import '../topics/topic_parts.dart';
import '../topics/word_drawings.dart';

/// A recall card of the review: the drawing (or the meaning) first; "Zeigen"
/// brings the word, with its sound where there is one; then the learner
/// says how well they knew it. Three calm answers, none of them wrong.
class RecallCardView extends StatefulWidget {
  const RecallCardView({
    super.key,
    required this.prompt,
    required this.help,
    required this.cues,
    required this.onRecall,
    this.tutor,
  });

  final RecallPrompt prompt;

  /// English under the German (A0–A1). (What the card means is in English
  /// at every level: it is the question.)
  final bool help;
  final StepCues cues;

  /// How well they knew it; the next card follows.
  final ValueChanged<Recall> onRecall;
  final String? tutor;

  static const heading = 'Wie heißt das auf Deutsch?';
  static const headingEn = "Say it, then check.";
  static const show = 'Zeigen';

  static const answers = [
    (Recall.notYet, 'Noch nicht', 'Not yet'),
    (Recall.nearly, 'Fast', 'Nearly'),
    (Recall.knew, 'Gewusst', 'Knew it'),
  ];

  @override
  State<RecallCardView> createState() => _RecallCardViewState();
}

class _RecallCardViewState extends State<RecallCardView>
    with TickerProviderStateMixin, HearsClips {
  late final _in = AnimationController(
    vsync: this,
    duration: WordDrawings.knows(widget.prompt.drawing)
        ? WordDrawings.drawTime(widget.prompt.drawing)
        : AppMotion.enter,
  );
  late final _word = AnimationController(
    vsync: this,
    duration: AppMotion.enter,
  );
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);
  bool _begun = false, _shown = false, _answered = false;

  late final UnitClip? _clip = () {
    final p = widget.prompt;
    final topic = p.topic;
    if (topic == null) return null;
    if (p.wordId case final id?) {
      return UnitClips.current.word(topic, id, tutor: widget.tutor);
    }
    if (p.lineId case final id?) {
      return UnitClips.current.line(
        topic,
        id,
        partner: false,
        tutor: widget.tutor,
      );
    }
    return null;
  }();

  @override
  List<UnitClip> get ownClips => [?_clip];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(RecallCardView old) {
    super.didUpdateWidget(old);
    _begin();
  }

  void _begin() {
    if (_begun || !widget.cues.active) return;
    _begun = true;
    if (context.reduceMotion) {
      _in.value = 1;
    } else {
      unawaited(_in.forward());
    }
    widget.cues.onEntered();
  }

  @override
  void dispose() {
    _in.dispose();
    _word.dispose();
    _ring.dispose();
    super.dispose();
  }

  void _show() {
    if (_shown) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _shown = true);
    if (context.reduceMotion) {
      _word.value = 1;
    } else {
      unawaited(_word.forward());
    }
    if (_clip case final clip?) unawaited(sound.play(clip));
  }

  void _answer(Recall recall) {
    if (_answered) return;
    setState(() => _answered = true);
    hush();
    widget.onRecall(recall);
    if (recall == Recall.knew && !context.reduceMotion) {
      unawaited(_ring.forward(from: 0));
      Timer(const Duration(milliseconds: 420), _next);
    } else {
      _next();
    }
  }

  void _next() {
    if (mounted) widget.cues.onNext();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.prompt;
    final scheme = context.colors;
    final drawn = WordDrawings.knows(p.drawing);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading(
          RecallCardView.heading,
          english: RecallCardView.headingEn,
          help: widget.help,
        ),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (drawn)
                    Semantics(
                      image: true,
                      label: p.english,
                      child: SizedBox.square(
                        dimension: 148,
                        child: WordDrawingView(
                          drawing: p.drawing,
                          progress: _in,
                        ),
                      ),
                    )
                  else
                    Rise(
                      progress: _in,
                      rise: AppMotion.enterRise,
                      child: _Meaning(p.english),
                    ),
                  const SizedBox(height: Space.lg),
                  // (Its room is kept, so nothing moves as it comes; nobody
                  // hears or taps it before.)
                  Visibility(
                    visible: _shown,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: Rise(
                      progress: _word,
                      rise: AppMotion.enterRise,
                      child: LightRing(
                        progress: _ring,
                        color: context.tutorColors.success,
                        radius: SpeechBubble.radius,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Semantics(
                                    liveRegion: true,
                                    child: GermanText(
                                      p.german,
                                      textAlign: TextAlign.center,
                                      style: context.text.headlineSmall
                                          ?.copyWith(color: scheme.onSurface),
                                    ),
                                  ),
                                ),
                                if (_clip case final clip?) ...[
                                  const SizedBox(width: Space.sm),
                                  HearButton(
                                    playing: hearing,
                                    breath: breath,
                                    size: 44,
                                    onTap: () => unawaited(toggle(clip)),
                                  ),
                                ],
                              ],
                            ),
                            if (drawn) ...[
                              const SizedBox(height: 2),
                              HelpLine(p.english, textAlign: TextAlign.center),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.md,
            Space.xs,
            Space.md,
            Space.md,
          ),
          child: AnimatedSwitcher(
            duration: context.motion(AppMotion.standard),
            child: _shown
                ? Wrap(
                    key: const ValueKey('answers'),
                    alignment: WrapAlignment.center,
                    children: [
                      for (final (recall, de, en) in RecallCardView.answers)
                        AnswerChip(
                          text: de,
                          hint: widget.help ? en : null,
                          selected: false,
                          onPressed: _answered ? null : () => _answer(recall),
                        ),
                    ],
                  )
                : Center(
                    key: const ValueKey('show'),
                    child: ContinueButton(
                      text: RecallCardView.show,
                      onPressed: _show,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// What the word means, on its paper (a word without a drawing).
class _Meaning extends StatelessWidget {
  const _Meaning(this.english);

  final String english;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: SpeechBubble.fillFor(context.colors),
      borderRadius: BorderRadius.circular(SpeechBubble.radius),
      boxShadow: SpeechBubble.shadowsFor(context.colors),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.lg,
        vertical: Space.md,
      ),
      child: Text(
        english,
        textAlign: TextAlign.center,
        style: context.text.titleLarge?.copyWith(
          color: context.colors.onSurface,
        ),
      ),
    ),
  );
}
