import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

import '../auth/auth_service.dart';
import '../config/env.dart';
import '../widgets/tutor_character.dart';
import 'audio_route.dart';
import 'call_reporter.dart';
import 'call_request.dart';
import 'call_turn.dart';
import 'expression_director.dart';
import 'gpt_live_client.dart';
import 'mic_gate.dart';
import 'prosody_tracker.dart';
import 'screen_awake.dart';
import 'text_cues.dart';
import 'viseme_estimator.dart';
import 'voice_analyzer.dart';
import 'voice_playback.dart';

enum LiveStatus { offline, connecting, live, error }

/// Why a conversation couldn't start ([LiveTutorSession.problem]).
enum LiveProblem {
  /// The learner hasn't allowed the microphone.
  microphone,

  /// There's no sign-in to send, or the backend didn't accept it.
  signIn,

  /// The backend didn't answer: it's down, or the phone is offline.
  unreachable,
}

/// Makes the connection to the backend's live relay (`GptLiveClient`).
typedef LiveClientMaker = GptLiveClient Function({
  required String token,
  String? tutor,
  String? topic,
});

/// Voice activity on the learner's mic: adaptive noise floor, quick start,
/// slower end, so short pauses inside a sentence don't end it.
class MicVad {
  static const startAfter = Duration(milliseconds: 90);
  static const endAfter = Duration(milliseconds: 450);

  double _floor = 0.004;
  bool _speaking = false;
  Duration _above = Duration.zero;
  Duration _below = Duration.zero;
  double level = 0;

  bool get speaking => _speaking;

  /// Threshold the RMS must pass to count as speech.
  double get threshold => math.max(_floor * 3.5, 0.01);

  /// Feeds one chunk's RMS lasting [dt]; returns whether speaking changed.
  bool add(double rms, Duration dt) {
    final s = dt.inMicroseconds / 1e6;
    // The floor falls fast to quiet and rises slowly: under speech so slowly
    // that a long sentence never becomes the room's own noise.
    final tau = rms < _floor
        ? 0.3
        : _speaking
        ? 20.0
        : 6.0;
    _floor += (rms - _floor) * (1 - math.exp(-s / tau));
    _floor = _floor.clamp(0.0005, 0.05);
    level = (rms / (threshold * 4)).clamp(0.0, 1.0);
    final loud = rms > threshold;
    if (loud) {
      _above += dt;
      _below = Duration.zero;
    } else {
      _below += dt;
      _above = Duration.zero;
    }
    final was = _speaking;
    if (!_speaking && _above >= startAfter) _speaking = true;
    if (_speaking && _below >= endAfter) _speaking = false;
    return was != _speaking;
  }

  void reset() {
    _speaking = false;
    _above = _below = Duration.zero;
  }
}

/// One live conversation with GPT-Live, and everything the face derives
/// from it:
///
/// - **How he says it:** the tutor's played audio → loudness (jaw), a
///   spectral viseme guess (mouth shape, ahead of the sound), talking
///   on/off, and prosody cues (lively, rising, stressed).
/// - **What he says:** his transcript → moods and gestures, timed to the
///   moment that part of the voice is heard.
/// - **What the learner does:** mic voice activity (listening, thinking,
///   listening nods) and their transcript (empathy cues).
///
/// All of it goes through [director], which arbitrates and rate-limits.
class LiveTutorSession extends ChangeNotifier {
  LiveTutorSession({
    required this.lipSync,
    required this.director,
    this.tutor,
    VowelBands vowels = const VowelBands(),
    Future<String?> Function()? accessToken,
    this._beforeConnect,
    @visibleForTesting this.openMic,
    @visibleForTesting LiveClientMaker? client,
    @visibleForTesting VoicePlayback Function()? playback,
    @visibleForTesting this.headphones = AudioRoute.headphones,
    @visibleForTesting this.tutorWithin = const Duration(seconds: 15),
    @visibleForTesting this.quietMost = const Duration(seconds: 4),
    @visibleForTesting this.micQuietMost = const Duration(seconds: 3),
    @visibleForTesting this.tryFor = const Duration(seconds: 5),
    @visibleForTesting Stopwatch Function() stopwatch = Stopwatch.new,
  }) : _loopClock = stopwatch(),
       _report = CallReporter(stopwatch()),
       _visemes = VisemeEstimator(vowels: vowels),
       _accessToken = accessToken ?? AuthService.instance.accessToken,
       _makeClient = client ?? GptLiveClient.new,
       _makePlayback = playback ?? (() => VoicePlayback(sampleRate: _rate));

  /// Checks only: where the learner's voice comes from (mono PCM16 at 24
  /// kHz), in place of the device's microphone; null opens the microphone.
  @visibleForTesting
  final Future<Stream<Uint8List>> Function()? openMic;

  /// Whether the learner wears headphones now, asked every second: they may
  /// put them in or take them out in the middle of a call.
  final Future<bool> Function() headphones;
  Timer? _routeTimer;

  /// How long the tutor may take to come on the line once the backend has
  /// answered.
  final Duration tutorWithin;

  /// The connection broke in the middle of the call, which goes on at the
  /// backend for a while: the phone is on its way back to it.
  bool reconnecting = false;

  /// A running call this quiet has lost its connection, though nobody said
  /// so: a phone that leaves the Wi-Fi is often told nothing.
  final Duration quietMost;

  /// A microphone gives something ten times a second, also in a silent room.
  /// One this quiet has been stopped (iOS does that when the learner was in
  /// another app, and doesn't start it again), so it is opened again.
  final Duration micQuietMost;
  Duration _micAt = Duration.zero;

  /// Counts the times it was opened or closed: one that has been closed while
  /// it was opening isn't listened to. [_micOpening] is the one on its way.
  int _micTurn = 0;
  int? _micOpening;

  /// The learner is in another app, or has locked the phone ([leave]).
  bool _left = false;

  /// Counts the ways back: only the last one goes on.
  int _returns = 0;

  /// How long one try to come back may take, and the pause before the next.
  final Duration tryFor;
  static const _nextTry = Duration(milliseconds: 400);

  /// Who teaches: the id the backend knows the tutor on screen by, so that
  /// the voice is always theirs. Null leaves it to the learner's profile.
  final String? tutor;

  /// What the next conversation is: about the topic the learner comes from in
  /// Themen ("Diskutier es live"), its Sprechzeit, a feature's own. The next
  /// [start] takes it (once); null: a free one.
  CallRequest? request;

  /// What this app can show in a call, by the feature's name, besides the next
  /// call ([onTutorCall]): the tutor promises nothing that isn't here. A
  /// feature adds its name once its part of the page is there.
  static const shows = {'help'}; // CallHelp

  /// What it understands besides, which is no feature the backend could switch on:
  /// whom the learner plays (`call.scene`), that a call can't begin because
  /// the backend doesn't have what it is about ([LiveRefused.play]), and B1's
  /// course with its rules, which the tutor may then speak of.
  static const understands = {'scene', 'no_play', 'course_b1'};

  /// Hears of the next call the learner and the tutor agree on; null: the
  /// app can't set one, and the tutor offers none.
  void Function(LiveTutorCall call)? onTutorCall;

  /// The running call's limits, as the backend said them before anything
  /// else ([LiveLimits]); null for a call without limits (and before it
  /// said). Kept once it ends, for the recap.
  LiveLimits? limits;

  /// Why the last call ended, when it wasn't the learner who ended it: what
  /// the backend said ("limit", "idle", "allowance"), or [dropped]. A calm
  /// ending; null while one runs.
  String? endedBy;

  /// [endedBy] when the connection went away in the middle of a call.
  static const dropped = 'dropped';

  /// [endedBy] when the learner was gone, in another app, for longer than the
  /// backend waits.
  static const left = 'left';

  /// Connecting takes unusually long: the page says so.
  bool takingLong = false;
  static const _longStart = Duration(seconds: 6);
  Timer? _longTimer, _startTimer;

  /// The backend didn't start the call ([LiveRefused]): the live minutes were
  /// used up, with what it said is left, or it didn't have what the call was to be
  /// about. Null otherwise.
  LiveRefused? refused;

  /// The share of the call's time still left, 1 to 0, for the fine ring
  /// around the orb: 1 for a call without limits, and while none runs.
  final timeLeft = ValueNotifier<double>(1);

  /// The words the call is teaching, as the backend finds them ([LiveWord]).
  Stream<LiveWord> get words => _words.stream;
  final _words = StreamController<LiveWord>.broadcast();

  /// What features have of their own in a call ([LiveOwn]), for the page that
  /// shows it. One may still come while the call ends.
  Stream<LiveOwn> get own => _own.stream;
  final _own = StreamController<LiveOwn>.broadcast();

  /// Tells the backend something of a feature's (`call.help`), while a call
  /// runs; nothing without one. On the way back to a call that lost its
  /// connection it is lost.
  void sendOwn(String type, [Map<String, Object?> data = const {}]) =>
      _client?.sendOwn(type, data);

  /// The backend is ending the call ([LiveCallEnd]): the learner's sound
  /// isn't sent any more, and what the tutor still says plays to its end.
  bool _ending = false;
  final _callClock = Stopwatch();

  /// The longest the last of his voice may play once the backend has
  /// ended a call.
  static const _drainFor = Duration(seconds: 4);

  /// Makes the connection to the backend (tests: a stand-in).
  final LiveClientMaker _makeClient;

  /// Makes the player of his live voice (tests: a stand-in).
  final VoicePlayback Function() _makePlayback;

  final TutorLipSync lipSync;
  final ExpressionDirector director;

  /// The signed-in learner's token for the backend; null when signed out.
  final Future<String?> Function() _accessToken;

  /// Runs before each connection, e.g. to finish saving the learner's
  /// onboarding answers: the backend builds the tutor's prompt from their
  /// profile as the session starts. If it fails, the session starts anyway.
  final Future<void> Function()? _beforeConnect;

  /// Slow voice level for the tutor's `AmbientGlow`.
  final glow = ValueNotifier<double>(0);

  /// The learner's voice, 0–1, for the orb: their mic level, smoothed, with
  /// the room's noise left out ([voiceShare]). 0 while muted, and while he
  /// talks and the mic is gated.
  final micLevel = ValueNotifier<double>(0);

  /// Mic level up to this is the room, not the learner.
  static const _roomLevel = 0.12;

  /// What [level], a raw mic level (0–1), says about the learner's voice.
  static double voiceShare(double level, {required bool muted}) =>
      muted ? 0 : ((level - _roomLevel) / (1 - _roomLevel)).clamp(0.0, 1.0);

  /// Mono PCM16 LE both ways; must match the backend's SAMPLE_RATE.
  static const _rate = 24000;

  static const _frameSamples = _rate ~/ 100;

  /// His voice under this is silence: GPT-Live's has a little noise.
  static const _audible = 0.003;

  static bool _isVoice(VoiceFrame f) => f.level > 0 && f.rms > _audible;

  /// How late he may be heard at most, once he has paused. What a stutter of
  /// the network held up comes all at once, and the player alone would keep
  /// him that late for the rest of the call.
  static const _lateMost = 0.4; // seconds

  /// Voice quiet for this long counts as him having stopped talking.
  static const _talkHangoverFrames = 50;

  LiveStatus _status = LiveStatus.offline;
  LiveStatus get status => _status;

  /// The screen stays on from connecting until the call is over, however it
  /// ends ([ScreenAwake]).
  set status(LiveStatus value) {
    _status = value;
    final calling = value == LiveStatus.connecting || value == LiveStatus.live;
    if (calling && !_disposed) {
      ScreenAwake.hold(this);
    } else {
      ScreenAwake.release(this);
    }
  }

  /// Why the last start failed, while [status] is [LiveStatus.error]; null
  /// otherwise. The details are only in the debug log, never on the page.
  LiveProblem? problem;

  /// What each of them says in their turn, or said in their last one: whole,
  /// only ever added to, until the first word of a new turn of theirs.
  String tutorCaption = '';
  String studentCaption = '';

  /// Whether the newest of these words are the learner's.
  bool learnerSaidLast = false;

  /// How often the learner has taken the word in this call.
  int learnerLines = 0;

  final _turns = CallTurns();

  /// Whose turn it is, for the page. Never the learner's once the backend is
  /// ending the call: nobody hears them any more.
  CallTurn get turn => switch (_turns.now) {
    CallTurn.learner when _ending => CallTurn.thinking,
    final turn => turn,
  };

  /// It is the learner's turn, and they have said nothing for a while: the
  /// page tells them that they may.
  bool get learnerWaits => _turns.waiting;

  bool muted = false;
  bool _muteUsed = false;
  num usageSeconds = 0;

  GptLiveClient? _client;
  StreamSubscription<LiveEvent>? _events;

  /// The microphone, made the first time a conversation needs it (never
  /// with a stand-in, [openMic]).
  AudioRecorder? _recorderMade;
  AudioRecorder get _recorder => _recorderMade ??= AudioRecorder();
  StreamSubscription<Uint8List>? _mic;
  VoicePlayback? _playback;

  // Tutor voice timeline (frames indexed from the stream start).
  final _analyzer = VoiceAnalyzer(sampleRate: _rate);
  final _frames = <VoiceFrame>[];
  int _frameBase = 0;
  int _nextFrame = 0;
  int _lastAudibleFrame = -1000000;
  int _heardTo = 0; // by the microphone ([_heardOfHim])
  final VisemeEstimator _visemes;
  final _prosody = ProsodyTracker();

  // Cues on the timeline: (sample index, action), in order.
  final _cues = <(int, VoidCallback)>[];

  final _tutorText = SentenceSplitter();
  final _studentText = SentenceSplitter();
  bool _earlyCueSent = false;

  Timer? _loop;

  /// The loop's clock (tests: one that jumps).
  final Stopwatch _loopClock;
  Duration _lastLoop = Duration.zero;
  Duration _lastStudentText = const Duration(days: -1);
  Duration _lastTutorText = const Duration(days: -1); // when it was shown
  Duration _studentQuietSince = Duration.zero;

  final _vad = MicVad();
  double _micRaw = 0;
  final _gate = MicGate();
  bool _dropOutput = false;

  /// After a tap: for how many samples nothing of what he was saying has come,
  /// no sound and no word. Null: no tap has stopped him.
  int? _quietSinceTap;
  bool _hisPause = false;
  int? _micOddByte;
  int? _outOddByte;
  bool _wasSpeaking = false;

  /// His next words begin a new turn: the learner has said something, or
  /// stopped him.
  bool _newTutorTurn = true;

  /// The learner's next words begin a new turn: he was heard since their last
  /// ones ([_heardSince]), and they have spoken up again. (Without that they
  /// are the last ones of the turn before, which can come once he has begun to
  /// answer.)
  bool _newStudentTurn = true;
  bool _heardSince = false;

  /// When the microphone last held the learner's voice, by the loop's clock.
  /// Their [_vad] alone can't say whether they speak now: while his voice is
  /// in the microphone it hears nothing, and stays as it was.
  Duration _learnerHeardAt = const Duration(days: -1);
  static const _learnerPauses = Duration(milliseconds: 550);
  bool _disposed = false;

  // Timing log (LIVE_TIMING_LOG): when his text arrives, and when each
  // answer's first frame is heard.
  bool _timingLog = false;
  int _answers = 0;
  int? _answerStart; // stream sample where the answer not yet heard begins
  DateTime? _answerArrived;
  int _lastSoundFrame = -1000000; // as it arrives, not as it's heard
  int _droppedSamples = 0;

  bool get tutorSpeaking => director.talking;

  // ---- Lifecycle ------------------------------------------------------

  /// Counts the calls: one that has been put away ([_teardown]) goes no
  /// further, wherever it was waiting.
  int _call = 0;

  /// Done once the last call's microphone and player are closed. The phone
  /// has one of each, so the next call waits for that.
  Future<void> _gone = Future.value();

  /// The player is being set up, and can't be closed before that is done.
  Future<void> _settingUp = Future.value();

  Future<void> start() async {
    if (status == LiveStatus.connecting || status == LiveStatus.live) return;
    final call = ++_call;
    status = LiveStatus.connecting;
    problem = null;
    _longTimer = Timer(_longStart, () {
      if (status != LiveStatus.connecting) return;
      takingLong = true;
      notifyListeners();
    });
    limits = null;
    endedBy = null;
    refused = null;
    _ending = reconnecting = false;
    // (Off, it was for the last call: nobody would think of it now.)
    muted = _muteUsed = false;
    timeLeft.value = 1;
    tutorCaption = studentCaption = '';
    learnerSaidLast = _heardSince = false;
    learnerLines = 0;
    _newTutorTurn = _newStudentTurn = true;
    _turns.reset();
    _report.begins();
    notifyListeners();
    try {
      await _gone;
      final allowed = openMic != null || await _recorder.hasPermission();
      if (call != _call) return;
      if (!allowed) {
        _fail(
          LiveProblem.microphone,
          'Microphone permission is needed to talk to the tutor.',
        );
        return;
      }
      _report.step('microphone');
      try {
        await _beforeConnect?.call();
      } catch (e) {
        debugPrint('LiveTutorSession: before connecting: $e');
      }
      final token = await _accessToken();
      if (call != _call) return;
      if (token == null) {
        _fail(
          LiveProblem.signIn,
          'Your sign-in has expired. Please sign in again.',
        );
        return;
      }
      _report.step('signIn');
      final playback = _playback = _makePlayback();
      await (_settingUp = playback.init());
      if (call != _call) return;
      _report.step('player');
      _resetTimeline();
      _timingLog = Env.liveTimingLog;

      final asked = request;
      request = null;
      final client = _makeClient(
        token: token,
        tutor: tutor,
        topic: asked?.topic,
      );
      client.uri = GptLiveClient.withRequest(
        client.uri,
        asked,
        can: {...shows, ...understands, if (onTutorCall != null) 'call'},
      );
      if (onTutorCall != null) client.uri = GptLiveClient.withCalls(client.uri);
      _client = client;
      _events = client.events.listen(_onEvent);
      await client.connect();
      if (call != _call) return;
      _report.step('server');
      _startTimer = Timer(tutorWithin, () {
        if (call != _call || status != LiveStatus.connecting) return;
        _fail(LiveProblem.unreachable, 'the tutor never came on the line');
        unawaited(_teardown());
      });
      // Start the mic after the player, so the recorder's playAndRecord
      // session (default-to-speaker) is the one in force.
      await _micOn();
      if (call != _call) return;
      _report.step('micOpen');
      unawaited(_askRoute());
      _routeTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => unawaited(_askRoute()),
      );
      _loopClock
        ..reset()
        ..start();
      _lastLoop = _micAt = _studentQuietSince = Duration.zero;
      // (By the last call's clock, these would be in the future.)
      _lastStudentText = _lastTutorText = _learnerHeardAt = const Duration(
        days: -1,
      );
      _loop = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
    } catch (e) {
      if (call != _call) return; // ended meanwhile
      _fail(
        GptLiveClient.refusedSignIn(e)
            ? LiveProblem.signIn
            : LiveProblem.unreachable,
        '${Env.backendUrl}: $e',
      );
      await _teardown();
    }
  }

  /// How the microphone is opened: after a phone call it goes on by itself,
  /// and without the headphones it goes on with the phone's own.
  @visibleForTesting
  static RecordConfig get micConfig => RecordConfig(
    encoder: AudioEncoder.pcm16bits,
    sampleRate: _rate,
    numChannels: 1,
    echoCancel: Env.echoCancel,
    noiseSuppress: Env.echoCancel,
    audioInterruption: AudioInterruptionMode.pauseResume,
    audioRouteChange: AudioRouteChangeMode.follow,
    iosConfig: const IosRecordConfig(
      categoryOptions: [
        IosAudioCategoryOption.defaultToSpeaker,
        IosAudioCategoryOption.allowBluetooth,
        IosAudioCategoryOption.allowBluetoothA2DP,
      ],
    ),
  );

  /// Opens the microphone, also one that has stopped.
  Future<void> _micOn() async {
    final turn = _micOpening = ++_micTurn;
    try {
      await _micStopped();
      if (turn != _micTurn) return;
      final stream =
          await openMic?.call() ?? await _recorder.startStream(micConfig);
      if (turn == _micTurn) _mic = stream.listen(_onMic);
    } finally {
      if (_micOpening == turn) _micOpening = null;
      _micAt = _loopClock.elapsed;
    }
  }

  Future<void> _micOff() {
    _micTurn++;
    return _micStopped();
  }

  Future<void> _micStopped() async {
    final mic = _mic;
    _mic = null;
    await mic?.cancel();
    final recorder = _recorderMade;
    // (One that is still opening answers once it has.)
    if (recorder != null && await recorder.isRecording()) await recorder.stop();
  }

  /// The microphone has stopped, the call hasn't: open it again. While
  /// something else has it (a phone call), that fails, and the next try comes
  /// after [micQuietMost].
  Future<void> _micAgain() async {
    debugPrint('LiveTutorSession: opening the microphone again');
    try {
      await _micOn();
    } catch (e) {
      debugPrint('LiveTutorSession: no microphone yet: $e');
    }
  }

  Future<void> stop() async {
    _callClock.stop();
    reconnecting = false;
    final done = _teardown();
    final call = _call;
    await done;
    if (call != _call) return;
    timeLeft.value = 1;
    status = LiveStatus.offline;
    notifyListeners();
  }

  /// Puts the call away. What belongs to it leaves the fields at once, so that
  /// nothing here touches the next call's.
  Future<void> _teardown() {
    _call++;
    _started();
    _report.ends();
    _left = false;
    _loop?.cancel();
    _loop = null;
    _routeTimer?.cancel();
    _events?.cancel().ignore();
    _events = null;
    final hungUp = _client?.dispose();
    _client = null;
    final playback = _playback;
    _playback = null;
    final before = _gone;
    return _gone = () async {
      await before;
      await _closed('the microphone', _micOff);
      await _closed('the player', () => _settingUp);
      await _closed('the player', () async => playback?.dispose());
      await _closed('the connection', () async => hungUp);
      if (_disposed) return;
      _vad.reset();
      _gate.reset();
      _micRaw = 0;
      lipSync.stop();
      glow.value = 0;
      micLevel.value = 0;
      director.reset();
    }();
  }

  /// Waits for [thing] to close. One that can't mustn't keep the learner in
  /// the call, or from the next one.
  static Future<void> _closed(
    String thing,
    Future<void> Function() close,
  ) async {
    try {
      await close();
    } catch (e) {
      debugPrint('LiveTutorSession: closing $thing: $e');
    }
  }

  /// The start couldn't be finished: the page says [why] in its own words,
  /// the [details] are for the debug log.
  void _fail(LiveProblem why, String details) {
    if (_disposed) return;
    debugPrint('LiveTutorSession: could not start (${why.name}): $details');
    _started();
    status = LiveStatus.error;
    problem = why;
    notifyListeners();
  }

  /// The start is over, one way or another: nothing waits for it any more.
  void _started() {
    _longTimer?.cancel();
    _startTimer?.cancel();
    takingLong = false;
  }

  void _resetTimeline() {
    _frames.clear();
    _frameBase = 0;
    _nextFrame = _heardTo = 0;
    _lastAudibleFrame = -1000000;
    _cues.clear();
    _visemes.reset();
    _prosody.reset();
    _analyzer.reset();
    _answers = _droppedSamples = 0;
    _answerStart = _answerArrived = null;
    _lastSoundFrame = -1000000;
    _dropOutput = false;
  }

  /// Nobody hears the learner any more, and he was cut off in his sentence.
  void _cutOff() {
    _vad.reset();
    _gate.learnerStopped();
    _dropOutput = false;
    _micRaw = 0;
    _tutorText.flush();
    _earlyCueSent = false;
    _newTutorTurn = true;
  }

  /// The learner leaves the app, or locks the phone. He doesn't talk on in
  /// their pocket, and nobody listens there: the call waits for them at the
  /// backend, as it does for a phone that has lost its connection, until they
  /// are [back]. One that hasn't begun, or that can't wait, is over.
  void leave() {
    final calling =
        status == LiveStatus.connecting || status == LiveStatus.live;
    if (!calling || _left) return;
    final client = _client;
    if (status == LiveStatus.connecting || !(client?.canComeBack ?? false)) {
      unawaited(stop());
      return;
    }
    _report.left();
    _left = reconnecting = true;
    _returns++;
    client!.letGo();
    _cutOff();
    unawaited(_playback?.flush());
    _afterFlush();
    unawaited(_closed('the microphone', _micOff));
    notifyListeners();
  }

  /// The learner is in the app again.
  void back() {
    if (!_left || _leftTooLong()) return;
    _left = reconnecting = false;
    _report.back();
    unawaited(_comeBack());
    unawaited(_micAgain());
  }

  /// Whether they were gone for longer than the backend waits: the call is
  /// over, then.
  bool _leftTooLong() {
    final client = _client;
    if (client != null && client.quietFor < client.waits) return false;
    _lost(left);
    return true;
  }

  /// The connection is gone, the call isn't: back to it, for as long as the
  /// backend waits.
  Future<void> _comeBack() async {
    final client = _client;
    if (client == null || reconnecting) return;
    reconnecting = true;
    final mine = ++_returns;
    bool still() => identical(_client, client) && mine == _returns;
    _cutOff();
    _report.stopped('line');
    notifyListeners();
    while (client.quietFor < client.waits && timeLeft.value > 0) {
      try {
        final token = await _accessToken().timeout(tryFor);
        if (!still()) return;
        if (token == null) break; // signed out
        await client.comeBack(token, within: tryFor);
        if (!still()) return;
        reconnecting = false;
        _lastAudibleFrame = -1000000;
        // (What was tapped just before may have been lost with the
        // connection.)
        if (_muteUsed) client.setMuted(muted);
        notifyListeners();
        return;
      } catch (e) {
        if (!still()) return;
        debugPrint('LiveTutorSession: not back yet: $e');
        if (GptLiveClient.callIsOver(e)) break;
        await Future<void>.delayed(_nextTry);
        if (!still()) return;
      }
    }
    _lost(dropped);
  }

  /// The connection is gone for good, for the reason [why]. A calm ending, and
  /// if the call's time has run out meanwhile, that one.
  void _lost(String why) {
    _callClock.stop();
    endedBy = timeLeft.value > 0 ? why : limits?.endsBy ?? why;
    timeLeft.value = 1;
    reconnecting = false;
    unawaited(_teardown());
    status = LiveStatus.offline;
    notifyListeners();
  }

  /// Mute the learner's mic (the model keeps going).
  void setMuted(bool value) {
    muted = value;
    _muteUsed = true;
    _client?.setMuted(value);
    notifyListeners();
  }

  /// Stop him talking now: a tap on the orb in his turn, also in a pause of
  /// his. What he says next is something new.
  Future<void> interrupt() async {
    if (!tutorSpeaking && turn != CallTurn.tutor) return;
    if (_timingLog) _timeFlush('tap');
    _dropOutput = _newTutorTurn = true;
    _quietSinceTap = 0;
    await _playback?.flush();
    _afterFlush();
    _report.stopped('tap');
    _client?.interrupt();
  }

  /// A tap stops him here at once, but GPT-Live may go on: once for 2.5 s,
  /// with a pause of 0.9 s in it. So what comes is still the same, until
  /// nothing has come for [_talksOn] (in an hour of calls he paused for that
  /// long six times), or the learner has spoken ([_onVad]).
  void _restAfterTap(int samples, {required bool silent}) {
    final quiet = _quietSinceTap;
    if (quiet == null) return;
    _quietSinceTap = silent ? quiet + samples : 0;
    if (!silent || _ms(quiet + samples) < _talksOn.inMilliseconds) return;
    _dropOutput = false;
    _quietSinceTap = null;
  }

  void lessonEvent(LessonEvent e) => director.lessonEvent(e);

  // ---- Server events --------------------------------------------------

  void _onEvent(LiveEvent e) {
    switch (e) {
      case LiveStarted():
        _started();
        _report.step('tutor');
        _turns.begins();
        status = LiveStatus.live;
        notifyListeners();
      case LiveAudio(:final pcm):
        if (_dropOutput) {
          final samples = pcm.length ~/ 2, silent = _loudness(pcm) <= _audible;
          _droppedSamples += samples;
          if (_report.on && !silent) _report.dropped(_ms(samples));
          _restAfterTap(samples, silent: silent);
          return;
        }
        final playback = _playback;
        if (playback == null) return;
        // Analyser and player must see the very same samples, or frame
        // indexes drift from playback: even out odd chunks once, here.
        final even = _evenOut(pcm, _outOddByte, (b) => _outOddByte = b);
        if (even.isEmpty || _catchesUp(even, playback)) return;
        // Analyse on arrival (ahead of playback), then queue.
        final fresh = _analyzer.addBytes(even);
        if (_timingLog) _timeSound(fresh, _frameBase + _frames.length);
        _frames.addAll(fresh);
        playback.add(even);
      case LiveTutorText(:final delta, :final startMs, :final endMs):
        if (_timingLog) _timeText(delta, startMs, endMs);
        if (_dropOutput) {
          _restAfterTap(0, silent: false);
          return;
        }
        _onTutorText(delta);
      case LiveStudentText(:final delta):
        _onStudentText(delta);
      case LiveDelegation():
        _turns.looksUp();
      case LiveUsage(:final seconds):
        if (seconds != null) usageSeconds = seconds;
        notifyListeners();
      case LiveError(:final code, :final message):
        // Nothing the learner could do about it: a call that can't go on is
        // closed next, and any other goes on.
        debugPrint('LiveTutorSession: the backend says: $code: $message');
      case LiveWord():
        _words.add(e);
      case LiveOwn(type: 'call.watch'):
        _report.watch(_sendReport);
      case LiveOwn():
        _own.add(e);
      case LiveLimits():
        limits = e;
        _callClock
          ..reset()
          ..start();
        notifyListeners();
      case LiveCallEnd(:final reason):
        endedBy = reason;
        _ending = true;
        micLevel.value = 0;
        notifyListeners();
      case LiveTutorCall():
        onTutorCall?.call(e);
      case LiveRefused():
        refused = e;
        _ending = true;
        notifyListeners();
      case LiveLost() when status == LiveStatus.live && !_ending:
        unawaited(_comeBack());
      case LiveClosed(:final reason) || LiveLost(:final reason):
        if (_disposed) return;
        if (_ending) {
          if (status != LiveStatus.offline) unawaited(_endCalmly());
          return;
        }
        switch (status) {
          case LiveStatus.offline || LiveStatus.error:
            break;
          case LiveStatus.connecting:
            _fail(LiveProblem.unreachable, 'closed before it began: $reason');
            unawaited(_teardown());
          case LiveStatus.live:
            debugPrint('LiveTutorSession: the line went away: $reason');
            _lost(dropped);
        }
    }
  }

  /// Whether to leave this piece of his out: he is late, and it is silence.
  /// A pause keeps its first piece, so his sentences never run together.
  bool _catchesUp(Uint8List piece, VoicePlayback playback) {
    final silent = _loudness(piece) < _audible;
    final late = playback.backlog > _lateMost * _rate;
    final leaveOut = silent && _hisPause && late;
    _hisPause = silent;
    return leaveOut;
  }

  /// The backend ended the call (its time, the learner's silence, the day's
  /// minutes) or refused it: what he still says plays to its end, then the
  /// conversation goes quietly. No error: the page shows a calm ending.
  Future<void> _endCalmly() async {
    _callClock.stop();
    final call = _call;
    final waited = Stopwatch()..start();
    while ((_playback?.backlog ?? 0) > 0 &&
        waited.elapsed < _drainFor &&
        call == _call) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (call == _call) await stop();
  }

  /// Text is anchored where the audio stream is now (received), and acted
  /// on when playback gets there: the face reacts as the words are heard.
  void _at(VoidCallback action) {
    final anchor = _playback?.received ?? 0;
    _cues.add((anchor, action));
  }

  void _onTutorText(String delta) {
    _turns.tutorSaid(delta);
    _at(() {
      final now = _loopClock.elapsed;
      // First words of a new answer: his previous turn's caption goes.
      if (_newTutorTurn && now - _lastTutorText > _talksOn) tutorCaption = '';
      _newTutorTurn = false;
      _lastTutorText = now;
      tutorCaption = _withWords(tutorCaption, delta);
      if (!_brokenOff.hasMatch(tutorCaption)) {
        _heardSince = true;
        studentCaption = _withClosedQuote(studentCaption);
      }
      learnerSaidLast = false;
      notifyListeners();
    });
    final done = _tutorText.add(delta);
    // Praise or a greeting usually opens the sentence: react early, on the
    // words, not at the full stop.
    if (!_earlyCueSent) {
      final early = TextCues.tutor(_tutorText.pending);
      if (early != null && early.mood != TutorMood.asking) {
        _earlyCueSent = true;
        _at(() => _tutorCue(early));
      }
    }
    for (final sentence in done) {
      final cue = TextCues.tutor(sentence);
      final early = _earlyCueSent;
      _earlyCueSent = false;
      if (cue == null) continue;
      // The question's tilt lands at its end; other cues already fired
      // early don't repeat.
      if (cue.mood == TutorMood.asking || !early) _at(() => _tutorCue(cue));
    }
  }

  void _tutorCue(TextCue cue) {
    director.tutorCue(cue);
    final g = cue.gesture;
    if (g != null) director.tutorGesture(g, '"${cue.reason}"');
  }

  void _onStudentText(String delta) {
    final now = _loopClock.elapsed;
    final since = now - _lastStudentText;
    // (A voice too soft for the [_vad]: words after a while are new ones.)
    final anew = _newStudentTurn || (_heardSince && since > _wordsLate);
    if (anew && since > _talksOn) studentCaption = '';
    _newStudentTurn = _heardSince = false;
    _lastStudentText = now;
    final first = studentCaption.isEmpty;
    studentCaption = _withWords(studentCaption, delta);
    if (first && studentCaption.isNotEmpty) learnerLines++;
    if (_turns.learnerSaid()) learnerSaidLast = _newTutorTurn = true;
    notifyListeners();
    for (final sentence in _studentText.add(delta)) {
      final cue = TextCues.student(sentence);
      if (cue != null) director.studentCue(cue);
    }
  }

  /// The learner's last words come within a second of being said, now and
  /// then once he has begun to answer. What comes this long after them is new.
  static const _wordsLate = Duration(milliseconds: 2500);

  /// What follows somebody's last words this soon still belongs to them,
  /// whoever has said something in between: nobody has answered by then. It is
  /// the rest of a sentence, of a word ("Tsch", "üss"), or a full stop.
  static const _talksOn = Duration(seconds: 1);

  /// A word or two of his, and no sentence ("Sehr gut,"): he broke off,
  /// because the learner wasn't done. Theirs goes on.
  static final _brokenOff = RegExp(r'^[^\s.!?…]+( [^\s.!?…]+)?$');

  /// A turn is kept whole. Only somebody who talks for minutes without a stop
  /// loses the beginning, a good part of it at once: the lines that are left
  /// break anew each time.
  static const _captionMost = 1500, _captionKept = 1000;

  /// [caption] and its next [words]. Each word brings the space before it, now
  /// and then two; and a turn can begin with the sign that ended the last one.
  static String _withWords(String caption, String words) {
    var text = '$caption$words'.replaceAll(_spaces, ' ');
    if (caption.isEmpty) text = text.replaceFirst(_noBeginning, '');
    if (text.length <= _captionMost) return text;
    final from = text.length - _captionKept;
    final cut = text.indexOf(' ', from);
    return '…${text.substring(cut < 0 ? from : cut)}';
  }

  static final _spaces = RegExp(r'\s+');
  static final _noBeginning = RegExp(r'^[\s.,;:!?…]+');

  /// OpenAI's words of a learner often end inside a quotation („süß): the
  /// other mark never comes. It goes before the sentence's own sign.
  static String _withClosedQuote(String caption) {
    final open = _openQuote.firstMatch(caption);
    if (open == null) return caption;
    return '${caption.substring(0, open.start)}${open[1]}“${open[2]}';
  }

  static final _openQuote = RegExp(r'(„[^“”"]*[^“”".,!?…\s])([.,!?…\s]*)$');

  // ---- Learner mic ----------------------------------------------------

  /// PCM16 must have an even byte length; carries a stray byte over.
  static Uint8List _evenOut(
    Uint8List chunk,
    int? carried,
    void Function(int?) carry,
  ) {
    var data = chunk;
    if (carried != null) {
      data = Uint8List(chunk.length + 1)
        ..[0] = carried
        ..setRange(1, chunk.length + 1, chunk);
    }
    carry(null);
    if (data.length.isOdd) {
      carry(data.last);
      data = Uint8List.sublistView(data, 0, data.length - 1);
    }
    return data;
  }

  /// The loudness (rms, 0–1) of mono PCM16.
  static double _loudness(Uint8List pcm) {
    final view = ByteData.sublistView(pcm);
    final n = pcm.length ~/ 2;
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      final v = view.getInt16(i * 2, Endian.little) / 32768.0;
      sum += v * v;
    }
    return math.sqrt(sum / n);
  }

  Future<void> _askRoute() async => _gate.headphones = await headphones();

  void _onMic(Uint8List chunk) {
    _micAt = _loopClock.elapsed;
    if (_ending || reconnecting) return;
    final data = _evenOut(chunk, _micOddByte, (b) => _micOddByte = b);
    if (data.isEmpty) return;

    final rms = _loudness(data);
    final dt = Duration(microseconds: data.length ~/ 2 * 1000000 ~/ _rate);

    final him = _heardOfHim();
    final piece = Env.echoGuard
        ? _gate.hear(rms: rms, dt: dt, him: him, speech: _vad.threshold)
        : MicPiece.open;
    if (piece == MicPiece.bargeIn) unawaited(_bargeIn());

    // The face and the orb follow only what is surely the learner.
    final theirs = piece == MicPiece.open || piece == MicPiece.bargeIn;
    final vadChanged = theirs && _vad.add(rms, dt);
    if (theirs && rms > _vad.threshold) _learnerHeardAt = _micAt;
    _report.mic(
      ms: dt.inMilliseconds,
      speaks: theirs && rms > _vad.threshold,
      leftOut: piece == MicPiece.silence && _gate.maybeLearner,
    );
    _micRaw = theirs ? _vad.level : 0;
    if (vadChanged) _onVad();

    if (!muted) {
      _client?.appendAudio(
        piece == MicPiece.silence ? Uint8List(data.length) : data,
      );
    }
  }

  void _onVad() {
    if (_timingLog) {
      _timing(_vad.speaking ? 'learner speaking' : 'learner quiet');
    }
    if (_vad.speaking) {
      // (Their caption stays until the new words are here: a pause within a
      // sentence is not the end of it.)
      if (_heardSince) _newStudentTurn = true;
    } else {
      _studentQuietSince = _loopClock.elapsed;
      _gate.learnerStopped();
      if (_dropOutput) {
        Timer(const Duration(milliseconds: 300), () => _dropOutput = false);
      }
    }
  }

  Future<void> _bargeIn() async {
    if (_timingLog) _timeFlush('barge-in');
    // Drop what he was still going to say; GPT-Live hears the learner now
    // (the mic is no longer gated) and yields. Late audio from the old turn
    // is dropped until the learner stops.
    _dropOutput = true;
    _quietSinceTap = null;
    // A short noise can be loud enough for that, and never was the learner:
    // then nobody stops talking either.
    Timer(_noise, () {
      if (_vad.speaking) return;
      _dropOutput = false;
      _gate.learnerStopped();
    });
    await _playback?.flush();
    _afterFlush();
    _report.stopped('talked over');
  }

  static const _noise = Duration(milliseconds: 600);

  void _afterFlush() {
    final p = _playback;
    if (p == null) return;
    // What was still to come was never heard, and he has stopped talking. (A
    // frame that has begun has his voice in it: the next one counts.)
    _nextFrame = _heardTo = (p.received / _frameSamples).ceil();
    _lastAudibleFrame = -1000000;
    // Timing log: his answer is over; the next sound starts a new one.
    _answerStart = null;
    _lastSoundFrame = -1000000;
    _cues.clear();
    _turns.stopped();
    _tutorText.flush();
    _earlyCueSent = false;
    _visemes.reset();
    lipSync.stop();
  }

  /// How loud the tutor was heard since this was last asked: nothing while he
  /// is stopped, or between his answers.
  double _heardOfHim() {
    final p = _playback;
    if (p == null) return 0;
    final from = math.max(_heardTo, _frameBase);
    _heardTo = p.position ~/ _frameSamples;
    var loudest = 0.0;
    for (var i = from; i < _heardTo && i - _frameBase < _frames.length; i++) {
      loudest = math.max(loudest, _frames[i - _frameBase].rms);
    }
    return loudest;
  }

  // ---- The face loop (~60 Hz) ----------------------------------------

  void _tick() {
    final limit = limits?.limitSeconds;
    if (limit != null && limit > 0 && _callClock.isRunning) {
      final left =
          1 -
          _callClock.elapsedMilliseconds /
              (limit * Duration.millisecondsPerSecond);
      timeLeft.value = left.clamp(0.0, 1.0);
    }
    final p = _playback;
    if (p == null) return;
    if (_left && _leftTooLong()) return;
    if (_client case final client?
        when client.canComeBack &&
            client.quietFor > quietMost &&
            status == LiveStatus.live &&
            !_ending) {
      unawaited(_comeBack());
    }
    final now = _loopClock.elapsed;
    final dt = now - _lastLoop;
    _lastLoop = now;
    if (now - _micAt > micQuietMost &&
        _micOpening == null &&
        !_left &&
        status == LiveStatus.live &&
        !_ending) {
      _report.add('microphone');
      unawaited(_micAgain());
    }

    final pos = p.position;
    if (_timingLog) _timePlay(pos);
    // Timed cues whose audio is now heard.
    while (_cues.isNotEmpty && _cues.first.$1 <= pos) {
      _cues.removeAt(0).$2();
    }

    // Walk the frames up to "now + lead". Shapes lead the sound: that
    // covers output latency and real mouths' lead, and the face says how
    // much it wants.
    final target =
        pos ~/ _frameSamples +
        lipSync.lead.inMicroseconds ~/ VoiceAnalyzer.frame.inMicroseconds;
    final available = _frameBase + _frames.length;
    var latest = VoiceFrame.silent;
    final audibleBefore = _lastAudibleFrame;
    while (_nextFrame <= target && _nextFrame < available) {
      final i = _nextFrame - _frameBase;
      if (i >= 0) {
        final f = _frames[i];
        final ahead = _frames.sublist(
          i + 1,
          math.min(_frames.length, i + 1 + 6),
        );
        _visemes.next(f, ahead);
        if (_isVoice(f)) _lastAudibleFrame = _nextFrame;
        final cue = _prosody.add(f);
        if (cue != null) director.prosody(cue);
        latest = f;
      }
      _nextFrame++;
    }

    // Cut off in a word, he has stopped once what was there has played.
    final cutOff = reconnecting && p.backlog <= 0;
    final speaking =
        !cutOff && _nextFrame - _lastAudibleFrame < _talkHangoverFrames;
    director.setTutorSpeaking(speaking);

    if (speaking) {
      lipSync
        // Guessed shapes: nothing is known about what comes next.
        ..ahead = null
        ..set(viseme: _visemes.current, held: false)
        ..pushLoudness(latest.level, dt);
      glow.value = _smooth(glow.value, latest.level, dt);
    } else {
      if (lipSync.viseme != TutorViseme.rest) lipSync.stop();
      glow.value = _smooth(glow.value, 0, dt);
      // His turn is over (and nothing of it is still queued): anything
      // left unpunctuated still counts.
      if (_wasSpeaking && p.backlog <= 0) {
        final rest = _tutorText.flush();
        _earlyCueSent = false;
        if (rest.isNotEmpty) {
          final cue = TextCues.tutor(rest);
          if (cue != null) _tutorCue(cue);
        }
      }
    }
    _wasSpeaking = speaking;

    micLevel.value = _smooth(
      micLevel.value,
      voiceShare(_micRaw, muted: muted),
      dt,
    );

    // The learner: mic activity, or their words still arriving.
    final textRecent =
        now - _lastStudentText < const Duration(milliseconds: 700);
    director.setStudentSpeaking(_vad.speaking || (textRecent && !speaking));
    if (!_vad.speaking &&
        now - _studentQuietSince > const Duration(milliseconds: 1200)) {
      final rest = _studentText.flush();
      if (rest.isNotEmpty) {
        final cue = TextCues.student(rest);
        if (cue != null) director.studentCue(cue);
      }
    }

    director.tick();

    // Whose turn it is. (Where the network keeps the rest of a word, he
    // hasn't paused.)
    final midWord = !reconnecting && _lastAudibleFrame == available - 1;
    final changed = _turns.tick(
      now,
      heard: _lastAudibleFrame != audibleBefore || midWord,
      soon: _frames.skip(math.max(0, _nextFrame - _frameBase)).any(_isVoice),
      speaks: _vad.speaking && !muted && now - _learnerHeardAt < _learnerPauses,
      open: !muted && !reconnecting,
    );
    if (learnerWaits && studentCaption.isNotEmpty) {
      // Their last turn's words make way for the page's.
      studentCaption = '';
      _newStudentTurn = true;
    }
    if (changed) notifyListeners();
    if (_report.on) _tellReport(p, pos, midWord);

    // Forget heard frames, keeping a little history for the echo estimate.
    final drop = _nextFrame - _frameBase - 100;
    if (drop > 500) {
      _frames.removeRange(0, drop);
      _frameBase += drop;
    }
  }

  // ---- For a backend that watches the call ([CallReporter]) ------------

  final CallReporter _report;

  bool _sendReport(Map<String, Object?> page) {
    final client = _client;
    if (client == null || !client.isOpen || reconnecting) return false;
    client.sendOwn('call.log', page);
    return true;
  }

  /// The voice is played up to [pos], and what the page shows with it.
  void _tellReport(VoicePlayback p, int pos, bool midWord) {
    final frame = pos ~/ _frameSamples - _frameBase;
    _report
      ..tick(
        position: pos,
        sound:
            frame >= 0 &&
            frame < _frames.length &&
            _frames[frame].rms > _audible,
        midWord: midWord,
        behind: _ms(p.backlog),
        mouth: lipSync.viseme.name,
        turn: learnerWaits ? 'learnerWaits' : turn.name,
        muted: muted,
        headphones: _gate.headphones,
      )
      ..page(
        mood: director.mood.name,
        why: director.reason,
        gesture: director.lastGesture,
        tutorCaption: tutorCaption,
        learnerCaption: studentCaption,
      );
  }

  // ---- Timing log (LIVE_TIMING_LOG) ------------------------------------
  //
  // Stream positions are ms of his audio: `rx` where arriving audio lands
  // (text is anchored there), `played` how much has been heard.

  void _timing(String line) =>
      debugPrint('LiveTiming ${_clock(DateTime.now())} $line');

  static String _clock(DateTime t) => t.toIso8601String().substring(11, 23);

  static int _ms(int samples) => samples * 1000 ~/ _rate;

  String get _streamAt {
    final p = _playback;
    if (p == null) return 'rx=- played=-';
    return 'rx=${_ms(p.received)} played=${_ms(p.position)}';
  }

  void _timeText(String delta, int? startMs, int? endMs) => _timing(
    'text $_streamAt start_ms=$startMs end_ms=$endMs'
    '${_dropOutput ? ' dropped' : ''} ${jsonEncode(delta)}',
  );

  /// GPT-Live streams audio all the time, silence too, so an answer starts
  /// with the first audible frame after a quiet spell as long as the face's
  /// (500 ms), as it arrives. [first] is the index of `fresh.first`.
  void _timeSound(List<VoiceFrame> fresh, int first) {
    if (_droppedSamples > 0) {
      _timing('dropped ${_ms(_droppedSamples)} ms of his audio after a flush');
      _droppedSamples = 0;
    }
    for (var k = 0; k < fresh.length; k++) {
      final f = fresh[k];
      if (f.level <= 0 || f.rms <= _audible) continue;
      final i = first + k;
      if (i - _lastSoundFrame >= _talkHangoverFrames && _answerStart == null) {
        _answers++;
        _answerStart = i * _frameSamples;
        _answerArrived = DateTime.now();
        _timing(
          'audio #$_answers first sound arrived, stream '
          '${_ms(i * _frameSamples)} ms; $_streamAt',
        );
      }
      _lastSoundFrame = i;
    }
  }

  /// The answer's first frame was heard once playback passed it, that is
  /// (pos − start) samples ago.
  void _timePlay(int pos) {
    final start = _answerStart;
    if (start == null || pos <= start) return;
    _answerStart = null;
    final heard = DateTime.now().subtract(
      Duration(microseconds: (pos - start) * 1000000 ~/ _rate),
    );
    final wait = heard.difference(_answerArrived!).inMilliseconds;
    _timing(
      'play #$_answers first frame heard ${_clock(heard)}, stream '
      '${_ms(start)} ms, $wait ms after it arrived',
    );
  }

  void _timeFlush(String why) {
    final p = _playback;
    if (p == null) return;
    _timing('flush ($why) $_streamAt unplayed=${_ms(p.backlog)}ms');
  }

  static double _smooth(double current, double target, Duration dt) {
    final tau = target > current ? 0.12 : 0.45;
    final k = 1 - math.exp(-dt.inMicroseconds / 1e6 / tau);
    return (current + (target - current) * k).clamp(0.0, 1.0);
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    // The lip sync and director belong to the screen and may be disposed
    // right after this; the async teardown must not touch them.
    _disposed = true;
    ScreenAwake.release(this);
    _words.close();
    _own.close();
    _teardown().whenComplete(() {
      _recorderMade?.dispose();
      glow.dispose();
      micLevel.dispose();
      timeLeft.dispose();
    });
    super.dispose();
  }
}
