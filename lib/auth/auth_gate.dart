import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:sensors_plus/sensors_plus.dart' show AccelerometerEvent;

import '../config/env.dart';
import '../learner/learner_api.dart';
import '../learner/learner_profile.dart';
import '../live/expression_director.dart';
import '../live/live_tutor_session.dart';
import '../live/mic_access.dart';
import '../live/mic_check.dart';
import '../live/viseme_track.dart';
import '../live/voice_clip.dart';
import '../notebook/notebook_store.dart';
import '../placement/placement_record.dart';
import '../screens/live_tutor_screen.dart';
import '../screens/mic_screen.dart';
import '../screens/notebook_screen.dart';
import '../screens/onboarding_screen.dart';
import '../screens/placement_screen.dart';
import '../screens/sign_in_screen.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/page_switch.dart';
import '../widgets/tutor_lip_sync.dart';
import '../widgets/tutor_presence.dart';
import 'auth_service.dart';
import 'sign_in_provider.dart';

/// Shows the sign-in screen until there is a session, then onboarding for a
/// learner who hasn't answered its questions yet, then the mic page, then the
/// tutor.
///
/// A sign-in started on the sign-in screen holds it until Nico has said
/// "Herzlich willkommen!" ([SignInScreen.onWelcomed]), so the auth stream's
/// "signed in" can't cut the welcome short. While he says it, the gate asks
/// the backend whether the learner has done onboarding ([LearnerApi]); if
/// not (or the backend can't say), onboarding comes next. A saved session
/// waits for that answer (at most [_launchWait]) and goes to the tutor if
/// none comes. `ONBOARDING_ALWAYS` in `.env` shows onboarding every time.
///
/// All three screens show the same Nico ([TutorPresence]) in the same place
/// (`TutorStage`). After the welcome the sign-in screen clears its words
/// away and hands him over: the next screen takes its place in the same
/// frame, with his face exactly as it was, and only its own words and
/// controls come in. Onboarding hands him to the tutor the same way. Any
/// other change (signing out, a welcome that ended without a session, a
/// saved session opening) fades one screen out and the next in, over the
/// same wash. Signing out first shows on the tutor page, which stays until
/// it's done ([_AuthGateState._signOut]).
///
/// After onboarding, a learner who gave A0 to B1 is offered Nico's short
/// placement check ([PlacementScreen]) once (`PLACEMENT_ALWAYS` in `.env`
/// offers it after every onboarding); what it found is saved after the
/// onboarding answers, and never changes their level.
///
/// After onboarding (and the check), Nico asks for the microphone and for a hello
/// ([MicScreen]) before the first conversation; the same page comes up when
/// the orb is tapped while the mic isn't allowed, and hands him back to the
/// tutor page, which then starts the conversation by itself if the mic is
/// allowed now. Like the notebook, it shows only to the learner it was
/// opened for.
///
/// From the tutor page the learner can open their notebook
/// ([NotebookScreen]), a fifth page with the same Nico, handed over both
/// ways like the others. Its data ([NotebookStore]) is kept for the app
/// run, for the signed-in learner only: a new sign-in or a sign-out drops
/// it, and it never shows to another account.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, this.hooks = const GateHooks()});

  /// Tests only: stand-ins for what the gate reaches outside itself. The
  /// app passes none, and the gate uses the real ones.
  @visibleForTesting
  final GateHooks hooks;

  /// Whether the mic page shows: it was opened ([visit]) for the learner
  /// signed in now. Never for another account, whatever happened to the
  /// session in between.
  static bool showsMic({
    required MicVisit? visit,
    required String? owner,
    required String? user,
  }) => visit != null && owner != null && user != null && owner == user;

  /// Whether the placement page shows: it was opened for the learner signed
  /// in now.
  static bool showsPlacement({
    required bool open,
    required String? owner,
    required String? user,
  }) => open && owner != null && user != null && owner == user;

  /// Whether onboarding goes on to the placement check: the learner gave A0
  /// to B1, and it hasn't been offered to them yet ([offered] null: the
  /// backend couldn't say, so not), unless it's [always] wanted.
  static bool offersPlacement(
    CefrLevel level, {
    required bool? offered,
    required bool always,
  }) =>
      const {
        CefrLevel.a0,
        CefrLevel.a1,
        CefrLevel.a2,
        CefrLevel.b1,
      }.contains(level) &&
      (always || offered == false);

  /// Whether the notebook shows: it was opened, and what it holds is the
  /// signed-in learner's. Never another account's, whatever happened to
  /// the session in between.
  static bool showsNotebook({
    required bool open,
    required String? owner,
    required String? user,
  }) => open && owner != null && user != null && owner == user;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

/// Stand-ins for what [AuthGate] reaches outside itself, so a test can drive
/// the real gate through signing in and out, a session that ends, and
/// another account: sign-in ([auth]), the learner's profile on the backend
/// ([learners]), the notebook's data for a learner ([notebookFor]), the
/// sign-in and onboarding pages' voice, tilt and clock, the microphone's
/// permission and the mic page's listening ([mic], [micListener]), and the
/// tutor page's conversation ([tutorSession]). Each null is the real one.
@visibleForTesting
class GateHooks {
  const GateHooks({
    this.auth,
    this.learners,
    this.notebookFor,
    this.voice,
    this.tiltEvents,
    this.clock,
    this.mic,
    this.micListener,
    this.tutorSession,
    this.placementRandom,
  });

  final GateAuth? auth;
  final LearnerApi? learners;
  final NotebookStore Function(String ownerId)? notebookFor;
  final VoiceClip Function(
    String asset,
    TutorLipSync lipSync, {
    VisemeTrack? track,
  })?
  voice;
  final Stream<AccelerometerEvent>? tiltEvents;
  final DateTime Function()? clock;
  final MicAccess? mic;
  final MicListener Function()? micListener;
  final LiveTutorSession Function(
    TutorLipSync lipSync,
    ExpressionDirector director,
  )?
  tutorSession;

  /// The placement check's draw of cards and layouts.
  final math.Random Function()? placementRandom;
}

class _AuthGateState extends State<AuthGate> {
  /// How long a saved session waits to hear whether onboarding is needed.
  static const _launchWait = Duration(seconds: 2);

  late final GateAuth _auth = widget.hooks.auth ?? AuthService.instance;
  late final LearnerApi _learners = widget.hooks.learners ?? LearnerApi();

  /// Nico, on whichever screen shows.
  final _nico = TutorPresence();

  /// True from the moment a sign-in starts on the sign-in screen until its
  /// welcome has played. Set before signing in, so it's already up when the
  /// auth stream reports the new session.
  bool _welcoming = false;

  /// Bumped to start the sign-in screen afresh if a welcome ends without a
  /// session after all.
  int _attempt = 0;

  /// The screen showing has cleared itself away for the next: the switch
  /// this brings about hands Nico over at once.
  bool _handOver = false;

  /// Whether the signed-in learner has answered the onboarding questions:
  /// null until the backend says, or if it couldn't.
  bool? _onboarded;
  Future<void>? _checking;

  /// Bumped each time the gate forgets the last learner ([_forgetLearner]):
  /// an answer about them that comes after is ignored.
  int _learner = 0;

  /// Onboarding shows.
  bool _onboarding = false;

  /// A saved session is waiting to hear whether onboarding is needed.
  bool _waiting = false;
  Timer? _waitTimer;

  /// Signing out is under way: the tutor page stays until it's done
  /// ([_signOut]).
  bool _leaving = false;
  static const _signOutAtLeast = Duration(milliseconds: 1000);
  static const _signOutAtMost = Duration(seconds: 5);

  /// Answers the backend hasn't taken yet, and the save under way.
  LearnerProfile? _unsaved;
  Future<void>? _saving;

  /// The notebook shows, and what it shows: one learner's, kept for the
  /// app run (made on first open).
  bool _notebook = false;
  NotebookStore? _notebookStore;

  /// The mic page shows, why, and for whom ([AuthGate.showsMic]).
  MicVisit? _mic;
  String? _micFor;

  /// The tutor page about to take Nico back from the mic page starts the
  /// conversation by itself: the learner tapped the orb to talk, and the
  /// mic is allowed now. Only for the switch that brings it about.
  bool _startOnOpen = false;

  /// The learner's level, for the mic page's English: their onboarding
  /// answer, or the backend's.
  CefrLevel? _level;

  /// Whether Nico has offered this learner the placement check: null until
  /// the backend says, or if it couldn't.
  bool? _placementOffered;

  /// The placement page shows, and for whom.
  bool _placement = false;
  String? _placementFor;

  /// What the placement check found, until the backend has it.
  PlacementRecord? _unsavedPlacement;

  @override
  void initState() {
    super.initState();
    if (_auth.session != null) {
      _waiting = true;
      _waitTimer = Timer(_launchWait, _decideAtLaunch);
      unawaited(_check().whenComplete(_decideAtLaunch));
    }
  }

  /// Asks the backend, once per sign-in, whether the learner has done
  /// onboarding.
  Future<void> _check() => _checking ??= () async {
    final learner = _learner;
    try {
      final me = await _learners.status();
      if (mounted && learner == _learner) {
        setState(() {
          _onboarded = me.onboarded;
          _level ??= me.level;
          _placementOffered = me.placementOffered;
        });
      }
    } catch (e) {
      debugPrint('AuthGate: asking about onboarding failed: $e');
    }
  }();

  /// A saved session: onboarding if the backend said it's not done (or
  /// it's always wanted), else the tutor.
  void _decideAtLaunch() {
    _waitTimer?.cancel();
    if (!mounted || !_waiting) return;
    setState(() {
      _waiting = false;
      _onboarding = Env.alwaysOnboard || _onboarded == false;
    });
  }

  Future<bool> _signIn(SignInProvider provider) async {
    _dropNotebook();
    // Whoever signs in now is asked afresh: a session that ended by itself
    // (not through [_signOut]) left the last learner's answers behind.
    _forgetLearner();
    setState(() => _welcoming = true);
    try {
      final signedIn = await _auth.signIn(provider);
      if (signedIn) {
        // During the welcome, so the answer is there when it ends.
        unawaited(_check());
      } else if (mounted) {
        setState(() => _welcoming = false);
      }
      return signedIn;
    } catch (_) {
      if (mounted) setState(() => _welcoming = false);
      rethrow;
    }
  }

  void _welcomed() {
    _dropNotebook();
    setState(() {
      _welcoming = false;
      if (_auth.session == null) {
        _attempt++;
      } else {
        // If the backend can't say, he asks: three quick questions do no
        // harm.
        _onboarding = Env.alwaysOnboard || _onboarded != true;
        _handOver = true;
      }
    });
    _endHandOver();
  }

  /// Onboarding is over: its answers go to the backend, and Nico on to the
  /// tutor, as he is.
  void _onboardingDone(LearnerProfile profile) {
    if (kDebugMode) {
      debugPrint('AuthGate: onboarding answers ${profile.toJson()}');
    }
    _unsaved = profile;
    _saving = _save();
    final user = _auth.session?.user.id;
    final check = AuthGate.offersPlacement(
      profile.cefrLevel,
      offered: _placementOffered,
      always: Env.alwaysPlacement,
    );
    setState(() {
      _onboarding = false;
      _onboarded = true;
      _level = profile.cefrLevel;
      if (check && user != null) {
        // His placement check first, if they'd like it.
        _placement = true;
        _placementFor = user;
      } else {
        // Before the first conversation, the mic: Nico asks for it himself.
        _mic = MicVisit.afterOnboarding;
        _micFor = user;
      }
      _handOver = true;
    });
    _endHandOver();
  }

  /// The placement check is over (taken, declined or stopped): what it
  /// found goes to the backend after the onboarding answers, and Nico on to
  /// the mic page, as he is.
  void _placementDone(PlacementRecord record) {
    if (kDebugMode) debugPrint('AuthGate: placement $record');
    _unsavedPlacement = record;
    _placementOffered = true;
    final before = _saving;
    _saving = () async {
      await before;
      await _savePlacement();
    }();
    if (!mounted) return;
    setState(() {
      _placement = false;
      _placementFor = null;
      _mic = MicVisit.afterOnboarding;
      _micFor = _auth.session?.user.id;
      _handOver = true;
    });
    _endHandOver();
  }

  /// The tutor page has cleared itself away because the orb was tapped
  /// without the mic: the mic page takes Nico on. Not while signing out,
  /// and only with a session; false then.
  bool _openMic() {
    final user = _auth.session?.user.id;
    if (_leaving || user == null || !mounted) return false;
    setState(() {
      _mic = MicVisit.fromOrb;
      _micFor = user;
      _handOver = true;
    });
    _endHandOver();
    return true;
  }

  /// The mic page is done and has cleared its words away: the tutor page
  /// takes Nico back, and starts the conversation by itself if the learner
  /// came from the orb and the mic is allowed now.
  void _micDone(MicOutcome outcome) {
    if (!mounted) return;
    setState(() {
      _startOnOpen = _mic == MicVisit.fromOrb && outcome.allowed;
      _mic = null;
      _micFor = null;
      _handOver = true;
    });
    _endHandOver();
  }

  /// The tutor page has cleared itself away: the notebook takes Nico on.
  /// Not while signing out, and only with a session; false then.
  bool _openNotebook() {
    final user = _auth.session?.user.id;
    if (_leaving || user == null || !mounted) return false;
    if (_notebookStore?.ownerId != user) {
      _dropNotebook();
      _notebookStore = (widget.hooks.notebookFor ?? NotebookStore.forLearner)(
        user,
      );
    }
    setState(() {
      _notebook = true;
      _handOver = true;
    });
    _endHandOver();
    return true;
  }

  /// The notebook has cleared itself away: back to the tutor page.
  void _closeNotebook() {
    if (!_notebook || !mounted) return;
    setState(() {
      _notebook = false;
      _handOver = true;
    });
    _endHandOver();
  }

  /// Forgets the notebook (a sign-in, a sign-out): the next learner never
  /// sees this one's. Disposed once a page still fading out with it is gone.
  void _dropNotebook() {
    _notebook = false;
    final store = _notebookStore;
    _notebookStore = null;
    if (store != null) Timer(_storeGone, store.dispose);
  }

  static const _storeGone = Duration(seconds: 1);

  /// Only the switch this frame brings about hands over; any later one
  /// fades.
  void _endHandOver() => WidgetsBinding.instance.addPostFrameCallback((_) {
    _handOver = false;
    _startOnOpen = false;
  });

  Future<void> _save() async {
    final profile = _unsaved;
    if (profile == null) return;
    try {
      await _learners.saveOnboarding(profile);
      if (identical(_unsaved, profile)) _unsaved = null;
    } catch (e) {
      debugPrint('AuthGate: saving the onboarding answers failed: $e');
    }
  }

  Future<void> _savePlacement() async {
    final record = _unsavedPlacement;
    if (record == null) return;
    try {
      await _learners.savePlacement(record);
      if (identical(_unsavedPlacement, record)) _unsavedPlacement = null;
    } on LearnerApiException catch (e) {
      debugPrint('AuthGate: saving the placement check failed: $e');
      // Refused: trying again wouldn't help.
      final code = e.statusCode;
      if (code != null &&
          code >= 400 &&
          code < 500 &&
          identical(_unsavedPlacement, record)) {
        _unsavedPlacement = null;
      }
    } catch (e) {
      debugPrint('AuthGate: saving the placement check failed: $e');
    }
  }

  /// Before a conversation connects: the answers (and the placement check)
  /// must be saved first, as the backend builds the tutor's prompt from
  /// them. One more try if they didn't go through.
  Future<void> _beforeConnect() async {
    await _saving;
    if (_unsaved != null) await (_saving = _save());
    if (_unsavedPlacement != null) await (_saving = _savePlacement());
  }

  /// Signing out: the tutor page stays, showing that it's under way, until
  /// it's done, then fades to the sign-in page. It stays at least
  /// [_signOutAtLeast], so the learner sees it happen and Nico's nod
  /// lands, and at most [_signOutAtMost]: the local session is gone at
  /// once, and a server that's slow to revoke it needn't hold anyone up.
  Future<void> _signOut() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    try {
      await Future.wait<void>([
        Future<void>.delayed(_signOutAtLeast),
        _auth.signOut().timeout(_signOutAtMost, onTimeout: () {}),
      ]);
    } catch (e) {
      // The local session is gone either way; never leave the page stuck.
      debugPrint('AuthGate: signing out: $e');
    }
    if (!mounted) return;
    _dropNotebook();
    setState(() {
      _leaving = false;
      _onboarding = false;
      _forgetLearner();
    });
  }

  /// Forgets what the gate knew about the last learner: whether they had
  /// done onboarding (and the question in flight), and answers the backend
  /// hasn't taken yet. The next learner is asked afresh, and never gets the
  /// last one's answers saved to their profile. Once signed out, and as a
  /// sign-in starts.
  void _forgetLearner() {
    _learner++;
    _onboarded = null;
    _checking = null;
    _unsaved = null;
    _saving = null;
    _level = null;
    _mic = null;
    _micFor = null;
    _startOnOpen = false;
    _placementOffered = null;
    _placement = false;
    _placementFor = null;
    _unsavedPlacement = null;
  }

  @override
  void dispose() {
    _waitTimer?.cancel();
    _learners.close();
    _notebookStore?.dispose();
    _nico.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: _auth.changes,
      builder: (context, snapshot) {
        final session = snapshot.data?.session ?? _auth.session;
        final Widget page;
        if ((session == null && !_leaving) || _welcoming) {
          page = SignInScreen(
            key: ValueKey('sign-in-$_attempt'),
            presence: _nico,
            onSignIn: _signIn,
            onWelcomed: _welcomed,
            voice: widget.hooks.voice,
            tiltEvents: widget.hooks.tiltEvents,
            clock: widget.hooks.clock,
          );
        } else if (_waiting) {
          page = const SizedBox.expand(key: ValueKey('waiting'));
        } else if (_onboarding) {
          page = OnboardingScreen(
            key: const ValueKey('onboarding'),
            presence: _nico,
            onDone: _onboardingDone,
            voice: widget.hooks.voice,
          );
        } else if (AuthGate.showsPlacement(
          open: _placement,
          owner: _placementFor,
          user: session?.user.id,
        )) {
          page = PlacementScreen(
            key: const ValueKey('placement'),
            presence: _nico,
            level: _level ?? CefrLevel.a1,
            onDone: _placementDone,
            voice: widget.hooks.voice,
            random: widget.hooks.placementRandom?.call(),
          );
        } else if (AuthGate.showsMic(
          visit: _mic,
          owner: _micFor,
          user: session?.user.id,
        )) {
          page = MicScreen(
            key: const ValueKey('mic'),
            presence: _nico,
            visit: _mic!,
            level: _level,
            onDone: _micDone,
            access: widget.hooks.mic,
            listener: widget.hooks.micListener,
            voice: widget.hooks.voice,
          );
        } else if (AuthGate.showsNotebook(
          open: _notebook,
          owner: _notebookStore?.ownerId,
          user: session?.user.id,
        )) {
          page = NotebookScreen(
            key: const ValueKey('notebook'),
            presence: _nico,
            store: _notebookStore!,
            onClose: _closeNotebook,
          );
        } else {
          page = LiveTutorScreen(
            key: const ValueKey('tutor'),
            presence: _nico,
            onSignOut: _signOut,
            beforeConnect: _beforeConnect,
            onNotebook: _openNotebook,
            onMicNeeded: _openMic,
            micAccess: widget.hooks.mic,
            startOnOpen: _startOnOpen,
            session: widget.hooks.tutorSession,
          );
        }
        return AmbientWash(
          child: PageSwitch(handOver: _handOver, child: page),
        );
      },
    );
  }
}
