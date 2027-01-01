import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../course/unit_clips.dart';
import '../../live/voice_clip.dart' show ClipCue;
import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../topics/topic_models.dart';
import '../../tutors/tutor.dart';
import '../../tutors/tutors.dart';
import '../notebook/notebook_parts.dart';
import '../placement/answer_card.dart';
import '../placement/placement_metrics.dart';
import '../speech_bubble.dart';
import '../spoken_language.dart';
import '../spoken_text.dart';
import 'hear_views.dart';
import 'step_cues.dart';
import 'step_swipe.dart';
import 'topic_parts.dart';

/// Hören (the course, 2026-12-17): the unit's dialogue as a scene, before
/// the learner takes part in it. The talk builds bubble by bubble as each
/// line is spoken in its recording: the partner's on the left in the
/// tutor's paper, the learner's own on the right in their quiet tint, and
/// each line's words light up as they are heard ([SpokenText]).
///
/// A tap on a bubble plays it again (the scene waits meanwhile and goes on
/// with the line it was in); for A0–A1 the tap also shows its English
/// under it. Leaving the step stops the scene; coming back goes on with the
/// line it stopped in. Once the last line has been heard to its end the
/// step is done ([onHeard]), and the way on and "Noch einmal" come.
///
/// Whose voice: a line's recording as [UnitClips.line] picks it (the
/// partner's lines the learner's tutor's where both tutors have them). With
/// reduce motion the bubbles are simply there; the pauses stay.
class ListenStepView extends StatefulWidget {
  const ListenStepView({
    super.key,
    required this.step,
    required this.help,
    required this.cues,
    required this.onHeard,
    this.tutor,
    this.mission,
  });

  final ListenStep step;
  final bool help;
  final StepCues cues;

  /// The scene was heard to its end (once per go).
  final VoidCallback onHeard;

  /// The learner's tutor.
  final String? tutor;

  /// The unit's mission: who the partner is, in the form that fits the
  /// voice that speaks them; null: as the dialogue names them.
  final TopicMission? mission;

  static const heading = 'Hör zu';
  static const headingEn = 'Listen.';
  static const again = 'Noch einmal';

  /// Before the first line.
  static const firstLine = Duration(milliseconds: 500);

  /// A bubble's way in, before its line plays.
  static const bubbleIn = Duration(milliseconds: 260);

  /// Between two lines: a beat, a little longer when the speaker changes.
  static const sameSpeaker = Duration(milliseconds: 380);
  static const otherSpeaker = Duration(milliseconds: 620);

  /// A word lights this long before the aligner says it starts (as the
  /// tutor's captions: `SpokenProgress.leadMs`).
  static const lead = Duration(milliseconds: 80);

  @override
  State<ListenStepView> createState() => _ListenStepViewState();
}

class _Line {
  _Line(this.line, this.clip)
    : text = ListenStep.saidIn(line),
      en = ListenStep.englishOf(line);

  final DialogueLine line;
  final UnitClip? clip;
  final String text;
  final String? en;
  late final said = ValueNotifier<int>(0);

  int get words => SpokenText.words(text).length;
  bool get timed => clip?.starts?.length == words;
}

class _ListenStepViewState extends State<ListenStepView>
    with TickerProviderStateMixin, HearsClips {
  late final List<_Line> _lines = [
    for (final l in widget.step.dialogue.lines)
      _Line(
        l,
        l.id == null
            ? null
            : UnitClips.current.line(
                widget.step.topic,
                l.id!,
                partner: l.partner,
                tutor: widget.tutor,
              ),
      ),
  ];

  @override
  List<UnitClip> get ownClips => [for (final l in _lines) ?l.clip];

  /// How many bubbles are in; the line the scene says next.
  int _shown = 0, _next = 0;
  bool _running = false, _heardAll = false, _begun = false;

  /// [ListenStepView.onHeard] was called (once: "Noch einmal" is extra).
  bool _told = false;

  /// A bubble the learner tapped plays: the scene waits for it.
  Completer<void>? _aside;

  /// The lines whose English shows (tapped, A0–A1).
  final _english = <int>{};
  final _scroll = ScrollController();

  bool get _still => mounted && widget.cues.active;

  /// The scene's pauses: each wakes early when the page goes.
  final _pauses = <(Timer, Completer<void>)>{};

  Future<void> _wait(Duration d) {
    final done = Completer<void>();
    late final (Timer, Completer<void>) pause;
    pause = (
      Timer(d, () {
        _pauses.remove(pause);
        done.complete();
      }),
      done,
    );
    _pauses.add(pause);
    return done.future;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(ListenStepView old) {
    super.didUpdateWidget(old);
    if (widget.cues.active && !old.cues.active) {
      _begin();
      unawaited(_scene(after: ListenStepView.sameSpeaker));
    } else if (!widget.cues.active && old.cues.active) {
      hush();
    }
  }

  void _begin() {
    if (_begun || !widget.cues.active) return;
    _begun = true;
    widget.cues.onEntered();
    unawaited(_scene(after: ListenStepView.firstLine));
  }

  @override
  void dispose() {
    for (final (timer, done) in _pauses) {
      timer.cancel();
      if (!done.isCompleted) done.complete();
    }
    _pauses.clear();
    for (final l in _lines) {
      l.said.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  /// The scene, from the line it is at, while the step is shown.
  Future<void> _scene({Duration after = Duration.zero}) async {
    if (_running || _heardAll) return;
    _running = true;
    try {
      await _wait(after);
      while (_still && _next < _lines.length) {
        if (!mounted) return;
        final i = _next;
        if (_shown <= i) {
          setState(() => _shown = i + 1);
          _follow();
          final bubbleIn = context.motion(ListenStepView.bubbleIn);
          await _wait(bubbleIn);
          if (!_still) return;
        }
        final heard = await _say(i);
        if (!_still) return;
        if (!heard) {
          if (_aside case final aside?) {
            // A bubble the learner tapped: then this line again.
            await aside.future;
            continue;
          }
          // It couldn't play: on after its length, never stuck.
          await _wait(_lines[i].clip?.length ?? const Duration(seconds: 1));
          if (!_still) return;
        }
        _next = i + 1;
        if (_next < _lines.length) {
          final turn = _lines[i].line.partner != _lines[_next].line.partner;
          await _wait(
            turn ? ListenStepView.otherSpeaker : ListenStepView.sameSpeaker,
          );
        }
      }
      if (mounted && _next >= _lines.length && !_heardAll) {
        setState(() => _heardAll = true);
        if (!_told) {
          _told = true;
          widget.onHeard();
        }
      }
    } finally {
      _running = false;
    }
  }

  /// Plays line [i], its words lighting as they're heard; true once heard
  /// to its end.
  Future<bool> _say(int i) async {
    final line = _lines[i];
    final clip = line.clip;
    if (clip == null) return false;
    line.said.value = line.timed ? 0 : line.words;
    final cues = [
      if (line.timed)
        for (final (k, start) in clip.starts!.indexed)
          ClipCue(Duration(milliseconds: start) - ListenStepView.lead, () {
            if (line.said.value < k + 1) line.said.value = k + 1;
          }),
    ];
    final heard = await sound.play(clip, cues: cues);
    // (The page went while the line played: nobody reads along any more.)
    if (mounted) line.said.value = line.words;
    return heard;
  }

  /// A bubble tapped: it plays again (a second tap stops it); its English
  /// shows for A0–A1.
  Future<void> _tap(int i) async {
    HapticFeedback.selectionClick();
    if (widget.help && _lines[i].en != null) {
      setState(() => _english.add(i));
    }
    final clip = _lines[i].clip;
    if (clip == null) return;
    if (sound.playing.value == clip) {
      await sound.stop();
      return;
    }
    final aside = _aside ??= Completer<void>();
    try {
      await _say(i);
    } finally {
      if (identical(_aside, aside)) {
        _aside = null;
        aside.complete();
      }
    }
  }

  /// "Noch einmal": the scene from its first line.
  void _again() {
    hush();
    for (final l in _lines) {
      l.said.value = 0;
    }
    setState(() {
      _heardAll = false;
      _next = 0;
    });
    unawaited(_scene(after: ListenStepView.sameSpeaker));
  }

  /// The newest bubble comes into view.
  void _follow() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (context.reduceMotion) {
        _scroll.jumpTo(end);
      } else {
        unawaited(
          _scroll.animateTo(
            end,
            duration: AppMotion.standard,
            curve: AppMotion.settle,
          ),
        );
      }
    });
  }

  /// The partner as heard: their voice is a tutor's, a woman's or a man's.
  String get _partner {
    final name = widget.step.dialogue.partnerDe;
    final voice = _lines
        .where((l) => l.line.partner && l.clip != null)
        .map((l) => Tutors.byId(l.clip!.tutor))
        .firstOrNull;
    return voice == null
        ? name
        : widget.mission?.partnerHeard(
                name,
                feminine: voice.gender == TutorGender.female,
              ) ??
              name;
  }

  @override
  Widget build(BuildContext context) {
    final partner = widget.step.dialogue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading(
          ListenStepView.heading,
          english: ListenStepView.headingEn,
          help: widget.help,
        ),
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.xs,
              Space.lg,
              Space.lg,
            ),
            children: [
              Padding(
                padding: const EdgeInsets.only(left: Space.xs, bottom: 4),
                child: Row(
                  children: [
                    GermanText(
                      _partner,
                      style: context.text.labelMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    if (partner.partnerHelp case final en?
                        when widget.help) ...[
                      const SizedBox(width: Space.xs),
                      HelpLine('· $en'),
                    ],
                  ],
                ),
              ),
              for (var i = 0; i < _shown; i++)
                _BubbleIn(
                  key: ValueKey('listen-line-$i'),
                  child: _bubble(context, i),
                ),
            ],
          ),
        ),
        AnimatedSize(
          duration: context.motion(AppMotion.standard),
          curve: AppMotion.settle,
          child: _heardAll
              ? Padding(
                  padding: const EdgeInsets.only(
                    bottom: Space.md,
                    top: Space.xs,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: _again,
                        child: Semantics(
                          attributedLabel: german(ListenStepView.again),
                          excludeSemantics: true,
                          child: const Text(ListenStepView.again),
                        ),
                      ),
                      StepOn(onNext: widget.cues.onNext),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  Widget _bubble(BuildContext context, int i) {
    final line = _lines[i];
    final mine = !line.line.partner;
    final scheme = context.colors;
    final width = MediaQuery.sizeOf(context).width;
    final playing = sound.playing.value == line.clip && line.clip != null;
    final look = PlacementCard.colorsFor(
      CardLook.chosen,
      scheme: scheme,
      tutor: context.tutorColors,
    );
    final style = PlacementMetrics.replyStyle(context.text)
        .copyWith(color: mine ? look.ink : scheme.onSurface);
    final english = _english.contains(i) && line.en != null;
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width * 0.8),
          child: Semantics(
            button: true,
            attributedLabel: german(line.text),
            hint: HearButton.label,
            excludeSemantics: true,
            onTap: () => unawaited(_tap(i)),
            child: GestureDetector(
              onTap: () => unawaited(_tap(i)),
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              child: AnimatedContainer(
                duration: context.motion(AppMotion.standard),
                curve: AppMotion.settle,
                padding: PlacementMetrics.replyPadding,
                decoration: BoxDecoration(
                  color: mine ? look.fill : SpeechBubble.fillFor(scheme),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(mine ? SpeechBubble.radius : 6),
                    topRight: Radius.circular(mine ? 6 : SpeechBubble.radius),
                    bottomLeft: const Radius.circular(SpeechBubble.radius),
                    bottomRight: const Radius.circular(SpeechBubble.radius),
                  ),
                  border: mine
                      ? Border.all(color: look.edge, width: look.edgeWidth)
                      : playing
                      ? Border.all(
                          color: scheme.primary.withValues(alpha: 0.35),
                        )
                      : null,
                  boxShadow: mine ? null : SpeechBubble.shadowsFor(scheme),
                ),
                child: Column(
                  crossAxisAlignment: mine
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SpokenText(line.text, said: line.said, style: style),
                    if (english) ...[
                      const SizedBox(height: 2),
                      HelpLine(
                        line.en!,
                        textAlign: mine ? TextAlign.end : TextAlign.start,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @visibleForTesting
  int get shownForTests => _shown;
}

/// A bubble's way into the talk: it opens from nothing and fades in, once.
class _BubbleIn extends StatefulWidget {
  const _BubbleIn({super.key, required this.child});

  final Widget child;

  @override
  State<_BubbleIn> createState() => _BubbleInState();
}

class _BubbleInState extends State<_BubbleIn>
    with SingleTickerProviderStateMixin {
  late final _in = AnimationController(
    vsync: this,
    duration: ListenStepView.bubbleIn,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_in.status == AnimationStatus.dismissed) {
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
    final t = CurvedAnimation(parent: _in, curve: AppMotion.settle);
    return SizeTransition(
      sizeFactor: t,
      alignment: Alignment.topCenter,
      child: FadeTransition(opacity: t, child: widget.child),
    );
  }
}
