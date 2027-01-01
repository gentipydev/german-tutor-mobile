import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../course/probe_audio.dart';
import '../course/unit_sound.dart';
import '../live/mic_check.dart';
import '../screens/probe_screen.dart';
import '../theme/app_tokens.dart';
import '../widgets/course/take_parts.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/spoken_language.dart';
import '../widgets/topics/hear_views.dart';
import '../widgets/tutor_orb.dart';
import 'appointment.dart';
import 'appointment_parts.dart';
import 'appointment_sound.dart';
import 'appointments_words.dart';

/// One thing to practise aloud: a question people there ask, with two good
/// answers to it, or (without [answers]) one of the learner's own sentences.
@immutable
class Aloud {
  const Aloud(this.said, {this.answers = const []});

  Aloud.asked(OfficeQuestion q) : this(q.said, answers: q.answers);

  final Said said;
  final List<Both> answers;

  bool get asks => answers.isNotEmpty;
}

/// "Antworten üben": the questions one after the other. The learner hears one,
/// says an answer, hears themselves, and then reads how one can answer. "Passt"
/// goes on. Nothing checks or counts what they said: there are many right answers.
/// The same with their own three sentences: hear it, say it, compare.
///
/// No tutor is there, and no minute is used. What they say never leaves the phone
/// and is deleted when this goes. Where a question has no recording it is read;
/// without a microphone, or for who doesn't want to speak now, the answers open
/// all the same.
class SayAloud extends StatefulWidget {
  const SayAloud({
    super.key,
    required this.all,
    required this.help,
    required this.onAt,
    required this.onDone,
    this.recorder,
    this.player,
  });

  final List<Aloud> all;

  /// A0 and A1: English under the German, and a question's text at once.
  final bool help;

  /// The one with this place among [all] is on.
  final ValueChanged<int> onAt;

  /// All are done.
  final VoidCallback onDone;

  /// What records their takes, and plays them; null: the device's.
  final TakeRecorder Function()? recorder;
  final TakePlayer Function()? player;

  /// How fast "Langsamer" plays.
  static const slowly = 0.75;

  /// The lines that stand under the orb, for the room they need.
  static final _quietLines = [
    for (final line in [AppointmentWords.noMic, AppointmentWords.noMicSentence])
      (line.de, line.en),
    (ProbeScreen.tapToSpeak, ProbeScreen.tapToSpeakEn),
    (ProbeScreen.tapToStop, ProbeScreen.tapToStopEn),
    (ProbeScreen.sayAgain, ProbeScreen.sayAgainEn),
    (ProbeScreen.nothingHeard, ProbeScreen.nothingHeardEn),
  ];

  @override
  State<SayAloud> createState() => _SayAloudState();
}

class _SayAloudState extends State<SayAloud>
    with SingleTickerProviderStateMixin {
  late final TakeRecorder _recorder =
      widget.recorder?.call() ?? PcmTakeRecorder();
  late final TakePlayer _player = widget.player?.call() ?? DeviceTakePlayer();
  final _sound = UnitSound.current;
  final _micLevel = ValueNotifier<double>(0);
  final _ear = TakeEar();

  int _index = 0;
  bool _recording = false;

  /// Its text can be read, and how one can answer.
  late bool _read = _readAtOnce, _open = false;
  Take? _take;
  (String, String)? _note;

  StreamSubscription<MicChunk>? _mic;
  Timer? _limit;
  bool _ending = false;

  /// What plays or waits by itself belongs to one turn; a tap begins another.
  int _turn = 0;

  /// The turn the mic was last opened for.
  int _micTurn = 0;

  late final _light = AnimationController(
    vsync: this,
    duration: AppMotion.ring,
  );

  Aloud get _one => widget.all[_index];
  AppointmentClip? get _clip => AppointmentClips.current.of(_one.said);

  /// From A2 on a question is heard first, and its text comes on asking.
  bool get _readAtOnce => widget.help || !_one.asks || _clip == null;

  @override
  void initState() {
    super.initState();
    unawaited(_begin());
  }

  @override
  void dispose() {
    _turn++;
    _limit?.cancel();
    unawaited(_mic?.cancel());
    // Nothing recorded stays.
    unawaited(_recorder.discard());
    unawaited(_player.dispose());
    unawaited(_sound.stop());
    _micLevel.dispose();
    _light.dispose();
    super.dispose();
  }

  bool _on(int turn) => mounted && turn == _turn;

  // ---- What is heard ------------------------------------------------------------

  /// It is said by itself, once the page is there. (Not over a screen reader, which
  /// reads the page then.)
  Future<void> _begin() async {
    final turn = ++_turn;
    await Future<void>.delayed(AppMotion.enter);
    if (!mounted || turn != _turn) return;
    if (!MediaQuery.accessibleNavigationOf(context)) await _say();
  }

  Future<void> _say({bool slowly = false}) async {
    final clip = _clip;
    if (clip == null) return;
    await _sound.play(clip, speed: slowly ? SayAloud.slowly : 1);
  }

  /// A tap on the speaker, or on "Langsamer"; while it plays, the speaker stops it.
  Future<void> _hear({bool slowly = false}) async {
    final turn = ++_turn, plays = _sound.playing.value == _clip;
    await _quiet();
    if (_on(turn) && (slowly || !plays)) await _say(slowly: slowly);
  }

  Future<void> _hearTake() async {
    final take = _take, turn = ++_turn;
    await _quiet();
    if (_on(turn) && take != null) await _player.play(take.play);
  }

  Future<void> _quiet() async {
    await _sound.stop();
    await _player.stop();
  }

  /// Their take, and then what to compare it with: the answers, or the sentence as
  /// it is said.
  Future<void> _hearBack() async {
    const pause = Duration(milliseconds: 300);
    final turn = ++_turn;
    await Future<void>.delayed(pause);
    if (!_on(turn)) return;
    if (_take case final take?) await _player.play(take.play);
    if (!_on(turn)) return;
    if (_one.asks) return _show();
    await Future<void>.delayed(pause);
    if (_on(turn)) await _say();
  }

  /// How one can answer, and with it what was asked.
  void _show() => setState(() => _open = _read = true);

  // ---- The orb: the microphone ----------------------------------------------------

  Future<void> _record() async {
    final turn = _micTurn = ++_turn;
    await _quiet();
    if (!_on(turn)) return;
    try {
      final stream = await _recorder.start();
      if (!_on(turn)) {
        // Left meanwhile, or something else was tapped: the mic closes again, unless
        // a second tap on the orb has it.
        if (!mounted) {
          await _recorder.discard();
        } else if (turn == _micTurn) {
          await _recorder.stop();
        }
        return;
      }
      unawaited(HapticFeedback.lightImpact());
      _ear.reset();
      setState(() {
        _recording = true;
        _take = null;
        _note = null;
      });
      _limit = Timer(TakeEar.longest, () => unawaited(_endTake()));
      _mic = stream.listen((chunk) {
        _micLevel.value = TakeEar.levelOf(chunk);
        if (_ear.hear(chunk)) unawaited(_endTake());
      }, onDone: () => unawaited(_endTake()));
    } catch (e) {
      // No mic (not allowed, or taken): they say it aloud without a take.
      debugPrint('SayAloud: the mic did not open: $e');
      if (!_on(turn)) return;
      final note = _one.asks
          ? AppointmentWords.noMic
          : AppointmentWords.noMicSentence;
      _note = (note.de, note.en);
      _show();
    }
  }

  Future<void> _endTake() async {
    if (!_recording || _ending) return;
    _ending = true;
    _limit?.cancel();
    final mic = _mic;
    _mic = null;
    unawaited(mic?.cancel());
    _micLevel.value = 0;
    final heard = _ear.heard;
    final take = await _recorder.stop();
    _ending = false;
    // (Left while it was being written: it goes, too.)
    if (!mounted) return _recorder.discard();
    setState(() {
      _recording = false;
      if (heard) {
        _take = take;
        _open |= !_one.asks;
      } else {
        _note = (ProbeScreen.nothingHeard, ProbeScreen.nothingHeardEn);
      }
    });
    if (heard) await _hearBack();
  }

  /// "Passt": the next one.
  Future<void> _fits() async {
    final turn = ++_turn;
    unawaited(_light.forward(from: 0));
    await _quiet();
    if (!_on(turn)) return;
    if (_index == widget.all.length - 1) return widget.onDone();
    setState(() {
      _index++;
      _read = _readAtOnce;
      _open = false;
      _take = _note = null;
    });
    widget.onAt(_index);
    await _begin();
  }

  // ---- The page -------------------------------------------------------------------

  (String, String) get _line => _recording
      ? (ProbeScreen.tapToStop, ProbeScreen.tapToStopEn)
      : _note ??
            (_take == null
                ? (ProbeScreen.tapToSpeak, ProbeScreen.tapToSpeakEn)
                : (ProbeScreen.sayAgain, ProbeScreen.sayAgainEn));

  @override
  Widget build(BuildContext context) {
    final air = TakeAir.of(MediaQuery.textScalerOf(context));
    final below = Space.md + MediaQuery.paddingOf(context).bottom;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, below),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight - below),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _words(context),
              Padding(
                padding: EdgeInsets.only(top: air.cardToOrb),
                child: Column(
                  children: [
                    RingOfLight(
                      light: _light,
                      child: TutorOrb(
                        state: _recording
                            ? OrbState.recording
                            : OrbState.inviting,
                        attributedLabel: german(
                          _recording ? ProbeScreen.recordingLabel : _line.$1,
                        ),
                        onTap: () =>
                            unawaited(_recording ? _endTake() : _record()),
                        level: _micLevel,
                      ),
                    ),
                    SizedBox(height: air.orbToLine),
                    TakeFoot(
                      line: _line,
                      help: widget.help,
                      room: TakeFoot.roomFor(
                        context,
                        constraints.maxWidth - 2 * Space.lg,
                        lines: SayAloud._quietLines,
                        help: widget.help,
                      ),
                      button: _open && !_recording ? ProbeScreen.fits : null,
                      onButton: () => unawaited(_fits()),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _words(BuildContext context) => Column(
    key: ValueKey(_index),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ComesIn(child: _card(context)),
      if (_take != null)
        Padding(
          padding: const EdgeInsets.only(left: Space.md, top: Space.sm),
          child: Row(
            children: [
              Expanded(
                child: BothLines(AppointmentWords.yourTake, help: widget.help),
              ),
              TakeButton(
                key: const ValueKey('say-aloud-take'),
                icon: Icons.play_arrow_rounded,
                label: AppointmentWords.hearTake,
                onPressed: () => unawaited(_hearTake()),
              ),
              const SizedBox(width: Space.sm),
            ],
          ),
        ),
      if (_one.asks)
        if (_open)
          ComesIn(child: _answers(context))
        else
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: QuietButton(
              AppointmentWords.showAnswers,
              help: widget.help,
              onPressed: _show,
            ),
          ),
    ],
  );

  /// The question or the sentence, with its speaker. While the mic is open nothing
  /// plays.
  Widget _card(BuildContext context) {
    final clip = _clip;
    return NotebookCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _read
                    ? BothLines(_one.said.text, help: widget.help, large: true)
                    : Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: QuietButton(
                          AppointmentWords.showText,
                          help: widget.help,
                          onPressed: () => setState(() => _read = true),
                        ),
                      ),
              ),
              if (clip != null)
                IgnorePointer(
                  ignoring: _recording,
                  child: ValueListenableBuilder(
                    valueListenable: _sound.playing,
                    builder: (context, playing, _) => HearButton(
                      size: SayIt.side,
                      playing: playing == clip,
                      onTap: () => unawaited(_hear()),
                    ),
                  ),
                ),
            ],
          ),
          if (clip != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: QuietButton(
                AppointmentWords.slower,
                help: widget.help,
                onPressed: _recording
                    ? null
                    : () => unawaited(_hear(slowly: true)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _answers(BuildContext context) => Semantics(
    liveRegion: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          AppointmentWords.canAnswer.de,
          help: widget.help ? AppointmentWords.canAnswer.en : null,
        ),
        for (final answer in _one.answers)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: NotebookCard(child: BothLines(answer, help: widget.help)),
          ),
      ],
    ),
  );
}
