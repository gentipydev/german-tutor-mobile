import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../course/probe_audio.dart';
import '../course/say_again.dart';
import '../course/unit_sound.dart';
import '../live/mic_check.dart';
import '../live/voice_clip.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/continue_button.dart';
import '../widgets/course/take_parts.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/spoken_language.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_orb.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';
import 'probe_screen.dart';

/// "Noch einmal sagen", right after a call: up to three of the learner's own
/// sentences, as they are right. The tutor says one (their voice, their face
/// speaking it; the phone's voice where there is no clip), the learner says
/// it, and then hears both, one after the other. "Passt" goes on. About a
/// minute.
///
/// It looks and works as Probe does (`ProbeScreen`): the sentence on a card,
/// the orb as the microphone, one quiet line under it. Nothing checks the
/// take; it never leaves the phone and is deleted when the page goes.
class SayAgainScreen extends StatefulWidget {
  const SayAgainScreen({
    super.key,
    required this.presence,
    required this.round,
    required this.onDone,
    this.onPractised,
    this.help = false,
    this.recorder,
    this.player,
    this.voice,
  });

  /// The tutor, as the tutor page left them.
  final TutorPresence presence;
  final SayAgainRound round;

  /// The page has cleared itself away: back to the tutor page.
  final VoidCallback onDone;

  /// The learner has said the sentence with this `ord` (once for each).
  final ValueChanged<int>? onPractised;

  /// English help lines (A0–A1).
  final bool help;

  /// Records the learner's takes (tests: a stand-in); null: the device's.
  final TakeRecorder Function()? recorder;

  /// Plays a take; null: the device's.
  final TakePlayer Function()? player;

  /// Makes the clip the tutor's face speaks (tests: a silent one).
  final VoiceClip Function(
    String name,
    SentenceSound sound,
    TutorLipSync lipSync,
  )?
  voice;

  static const title = 'Noch einmal sagen';
  static const titleEn = 'Say it again';
  static const listen = 'Erst zuhören';
  static const listenEn = 'Listen first';

  /// The lines that stand under the orb, for the room they need.
  static const quietLines = [(listen, listenEn), ...ProbeScreen.quietLines];

  @override
  State<SayAgainScreen> createState() => _SayAgainScreenState();
}

enum _Step {
  /// The tutor says the sentence.
  tutor,

  /// The learner's turn.
  yourTurn,
  recording,

  /// Said: their take and the tutor's, to compare.
  both,
  done,
}

class _SayAgainScreenState extends State<SayAgainScreen>
    with TickerProviderStateMixin {
  late final TakeRecorder _recorder =
      widget.recorder?.call() ?? PcmTakeRecorder();
  late final TakePlayer _player = widget.player?.call() ?? DeviceTakePlayer();
  TutorPresence get _nico => widget.presence;

  final _gestures = StreamController<TutorGesture>.broadcast();
  final _ripples = StreamController<void>.broadcast();
  final _micLevel = ValueNotifier<double>(0);
  final _ear = TakeEar();

  /// The tutor's clips by the sentence's place in the round: loaded before
  /// the mic ever opens (loading sets the sound for the whole app on iOS).
  final _clips = <int, VoiceClip>{};

  _Step _step = _Step.tutor;
  int _index = 0;
  bool _ready = false, _leaving = false, _talking = false;
  TutorMood _mood = TutorMood.attentive;
  Take? _take;
  (String, String)? _note;
  final _practised = <int>{};

  StreamSubscription<MicChunk>? _mic;
  Timer? _limit;

  /// The clip on the tutor's face, until it ends or is stopped.
  Completer<void>? _saying;

  /// What plays or waits by itself belongs to one turn; a tap begins another.
  int _turn = 0;

  late final _light = AnimationController(
    vsync: this,
    duration: AppMotion.ring,
  );

  /// The page's own things: they come in, and leave before the tutor is
  /// handed back.
  late final _shown = AnimationController(
    vsync: this,
    duration: AppMotion.enter,
  );

  List<RoundSentence> get _sentences => widget.round.sentences;
  RoundSentence get _sentence => _sentences[_index];

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    // (After the page's first build, also when there is no clip to load.)
    await Future<void>.value();
    if (!mounted) return;
    final make = widget.voice ?? SentenceClip.new;
    for (final (i, sentence) in _sentences.indexed) {
      final sound = sentence.sound;
      if (sound == null) continue;
      final clip = make('say_again_$i', sound, _nico.lipSync);
      final loaded = await clip.load();
      if (!mounted) {
        unawaited(clip.dispose());
        return;
      }
      if (loaded) {
        _clips[i] = clip;
      } else {
        unawaited(clip.dispose());
      }
    }
    setState(() => _ready = true);
    unawaited(_shown.animateTo(1, duration: context.motion(AppMotion.enter)));
    final turn = ++_turn;
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (_on(turn)) await _tutorFirst();
  }

  bool _on(int turn) => mounted && !_leaving && turn == _turn;

  // ---- What is heard -----------------------------------------------------------

  /// The tutor says the sentence, then it is the learner's turn.
  Future<void> _tutorFirst() async {
    final turn = ++_turn;
    setState(() {
      _step = _Step.tutor;
      _take = null;
      _note = null;
      _mood = TutorMood.explaining;
    });
    await _speak();
    if (!_on(turn)) return;
    setState(() {
      _step = _Step.yourTurn;
      _mood = TutorMood.attentive;
    });
  }

  /// The sentence once: on the tutor's face where its clip is there, else in
  /// the phone's voice.
  Future<void> _speak() async {
    final clip = _clips[_index];
    if (clip == null) {
      await UnitSound.current.say(_sentence.sentence);
      return;
    }
    final length = _sentence.sound!.length;
    final done = _saying = Completer<void>();
    void end() {
      if (!done.isCompleted) done.complete();
    }

    setState(() => _talking = true);
    // (Its end cue ends it, and so does a stop, [_quiet]; the timer only if
    // the player stalls.)
    final stall = Timer(length + const Duration(seconds: 2), end);
    await clip.play(cues: [ClipCue(length, end)]);
    await done.future;
    stall.cancel();
    if (!identical(_saying, done)) return;
    _saying = null;
    if (mounted) setState(() => _talking = false);
  }

  /// Their take, then the tutor's.
  Future<void> _hearBoth() async {
    final turn = ++_turn;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!_on(turn)) return;
    if (_take case final take?) await _player.play(take.play);
    if (!_on(turn)) return;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (_on(turn)) await _speak();
  }

  /// A tap on one of the card's two buttons.
  Future<void> _hear({required bool mine}) async {
    final turn = ++_turn;
    unawaited(HapticFeedback.selectionClick());
    await _quiet();
    if (!_on(turn)) return;
    if (_take case final take? when mine) {
      await _player.play(take.play);
    } else {
      await _speak();
    }
  }

  /// Whatever plays stops.
  Future<void> _quiet() async {
    final saying = _saying;
    _saying = null;
    if (saying != null && !saying.isCompleted) saying.complete();
    if (mounted && _talking) setState(() => _talking = false);
    for (final clip in _clips.values) {
      await clip.stop();
    }
    await UnitSound.current.stop();
    await _player.stop();
  }

  // ---- The orb: the microphone ---------------------------------------------------

  void _onOrb() {
    switch (_step) {
      case _Step.yourTurn || _Step.both:
        unawaited(_record());
      case _Step.recording:
        unawaited(_endTake());
      case _Step.tutor || _Step.done:
        break;
    }
  }

  Future<void> _record() async {
    final turn = ++_turn;
    await _quiet();
    if (!_on(turn)) return;
    try {
      final stream = await _recorder.start();
      if (!_on(turn)) {
        // Left meanwhile, or tapped once more: the mic isn't this turn's.
        if (!mounted || _leaving) await _recorder.discard();
        return;
      }
      unawaited(HapticFeedback.lightImpact());
      _ear.reset();
      setState(() {
        _step = _Step.recording;
        _take = null;
        _note = null;
        _mood = TutorMood.attentive;
      });
      _limit = Timer(TakeEar.longest, () => unawaited(_endTake()));
      _mic = stream.listen((chunk) {
        _micLevel.value = TakeEar.levelOf(chunk);
        if (_ear.hear(chunk)) unawaited(_endTake());
      }, onDone: () => unawaited(_endTake()));
    } catch (e) {
      // No mic (not allowed, or taken): they say it along, without a take.
      debugPrint('SayAgainScreen: the mic did not open: $e');
      if (!_on(turn)) return;
      setState(() {
        _step = _Step.both;
        _take = null;
        _note = (ProbeScreen.micOff, ProbeScreen.micOffEn);
      });
    }
  }

  bool _ending = false;

  Future<void> _endTake() async {
    if (_step != _Step.recording || _ending) return;
    _ending = true;
    _limit?.cancel();
    final mic = _mic;
    _mic = null;
    unawaited(mic?.cancel());
    _micLevel.value = 0;
    final heard = _ear.heard;
    final take = await _recorder.stop();
    _ending = false;
    if (!mounted || _leaving) return;
    if (!heard) {
      setState(() {
        _step = _Step.yourTurn;
        _note = (ProbeScreen.nothingHeard, ProbeScreen.nothingHeardEn);
      });
      return;
    }
    _said();
    setState(() {
      _take = take;
      _step = _Step.both;
    });
    await _hearBoth();
  }

  void _said() {
    if (_practised.add(_sentence.ord)) widget.onPractised?.call(_sentence.ord);
  }

  /// "Passt": a nod, then the next sentence.
  Future<void> _fits() async {
    final turn = ++_turn;
    unawaited(HapticFeedback.lightImpact());
    _said();
    _gestures.add(TutorGesture.nod);
    unawaited(_light.forward(from: 0));
    final last = _index == _sentences.length - 1;
    setState(() {
      _step = last ? _Step.done : _Step.tutor;
      if (!last) _index++;
      _take = null;
      _note = null;
      _mood = last ? TutorMood.encouraging : TutorMood.attentive;
    });
    await _quiet();
    if (last || !_on(turn)) return;
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (_on(turn)) await _tutorFirst();
  }

  Future<void> _leave() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    _turn++;
    _limit?.cancel();
    unawaited(_mic?.cancel());
    final out = _shown.animateBack(
      0,
      duration: context.motion(AppMotion.standard),
      curve: AppMotion.curve,
    );
    await _quiet();
    await _recorder.discard();
    if (!mounted) return;
    await out.orCancel.then((_) {}, onError: (_) {});
    if (!mounted) return;
    _nico.handedOverMood = _mood;
    widget.onDone();
  }

  @override
  void dispose() {
    _turn++;
    final saying = _saying;
    if (saying != null && !saying.isCompleted) saying.complete();
    _limit?.cancel();
    unawaited(_mic?.cancel());
    // Nothing recorded stays, and the tutor's clips go too.
    unawaited(_recorder.discard());
    unawaited(_player.dispose());
    if (_clips.isEmpty) unawaited(UnitSound.current.stop());
    for (final clip in _clips.values) {
      unawaited(clip.dispose());
    }
    _gestures.close();
    _ripples.close();
    _micLevel.dispose();
    _light.dispose();
    _shown.dispose();
    super.dispose();
  }

  // ---- The page --------------------------------------------------------------------

  OrbState get _orb => switch (_step) {
    _Step.recording => OrbState.recording,
    _Step.yourTurn || _Step.both => OrbState.inviting,
    _ => OrbState.idle,
  };

  String get _orbLabel => switch (_step) {
    _Step.tutor => SayAgainScreen.listen,
    _Step.recording => ProbeScreen.recordingLabel,
    _Step.both => ProbeScreen.sayAgain,
    _ => ProbeScreen.tapToSpeak,
  };

  (String, String) get _quietLine => switch (_step) {
    _Step.tutor => (SayAgainScreen.listen, SayAgainScreen.listenEn),
    _Step.recording => (ProbeScreen.tapToStop, ProbeScreen.tapToStopEn),
    _Step.both => _note ?? (ProbeScreen.sayAgain, ProbeScreen.sayAgainEn),
    _ => _note ?? (ProbeScreen.tapToSpeak, ProbeScreen.tapToSpeakEn),
  };

  String get _chip => _sentences.length == 1
      ? SayAgainScreen.title
      : '${SayAgainScreen.title} · ${_index + 1} von ${_sentences.length}';

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: TutorStage(
        bandRises: true,
        top: _fading(
          TakeTopRow(chip: _chip, onClose: () => unawaited(_leave())),
        ),
        nico: AmbientGlow(
          drift: _nico.glowDrift,
          level: _nico.voiceGlow,
          child: TutorCharacter(
            key: _nico.face,
            figure: _nico.tutor.figure,
            talking: _talking,
            mood: _mood,
            gestures: _gestures.stream,
            look: _nico.look,
            lipSync: _nico.lipSync,
            calm: true,
            handingOver: _leaving,
          ),
        ),
        band: _ready ? _fading(_band(context)) : const SizedBox.shrink(),
      ),
    );
  }

  Widget _fading(Widget child) => IgnorePointer(
    ignoring: _leaving,
    child: FadeTransition(opacity: _shown, child: child),
  );

  Widget _band(BuildContext context) {
    if (_step == _Step.done) return _doneBand(context);
    final air = TakeAir.of(MediaQuery.textScalerOf(context));
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        // (With large text it may not all fit: "Passt" stays in view.)
        reverse: true,
        physics: const ClampingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SentenceCard(
                key: ValueKey('say-again-$_index'),
                sentence: _sentence.sentence,
                // (While the mic is open, nothing plays.)
                onModel: _step == _Step.yourTurn || _step == _Step.both
                    ? () => unawaited(_hear(mine: false))
                    : null,
                onTake: _step == _Step.both && _take != null
                    ? () => unawaited(_hear(mine: true))
                    : null,
              ),
              SizedBox(height: air.cardToOrb),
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
                room: TakeFoot.roomFor(
                  context,
                  constraints.maxWidth - 2 * Space.lg,
                  lines: SayAgainScreen.quietLines,
                  help: widget.help,
                ),
                button: _step == _Step.both ? ProbeScreen.fits : null,
                onButton: () => unawaited(_fits()),
              ),
            ],
          ),
        ),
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
        ContinueButton(
          text: ProbeScreen.finish,
          onPressed: () => unawaited(_leave()),
        ),
        const SizedBox(height: Space.md),
      ],
    ),
  );
}

/// The learner's sentence as it is right, with the tutor's voice for it, and
/// once they have said it their own take before that, in a place kept for it.
class _SentenceCard extends StatelessWidget {
  const _SentenceCard({
    super.key,
    required this.sentence,
    this.onModel,
    this.onTake,
  });

  final String sentence;
  final VoidCallback? onModel;
  final VoidCallback? onTake;

  @override
  Widget build(BuildContext context) => ComesIn(
    child: NotebookCard(
      child: Row(
        children: [
          Expanded(
            child: GermanText(sentence, style: context.text.titleMedium),
          ),
          SizedBox.square(
            dimension: OrbSize.minTapTarget,
            child: switch (onTake) {
              final take? => TakeButton(
                key: const ValueKey('say-again-take'),
                icon: Icons.play_arrow_rounded,
                label: ProbeScreen.hearMine,
                onPressed: take,
              ),
              null => null,
            },
          ),
          TakeButton(
            key: const ValueKey('say-again-model'),
            icon: Icons.volume_up_rounded,
            label: ProbeScreen.hearModel,
            onPressed: onModel,
          ),
        ],
      ),
    ),
  );
}
