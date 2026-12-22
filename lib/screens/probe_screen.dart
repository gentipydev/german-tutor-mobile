import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../course/probe.dart';
import '../course/probe_audio.dart';
import '../course/unit_clips.dart';
import '../course/unit_sound.dart';
import '../live/mic_check.dart';
import '../live/voice_clip.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/continue_button.dart';
import '../widgets/course/take_parts.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/spoken_language.dart';
import '../widgets/spoken_text.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_orb.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';
import 'line_player.dart';

/// Probe (the course, phase 3): a unit's dialogue as a scene with the
/// tutor, from recordings: free, offline, no model. The tutor stands where
/// every page has them (`TutorStage`, handed over unchanged), and a chip
/// says who they play ("Emma als Verkäuferin"). They say the partner's
/// lines (their recordings, their face speaking them, the words lit as they
/// are said); the learner's line comes up as a card, with a speaker for its
/// model and as much help as their level needs, and the orb is the
/// microphone: a tap starts, a tap or a pause ends.
///
/// Then the learner hears their take beside the model (two small round
/// buttons on the card) and says themselves whether it fits: "Passt" goes
/// on, a tap on the orb says it again. Nothing checks the take (speech
/// recognition was removed 2026-12-18: it could only tell whether the line
/// was said, not how well). The learner's takes never leave the phone and
/// are deleted when the scene ends.
///
/// Fewer things at once (2026-12-18): under the tutor only what the step
/// needs (the line, the orb, one quiet line under it saying what a tap does
/// or what happened, and "Passt" once a take is in), each in the same place
/// on every step. While it records, the orb shows it: a coral of its own and
/// a stop sign ([OrbState.recording]).
///
/// After the last line: a second round with less help is offered, never
/// required; the station is done once the first round is through.
class ProbeScreen extends StatefulWidget {
  const ProbeScreen({
    super.key,
    required this.presence,
    required this.script,
    required this.onDone,
    this.onRehearsed,
    this.help = false,
    this.recorder,
    this.player,
    this.voice,
  });

  /// The tutor, as the page before left them.
  final TutorPresence presence;
  final ProbeScript script;

  /// The scene is left: back to Themen.
  final VoidCallback onDone;

  /// The first round is through: the unit's Probe station is done.
  final VoidCallback? onRehearsed;

  /// English help lines (A0–A1).
  final bool help;

  /// Records the learner's takes (tests: a stand-in); null: the device's.
  final TakeRecorder Function()? recorder;

  /// Plays a take; null: the device's.
  final TakePlayer Function()? player;

  /// Makes the clips the tutor's face speaks (tests: silent ones).
  final VoiceMaker? voice;

  /// The orb's words: what a tap does now.
  static const tapToSpeak = 'Tippen und sprechen';
  static const tapToStop = 'Tippen zum Beenden';
  static const sayAgain = 'Nochmal sprechen';
  static const tapToSpeakEn = 'Tap and speak';
  static const tapToStopEn = 'Tap to finish';
  static const sayAgainEn = 'Say it again';

  /// The orb recording, to a screen reader.
  static const recordingLabel = 'Aufnahme läuft. Tippen zum Beenden';

  /// A take is in, and fits: on to the next line.
  static const fits = 'Passt';

  /// The two small round buttons on the learner's card.
  static const hearMine = 'Mein Satz anhören';
  static const hearModel = 'Vorbild anhören';

  /// The tutor's line before the learner's, once more.
  static const hearAgain = 'Noch einmal hören';
  static const done = 'Geschafft!';
  static const doneEn = 'Done!';
  static const lessHelp = 'Noch eine Runde, mit weniger Hilfe';
  static const lessHelpEn = 'One more round, with less help';
  static const finish = 'Fertig';
  static const nothingHeard = 'Nichts gehört. Noch einmal?';
  static const nothingHeardEn = 'Nothing heard. Once more?';
  static const micOff = 'Ohne Mikrofon: Vorbild anhören und mitsprechen.';
  static const micOffEn = 'No microphone: hear the model and say it along.';

  /// The lines that stand under the orb as a scene goes, with their
  /// English: the room under the orb is as tall as the tallest, so nothing
  /// moves. (The rare note without a microphone, [micOff], may need more,
  /// and gets it.)
  static const quietLines = [
    (tapToSpeak, tapToSpeakEn),
    (tapToStop, tapToStopEn),
    (sayAgain, sayAgainEn),
    (nothingHeard, nothingHeardEn),
  ];

  @override
  State<ProbeScreen> createState() => _ProbeScreenState();
}

class _ProbeScreenState extends State<ProbeScreen>
    with SingleTickerProviderStateMixin {
  late final ProbeRun _run = ProbeRun(widget.script);
  late final TakeRecorder _recorder =
      widget.recorder?.call() ?? PcmTakeRecorder();
  late final TakePlayer _player = widget.player?.call() ?? DeviceTakePlayer();
  TutorPresence get _nico => widget.presence;

  final _gestures = StreamController<TutorGesture>.broadcast();
  TutorMood _mood = TutorMood.attentive;
  bool _talking = false;

  /// The tutor's clips of the partner's lines (and, where they are the one
  /// voice, the models), by line id: loaded before the mic ever opens.
  final _clips = <String, VoiceClip>{};
  final _loaded = <String, bool>{};

  /// How many words of the line being said are lit.
  final _lit = ValueNotifier<int>(0);

  /// The line the tutor's face is saying, until it ends or is stopped.
  Completer<void>? _saying;
  final _micLevel = ValueNotifier<double>(0);
  final _ripples = StreamController<void>.broadcast();

  StreamSubscription<MicChunk>? _mic;
  Timer? _limit;
  final _ear = TakeEar();
  Take? _take;
  (String, String)? _note;
  bool _leaving = false, _rehearsed = false, _ready = false;
  int _turn = 0;

  late final _light = AnimationController(
    vsync: this,
    duration: AppMotion.ring,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  bool _begun = false;

  /// The scene starts: the first line a moment after the page is in.
  Future<void> _begin() async {
    if (_begun) return;
    _begun = true;
    _run.begin();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (mounted) _advance();
  }

  /// Every clip the face speaks is loaded first: loading sets the sound for
  /// the whole app on iOS, which must never happen under an open mic.
  Future<void> _prepare() async {
    final make = widget.voice ?? VoiceClip.new;
    for (final line in widget.script.lines) {
      final clip = _faceClip(line);
      if (clip == null) continue;
      final voice = _clips[line.id] = make(clip.asset, _nico.lipSync);
      _loaded[line.id] = await voice.load();
      if (!mounted) return;
    }
    setState(() => _ready = true);
    await _begin();
  }

  /// The clip of [line] that the tutor's face speaks: the partner's lines,
  /// and the model of the learner's where it is in the tutor's own voice.
  UnitClip? _faceClip(ProbeLine line) {
    if (line.partner) return line.clip;
    final model = line.model;
    return model != null && model.tutor == widget.script.tutorId && model.face
        ? model
        : null;
  }

  void _advance() {
    if (!mounted || _leaving) return;
    _take = null;
    _note = null;
    switch (_run.step) {
      case ProbeStep.tutorSpeaks:
        unawaited(_sayPartner());
      case ProbeStep.yourTurn:
        setState(() => _mood = TutorMood.attentive);
      case ProbeStep.done:
        if (!_rehearsed) {
          _rehearsed = true;
          widget.onRehearsed?.call();
        }
        _gestures.add(TutorGesture.nod);
        setState(() => _mood = TutorMood.encouraging);
      case ProbeStep.recording || ProbeStep.check:
        setState(() {});
    }
  }

  /// The tutor says the partner's line, the words lit as they are heard;
  /// then the next line.
  Future<void> _sayPartner() async {
    final line = _run.line!;
    final turn = ++_turn;
    _lit.value = 0;
    setState(() => _mood = TutorMood.explaining);
    await _speak(line, line.clip!);
    if (!mounted || turn != _turn || _leaving) return;
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted || turn != _turn || _leaving) return;
    _run.next();
    _advance();
  }

  /// Plays [clip] of [line]: on the tutor's face where it has their frames
  /// and loaded, else as sound alone; its words lit as they come.
  Future<void> _speak(ProbeLine line, UnitClip clip) async {
    final starts = clip.starts ?? const <int>[];
    final cues = [
      for (final (i, at) in starts.indexed)
        ClipCue(
          Duration(
            milliseconds: (at - SpokenProgressLead.ms).clamp(0, 1 << 30),
          ),
          () {
            if (mounted) _lit.value = i + 1;
          },
        ),
    ];
    final voice = _clips[line.id];
    if (voice != null && (_loaded[line.id] ?? false) && clip.face) {
      if (_saying case final s? when !s.isCompleted) s.complete();
      final done = _saying = Completer<void>();
      setState(() => _talking = true);
      await voice.play(
        cues: [
          ...cues,
          ClipCue(clip.length, () {
            if (!done.isCompleted) done.complete();
          }),
        ],
      );
      // Its end cue completes it; a stop does too ([_stopVoices]).
      final stall = Timer(clip.length + const Duration(seconds: 2), () {
        if (!done.isCompleted) done.complete();
      });
      await done.future;
      stall.cancel();
      if (identical(_saying, done)) _saying = null;
      if (mounted) setState(() => _talking = false);
    } else {
      await UnitSound.current.play(clip, cues: cues);
    }
    if (mounted) _lit.value = 1 << 20;
  }

  /// The model of the learner's line: in the tutor's face where it is their
  /// voice, else heard (the other tutor's voice).
  Future<void> _playModel() async {
    final line = _run.line;
    final model = line?.model;
    if (line == null || model == null || _run.step == ProbeStep.recording) {
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    await _player.stop();
    _lit.value = 0;
    await _speak(line, model);
  }

  /// The tutor's line before the learner's, once more, on their face.
  Future<void> _hearBefore(ProbeLine line) async {
    final clip = line.clip;
    if (clip == null || _run.step == ProbeStep.recording) return;
    unawaited(HapticFeedback.selectionClick());
    await _player.stop();
    await _stopVoices();
    await _speak(line, clip);
  }

  Future<void> _playTake() async {
    final take = _take;
    if (take == null) return;
    unawaited(HapticFeedback.selectionClick());
    await _stopVoices();
    await _player.play(take.play);
  }

  Future<void> _stopVoices() async {
    final saying = _saying;
    _saying = null;
    if (saying != null && !saying.isCompleted) saying.complete();
    for (final clip in _clips.values) {
      await clip.stop();
    }
    await UnitSound.current.stop();
    if (mounted && _talking) setState(() => _talking = false);
  }

  // ---- The orb: the microphone ------------------------------------------------

  void _onOrb() {
    switch (_run.step) {
      case ProbeStep.yourTurn || ProbeStep.check:
        unawaited(_record());
      case ProbeStep.recording:
        unawaited(_endTake());
      case ProbeStep.tutorSpeaks || ProbeStep.done:
        break;
    }
  }

  Future<void> _record() async {
    await _stopVoices();
    await _player.stop();
    final turn = ++_turn;
    try {
      final stream = await _recorder.start();
      if (!mounted || turn != _turn || _leaving) {
        await _recorder.stop();
        return;
      }
      unawaited(HapticFeedback.lightImpact());
      _ear.reset();
      setState(() {
        _run.recording();
        _note = null;
        _mood = TutorMood.attentive;
      });
      _limit = Timer(TakeEar.longest, () => unawaited(_endTake()));
      _mic = stream.listen(_hear, onDone: () => unawaited(_endTake()));
    } catch (e) {
      // No mic (not allowed, or taken): the scene goes on without a take.
      debugPrint('ProbeScreen: the mic did not open: $e');
      if (!mounted) return;
      setState(() {
        _run.took();
        _take = null;
        _note = (ProbeScreen.micOff, ProbeScreen.micOffEn);
      });
    }
  }

  /// One piece of the mic: the orb follows the voice; a pause after speech
  /// ends the take, and so does a long wait with nothing heard.
  void _hear(MicChunk chunk) {
    _micLevel.value = TakeEar.levelOf(chunk);
    if (_ear.hear(chunk)) unawaited(_endTake());
  }

  Future<void> _endTake() async {
    if (_run.step != ProbeStep.recording) return;
    _limit?.cancel();
    final mic = _mic;
    _mic = null;
    unawaited(mic?.cancel());
    _micLevel.value = 0;
    final heard = _ear.heard;
    final take = await _recorder.stop();
    if (!mounted) return;
    if (!heard) {
      setState(() {
        _run.again();
        _note = (ProbeScreen.nothingHeard, ProbeScreen.nothingHeardEn);
      });
      return;
    }
    setState(() {
      _take = take;
      _run.took();
      _mood = TutorMood.attentive;
    });
  }

  /// "Passt": a nod, then the next line.
  void _fits() {
    unawaited(HapticFeedback.lightImpact());
    _gestures.add(TutorGesture.nod);
    unawaited(_light.forward(from: 0));
    _run.next();
    _advance();
  }

  void _oneMoreRound() {
    unawaited(HapticFeedback.selectionClick());
    _run.lessHelp();
    _advance();
  }

  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    _turn++;
    _limit?.cancel();
    unawaited(_mic?.cancel());
    await _stopVoices();
    await _player.stop();
    await _recorder.discard();
    widget.onDone();
  }

  @override
  void dispose() {
    _turn++;
    final saying = _saying;
    if (saying != null && !saying.isCompleted) saying.complete();
    _limit?.cancel();
    unawaited(_mic?.cancel());
    // Nothing recorded stays: the takes go with the scene.
    unawaited(_recorder.discard());
    unawaited(_player.dispose());
    for (final clip in _clips.values) {
      unawaited(clip.dispose());
    }
    _gestures.close();
    _ripples.close();
    _lit.dispose();
    _micLevel.dispose();
    _light.dispose();
    super.dispose();
  }

  // ---- The page -----------------------------------------------------------------

  OrbState get _orb => switch (_run.step) {
    ProbeStep.recording => OrbState.recording,
    ProbeStep.yourTurn || ProbeStep.check => OrbState.inviting,
    _ => OrbState.idle,
  };

  /// What the orb is to a screen reader: what a tap does now.
  String get _orbLabel => switch (_run.step) {
    ProbeStep.recording => ProbeScreen.recordingLabel,
    ProbeStep.check => ProbeScreen.sayAgain,
    _ => ProbeScreen.tapToSpeak,
  };

  /// The one quiet line under the orb, and its English: what a tap does now,
  /// or what happened (nothing heard, no microphone).
  (String, String) get _quietLine {
    final note = _note;
    return switch (_run.step) {
      ProbeStep.recording => (ProbeScreen.tapToStop, ProbeScreen.tapToStopEn),
      ProbeStep.check when _take == null && note != null => note,
      ProbeStep.check => (ProbeScreen.sayAgain, ProbeScreen.sayAgainEn),
      _ => note ?? (ProbeScreen.tapToSpeak, ProbeScreen.tapToSpeakEn),
    };
  }

  @override
  Widget build(BuildContext context) {
    final tutor = _nico.tutor;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: TutorStage(
        bandRises: true,
        top: TakeTopRow(
          chip: widget.script.chip(tutor.name),
          onClose: () => unawaited(_leave()),
        ),
        nico: TutorCharacter(
          key: _nico.face,
          figure: tutor.figure,
          talking: _talking,
          mood: _mood,
          gestures: _gestures.stream,
          look: _nico.look,
          lipSync: _nico.lipSync,
          calm: true,
          handingOver: _leaving,
        ),
        band: _ready ? _band(context) : const SizedBox.shrink(),
      ),
    );
  }

  Widget _band(BuildContext context) {
    if (!_begun) return const SizedBox.shrink();
    final line = _run.line;
    final step = _run.step;
    if (step == ProbeStep.done || line == null) return _doneBand(context);
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        // (With large text it may not all fit: "Passt" stays in view.)
        reverse: true,
        physics: const ClampingScrollPhysics(),
        child: _scene(
          context,
          line,
          step,
          room: TakeFoot.roomFor(
            context,
            constraints.maxWidth - 2 * Space.lg,
            lines: ProbeScreen.quietLines,
            help: widget.help,
          ),
        ),
      ),
    );
  }

  Widget _scene(
    BuildContext context,
    ProbeLine line,
    ProbeStep step, {
    required double room,
  }) {
    final air = TakeAir.of(MediaQuery.textScalerOf(context));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (line.partner)
            _PartnerLine(line: line, lit: _lit, help: widget.help, room: room)
          else ...[
            // (While it is their turn: gone as they speak, and once they have
            // said it, the take and the model now.)
            if (_run.before case final before? when step == ProbeStep.yourTurn)
              _Before(
                line: before,
                onHear: () => unawaited(_hearBefore(before)),
              ),
            _LearnerCard(
              line: line,
              help: _run.help,
              // Said: the whole line, to compare.
              whole: step == ProbeStep.check,
              helpLines: widget.help,
              onModel: step == ProbeStep.recording ? null : _playModel,
              onTake: step == ProbeStep.check && _take != null
                  ? () => unawaited(_playTake())
                  : null,
            ),
          ],
          SizedBox(height: air.cardToOrb),
          if (!line.partner) ...[
            RingOfLight(
              light: _light,
              child: TutorOrb(
                state: _orb,
                attributedLabel: german(_orbLabel),
                onTap: _onOrb,
                level: _micLevel,
                ripples: _ripples.stream,
              ),
            ),
            SizedBox(height: air.orbToLine),
            TakeFoot(
              line: _quietLine,
              help: widget.help,
              room: room,
              button: step == ProbeStep.check ? ProbeScreen.fits : null,
              onButton: _fits,
            ),
          ],
        ],
      ),
    );
  }

  Widget _doneBand(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.lg),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GermanText(ProbeScreen.done, style: context.text.headlineSmall),
        if (widget.help) const HelpLine(ProbeScreen.doneEn),
        const SizedBox(height: Space.md),
        if (_run.canGoLess)
          TextButton(
            onPressed: _oneMoreRound,
            child: Semantics(
              attributedLabel: german(ProbeScreen.lessHelp),
              excludeSemantics: true,
              child: Column(
                children: [
                  const Text(ProbeScreen.lessHelp, textAlign: TextAlign.center),
                  if (widget.help) const HelpLine(ProbeScreen.lessHelpEn),
                ],
              ),
            ),
          ),
        const SizedBox(height: Space.xs),
        ContinueButton(
          text: ProbeScreen.finish,
          onPressed: () => unawaited(_leave()),
        ),
        const SizedBox(height: Space.md),
      ],
    ),
  );
}

/// How far ahead of its sound a word lights (as the sign-in's captions).
abstract final class SpokenProgressLead {
  static const ms = 80;
}

/// The partner's line as the tutor says it, its words lit as heard.
class _PartnerLine extends StatelessWidget {
  const _PartnerLine({
    required this.line,
    required this.lit,
    required this.help,
    required this.room,
  });

  final ProbeLine line;
  final ValueListenable<int> lit;
  final bool help;

  /// The room under the orb: the line stands where the learner's card will.
  final double room;

  @override
  Widget build(BuildContext context) => ComesIn(
    key: ValueKey('partner-${line.id}'),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          attributedLabel: german(line.de),
          excludeSemantics: true,
          child: SpokenText(
            line.de,
            said: lit,
            textAlign: TextAlign.center,
            style: context.text.titleMedium,
          ),
        ),
        if (help && line.en.isNotEmpty)
          HelpLine(line.en, textAlign: TextAlign.center),
        Builder(
          builder: (context) {
            final air = TakeAir.of(MediaQuery.textScalerOf(context));
            return SizedBox(
              height: air.cardToOrb + OrbSize.diameter + air.orbToLine + room,
            );
          },
        ),
      ],
    ),
  );
}

/// What the tutor just said, quiet over the learner's line while it is their
/// turn: a tap says it once more (a beginner may not have caught it).
class _Before extends StatelessWidget {
  const _Before({required this.line, required this.onHear});

  final ProbeLine line;
  final VoidCallback onHear;

  @override
  Widget build(BuildContext context) {
    final ink = context.colors.onSurfaceVariant;
    return ComesIn(
      key: ValueKey('before-${line.id}'),
      child: Semantics(
        button: true,
        attributedLabel: german('${line.de} ${ProbeScreen.hearAgain}'),
        onTap: onHear,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: onHear,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.md,
                vertical: Space.xs,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      line.de,
                      textAlign: TextAlign.center,
                      style: context.text.bodyMedium?.copyWith(color: ink),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Icon(Icons.replay_rounded, size: 18, color: ink),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The learner's line as a card: as much of it as their help shows, its
/// English where that helps; at its trailing side small round buttons, the
/// model (a speaker), and once they have said it their own take (a play
/// sign) before it, in a place kept for it from the start.
class _LearnerCard extends StatelessWidget {
  const _LearnerCard({
    required this.line,
    required this.help,
    required this.helpLines,
    this.whole = false,
    this.onModel,
    this.onTake,
  });

  /// The whole line shows, whatever their help (they have said it).
  final bool whole;

  final ProbeLine line;
  final ProbeHelp help;
  final bool helpLines;

  /// The model; null while the mic is open.
  final VoidCallback? onModel;

  /// Their take, beside the model; null: none (yet).
  final VoidCallback? onTake;

  @override
  Widget build(BuildContext context) {
    final shown = whole ? line.de : line.shownAt(help);
    final english =
        line.englishAt(help) || (helpLines && help != ProbeHelp.gaps);
    return ComesIn(
      key: ValueKey('learner-${line.id}-${help.name}'),
      child: NotebookCard(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (shown.isNotEmpty)
                    Semantics(
                      attributedLabel: german(shown.replaceAll('___', '…')),
                      excludeSemantics: true,
                      child: Text(shown, style: context.text.titleMedium),
                    ),
                  if (english && line.en.isNotEmpty) HelpLine(line.en),
                ],
              ),
            ),
            // Their take's place is kept on every step, so the line wraps
            // the same way and the card keeps its size as the take comes.
            SizedBox.square(
              dimension: OrbSize.minTapTarget,
              child: switch (onTake) {
                final take? => TakeButton(
                  key: const ValueKey('probe-take'),
                  icon: Icons.play_arrow_rounded,
                  label: ProbeScreen.hearMine,
                  onPressed: take,
                ),
                null => null,
              },
            ),
            TakeButton(
              key: const ValueKey('probe-model'),
              icon: Icons.volume_up_rounded,
              label: ProbeScreen.hearModel,
              onPressed: onModel,
            ),
          ],
        ),
      ),
    );
  }
}
