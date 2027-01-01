import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:sensors_plus/sensors_plus.dart' show AccelerometerEvent;

import '../course/allowance.dart';
import '../course/minutes_marks.dart';
import '../course/invitation.dart';
import '../course/minutes_reminder.dart';
import '../course/tutor_calls.dart';
import '../course/probe.dart';
import '../course/probe_audio.dart';
import '../course/say_again.dart';
import '../course/station.dart';
import '../course/sprechzeit.dart';
import '../course/course_desk.dart';
import '../course/course_place.dart';
import '../course/level_check.dart';
import '../course/personal_order.dart';
import '../course/practice_time.dart';
import '../course/today.dart';
import '../course/course_switches.dart';
import '../cheatsheet/cheat_sheet_setup.dart';
import '../cheatsheet/level_cheat_sheet.dart';
import '../config/env.dart';
import '../data/app_data.dart';
import '../data/course_state_repository.dart';
import '../grammar/grammar.dart';
import '../learner/learner_api.dart';
import '../learner/learner_profile.dart';
import '../level/level_desk.dart';
import '../live/call_request.dart';
import '../live/expression_director.dart';
import '../live/live_tutor_session.dart';
import '../live/mic_access.dart';
import '../live/mic_check.dart';
import '../live/viseme_track.dart';
import '../live/voice_clip.dart';
import '../notebook/notebook_models.dart';
import '../notebook/notebook_store.dart';
import '../places/place.dart';
import '../places/places.dart';
import '../placement/placement_record.dart';
import '../settings/settings_store.dart';
import '../topics/topic_models.dart';
import '../topics/topic_store.dart';
import '../screens/grammar_screen.dart';
import '../screens/level_check_screen.dart';
import '../screens/probe_screen.dart';
import '../screens/say_again_screen.dart';
import '../screens/review_screen.dart';
import '../screens/live_tutor_screen.dart';
import '../screens/mic_screen.dart';
import '../screens/notebook_screen.dart';
import '../screens/onboarding_screen.dart';
import '../screens/placement_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/topics_screen.dart';
import '../screens/sign_in_screen.dart';
import '../screens/tutor_choice_screen.dart';
import '../tutors/tutor.dart';
import '../tutors/tutor_choice.dart';
import '../tutors/tutors.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/app_toast.dart';
import '../widgets/course/level_check_card.dart';
import '../widgets/page_switch.dart';
import '../widgets/settings/settings_parts.dart' show DeleteAccount;
import '../widgets/tutor_lip_sync.dart';
import '../widgets/tutor_placement.dart';
import '../widgets/tutor_presence.dart';
import 'auth_service.dart';
import 'gate_host.dart';
import 'sign_in_provider.dart';

/// Shows the sign-in screen until there is a session, then onboarding for a
/// learner who hasn't answered its questions yet, then the mic page, then the
/// tutor.
///
/// A sign-in started on the sign-in screen holds it until Nico has said
/// "Herzlich willkommen!" ([SignInScreen.onWelcomed]), so the auth stream's
/// "signed in" can't cut the welcome short. While he says it, the gate asks
/// the backend whether the learner has done onboarding ([LearnerApi]); if
/// not, onboarding comes next. If the backend can't say in time (it sleeps,
/// and takes up to a minute to wake), onboarding comes only for an account
/// made by this sign-in ([AuthGate.isNewAccount]); anyone else goes to the
/// tutor, and is asked the next time if they never answered. A saved session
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
/// same wash. Signing out first shows on the settings page, which stays
/// until it's done ([_AuthGateState._signOut]).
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
/// it, and it never shows to another account. The settings
/// ([SettingsScreen]) are a sixth page, opened and kept the same way
/// ([SettingsStore]); signing out and "Tutor wechseln" are there.
///
/// "Themen" opens the topic trainings ([TopicsScreen]): no tutor there, so
/// no hand-over: the tutor page fades out and the topics fade in, and back
/// the same way. Their data ([TopicStore]) is kept like the notebook's, for
/// the signed-in learner only.
///
/// With a [choice] (the app passes the device's), the learner picks who
/// teaches them: signed out, the carousel ([TutorChoiceScreen]) comes before
/// the sign-in page and hands the chosen tutor to it, who goes on with the
/// invitation (and Android's back, or a swipe from the left edge on iOS,
/// goes back to the carousel). Every page then shows that tutor, from its
/// own [TutorPresence]; the choice is kept on the device and sent to the
/// backend, which speaks with their voice. In the settings, "Tutor
/// wechseln" opens the carousel again: the new tutor welcomes the learner
/// and takes them on to the tutor page (back from the carousel without
/// choosing goes back to the settings); level, notebook and progress stay
/// as they are. A saved session on a device that hasn't chosen takes the
/// backend's choice. Without a [choice]: Nico, and no carousel, as before
/// there were two tutors.
///
/// With [data] (the app passes its own), the learner's profile, notebook and
/// topics are kept on the phone (encrypted), open at once and work offline;
/// changes go through the outbox. The database is one learner's at a time:
/// signing in as someone else, signing out, or a session that ends wipes
/// the last one's first (`AppData.claim` / `release`). Without it, every
/// page asks the backend, as before.
class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    this.choice,
    this.data,
    this.hooks = const GateHooks(),
  });

  /// Who teaches, on this device; null: Nico, without the carousel.
  final TutorChoice? choice;

  /// The app's data on the phone; null: the backend's alone.
  final AppData? data;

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

  /// Whether [user]'s account was made by this very sign-in, so nobody can
  /// have answered the onboarding questions with it. Both times are the auth
  /// server's: 20 ms apart then, or the seconds Facebook takes to come back to
  /// the app. Not said: no.
  static bool isNewAccount(User? user) {
    final made = DateTime.tryParse(user?.createdAt ?? '');
    final signedIn = DateTime.tryParse(user?.lastSignInAt ?? '');
    return made != null &&
        signedIn != null &&
        signedIn.difference(made) < const Duration(minutes: 1);
  }

  /// Whether the notebook shows: it was opened, and what it holds is the
  /// signed-in learner's. Never another account's, whatever happened to
  /// the session in between.
  static bool showsNotebook({
    required bool open,
    required String? owner,
    required String? user,
  }) => open && owner != null && user != null && owner == user;

  /// Whether the settings show: they were opened, and they are the
  /// signed-in learner's; or the learner is signing out from them
  /// ([leaving]: the session is gone at once, and the page shows it's under
  /// way until it's done). Never another account's.
  static bool showsSettings({
    required bool open,
    required String? owner,
    required String? user,
    required bool leaving,
  }) => open && owner != null && (user == null ? leaving : owner == user);

  /// Whether the topics show: they were opened, and what they hold is the
  /// signed-in learner's. Never another account's.
  static bool showsTopics({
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
/// ([learners]), the notebook's and the topics' data for a learner
/// ([notebookFor], [topicsFor]), the
/// sign-in and onboarding pages' voice, tilt and clock, the microphone's
/// permission and the mic page's listening ([mic], [micListener]), and the
/// tutor page's conversation ([tutorSession]). Each null is the real one.
@visibleForTesting
class GateHooks {
  const GateHooks({
    this.auth,
    this.learners,
    this.notebookFor,
    this.topicsFor,
    this.voice,
    this.tiltEvents,
    this.clock,
    this.mic,
    this.micListener,
    this.tutorSession,
    this.placementRandom,
    this.topicsRandom,
    this.cheatSheetStore,
    this.takes,
    this.takePlayer,
    this.course,
    this.today = const RulesToday(),
    this.courseStateFor,
    this.reminders,
    this.callAlerts,
    this.appointmentAlerts,
    this.invitation,
    this.sayAgainFor,
    this.places,
  });

  /// The features' own pages; null: the app's (`lib/places/places.dart`).
  final List<Place>? places;

  final GateAuth? auth;
  final LearnerApi? learners;
  final NotebookStore Function(String ownerId)? notebookFor;
  final TopicStore Function(String ownerId)? topicsFor;

  /// The learner's review cards, grammar marks and days (tests); null: the
  /// phone's database.
  final CourseStateRepository Function(String ownerId)? courseStateFor;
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

  /// The topic trainings' draws.
  final math.Random Function()? topicsRandom;

  /// Where the device keeps a learner's Spickzettel choice.
  final ChoiceStore? cheatSheetStore;

  /// Probe's microphone and the player of the learner's takes (tests:
  /// stand-ins; null: the device's).
  final TakeRecorder Function()? takes;
  final TakePlayer Function()? takePlayer;

  /// Who gets the course (tests); null: as the backend said with the
  /// start-up call.
  final CourseSwitches? course;

  /// Today's plan, by rules on the phone.
  final TodaySource today;

  /// Where the reminder that the minutes are back is set (tests: a
  /// stand-in); null: the phone's notifications.
  final Reminders? reminders;

  /// The same for the call agreed with the tutor.
  final CallAlerts? callAlerts;

  /// The notification that asks how an appointment was; null: the phone's.
  final AppointmentAlerts? appointmentAlerts;

  /// The invitation after a long break; null: the phone's.
  final Reminders? invitation;

  /// The sentences to say again after a call (tests); null: the backend's.
  final SayAgainSource Function(String ownerId)? sayAgainFor;
}

class _AuthGateState extends State<AuthGate> {
  /// How long a saved session waits to hear whether onboarding is needed.
  static const _launchWait = Duration(seconds: 2);

  late final GateAuth _auth = widget.hooks.auth ?? AuthService.instance;
  late final LearnerApi _learners =
      widget.hooks.learners ??
      LearnerApi(
        api: widget.data?.api,
        data: widget.data?.learners,
        userId: () => _auth.session?.user.id,
      );

  /// The auth stream, for a session that ends by itself.
  StreamSubscription<AuthState>? _sessions;

  /// Every tutor's presence, each made when first needed and kept for the app
  /// run: one face each.
  final _presences = <Tutor, TutorPresence>{};
  TutorPresence _presenceOf(Tutor tutor) =>
      _presences.putIfAbsent(tutor, () => TutorPresence(tutor: tutor));

  /// Who teaches now: the device's choice, the backend's, or Nico.
  late Tutor _tutor = widget.choice?.chosen ?? Tutors.nico;

  /// Nico (or whoever teaches), on whichever screen shows.
  TutorPresence get _nico => _presenceOf(_tutor);

  /// Signed out, the learner has chosen in the carousel: the sign-in page
  /// shows, the tutor going on from their greeting. Forgotten once someone
  /// is signed in: the next time, the carousel comes first again.
  bool _chosen = false;

  /// How the carousel comes up next: as the first page, or taking back the
  /// tutor from the sign-in page.
  ChoiceArrival _arrival = ChoiceArrival.opening;

  /// Signed in, the carousel is open from the tutor page; and the learner has
  /// chosen someone else there, who welcomes them.
  bool _switchOpen = false;
  bool _welcomeSwitch = false;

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

  /// Signing out is under way: the settings page stays until it's done
  /// ([_signOut]).
  bool _leaving = false;
  static const _signOutAtLeast = Duration(milliseconds: 1000);
  static const _signOutAtMost = Duration(seconds: 5);
  static const _flushAtSignOut = Duration(seconds: 2);

  /// Answers the backend hasn't taken yet, and the save under way.
  LearnerProfile? _unsaved;
  Future<void>? _saving;

  /// The notebook shows, and what it shows: one learner's, kept for the
  /// app run (made on first open).
  bool _notebook = false;
  NotebookStore? _notebookStore;

  /// The conversation it opens with, from that one's card.
  String? _notebookTalk;

  /// The settings show, and what they show: one learner's, kept for the app
  /// run (made on first open).
  bool _settings = false;
  SettingsStore? _settingsStore;

  /// The topics show, and what they show: one learner's, kept for the app
  /// run (made on first open).
  bool _topics = false;
  TopicStore? _topicsStore;

  /// The topic the topics page opens by itself (Heute's unit), for the
  /// visit that Heute started.
  String? _topicsAt;

  /// The topic whose card the topics page brings into view, nothing opened
  /// (the unit Probe was left from, 2026-12-18).
  String? _topicsShow;

  /// The course's page for this learner has opened with its menu once
  /// (after the entrance): from then on it opens as the learner left it.
  /// Set when a tutor page has taken the wish on
  /// (`LiveTutorScreen.onMenuTaken`), not when the page was first built
  /// here: one that fades in starts some frames later, from the newest
  /// build.
  bool _menuOpened = false;

  /// The profile on the phone changed: the level may have (the settings'
  /// level row), and the course's switches (the start-up call's answer).
  StreamSubscription<void>? _learnerChanges;

  /// The mic page shows, why, and for whom ([AuthGate.showsMic]).
  MicVisit? _mic;
  String? _micFor;

  /// The tutor page about to take Nico back from the mic page starts the
  /// conversation by itself: the learner tapped the orb to talk, and the
  /// mic is allowed now. Only for the switch that brings it about.
  bool _startOnOpen = false;

  /// What the next conversation is, asked for on another page ("Diskutier es
  /// live" in Themen, a unit's Sprechzeit, a feature's own), until a
  /// conversation has started with it.
  CallRequest? _call;

  /// The agreed call's notification was tapped: the tutor page starts the
  /// conversation, once it shows ([_answerTutor]).
  Object? _tutorCall;
  StreamSubscription<void>? _callTaps;

  /// The appointment whose reminder was tapped while its page couldn't open yet
  /// (the app's start, the onboarding): it does once the tutor page is there.
  String? _reminded;
  StreamSubscription<String>? _reminderTaps;
  late final AppLifecycleListener _returns;

  /// Probe shows: a unit's dialogue spoken with the tutor (the course).
  ProbeScript? _probe;

  /// "Noch einmal sagen" shows: a conversation's sentences, right after it.
  SayAgainRound? _sayAgain;

  /// The course's page beside Themen the menu led to (Wiederholen,
  /// Grammatik, the Stufen-Check); null: none.
  CoursePlace? _place;
  bool _placeFromMenu = true;

  /// How many pages lie over the one the gate shows ([_openOver]), and what
  /// tells them that the gate has changed.
  int _over = 0;
  final _changed = ValueNotifier<int>(0);

  /// The learner's review cards, grammar marks and days of practice, while
  /// they get the course.
  CourseStateRepository? _courseState;

  /// What was done of each unit when the learner left the menu, and what
  /// they did since then beside it: the tutor's silent reaction when they
  /// are back ([MenuMoment]).
  Map<String, Set<Station>>? _doneBefore;
  MenuMoment? _moment;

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
    _sessions = _auth.changes.listen((state) {
      // A session that ended by itself (a refresh the server refused): what
      // the phone kept of that learner goes. A sign-out does it itself.
      if (state.event == AuthChangeEvent.signedOut && !_leaving) {
        if (_over > 0) _onlyThisPage();
        unawaited(_release());
      }
    });
    _learnerChanges = _learners.changes.listen((_) => _learnerChanged());
    _callTaps = _callAlerts.taps.listen((_) => _answerTutor());
    unawaited(
      _callAlerts.openedBy().then((opened) {
        if (opened) _answerTutor();
      }),
    );
    _reminderTaps = _appointmentAlerts.opens.listen(_openReminded);
    unawaited(
      _appointmentAlerts.openedBy().then((item) {
        if (item != null) _openReminded(item);
      }),
    );
    _returns = AppLifecycleListener(onResume: _appIsBack);
    if (_auth.session case final session?) {
      _claim(session.user.id);
    }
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
          // A saved session on a device that hasn't chosen: the backend's
          // choice, before any page shows a face.
          final theirs = Tutors.byId(me.tutor);
          final choice = widget.choice;
          if (_waiting && theirs != null && choice?.chosen == null) {
            _tutor = theirs;
            unawaited(choice?.choose(theirs));
          }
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
    _dropSettings();
    _dropTopics();
    // Whoever signs in now is asked afresh: a session that ended by itself
    // (not through [_signOut]) left the last learner's answers behind.
    _forgetLearner();
    setState(() => _welcoming = true);
    try {
      final signedIn = await _auth.signIn(provider);
      if (signedIn) {
        // The phone's data becomes this learner's (another's goes first).
        if (_auth.session case final session?) _claim(session.user.id);
        // During the welcome, so the answer is there when it ends.
        unawaited(_check());
        unawaited(_saveTutor());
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
    _dropSettings();
    _dropTopics();
    setState(() {
      _welcoming = false;
      if (_auth.session == null) {
        _attempt++;
      } else {
        _chosen = false;
        _arrival = ChoiceArrival.opening;
        // If the backend can't say (it may still be waking up), only a
        // brand-new account is asked. Anyone else has most likely answered
        // before, and a second answer would replace their level (2026-12-30).
        final answered =
            _onboarded ?? !AuthGate.isNewAccount(_auth.session?.user);
        _onboarding = Env.alwaysOnboard || !answered;
        _handOver = true;
      }
    });
    _endHandOver();
  }

  /// The learner has chosen [presence]'s tutor in the carousel: the sign-in
  /// page takes them over, as they are.
  void _chose(TutorPresence presence) {
    unawaited(widget.choice?.choose(presence.tutor));
    setState(() {
      _tutor = presence.tutor;
      _chosen = true;
      _handOver = true;
    });
    _endHandOver();
  }

  /// Back from the sign-in page to the carousel, with the tutor as they are.
  void _backToChoice() {
    if (!mounted) return;
    setState(() {
      _chosen = false;
      _arrival = ChoiceArrival.back;
      _handOver = true;
    });
    _endHandOver();
  }

  /// "Tutor wechseln": the settings have cleared themselves away, and the
  /// carousel takes their tutor on. Not while signing out, and only with a
  /// session; false then.
  bool _openChoice() {
    if (_leaving || _auth.session == null || !mounted) return false;
    setState(() {
      _switchOpen = true;
      _handOver = true;
    });
    _endHandOver();
    return true;
  }

  /// Back from the carousel to the settings, nothing changed.
  void _closeChoice() {
    if (!mounted) return;
    setState(() {
      _switchOpen = false;
      _handOver = true;
    });
    _endHandOver();
  }

  /// The learner has gone over to [presence]'s tutor: kept, sent to the
  /// backend, and the new tutor welcomes them, then takes them on to the
  /// tutor page.
  void _switchTo(TutorPresence presence) {
    unawaited(widget.choice?.choose(presence.tutor));
    setState(() {
      _tutor = presence.tutor;
      _switchOpen = false;
      _settings = false;
      _welcomeSwitch = true;
      _handOver = true;
    });
    unawaited(_saveTutor());
    _endHandOver();
  }

  /// The new tutor has welcomed the learner: on to the tutor page.
  void _switched() {
    if (!mounted) return;
    setState(() {
      _welcomeSwitch = false;
      _handOver = true;
    });
    _endHandOver();
  }

  /// Sends who teaches to the backend, which speaks with their voice from
  /// now on (on every device). Only where there is a choice to send.
  Future<void> _saveTutor() async {
    if (widget.choice == null) return;
    try {
      await _learners.saveTutor(_tutor);
    } catch (e) {
      debugPrint('AuthGate: saving the tutor failed: $e');
    }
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

  /// The learner let their voice go to OpenAI, on the tutor page's card. If
  /// it can't be saved, it counts for this run, and they are asked again.
  void _voiceAllowed() => unawaited(
    _learners.allowVoice().then(
      (_) {},
      onError: (Object e) {
        debugPrint('AuthGate: the yes to OpenAI is not saved: $e');
      },
    ),
  );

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
  /// Not while signing out, and only with a session; false then. [talk]: the
  /// conversation it opens with.
  bool _openNotebook([String? talk]) {
    final user = _auth.session?.user.id;
    if (_leaving || user == null || !mounted) return false;
    _notebookOf(user);
    setState(() {
      _notebook = true;
      _notebookTalk = talk;
      _handOver = true;
    });
    _endHandOver();
    return true;
  }

  NotebookStore _notebookOf(String user) {
    if (_notebookStore case final store? when store.ownerId == user) {
      return store;
    }
    _dropNotebook();
    return _notebookStore =
        widget.hooks.notebookFor?.call(user) ??
        NotebookStore.forLearner(user, data: widget.data);
  }

  /// A conversation as the notebook has it by now, for the card right after
  /// it; null if it isn't there, or can't be read.
  Future<ConversationDetail?> _conversation(String id) async {
    final user = _auth.session?.user.id;
    if (_leaving || user == null || !mounted) return null;
    return _notebookOf(user).read(id);
  }

  /// The sentences of [user]'s conversations; null: no backend to ask.
  SayAgainDesk? _sayAgainDesk(String user) {
    final source =
        widget.hooks.sayAgainFor?.call(user) ??
        switch (widget.data?.api) {
          final api? => SayAgainApi(
            api,
            guard: () => _auth.session?.user.id == user,
          ),
          null => null,
        };
    return source == null ? null : SayAgainDesk(source);
  }

  Future<SayAgainRound?> _roundOf(
    String talk, {
    required bool Function() wanted,
  }) async {
    final user = _auth.session?.user.id;
    if (_leaving || user == null || !mounted) return null;
    return _sayAgainDesk(user)?.roundOf(talk, wanted: wanted);
  }

  /// The tutor page has cleared itself away: the sentences take the tutor on.
  bool _openSayAgain(SayAgainRound round) {
    if (_leaving || _auth.session == null || !mounted) return false;
    setState(() {
      _sayAgain = round;
      _handOver = true;
    });
    _endHandOver();
    return true;
  }

  /// They are said, or left: back to the tutor page.
  void _closeSayAgain() {
    if (_sayAgain == null || !mounted) return;
    setState(() {
      _sayAgain = null;
      _handOver = true;
    });
    _endHandOver();
  }

  void _sentencePractised(String talk, int ord) {
    final user = _auth.session?.user.id;
    if (user != null) unawaited(_sayAgainDesk(user)?.practised(talk, ord));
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
    _sayAgain = null;
    final store = _notebookStore;
    _notebookStore = null;
    if (store != null) Timer(_storeGone, store.dispose);
  }

  static const _storeGone = Duration(seconds: 1);

  /// The tutor page has cleared itself away: the settings take Nico on. Not
  /// while signing out, and only with a session; false then.
  bool _openSettings() {
    final user = _auth.session?.user.id;
    if (_leaving || user == null || !mounted) return false;
    if (_settingsStore?.ownerId != user) {
      _dropSettings();
      _settingsStore = SettingsStore(_learners, ownerId: user);
    }
    setState(() {
      _settings = true;
      _handOver = true;
    });
    _endHandOver();
    return true;
  }

  /// The settings have cleared themselves away: back to the tutor page.
  void _closeSettings() {
    if (!_settings || !mounted) return;
    setState(() {
      _settings = false;
      _handOver = true;
    });
    _endHandOver();
  }

  /// Forgets the settings (a sign-in, a sign-out): the next learner never
  /// sees this one's. Disposed once a page still fading out with them is
  /// gone.
  void _dropSettings() {
    _settings = false;
    final store = _settingsStore;
    _settingsStore = null;
    if (store != null) Timer(_storeGone, store.dispose);
    final sheet = _cheatSheetPrefs;
    _cheatSheetPrefs = null;
    if (sheet != null) Timer(_storeGone, sheet.dispose);
  }

  /// What the device keeps about the signed-in learner's Spickzettel in a
  /// call: on or off ("Spickzettel im Gespräch"). One learner's, made when
  /// first needed; a sign-in or a sign-out drops it (with the settings),
  /// and what the device has stays for their next sign-in.
  CheatSheetPrefs? _cheatSheetPrefs;

  CheatSheetPrefs _cheatSheetFor(String user) {
    final now = _cheatSheetPrefs;
    if (now != null && now.ownerId == user) return now;
    if (now != null) Timer(_storeGone, now.dispose);
    final prefs = CheatSheetPrefs(
      ownerId: user,
      store: widget.hooks.cheatSheetStore,
    );
    unawaited(prefs.load());
    return _cheatSheetPrefs = prefs;
  }

  /// How long the Spickzettel waits for the backend to say who the learner
  /// is, when the phone has no copy: then their level alone decides.
  static const _cheatSheetWait = Duration(milliseconds: 1500);

  /// Who the Spickzettel is for, as known now: the phone's copy of the
  /// learner at once, else the backend's answer, else just their level.
  Future<CheatSheetLearner> _cheatSheetLearner() async {
    var me = _learners.keptMe;
    if (me == null) {
      try {
        me = await _learners.me().timeout(_cheatSheetWait);
      } catch (e) {
        debugPrint('AuthGate: the learner, for the Spickzettel: $e');
      }
    }
    return CheatSheetLearner.fromMe(me, tutorName: _tutor.name, level: _level);
  }

  // ---- The course (A0–B1) -----------------------------------------------------

  CourseSwitches get _switches =>
      widget.hooks.course ?? _learners.courseSwitches;

  /// Whether the signed-in learner gets the course: the backend's switch
  /// for their level. Off while either isn't known: the app as it was.
  bool get _course => _switches.courseFor(_level);

  /// The grammar cards they get: B1's come with its course.
  GrammarSet get _grammar =>
      _course ? GrammarSet.current : GrammarSet.current.outsideCourse;

  /// Whether the learner's live calls have limits: the backend's switch.
  bool get _limits => _switches.limitsFor(_level);

  /// The learner's live minutes, when their calls are limited.
  LiveAllowance? get _allowance => _limits ? _learners.allowance : null;

  /// What the tutor page remembers of each learner's minutes in this run
  /// (with the marks the phone keeps).
  final _minutes = <String, MinutesMemory>{};
  MinutesMemory? _minutesFor(String user) => switch (_learners.minutesMarks) {
    final marks? => _minutes[user] ??= MinutesMemory(marks),
    null => null,
  };

  /// The reminder that the minutes are back: only for a learner whose
  /// calls are limited.
  late final Reminders _reminders = widget.hooks.reminders ?? PhoneReminders();
  ReminderDesk? get _reminder => switch (_learners.minutesMarks) {
    final marks? when _limits => ReminderDesk(
      reminders: _reminders,
      marks: marks,
      period: _allowance?.period ?? MinutesPeriod.week,
    ),
    _ => null,
  };

  /// The calls the learner agrees on with the tutor, one object per learner
  /// for the app run.
  late final CallAlerts _callAlerts =
      widget.hooks.callAlerts ?? PhoneCallAlerts();

  /// What the phone says about their appointments goes with the learner, too.
  late final AppointmentAlerts _appointmentAlerts =
      widget.hooks.appointmentAlerts ?? PhoneAppointmentAlerts();
  final _calls = <String, TutorCalls>{};

  /// One after a long break; it goes with the learner.
  late final _invitation = Invitation(
    reminders: widget.hooks.invitation ?? PhoneInvitation(),
    on: () => _features.contains('invitation'),
    tutor: () => _tutor.name,
    help: () => _level == CefrLevel.a0 || _level == CefrLevel.a1,
  );
  TutorCalls? _callsFor(String? user) => switch (_learners.callMarks) {
    final marks? when user != null => _calls[user] ??= TutorCalls(
      alerts: _callAlerts,
      marks: marks,
      invitation: _invitation..here(_now),
    ),
    _ => null,
  };

  /// The agreed call's notification was tapped: whatever page the learner
  /// had open goes, and the tutor page starts the conversation. Nothing for
  /// someone who isn't signed in (any more).
  void _answerTutor() {
    if (!mounted || _leaving || _auth.session == null) return;
    setState(() {
      _backToTutor();
      _call = null;
      _tutorCall = Object();
    });
  }

  /// The reminder of the appointment [item] was tapped: its page opens over the one
  /// that shows, and never starts a conversation (one that runs goes on).
  void _openReminded(String item) {
    if (!mounted || _leaving || _auth.session == null) return;
    final entering =
        _welcoming ||
        _switchOpen ||
        _welcomeSwitch ||
        _waiting ||
        _onboarding ||
        _placement ||
        _mic != null;
    _reminded = entering ? item : null;
    if (!entering) _host()?.open('appointments', item: item);
  }

  /// The app is there (again) with what the phone keeps of this learner: the
  /// features that are on hear of it.
  void _appIsBack() {
    if (!mounted || _leaving) return;
    _saidBy<Object>((place, host) {
      place.appIsBack(host);
      return null;
    });
  }

  /// Every page over the one the gate shows goes.
  void _onlyThisPage() =>
      Navigator.of(context).popUntil((route) => route.isFirst);

  /// Whatever page is open goes, and the tutor page comes, with the tutor on
  /// their stage; true if it wasn't there already.
  bool _backToTutor() {
    _onlyThisPage();
    if (_topics || _place != null) _sendKept();
    final away =
        _topics ||
        _place != null ||
        _notebook ||
        _settings ||
        _sayAgain != null ||
        _probe != null;
    if (away) _nico.handedOverPlace = null;
    _topics = _notebook = _settings = false;
    _place = null;
    _probe = null;
    _sayAgain = null;
    return away;
  }

  /// The profile on the phone changed: a level set in the settings is the
  /// learner's level from now (not while onboarding's answers are still to
  /// be saved: those are newer); the switches may have come.
  void _learnerChanged() {
    if (!mounted || _auth.session == null) return;
    final kept = _unsaved == null ? _learners.keptMe : null;
    final level = kept != null && kept['onboarded'] == true
        ? CefrLevel.fromWire(kept['level'])
        : null;
    setState(() {
      if (level != null) _level = level;
    });
    _topicsStore?.course = _course;
    unawaited(_invitation.here(_now));
    // (Switched off: nothing asks how an appointment was any more.)
    if (_learners.keptMe != null && !_features.contains('appointments')) {
      unawaited(_appointmentAlerts.cancel());
    }
  }

  /// [user]'s topics, made on first use and kept for the app run; read
  /// once then (the phone's copy at once, the backend behind it).
  ///
  /// The store shows the course's steps only to a learner who gets the
  /// course ([TopicStore.course]): told here, and again when the level or
  /// the switches change ([_learnerChanged]).
  TopicStore _topicsFor(String user) {
    final now = _topicsStore;
    if (now != null && now.ownerId == user) {
      now
        ..setCourse(_course, notify: false)
        ..setTutor(_tutor.id, notify: false);
      return now;
    }
    _dropTopics();
    final store = _topicsStore =
        widget.hooks.topicsFor?.call(user) ??
        TopicStore.forLearner(user, data: widget.data);
    store
      ..setCourse(_course, notify: false)
      ..setTutor(_tutor.id, notify: false);
    store.addListener(_topicsChanged);
    return store;
  }

  /// The topics changed (read, a station done): Heute follows.
  void _topicsChanged() {
    if (mounted && !_topics) setState(() {});
  }

  DateTime get _now => (widget.hooks.clock ?? DateTime.now)();

  /// [user]'s course state, read once (the phone's copy at once, the
  /// backend behind it); null without a place to keep one.
  CourseStateRepository? _stateFor(String user) {
    final now = _courseState;
    if (now != null && now.owner == user) return now;
    _dropCourseState();
    final made =
        widget.hooks.courseStateFor?.call(user) ??
        widget.data?.courseStateFor(user);
    if (made == null) return null;
    made.addListener(_courseStateChanged);
    unawaited(made.refresh());
    return _courseState = made;
  }

  void _courseStateChanged() {
    if (mounted && !_topics && _place == null) setState(() {});
  }

  void _dropCourseState() {
    _place = null;
    _doneBefore = null;
    _moment = null;
    final state = _courseState;
    _courseState = null;
    if (state != null) {
      state.removeListener(_courseStateChanged);
      Timer(_storeGone, state.dispose);
    }
  }

  /// The course as it stands for [user] now.
  CourseDesk _deskFor(String user) => CourseDesk(
    topics: _topicsFor(user),
    state: _stateFor(user),
    learner: CourseLearner.fromMe(_learners.keptMe),
    level: _level,
    now: _now,
    allowance: _allowance,
    offline: _topicsStore?.error?.kind == ApiFailure.offline,
    source: widget.hooks.today,
    offers: [
      for (final (:place, says: offer) in _saidBy((p, host) => p.today(host)))
        TodayPlace(place, offer),
    ],
  );

  /// Seconds practised on a page of the course: today's.
  void _practised(int seconds) => unawaited(
    _courseState?.addPractice(TodayProgress.dayOf(_now), seconds: seconds),
  );

  /// What the Heute card shows [user], from what the phone has; the topics
  /// are read the first time. The card remembers what it showed in
  /// [_todaySeen] (this learner's, for this run; the goal's day on the
  /// phone, with the topics' marks).
  TodayView _todayFor(String user) {
    final store = _topicsFor(user);
    if (store.list == null && !store.loading && store.error == null) {
      // After this frame: reading notifies the page.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !store.isDisposed) unawaited(store.load());
      });
    }
    final seen = _todaySeen ??= TodaySeen(marks: store.marks);
    return _deskFor(user).today.seenBy(seen);
  }

  /// What Heute showed this learner in this run ([_todayFor]).
  TodaySeen? _todaySeen;

  /// Something of Heute was tapped: its page comes (the topics page opens a
  /// unit by itself). A Sprechzeit the tutor page starts itself; when it
  /// can't, its unit opens, at Fertig.
  bool _openToday(TodayItem? item) {
    final user = _auth.session?.user.id;
    if (user == null) return false;
    return switch (item) {
      TodayStation(:final topic) ||
      TodayAgain(:final topic) => _openTopics(at: topic.id),
      TodaySprechzeit(:final offer) => _openTopics(at: offer.topic.id),
      TodayReview(:final plan) => _openPlace(
        ReviewPlace(plan, _stateFor(user)?.cards ?? const {}),
      ),
      TodayGrammar(:final card) => _openPlace(GrammarPlace(card.key)),
      TodayLevelCheck() => _openCheck(),
      TodayPlace(:final place, :final offer) => _openFeature(
        place,
        item: offer.item,
      ),
      null => _openTopics(),
    };
  }

  /// The page of the feature [id] comes, from the menu's card or Heute's;
  /// false while it is off.
  bool _openFeature(String id, {String? item}) => switch (_placeOf(id)) {
    final place? => _openPlace(FeaturePlace(place, item: item)),
    null => false,
  };

  /// A page of the course beside Themen: from the menu it takes over from
  /// its grown card, as Themen does; from Themen it fades in.
  bool _openPlace(CoursePlace place) {
    final user = _auth.session?.user.id;
    if (_leaving || user == null || !mounted) return false;
    if (_course) _noteDone(user);
    setState(() {
      _placeFromMenu = !_topics;
      _handOver = !_topics;
      _topics = false;
      _place = place;
    });
    _endHandOver();
    return true;
  }

  /// The features' own pages, and which of the features are on.
  List<Place> get _places => widget.hooks.places ?? places;
  Set<String> get _features => _learners.features;

  /// The page of the feature [id]; null while it is off.
  Place? _placeOf(String id) => !_features.contains(id)
      ? null
      : _places.where((place) => place.id == id).firstOrNull;

  /// The app as the page of a feature sees it; null without the phone's data
  /// or a session: then none of them is there.
  PlaceHost? _host({bool fromCard = false}) {
    final data = widget.data;
    final user = _auth.session?.user.id;
    if (data == null || user == null) return null;
    return GateHost(
      features: _features,
      level: _level,
      tutor: _tutor,
      fromCard: fromCard,
      allowance: _allowance,
      now: _now,
      api: data.api,
      guard: () => _auth.session?.user.id == user,
      docs: data.docsFor(user),
      outbox: data.usable ? data.outbox : null,
      recorder: widget.hooks.takes,
      player: widget.hooks.takePlayer,
      onOpen: (id, item) {
        if (_placeOf(id) case final place?) {
          _openOver(FeaturePlace(place, item: item));
        }
      },
      onGrammar: (rule) {
        if (!_grammar.isEmpty) _openOver(GrammarPlace(rule));
      },
      onTopic: _leaveForTopic,
      onCall: _talk,
    );
  }

  /// What each feature that is on says to [ask], in the menu's order; those
  /// that say nothing left out. One that fails is left out too: nobody loses
  /// the tutor's page for it.
  List<({String place, T says})> _saidBy<T extends Object>(
    T? Function(Place place, PlaceHost host) ask,
  ) {
    final on = _features;
    if (on.isEmpty) return const [];
    return [
      for (final place in _places)
        if (on.contains(place.id))
          if (_asked(place, ask) case final says?)
            (place: place.id, says: says),
    ];
  }

  /// The features whose places have failed in this run.
  final _failing = <String>{};

  T? _asked<T extends Object>(
    Place place,
    T? Function(Place place, PlaceHost host) ask,
  ) {
    final host = _host();
    if (host == null) return null;
    try {
      return ask(place, host);
    } catch (e, stack) {
      // (Said once: the gate asks each time it builds.)
      if (_failing.add(place.id)) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: e,
            stack: stack,
            library: 'the feature ${place.id}',
          ),
        );
      }
      return null;
    }
  }

  /// A page over the one that shows, which stays under it as it is: it fades
  /// in over it, and closes back to it.
  void _openOver(CoursePlace place) {
    if (_leaving || _auth.session == null || !mounted) return;
    final navigator = Navigator.of(context);
    late final CourseRoute route;
    void close() {
      if (route.isCurrent) {
        navigator.pop();
      } else if (route.isActive) {
        navigator.removeRoute(route);
      }
    }

    route = CourseRoute(
      context: context,
      builder: (_) => ValueListenableBuilder(
        valueListenable: _changed,
        builder: (_, _, _) => _placePage(place, close: close, fromCard: false),
      ),
    );
    _over++;
    unawaited(
      navigator.push(route).then((_) {
        _over--;
        _sendKept();
      }),
    );
  }

  /// A page beside Themen (or one over it) is left for the topic [id].
  void _leaveForTopic(String id) {
    if (_leaving || _auth.session == null || !mounted) return;
    _onlyThisPage();
    setState(() => _place = null);
    _openTopics(at: id);
  }

  /// The Stufen-Check of the learner's level, a fresh draw; false while its
  /// units aren't on the phone.
  bool _openCheck() {
    final user = _auth.session?.user.id;
    final level = _level;
    if (user == null || level == null) return false;
    final desk = _deskFor(user);
    final passed = desk.check == CheckStanding.passed;
    final items = passed
        ? const <CheckItem>[]
        : desk.checkItems(widget.hooks.topicsRandom?.call() ?? math.Random());
    if (!passed && items.isEmpty) return _openTopics();
    return _openPlace(LevelCheckPlace(level, items, passed: passed));
  }

  /// The place is left: back to the menu.
  void _closePlace() {
    if (_place == null || !mounted) return;
    unawaited(_courseState?.sendKept());
    _nico.handedOverPlace = TutorPlace.portrait;
    _takeStock();
    setState(() => _place = null);
  }

  /// What the units' exercises said of the learner's rules, kept on the
  /// phone as they were answered, goes out once, as the topics page is left.
  void _sendKept() => unawaited(_courseState?.sendKept());

  /// The menu is left for the course's pages: what is done now.
  void _noteDone(String user) => _doneBefore ??= _deskFor(user).doneNow;

  /// Back in the menu: what came new, for the tutor's silent reaction.
  void _takeStock() {
    final user = _auth.session?.user.id;
    final before = _doneBefore;
    _doneBefore = null;
    if (user == null || before == null || !_course) return;
    final since = _deskFor(user).momentSince(before);
    if (since != null && since.index > (_moment?.index ?? -1)) _moment = since;
  }

  /// The learner takes the level the check opened to them: theirs at once,
  /// saved as the course's.
  void _takeLevel(CefrLevel next) {
    unawaited(_saveLevel(next));
    _doneBefore = null;
    _moment = MenuMoment.proud;
    setState(() => _level = next);
    _topicsStore?.course = _course;
    _closePlace();
  }

  /// Another level, suggested: what the tutor page may ask.
  late final _levels = LevelDesk(
    _learners,
    course: () => _switches,
    sheet: () => switch (_auth.session?.user.id) {
      final user? => _cheatSheetFor(user),
      null => null,
    },
    sheetAt: (level) => const LevelCheatSheet().onByDefault(
      CheatSheetLearner(level: level, tutorName: _tutor.name),
    ),
    check: _checkNow,
    wish: Env.levelOffer,
  );

  /// Where the learner stands with the Stufen-Check of their level; null while
  /// the phone doesn't know what they have done.
  CheckStanding? _checkNow() {
    final user = _auth.session?.user.id;
    if (!_course || user == null) return CheckStanding.closed;
    final desk = _deskFor(user);
    final known = desk.topics.list != null && (desk.state?.known ?? true);
    return known ? desk.check : null;
  }

  Future<void> _saveLevel(CefrLevel next) async {
    try {
      await _learners.saveCourseLevel(next);
    } catch (e) {
      debugPrint('AuthGate: saving the level failed: $e');
    }
  }

  /// The page of [place]. [close]: how it leaves (the gate's own, or the
  /// route's over the notebook).
  Widget _placePage(
    CoursePlace place, {
    required VoidCallback close,
    required bool fromCard,
  }) {
    final help = _level == CefrLevel.a0 || _level == CefrLevel.a1;
    final state = _courseState;
    final page = switch (place) {
      ReviewPlace(:final plan, :final cards) => ReviewScreen(
        plan: plan,
        cards: cards,
        help: help,
        tutor: _tutor.id,
        grammar: _grammar,
        learner: state,
        level: _level,
        seed: _now.day,
        clock: widget.hooks.clock,
        fromCard: fromCard,
        onAnswered: (key, card) => unawaited(state?.keepCards({key: card})),
        onFinished: () {
          unawaited(state?.sendKept());
          _moment ??= MenuMoment.nod;
        },
        onClose: close,
      ),
      GrammarPlace(:final pattern) => GrammarScreen(
        cards: _grammar,
        level: _level,
        course: _course,
        learner: state,
        openAt: pattern,
        clock: widget.hooks.clock,
        fromCard: fromCard,
        onClose: close,
      ),
      LevelCheckPlace(:final level, :final items, :final passed) =>
        LevelCheckScreen(
          level: level,
          items: items,
          passedBefore: passed,
          titleOf: (id) => _topicsStore?.topicOf(id)?.titleDe ?? id,
          help: help,
          tutor: _tutor.id,
          seed: _now.day,
          fromCard: fromCard,
          onResult: (passed) => unawaited(
            state?.saveCards({
              LevelCheck.keyOf(level): {'passed': passed},
            }),
          ),
          onNextLevel: _takeLevel,
          onTopic: _leaveForTopic,
          grammar: _grammar,
          // (From one of the course's pages to another: no card grows.)
          onRule: (rule) => setState(() {
            _placeFromMenu = _handOver = false;
            _place = GrammarPlace(rule);
          }),
          onRuleAnswered: (rule, right) =>
              state?.practisedRule(rule, right: right),
          onClose: close,
        ),
      FeaturePlace(:final place, :final item) => switch (_host(
        fromCard: fromCard,
      )) {
        final host? => place.page(host, item: item, close: close),
        null => const SizedBox.shrink(),
      },
    };
    return CountsPractice(
      key: ValueKey('place-${place.runtimeType}-${identityHashCode(place)}'),
      onSeconds: place is FeaturePlace && !place.place.isPractice
          ? null
          : _practised,
      child: page,
    );
  }

  /// The course in the notebook's Üben; null for a learner without it.
  NotebookCourse? _notebookCourse() {
    final user = _auth.session?.user.id;
    if (!_course || user == null) return null;
    final state = _stateFor(user);
    if (state == null) return null;
    void over(BuildContext context, CoursePlace place) {
      final navigator = Navigator.of(context);
      unawaited(
        navigator
            .push(
              CourseRoute(
                context: context,
                builder: (_) =>
                    _placePage(place, close: navigator.pop, fromCard: false),
              ),
            )
            .then((_) => _courseState?.sendKept()),
      );
    }

    return NotebookCourse(
      grammar: _grammar,
      learner: state,
      review: () => _deskFor(user).review,
      openReview: (context) =>
          over(context, ReviewPlace(_deskFor(user).review, state.cards)),
      openGrammar: (context, pattern) => over(context, GrammarPlace(pattern)),
    );
  }

  /// The Stufen-Check under the level's core units, once it is open.
  WidgetBuilder? _checkCard(String user) {
    final level = _level;
    final standing = _deskFor(user).check;
    if (level == null || standing == CheckStanding.closed) return null;
    return (context) => LevelCheckCard(
      level: level,
      passed: standing == CheckStanding.passed,
      help: level == CefrLevel.a0 || level == CefrLevel.a1,
      onTap: _openCheck,
    );
  }

  /// "Themen": the topics page comes. No tutor there: the menu's card has
  /// grown to fill the screen, and the topics take over from it at once,
  /// under its cover (`TopicsArrival.fromCard`). Not while signing out, and
  /// only with a session; false then. [at]: the topic it opens by itself;
  /// [show]: the topic whose card it brings into view, opening nothing.
  bool _openTopics({String? at, String? show}) {
    final user = _auth.session?.user.id;
    if (_leaving || user == null || !mounted) return false;
    _topicsFor(user);
    if (_course) _noteDone(user);
    setState(() {
      _topics = true;
      _topicsAt = at;
      _topicsShow = show;
      _handOver = true;
    });
    _endHandOver();
    return true;
  }

  /// The topics page leaves: the tutor page fades in, with the menu open
  /// and Nico in his portrait, where the learner came from.
  void _closeTopics() {
    if (!_topics || !mounted) return;
    _sendKept();
    _nico.handedOverPlace = TutorPlace.portrait;
    _takeStock();
    setState(() => _topics = false);
  }

  /// "Diskutier es live mit {tutor}" on a preparation's Fertig: the topics
  /// page leaves, the tutor page comes with him on his stage (the menu
  /// closed), and starts the usual conversation by itself, about [topic]
  /// (the backend adds one line about it to his instructions).
  void _discuss(Topic topic) {
    if (_topics) _talk(CallRequest(topic: topic.id));
  }

  /// "Sprechzeit · 4 Min." on a unit's Fertig (the course): as "Diskutier
  /// es live", but the call is the unit's Sprechzeit (`mode=mission`).
  void _sprechzeit(Topic topic) {
    if (_topics) _talk(CallRequest(topic: topic.id, mission: true));
  }

  /// A conversation asked for on any page: that page leaves, the tutor page
  /// comes with him on his stage (the menu closed), and starts it by itself.
  /// Is the tutor page there already, it clears itself first. Not while
  /// signing out, and only with a session.
  void _talk(CallRequest request) {
    if (_leaving || _auth.session == null || !mounted) return;
    setState(() {
      if (_backToTutor()) {
        _startOnOpen = true;
      } else {
        _tutorCall = Object();
      }
      _call = request;
    });
    _endHandOver();
  }

  /// "Probe mit Emma" on a unit's Fertig: the topics page goes, and the
  /// tutor comes onto their stage to play the scene.
  void _rehearse(Topic topic) {
    final detail = _topicsStore?.detailOf(topic.id);
    if (!_topics || !mounted || detail == null) return;
    _sendKept();
    final script = ProbeScript.of(
      detail,
      tutorId: _tutor.id,
      feminine: _tutor.gender == TutorGender.female,
    );
    if (script == null) return;
    _nico.handedOverPlace = null;
    setState(() {
      _topics = false;
      _probe = script;
    });
    _endHandOver();
  }

  /// The scene is left ("×", back, its "Fertig"): back to the Themen list,
  /// its unit's card in view and nothing opened (2026-12-18; until then the
  /// unit opened by itself, at Fertig). Its marks, and its check if the
  /// scene finished it, come as the page always brings them.
  void _closeProbe() {
    final topic = _probe?.topicId;
    if (!mounted || topic == null) return;
    setState(() => _probe = null);
    _openTopics(show: topic);
  }

  /// A call with limits ended: what is left, and the unit's
  /// Sprechzeit mark (the backend sets it), are asked again.
  void _callEnded() {
    _levels.talkEnded();
    unawaited(
      _learners.refreshAllowance().then((_) {
        if (!mounted) return;
        setState(() {});
        // The day's live seconds count for its practice too.
        final live = _allowance?.liveOn(_now) ?? 0;
        if (live > 0) {
          unawaited(
            _courseState?.addPractice(TodayProgress.dayOf(_now), live: live),
          );
        }
      }),
    );
    // (What the brain noted in it: Heute's grammar card, the review.)
    unawaited(_courseState?.refresh());
    final store = _topicsStore;
    if (store != null && !store.isDisposed) unawaited(store.load());
  }

  /// The Sprechzeit the orb stage offers first (the course): the next unit
  /// whose stations are done and whose Sprechzeit isn't.
  SprechzeitOffer? _offerFor(String user) {
    final store = _topicsFor(user);
    final units = TopicsScreen.ordered(
      store.list?.at(TopicLevel.ofLearner(_level)) ?? const [],
      course: true,
    );
    return SprechzeitOffer.next(units, _allowance, DateTime.now());
  }

  /// What Fertig needs to lead a unit on to the tutor.
  SpeakingBridge _bridge() => SpeakingBridge(
    tutorId: _tutor.id,
    tutorName: _tutor.name,
    onSprechzeit: _sprechzeit,
    onProbe: _rehearse,
    allowance: () => _allowance,
    offline: () => _topicsStore?.error?.kind == ApiFailure.offline,
  );

  /// Forgets the topics (a sign-in, a sign-out): the next learner never sees
  /// this one's results.
  void _dropTopics() {
    _topics = false;
    _topicsAt = null;
    _topicsShow = null;
    _todaySeen = null;
    _call = null;
    _probe = null;
    _dropCourseState();
    final store = _topicsStore;
    _topicsStore = null;
    if (store != null) {
      store.removeListener(_topicsChanged);
      Timer(_storeGone, store.dispose);
    }
  }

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
    } on ApiException catch (e) {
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
  /// them. One more try if they didn't go through; and what the device kept
  /// while the backend was away (settings too) goes now.
  Future<void> _beforeConnect() async {
    await _saving;
    if (_unsaved != null) await (_saving = _save());
    if (_unsavedPlacement != null) await (_saving = _savePlacement());
    await _learners.sync();
  }

  /// Signing out: the settings page stays, showing that it's under way,
  /// until it's done, then fades to the sign-in page (or the carousel). It stays at least
  /// [_signOutAtLeast], so the learner sees it happen and Nico's nod
  /// lands, and at most [_signOutAtMost]: the local session is gone at
  /// once, and a server that's slow to revoke it needn't hold anyone up.
  ///
  /// [deleted]: their account is gone ([_deleteAccount]), so nothing is left
  /// to send.
  Future<void> _signOut({bool deleted = false}) async {
    if (_leaving) return;
    setState(() => _leaving = true);
    try {
      await Future.wait<void>([
        Future<void>.delayed(_signOutAtLeast),
        () async {
          // What's still on its way goes first, if it can within a moment.
          if (!deleted) await widget.data?.flush(timeout: _flushAtSignOut);
          await _auth
              .signOut(forGood: deleted)
              .timeout(_signOutAtMost, onTimeout: () {});
        }(),
      ]);
    } catch (e) {
      // The local session is gone either way; never leave the page stuck.
      debugPrint('AuthGate: signing out: $e');
    }
    await _release();
    if (!mounted) return;
    _dropNotebook();
    _dropSettings();
    _dropTopics();
    setState(() {
      _leaving = false;
      _onboarding = false;
      _chosen = false;
      _arrival = ChoiceArrival.opening;
      _forgetLearner();
    });
  }

  /// The learner's data leaves the phone with them, and so does the reminder
  /// of their minutes.
  Future<void> _release() async {
    unawaited(_reminders.cancel());
    unawaited(_callAlerts.cancel());
    unawaited(_appointmentAlerts.cancel());
    unawaited(_invitation.gone());
    _tutorCall = _reminded = null;
    try {
      await widget.data?.release();
    } catch (e) {
      debugPrint('AuthGate: wiping the phone\'s data: $e');
    }
  }

  /// "Endgültig löschen": the backend deletes the account and all that is
  /// theirs; then they go as when signing out, and the sign-in page says that
  /// it is done. Throws if it couldn't: nothing has changed here then, and the
  /// settings page says so.
  Future<void> _deleteAccount() async {
    if (_leaving) return;
    final user = _auth.session?.user.id;
    await _learners.deleteAccount();
    // What stays on the phone when signing out: they won't be back.
    if (user != null) unawaited(_cheatSheetFor(user).forget());
    await _signOut(deleted: true);
    if (!mounted) return;
    showToast(
      context,
      title: DeleteAccount.done,
      message: DeleteAccount.doneEn,
    );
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
    _menuOpened = false;
    _mic = null;
    _micFor = null;
    _startOnOpen = false;
    _placementOffered = null;
    _placement = false;
    _placementFor = null;
    _unsavedPlacement = null;
    _levels.forget();
  }

  /// The phone's data becomes [user]'s: another learner's is wiped first.
  void _claim(String user) {
    final data = widget.data;
    if (data == null) return;
    unawaited(
      data
          .claim(user)
          .then(
            (_) => _appIsBack(),
            onError: (Object e) {
              debugPrint('AuthGate: the phone\'s data: $e');
            },
          ),
    );
  }

  @override
  void dispose() {
    unawaited(_sessions?.cancel());
    unawaited(_callTaps?.cancel());
    unawaited(_reminderTaps?.cancel());
    _returns.dispose();
    _waitTimer?.cancel();
    _learners.close();
    _notebookStore?.dispose();
    _settingsStore?.dispose();
    _cheatSheetPrefs?.dispose();
    unawaited(_learnerChanges?.cancel());
    _changed.dispose();
    _topicsStore?.removeListener(_topicsChanged);
    _topicsStore?.dispose();
    for (final presence in _presences.values) {
      presence.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_over > 0) {
      // After this frame: the pages over this one aren't built with it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _changed.value++;
      });
    }
    return StreamBuilder<AuthState>(
      stream: _auth.changes,
      builder: (context, snapshot) {
        final session = snapshot.data?.session ?? _auth.session;
        final Widget page;
        final choice = widget.choice;
        if (((session == null && !_leaving) || _welcoming) &&
            choice != null &&
            !_chosen) {
          final chosen = choice.chosen;
          page = TutorChoiceScreen(
            key: ValueKey('choice-$_attempt'),
            tutors: [for (final tutor in choice.order) _presenceOf(tutor)],
            first: chosen == null ? 0 : choice.order.indexOf(_tutor),
            arrival: _arrival,
            nudges: chosen == null,
            onChosen: _chose,
            voice: widget.hooks.voice,
            clock: widget.hooks.clock,
          );
        } else if ((session == null && !_leaving) || _welcoming) {
          page = SignInScreen(
            key: ValueKey('sign-in-$_attempt-${_tutor.id}'),
            presence: _nico,
            entry: _chosen ? SignInEntry.greeted : SignInEntry.opening,
            onBack: _chosen ? _backToChoice : null,
            onSignIn: _signIn,
            onWelcomed: _welcomed,
            voice: widget.hooks.voice,
            tiltEvents: widget.hooks.tiltEvents,
            clock: widget.hooks.clock,
          );
        } else if (_switchOpen && choice != null) {
          page = TutorChoiceScreen(
            key: const ValueKey('choice-switch'),
            tutors: [for (final tutor in choice.order) _presenceOf(tutor)],
            first: choice.order.indexOf(_tutor),
            arrival: ChoiceArrival.switching,
            current: _nico,
            onBack: _closeChoice,
            onChosen: _switchTo,
            nudges: false,
            voice: widget.hooks.voice,
            clock: widget.hooks.clock,
          );
        } else if (_welcomeSwitch) {
          page = SignInScreen(
            key: ValueKey('welcome-${_tutor.id}'),
            presence: _nico,
            entry: SignInEntry.welcoming,
            // (Signed in already: nobody signs in here.)
            onSignIn: (_) async => false,
            onWelcomed: _switched,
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
            talk: _notebookTalk,
            onClose: _closeNotebook,
            course: _notebookCourse(),
          );
        } else if (AuthGate.showsSettings(
          open: _settings,
          owner: _settingsStore?.ownerId,
          user: session?.user.id,
          leaving: _leaving,
        )) {
          page = SettingsScreen(
            key: ValueKey('settings-${_tutor.id}'),
            presence: _nico,
            store: _settingsStore!,
            course: _switches,
            cheatSheet: _cheatSheetFor(_settingsStore!.ownerId),
            cheatSheetSource: const LevelCheatSheet(),
            reminder: _reminder,
            calls: _callsFor(session?.user.id),
            more: [
              for (final place in _places)
                if (_features.contains(place.id))
                  (
                    place: place.id,
                    build: (rows) =>
                        _asked(place, (p, host) => p.settings(host, rows)),
                  ),
            ],
            onClose: _closeSettings,
            onSwitchTutor: choice == null ? null : _openChoice,
            onSignOut: _signOut,
            onDeleteAccount: _deleteAccount,
          );
        } else if (_probe != null && session != null && !_leaving) {
          final script = _probe!;
          page = CountsPractice(
            key: ValueKey('probe-${script.topicId}'),
            onSeconds: _practised,
            child: ProbeScreen(
              presence: _nico,
              script: script,
              help: _level == CefrLevel.a0 || _level == CefrLevel.a1,
              voice: widget.hooks.voice,
              recorder: widget.hooks.takes,
              player: widget.hooks.takePlayer,
              onRehearsed: () => unawaited(
                _topicsStore?.stationDone(script.topicId, Station.probe),
              ),
              onDone: _closeProbe,
            ),
          );
        } else if (_sayAgain != null && session != null && !_leaving) {
          final round = _sayAgain!;
          page = CountsPractice(
            key: ValueKey('say-again-${round.talk}'),
            onSeconds: _course ? _practised : null,
            child: SayAgainScreen(
              presence: _nico,
              round: round,
              help: _level == CefrLevel.a0 || _level == CefrLevel.a1,
              voice: switch (widget.hooks.voice) {
                final make? => (name, _, lipSync) => make(name, lipSync),
                null => null,
              },
              recorder: widget.hooks.takes,
              player: widget.hooks.takePlayer,
              onPractised: (ord) => _sentencePractised(round.talk, ord),
              onDone: _closeSayAgain,
            ),
          );
        } else if (_place != null && session != null && !_leaving) {
          page = _placePage(
            _place!,
            close: _closePlace,
            fromCard: _placeFromMenu,
          );
        } else if (AuthGate.showsTopics(
          open: _topics,
          owner: _topicsStore?.ownerId,
          user: session?.user.id,
        )) {
          page = TopicsScreen(
            key: const ValueKey('topics'),
            store: _topicsStore!
              ..setCourse(_course, notify: false)
              ..setTutor(_tutor.id, notify: false),
            onClose: _closeTopics,
            level: _level,
            course: _course,
            openTopic: _topicsAt,
            showTopic: _topicsShow,
            tutorName: _tutor.name,
            tutorId: _tutor.id,
            onDiscuss: _discuss,
            speaking: _course ? _bridge() : null,
            grammar: _course ? _stateFor(session!.user.id) : null,
            below: _course ? _checkCard(session!.user.id) : null,
            onPractice: _course ? _practised : null,
            arrival: TopicsArrival.fromCard,
            random: widget.hooks.topicsRandom?.call(),
          );
        } else {
          if (_reminded case final item?) {
            _reminded = null;
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _openReminded(item),
            );
          }
          // The course (A0–B1): Heute first in the menu, and the page opens
          // with the menu the first time after the entrance (not when a
          // conversation starts by itself).
          final user = session?.user.id;
          final course = _course && user != null;
          final menu =
              course &&
              !_menuOpened &&
              !_startOnOpen &&
              _tutorCall == null &&
              _call == null;
          page = LiveTutorScreen(
            key: ValueKey('tutor-${_tutor.id}'),
            presence: _nico,
            beforeConnect: _beforeConnect,
            onNotebook: _openNotebook,
            onSettings: _openSettings,
            onTopics: _openTopics,
            // Grammatik beside Themen, for who has the course, once the
            // cards are on the phone (where the notebook's Üben offered it
            // until 2026-12-18).
            onGrammar: course && !_grammar.isEmpty
                ? () => _openPlace(const GrammarPlace(null))
                : null,
            places: [
              for (final (:place, says: card) in _saidBy(
                (p, host) => p.menu(host),
              ))
                (place: place, card: card),
            ],
            onPlace: _openFeature,
            onWriting: _placeOf('chat') == null
                ? null
                : () => _host()?.open('chat'),
            today: course ? _todayFor(user) : null,
            onToday: course ? _openToday : null,
            moment: course ? _moment : null,
            onMomentTaken: () => _moment = null,
            menuOnOpen: menu,
            onMenuTaken: () => _menuOpened = true,
            onMicNeeded: _openMic,
            micAccess: widget.hooks.mic,
            voiceAllowed: () => _learners.voiceConsent?.allows ?? false,
            onVoiceAllowed: _voiceAllowed,
            startOnOpen: _startOnOpen,
            request: _call,
            onRequestTaken: () => _call = null,
            offer: course && !_startOnOpen && _call == null
                ? _offerFor(user)
                : null,
            allowance: _allowance,
            minutes: user == null ? null : _minutesFor(user),
            reminder: _reminder,
            calls: _callsFor(user),
            level: _levels,
            tutorCall: _tutorCall,
            onTutorCallTaken: () => _tutorCall = null,
            missionSheet: (topic) => switch (_topicsStore?.topicOf(topic)) {
              final unit? => SprechzeitOffer.sheetItems(
                unit,
                _topicsStore?.detailOf(topic),
              ),
              null => const [],
            },
            personalSheet: course ? () => _deskFor(user).sheetItems : null,
            onCallRecord: _learners.callRecord,
            onNextCall: _learners.nextCall,
            onConversation: _conversation,
            onOpenConversation: _openNotebook,
            sayAgain: _roundOf,
            onSayAgain: _openSayAgain,
            onCallEnded: _callEnded,
            // (The list: the unit's new mark, and what comes next.)
            onBackToTopics: _openTopics,
            onBackToPlay: (play, item) {
              if (_placeOf(play) == null) return false;
              _host()?.open(play, item: item);
              return true;
            },
            guideOf: (play) => switch ((_placeOf(play), _host())) {
              (final place?, final host?) => place.guide(host),
              _ => null,
            },
            titleOf: (topic) => _topicsStore?.topicOf(topic)?.titleDe ?? topic,
            help: _level == CefrLevel.a0 || _level == CefrLevel.a1,
            cheatSheet: switch (session?.user.id) {
              final user? => CheatSheetSetup(
                source: const LevelCheatSheet(),
                learner: _cheatSheetLearner,
                prefs: _cheatSheetFor(user),
              ),
              null => null,
            },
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
