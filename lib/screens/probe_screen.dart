import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../course/probe.dart';
import '../course/probe_audio.dart';
import '../course/speech_model.dart';
import '../course/unit_clips.dart';
import '../course/unit_sound.dart';
import '../live/mic_check.dart';
import '../live/voice_clip.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/answer_chip.dart';
import '../widgets/continue_button.dart';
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
/// on, a tap on the orb says it again. That is the way without recognition,
/// always there. Where a recogniser is ready on the phone
/// ([recognizer]) the words it heard light up in the line: with most of the
/// content words there a ring of light and the tutor's encouraging look,
/// otherwise the reassuring look and "Nochmal?". Never a score, nothing
/// red, no "falsch". The learner's takes never leave the phone and are
/// deleted when the scene ends.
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
    this.recognizer = const NoRecognizer(),
    this.offer,
    this.voice,
  });

  /// Recognition offered once ("Mithören lassen?"); null: not offered.
  final RecognitionOffer? offer;

  static const offerTitle = 'Mithören lassen?';
  static String offerLine(String size) =>
      'Dann zeigt die App, welche Wörter sie verstanden hat. Dafür lädt sie '
      'einmal ein Sprachmodell ($size, am besten im WLAN). Die Aufnahmen '
      'bleiben auf dem Handy.';
  static const offerYes = 'Ja, laden';
  static const offerNo = 'Nein, danke';
  static const loading = 'Das Sprachmodell wird geladen …';
  static const checking = 'Einen Moment …';
  static const checkingEn = 'One moment …';

  // The same for A0–A1, small under the German.
  static const offerTitleEn = 'Let the app listen along?';
  static String offerLineEn(String size) =>
      'It then shows which words it understood. For that it downloads a '
      'speech model once ($size, best on Wi-Fi). Your recordings stay on '
      'the phone.';
  static const offerYesEn = 'Yes, download';
  static const offerNoEn = 'No, thanks';
  static const loadingEn = 'The speech model is downloading …';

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

  /// Checks what was said; [NoRecognizer]: the learner rates their take.
  final LineRecognizer recognizer;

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

  /// The recogniser unsure of a take: the gentle "once more?".
  static const againAsk = 'Nochmal?';
  static const againAskEn = 'Once more?';

  /// A take is in, and fits: on to the next line.
  static const fits = 'Passt';

  /// The two small round buttons on the learner's card.
  static const hearMine = 'Mein Satz anhören';
  static const hearModel = 'Vorbild anhören';

  /// Between the card and the orb, the orb and its line, the line and
  /// "Passt": more air than before; where large text needs the room (as the
  /// words' grid goes to one column), a little less, so the card stays in
  /// view.
  static ({double cardToOrb, double orbToLine, double lineToFits}) airFor(
    TextScaler scaler,
  ) => scaler.scale(16) > 16 * 1.3
      ? (cardToOrb: Space.md, orbToLine: Space.sm, lineToFits: Space.sm)
      : (cardToOrb: Space.lg, orbToLine: Space.sm, lineToFits: Space.md);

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
    (againAsk, againAskEn),
    (checking, checkingEn),
    (nothingHeard, nothingHeardEn),
  ];

  /// A pause this long after the learner spoke ends their take.
  static const pause = Duration(milliseconds: 1200);

  /// The longest take, and how long the orb waits for a first sound.
  static const longest = Duration(seconds: 15);
  static const waitsFor = Duration(seconds: 8);

  /// Mic loudness (RMS) from which it counts as speech.
  static const speech = 0.035;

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
  Duration _quiet = Duration.zero,
      _spoken = Duration.zero,
      _heardFor = Duration.zero;
  Take? _take;
  bool _checking = false;
  LineMatch? _match;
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
    widget.offer?.addListener(_offerChanged);
    unawaited(_prepare());
  }

  void _offerChanged() {
    if (!mounted) return;
    setState(() {});
    // Answered before the scene: it starts.
    if (_ready && !_begun && !(widget.offer?.asks ?? false)) {
      unawaited(_begin());
    }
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
    // Recognition is offered once, before the scene, on its own.
    await widget.offer?.load();
    if (!mounted || (widget.offer?.asks ?? false)) return;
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
    _match = null;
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
      _quiet = _spoken = _heardFor = Duration.zero;
      setState(() {
        _run.recording();
        _note = null;
        _mood = TutorMood.attentive;
      });
      _limit = Timer(ProbeScreen.longest, () => unawaited(_endTake()));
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
    _micLevel.value = ((chunk.rms - 0.01) * 8).clamp(0.0, 1.0);
    _heardFor += chunk.length;
    if (chunk.rms >= ProbeScreen.speech) {
      _spoken += chunk.length;
      _quiet = Duration.zero;
    } else {
      _quiet += chunk.length;
    }
    final paused =
        _spoken > const Duration(milliseconds: 250) &&
        _quiet >= ProbeScreen.pause;
    final nothing =
        _spoken == Duration.zero && _heardFor >= ProbeScreen.waitsFor;
    if (paused || nothing) unawaited(_endTake());
  }

  Future<void> _endTake() async {
    if (_run.step != ProbeStep.recording) return;
    _limit?.cancel();
    final mic = _mic;
    _mic = null;
    unawaited(mic?.cancel());
    _micLevel.value = 0;
    final heard = _spoken > const Duration(milliseconds: 250);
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
    if (take != null) await _check(take);
  }

  /// With a recogniser: the words it heard light up in the line; with most
  /// of the content words there, a ring of light and the encouraging look,
  /// otherwise the reassuring look and "Nochmal?". Never blocks: without an
  /// answer the learner rates their take, as always.
  Future<void> _check(Take take) async {
    final line = _run.line;
    final recognizer = widget.recognizer;
    if (line == null || !await recognizer.available()) return;
    final turn = _turn;
    if (!mounted) return;
    setState(() => _checking = true);
    final heard = await recognizer.hear(take.hear, expected: line.de);
    if (!mounted || turn != _turn || _run.step != ProbeStep.check) return;
    setState(() {
      _checking = false;
      if (heard == null || heard.isEmpty) return;
      final match = _match = LineMatch(line.de, heard);
      if (match.mostly) {
        _mood = TutorMood.encouraging;
        unawaited(_light.forward(from: 0));
        unawaited(HapticFeedback.lightImpact());
      } else {
        _mood = TutorMood.reassuring;
      }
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
    unawaited(widget.recognizer.release());
    widget.offer?.removeListener(_offerChanged);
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
  /// or what happened (nothing heard, no microphone, the recogniser's
  /// "Nochmal?", its moment).
  (String, String) get _quietLine {
    final note = _note;
    return switch (_run.step) {
      ProbeStep.recording => (ProbeScreen.tapToStop, ProbeScreen.tapToStopEn),
      ProbeStep.check when _checking => (
        ProbeScreen.checking,
        ProbeScreen.checkingEn,
      ),
      ProbeStep.check when _take == null && note != null => note,
      ProbeStep.check when _match != null && !_match!.mostly => (
        ProbeScreen.againAsk,
        ProbeScreen.againAskEn,
      ),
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
        top: _TopRow(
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
    final offer = widget.offer;
    if (!_begun && offer != null && offer.asks) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: _OfferCard(offer: offer, help: widget.help),
      );
    }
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
          room: _underOrb(context, constraints.maxWidth - 2 * Space.lg),
        ),
      ),
    );
  }

  /// The room under the orb, the same on every step of a line, so its card,
  /// the orb and "Passt" keep their places: the tallest of the quiet lines at
  /// this width and text size (with their English for A0–A1), then "Passt".
  double _underOrb(BuildContext context, double width) {
    final scaler = MediaQuery.textScalerOf(context);
    double height(String text, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: width);
      final h = painter.height;
      painter.dispose();
      return h;
    }

    var line = 0.0;
    for (final (de, en) in ProbeScreen.quietLines) {
      line = math.max(
        line,
        height(de, context.text.bodyMedium) +
            (widget.help ? height(en, context.text.bodySmall) : 0),
      );
    }
    return line.ceilToDouble() +
        ProbeScreen.airFor(scaler).lineToFits +
        ContinueButton.height;
  }

  Widget _scene(
    BuildContext context,
    ProbeLine line,
    ProbeStep step, {
    required double room,
  }) {
    final air = ProbeScreen.airFor(MediaQuery.textScalerOf(context));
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
              match: _match,
              light: _light,
              onModel: step == ProbeStep.recording ? null : _playModel,
              onTake: step == ProbeStep.check && _take != null
                  ? () => unawaited(_playTake())
                  : null,
            ),
          ],
          SizedBox(height: air.cardToOrb),
          if (!line.partner) ...[
            if (widget.offer?.downloading ?? false)
              _Quiet(
                ProbeScreen.loading,
                english: widget.help ? ProbeScreen.loadingEn : null,
              ),
            _RingOfLight(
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
            _underTheOrb(context, step, room),
          ],
        ],
      ),
    );
  }

  /// Under the orb: its one quiet line, then, once a take is in, "Passt"
  /// alone, the one main button. The same room on every step (more only for
  /// the note without a microphone).
  Widget _underTheOrb(BuildContext context, ProbeStep step, double room) {
    final (de, en) = _quietLine;
    final fits = step == ProbeStep.check && !_checking;
    final air = ProbeScreen.airFor(MediaQuery.textScalerOf(context));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: room - air.lineToFits - ContinueButton.height,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GermanText(
                de,
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              if (widget.help) HelpLine(en, textAlign: TextAlign.center),
            ],
          ),
        ),
        SizedBox(height: air.lineToFits),
        SizedBox(
          height: ContinueButton.height,
          child: fits
              ? ContinueButton(text: ProbeScreen.fits, onPressed: _fits)
              : null,
        ),
      ],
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

/// The chip that says who the tutor plays, and the way out.
class _TopRow extends StatelessWidget {
  const _TopRow({required this.chip, required this.onClose});

  final String chip;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.sm + 4,
                  vertical: Space.xs + 2,
                ),
                decoration: ShapeDecoration(
                  color: glass.fill,
                  shape: StadiumBorder(
                    side: BorderSide(color: glass.edge, width: glass.edgeWidth),
                  ),
                ),
                child: GermanText(
                  chip,
                  maxLines: 1,
                  style: context.text.labelLarge,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Schließen',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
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
  Widget build(BuildContext context) => _ComeIn(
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
            final air = ProbeScreen.airFor(MediaQuery.textScalerOf(context));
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
    return _ComeIn(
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
/// sign) before it, in a place kept for it from the start; with a
/// recogniser, the words it heard lit, and a ring of light when most of them
/// were.
class _LearnerCard extends StatelessWidget {
  const _LearnerCard({
    required this.line,
    required this.help,
    required this.helpLines,
    required this.light,
    this.whole = false,
    this.match,
    this.onModel,
    this.onTake,
  });

  /// The whole line shows, whatever their help (they have said it).
  final bool whole;

  final ProbeLine line;
  final ProbeHelp help;
  final bool helpLines;
  final LineMatch? match;
  final Animation<double> light;

  /// The model; null while the mic is open.
  final VoidCallback? onModel;

  /// Their take, beside the model; null: none (yet).
  final VoidCallback? onTake;

  @override
  Widget build(BuildContext context) {
    final shown = whole ? line.de : line.shownAt(help);
    final english =
        line.englishAt(help) || (helpLines && help != ProbeHelp.gaps);
    return _ComeIn(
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
                      child: _Lit(text: shown, match: match),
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
                final take? => _RoundButton(
                  key: const ValueKey('probe-take'),
                  icon: Icons.play_arrow_rounded,
                  label: ProbeScreen.hearMine,
                  onPressed: take,
                ),
                null => null,
              },
            ),
            _RoundButton(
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

/// A line with the words a recogniser heard lit (in the success colour,
/// never anything red for the rest).
class _Lit extends StatelessWidget {
  const _Lit({required this.text, this.match});

  final String text;
  final LineMatch? match;

  @override
  Widget build(BuildContext context) {
    final style = context.text.titleMedium;
    final m = match;
    if (m == null) return Text(text, style: style);
    final heard = {
      for (final (w, on) in m.words)
        if (on) w,
    };
    return Text.rich(
      TextSpan(
        children: [
          for (final part in text.split(' ')) ...[
            TextSpan(
              text: part,
              style:
                  heard.contains(
                    part.replaceAll(
                      RegExp(r'[^\p{L}\p{N}]', unicode: true),
                      '',
                    ),
                  )
                  ? style?.copyWith(color: context.tutorColors.success)
                  : style,
            ),
            const TextSpan(text: ' '),
          ],
        ],
      ),
    );
  }
}

/// A small round button on the learner's card (their take, the model): a
/// round piece of the cards' glass with a hairline, as the listening steps'
/// speaker, a finger's size to tap.
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  static const side = 40.0;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    final on = onPressed != null;
    return Semantics(
      button: true,
      enabled: on,
      attributedLabel: german(label),
      onTap: onPressed,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onPressed == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onPressed!();
              },
        child: SizedBox.square(
          dimension: OrbSize.minTapTarget,
          child: Center(
            child: AnimatedOpacity(
              opacity: on ? 1 : 0.4,
              duration: context.motion(AppMotion.quick),
              child: Container(
                width: side,
                height: side,
                decoration: ShapeDecoration(
                  color: glass.fill,
                  shape: CircleBorder(
                    side: BorderSide(color: glass.edge, width: glass.edgeWidth),
                  ),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Comes in from a little below with the one settling curve (at once with
/// reduce motion): each new line of the scene.
class _ComeIn extends StatelessWidget {
  const _ComeIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.enter,
      curve: AppMotion.settle,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// A quiet line of the scene's own (loading, checking): no spinner.
class _Quiet extends StatelessWidget {
  const _Quiet(this.text, {this.english});

  final String text;

  /// Its English (A0–A1); null: none.
  final String? english;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.xs),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GermanText(
          text,
          textAlign: TextAlign.center,
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        if (english case final english?)
          HelpLine(english, textAlign: TextAlign.center),
      ],
    ),
  );
}

/// "Mithören lassen?": recognition offered once, in plain words, before
/// its first use: what it does, what it loads, and that the takes stay on
/// the phone.
class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer, required this.help});

  final RecognitionOffer offer;

  /// English under the German (A0–A1): nobody should have to guess what is
  /// downloaded, and where their voice goes.
  final bool help;

  Widget _answer(String de, String en, VoidCallback onPressed) => TextButton(
    onPressed: onPressed,
    child: Semantics(
      attributedLabel: german(de),
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [Text(de), if (help) HelpLine(en)],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    physics: const ClampingScrollPhysics(),
    padding: const EdgeInsets.only(bottom: Space.sm),
    child: NotebookCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GermanText(
            ProbeScreen.offerTitle,
            style: context.text.titleMedium?.copyWith(
              color: context.colors.onSurface,
            ),
          ),
          if (help) const HelpLine(ProbeScreen.offerTitleEn),
          const SizedBox(height: Space.xs),
          GermanText(
            ProbeScreen.offerLine(offer.size),
            style: context.text.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          if (help) ...[
            const SizedBox(height: 2),
            HelpLine(ProbeScreen.offerLineEn(offer.size)),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              alignment: WrapAlignment.end,
              children: [
                _answer(
                  ProbeScreen.offerNo,
                  ProbeScreen.offerNoEn,
                  () => unawaited(offer.decline()),
                ),
                _answer(
                  ProbeScreen.offerYes,
                  ProbeScreen.offerYesEn,
                  () => unawaited(offer.accept()),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// A ring of light that leaves the orb once, when most of a line was
/// heard (never with reduce motion: nothing then).
class _RingOfLight extends StatelessWidget {
  const _RingOfLight({required this.light, required this.child});

  final Animation<double> light;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    final color = context.tutorColors.success;
    return AnimatedBuilder(
      animation: light,
      child: child,
      builder: (context, child) {
        final t = light.value;
        final on = light.isAnimating && t < 1;
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            if (on)
              IgnorePointer(
                child: Container(
                  width: OrbSize.diameter * (1 + 0.6 * t),
                  height: OrbSize.diameter * (1 + 0.6 * t),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color.withValues(alpha: 0.6 * (1 - t)),
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            child!,
          ],
        );
      },
    );
  }
}
