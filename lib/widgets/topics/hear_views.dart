import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../course/unit_clips.dart';
import '../../course/unit_sound.dart';
import '../../live/voice_clip.dart' show ClipCue;
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../answer_chip.dart';
import '../continue_button.dart';
import '../exercise/answer_pill.dart';
import '../light.dart';
import '../notebook/notebook_parts.dart';
import '../placement/answer_card.dart';
import '../spoken_language.dart';
import 'reading_view.dart';
import 'reply_card.dart';
import 'step_cues.dart';
import 'topic_parts.dart';

/// The speaker of a listening step (the course, 2026-12-17): a round piece
/// of the cards' soft glass with a hairline and a speaker in it. A tap
/// plays what it holds, again as often as wanted (never at a cost); while
/// that plays its glass takes the accent's tint and a faint ring breathes
/// out of it, and a second tap stops it. "Anhören" to a screen reader.
class HearButton extends StatelessWidget {
  const HearButton({
    super.key,
    required this.playing,
    required this.onTap,
    this.size = HearButton.side,
    this.breath,
    this.look,
  });

  final bool playing;
  final VoidCallback onTap;
  final double size;

  /// The ring's breath while it plays (0 → 1, repeating); null: none.
  final Animation<double>? breath;

  /// How it looks on an exercise's page, as all that can be tapped there;
  /// null: glass.
  final ExerciseLook? look;

  static const side = 64.0;
  static const label = 'Anhören';

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(
      selected: playing,
      scheme: context.colors,
    );
    final ink = playing
        ? context.colors.primary
        : context.colors.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: playing,
      attributedLabel: german(label),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        child: SizedBox.square(
          dimension: math.max(size, OrbSize.minTapTarget),
          child: Center(
            child: LightRing(
              progress: playing && breath != null
                  ? breath!
                  : kAlwaysDismissedAnimation,
              color: context.colors.primary,
              strength: 0.5,
              child: AnimatedContainer(
                duration: context.motion(AppMotion.standard),
                curve: AppMotion.settle,
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: look?.fill ?? glass.fill,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: look?.edge ?? glass.edge,
                    width: look == null ? glass.edgeWidth : Hairline.state,
                  ),
                ),
                child: Icon(
                  playing ? Icons.volume_up_rounded : Icons.volume_up_outlined,
                  color: ink,
                  size: size * 0.42,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A listening step's sound: what plays ([UnitSound.current]), whether it
/// is this step's, the speaker's breath. The sound stops when the step is
/// left or goes.
mixin HearsClips<T extends StatefulWidget> on State<T>, TickerProvider {
  final UnitSound sound = UnitSound.current;

  /// The clips this step plays.
  List<UnitClip> get ownClips;

  late final AnimationController breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  /// One of this step's clips is playing.
  bool get hearing => ownClips.contains(sound.playing.value);

  void _soundChanged() {
    if (!mounted) return;
    setState(() {});
    if (hearing && !context.reduceMotion) {
      if (!breath.isAnimating) unawaited(breath.repeat());
    } else {
      breath
        ..stop()
        ..value = 0;
    }
  }

  @override
  void initState() {
    super.initState();
    sound.playing.addListener(_soundChanged);
  }

  /// Plays [clip], or stops it if it's playing; true once heard to the end.
  Future<bool> toggle(UnitClip clip, {List<ClipCue> cues = const []}) {
    if (sound.playing.value == clip) {
      unawaited(sound.stop());
      return Future.value(false);
    }
    return sound.play(clip, cues: cues);
  }

  /// Stops this step's sound (only its own), a moment later: the step is
  /// left from within a build (the training's next page), and stopping tells
  /// every other heard step, which can't be built again then (2026-12-18:
  /// found as a whole unit with three of them was played through). Not if
  /// something else plays by then.
  void hush() {
    if (!hearing) return;
    final mine = sound.playing.value;
    scheduleMicrotask(() {
      if (identical(sound.playing.value, mine)) unawaited(sound.stop());
    });
  }

  @override
  void dispose() {
    sound.playing.removeListener(_soundChanged);
    // Stopped a moment later: stopping tells the page that comes next, which
    // can't be built again while this one is being taken down. Not if
    // something else plays by then.
    final mine = sound.playing.value;
    if (hearing) {
      scheduleMicrotask(() {
        if (identical(sound.playing.value, mine)) unawaited(sound.stop());
      });
    }
    breath.dispose();
    super.dispose();
  }
}

/// Was hörst du? and Welches Wort? (the course, 3.5): a line of the
/// dialogue, or a word, plays as the step is first shown; the learner picks
/// its text of three ([HearPickStep]) or its drawing of three
/// ([HearWordStep], A0), or "Weiß nicht". The speaker plays it again as
/// often as wanted, before and after the answer; hearing again never costs
/// the point.
///
/// As every exercise: right turns sage, sends one ring of light and the
/// page goes on by itself; wrong fades where it is and the right one lights
/// up, then "Weiter". Once answered, what was heard is shown (the word with
/// its article; the line's English for A0–A1).
class HearStepView extends StatefulWidget {
  const HearStepView({
    super.key,
    required this.step,
    required this.help,
    required this.seed,
    required this.cues,
    required this.onAnswer,
    this.tutor,
  }) : assert(step is HearPickStep || step is HearWordStep);

  /// A [HearPickStep] or a [HearWordStep].
  final TopicStep step;
  final bool help;
  final int seed;
  final StepCues cues;

  /// The learner's tutor: whose voice comes first where both recorded it.
  final String? tutor;

  /// The learner answered: right at the first pick or not.
  final ValueChanged<bool> onAnswer;

  /// What it asks, in German and English.
  static (String, String) headingOf(TopicStep step) => switch (step) {
    HearWordStep() => ('Welches Wort hörst du?', 'Which word do you hear?'),
    _ => ('Was hörst du?', 'What do you hear?'),
  };

  /// A beat after the cards are in, before it plays by itself.
  static const firstPlay = Duration(milliseconds: 350);

  /// A picture card's size.
  static const pictureCard = Size(100, 86);

  /// The clip it plays: the line in its voice (a partner's line the
  /// learner's tutor's where they have it), or the word.
  static UnitClip? clipOf(TopicStep step, {String? tutor}) => switch (step) {
    HearPickStep(:final topic, :final line) when line.id != null =>
      UnitClips.current.line(
        topic,
        line.id!,
        partner: line.partner,
        tutor: tutor,
      ),
    HearWordStep(:final topic, :final word) when word.id != null =>
      UnitClips.current.word(topic, word.id!, tutor: tutor),
    _ => null,
  };

  @override
  State<HearStepView> createState() => _HearStepViewState();
}

class _HearStepViewState extends State<HearStepView>
    with TickerProviderStateMixin, StepTimers, HearsClips {
  late final UnitClip? _clip = HearStepView.clipOf(
    widget.step,
    tutor: widget.tutor,
  );

  @override
  List<UnitClip> get ownClips => [?_clip];

  late final int _options = switch (widget.step) {
    HearPickStep(:final options) => options.length,
    HearWordStep(:final options) => options.length,
    _ => 0,
  };
  late final List<int> _order = [for (var i = 0; i < _options; i++) i]
    ..shuffle(math.Random(widget.seed));
  late final _in = AnimationController(
    vsync: this,
    duration: RiseIn.total(_order.length + 2),
  );
  late final _ring = AnimationController(vsync: this, duration: AppMotion.ring);

  /// The pick (-1 "Weiß nicht"); null while open.
  int? _picked;
  bool _begun = false, _waiting = false, _played = false;

  @override
  bool get stepActive => widget.cues.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(HearStepView old) {
    super.didUpdateWidget(old);
    if (widget.cues.active && !old.cues.active) {
      _begin();
      resumeTimers();
    } else if (!widget.cues.active && old.cues.active) {
      hush();
    }
  }

  void _begin() {
    if (_begun || !widget.cues.active) return;
    _begun = true;
    final soon = context.reduceMotion || widget.cues.entered;
    if (soon) {
      _in.value = 1;
    } else {
      unawaited(_in.forward());
    }
    widget.cues.onEntered();
    // It plays by itself, once, as the step is first shown.
    after(
      soon ? HearStepView.firstPlay : RiseIn.total(2) + HearStepView.firstPlay,
      () {
        if (_played || _picked != null) return;
        _hear();
      },
    );
  }

  @override
  void dispose() {
    _in.dispose();
    _ring.dispose();
    super.dispose();
  }

  void _hear() {
    final clip = _clip;
    if (clip == null) return;
    _played = true;
    unawaited(toggle(clip));
  }

  void _pick(int option) {
    if (_picked != null) return;
    final right = option == 0;
    setState(() => _picked = option);
    widget.onAnswer(right);
    if (right) {
      unawaited(HapticFeedback.lightImpact());
      if (!context.reduceMotion) {
        after(TopicTiming.ringAfter, () => unawaited(_ring.forward(from: 0)));
      }
      afterIfStill(TopicTiming.onAfterRight, () {
        // Not over the sound the learner asked for again.
        if (!hearing) widget.cues.onNext();
      });
      after(TopicTiming.onAfterRight, () => setState(() => _waiting = true));
    } else {
      setState(() => _waiting = true);
    }
  }

  CardLook _lookOf(int option) {
    final picked = _picked;
    if (picked == null) return CardLook.idle;
    if (option == 0) return picked == 0 ? CardLook.right : CardLook.reveal;
    return option == picked ? CardLook.dimmed : CardLook.idle;
  }

  /// What was heard, shown once answered.
  Widget _heard(BuildContext context) => switch (widget.step) {
    HearWordStep(:final word) => Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.sm,
      children: [
        if (word.article case final article?) ArticleChip(article),
        GermanText(
          word.de,
          style: context.text.titleLarge?.copyWith(
            color: context.colors.onSurface,
          ),
        ),
        if (widget.help) HelpLine(word.en),
      ],
    ),
    HearPickStep(:final en) when widget.help && en.isNotEmpty => HelpLine(
      '“$en”',
      textAlign: TextAlign.center,
    ),
    _ => const SizedBox.shrink(),
  };

  Widget _option(BuildContext context, int n, int o) {
    final tap = _picked == null ? () => _pick(o) : null;
    final ring = o == 0 && _picked == 0 ? _ring : null;
    return switch (widget.step) {
      HearPickStep(:final options) => Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: WideReplyCard(
          text: options[o],
          look: _lookOf(o),
          ring: ring,
          onTap: tap,
        ),
      ),
      HearWordStep(:final options) => ReplyCard(
        // What the picture means, for a screen reader.
        text: options[o].en,
        english: true,
        picture: options[o].drawing,
        size: HearStepView.pictureCard,
        look: _lookOf(o),
        ring: ring,
        onTap: tap,
      ),
      _ => const SizedBox.shrink(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (de, en) = HearStepView.headingOf(widget.step);
    final count = _order.length + 2;
    final pictures = widget.step is HearWordStep;
    final options = [
      for (final (n, o) in _order.indexed)
        RiseIn(
          progress: _in,
          index: n + 1,
          count: count,
          child: _option(context, n, o),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading(de, english: en, help: widget.help),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.sm,
              Space.lg,
              Space.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RiseIn(
                  progress: _in,
                  index: 0,
                  count: count,
                  child: Center(
                    child: HearButton(
                      playing: hearing,
                      breath: breath,
                      onTap: _hear,
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: context.motion(AppMotion.standard),
                  curve: AppMotion.settle,
                  child: _picked == null
                      ? const SizedBox(height: Space.lg)
                      : Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: Space.md,
                          ),
                          child: _heard(context),
                        ),
                ),
                if (pictures)
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: Space.md,
                    runSpacing: Space.md,
                    children: options,
                  )
                else
                  ...options,
                if (_picked == null)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.sm),
                    child: Center(
                      child: TextButton(
                        onPressed: () => _pick(-1),
                        // (As on every other exercise: quiet.)
                        style: TextButton.styleFrom(
                          foregroundColor: context.colors.onSurfaceVariant,
                        ),
                        child: Semantics(
                          attributedLabel: german('Weiß nicht'),
                          excludeSemantics: true,
                          child: const Text('Weiß nicht'),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.md, top: Space.xs),
          child: Center(
            child: AnimatedOpacity(
              opacity: _waiting ? 1 : 0,
              duration: context.motion(AppMotion.standard),
              child: IgnorePointer(
                ignoring: !_waiting,
                child: ExcludeSemantics(
                  excluding: !_waiting,
                  child: ContinueButton(onPressed: widget.cues.onNext),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
