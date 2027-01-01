import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../cheatsheet/cheat_sheet_setup.dart';
import '../course/allowance.dart';
import '../course/course_desk.dart';
import '../course/minutes_marks.dart';
import '../course/minutes_reminder.dart';
import '../course/tutor_calls.dart';
import '../course/say_again.dart' show SayAgainRound;
import '../course/sprechzeit.dart';
import '../course/today.dart';
import '../level/level_card.dart';
import '../level/level_desk.dart';
import '../level/level_offer.dart';
import '../live/call_help.dart';
import '../live/call_lines.dart';
import '../live/call_request.dart';
import '../live/call_turn.dart';
import '../live/expression_director.dart';
import '../live/gpt_live_client.dart' show LiveOwn, LiveRefused, LiveTutorCall;
import '../live/live_tutor_session.dart';
import '../live/mic_access.dart';
import '../notebook/notebook_models.dart';
import '../places/place.dart';
import '../places/play_guide.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../tutors/tutor.dart';
import '../tutors/tutor_texts.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/answer_chip.dart';
import '../widgets/app_toast.dart';
import '../widgets/call_button.dart';
import '../widgets/cheatsheet/cheat_sheet.dart';
import '../widgets/hub/hub_button.dart';
import '../widgets/hub/hub_card.dart';
import '../widgets/hub/hub_entries.dart';
import '../widgets/hub/hub_view.dart';
import '../widgets/hub/today_card.dart';
import '../widgets/live_captions.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/orb_waves.dart';
import '../widgets/rise.dart';
import '../widgets/spoken_language.dart';
import '../widgets/spoken_text.dart';
import '../widgets/sprechzeit/minute_wreath.dart';
import '../widgets/sprechzeit/minutes_offer.dart';
import '../widgets/sprechzeit/recap_card.dart';
import '../widgets/sprechzeit/time_ring.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_orb.dart';
import '../widgets/tutor_placement.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';
import '../widgets/voice_consent_card.dart';
import '../widgets/voice_glow.dart';
import 'lesson_screen.dart';
import 'line_player.dart';
import 'onboarding_lines.dart';
import 'spoken_progress.dart';
import 'topics_screen.dart';

/// Talking with Nico: he stands where the sign-in page left him
/// ([TutorStage]), with the mic orb under him and a toolbar along the top.
///
/// Taking him over from the sign-in page ([presence]), the page changes
/// nothing on him: the same face in the same place, still smiling the
/// welcome's smile ([TutorPresence.handedOverMood]). Only the page's own
/// controls come in: the orb grows in, then the toolbar. A moment later his
/// smile relaxes on its own, and from then on the conversation sets his face.
///
/// No words ask for the tap that starts a conversation: the orb does, by
/// itself ([OrbState.inviting]). A tap while the microphone isn't allowed
/// doesn't bring the system's question cold: the page clears itself away
/// and hands Nico to the mic page ([onMicNeeded]), where he asks for it
/// himself; back from there with the mic allowed, the conversation starts
/// by itself ([startOnOpen]). If no tap comes for a while, Nico glances
/// down at it and it answers with a wave of light, a few times, further and
/// further apart.
///
/// In a call nothing on the page moves but his face, the words and the orb's
/// light (2026-12-25). What he says and what the learner says stand under him,
/// each in a place of their own that is there from the first word to the last
/// ([LiveCaptions]) and takes no room from him. Whose turn it is, the orb
/// alone shows, by its colour, its sign and its size (`CallTurn`); under it is
/// nothing. The page says only what the orb can't ([CallLine]), where the
/// learner's words stand otherwise. The orb keeps its height before, during
/// and after a call, and the two buttons a call needs stand beside it.
///
/// A conversation that can't start (the backend down, no microphone, a
/// sign-in that ran out) says so in a toast from the top, as the sign-in
/// page does, and Nico looks reassuring for a moment; the orb is ready for
/// another try at once.
///
/// While no conversation runs, one glass button at the top right opens the
/// menu (2026-12-15), and so does a swipe up: Nico makes room. The page's
/// words clear first (the last conversation's captions, a line under the
/// orb); the orb sinks away, and he glides up into his round portrait at the
/// top left
/// ([TutorPlacement]), the same face all the way; beside him his name, and
/// under him the places the page leads to come in as cards ([HubView]).
/// The button's dots have turned into a ×; it, a swipe down or Android's
/// back closes the menu the same way back.
///
/// From the menu, the notebook ([onNotebook]) and the settings
/// ([onSettings]) take him on in the portrait as he is: the menu's own
/// things leave, then the page switches, and he doesn't move. Back from
/// them, the page opens with the menu open, his portrait where it was
/// ([TutorPresence.handedOverPlace]). "Themen" ([onTopics]) has no tutor:
/// its card grows into the page, and the topics take over from it; so does
/// "Grammatik" ([onGrammar]), right after it, for a learner with the course.
///
/// While a call runs, a learner whose Spickzettel is on ([cheatSheet]; by
/// default up to B1) has help within reach: "Hilfe" beside the orb, and a
/// sheet over the lower half of the page that never covers Nico's face or
/// touches the call ([CheatSheet]). What it holds is read as each call
/// starts, from its source (`CheatSheetSource`), for the topic the call is
/// about.
///
/// The learner's minutes (2026-12-18, "deine 10 Minuten"; a week's since
/// 2026-12-22), for one whose calls are limited ([allowance]): the offer
/// stands in the free space under the tutor while no call runs, a big number
/// with "deine Minuten mit Emma" and that they come back every week
/// ([MinutesOffer]). The orb wears nothing
/// until a call runs: then the minutes are fine arcs around it, one a minute
/// ([MinuteWreath]), which empty as the call spends them. The first time, the
/// tutor gives them in words; each new week the number counts up once; after a
/// call the last words rest a while, then it rolls on to what is left.
/// Used up, the orb is quiet and the offer says they're back on Monday, with
/// the reminder ([reminder]) one tap away.
///
/// (From 2026-12-16 to 2026-12-17 a warm-up rose here before a call: a page
/// of tiles under Nico, with lines of his own. It went: a tap on the orb
/// starts the conversation, as before it.)
class LiveTutorScreen extends StatefulWidget {
  const LiveTutorScreen({
    super.key,
    this.presence,
    this.beforeConnect,
    this.onNotebook,
    this.onSettings,
    this.onTopics,
    this.onGrammar,
    this.places = const [],
    this.onPlace,
    this.onWriting,
    this.onMicNeeded,
    this.micAccess,
    this.voiceAllowed,
    this.onVoiceAllowed,
    this.startOnOpen = false,
    this.request,
    this.onRequestTaken,
    this.help = false,
    this.today,
    this.moment,
    this.onMomentTaken,
    this.onToday,
    this.menuOnOpen = false,
    this.onMenuTaken,
    this.cheatSheet,
    this.session,
    this.offer,
    this.allowance,
    this.missionSheet,
    this.personalSheet,
    this.onCallRecord,
    this.onNextCall,
    this.onConversation,
    this.onOpenConversation,
    this.onCallEnded,
    this.onBackToTopics,
    this.onBackToPlay,
    this.guideOf,
    this.titleOf,
    this.minutes,
    this.reminder,
    this.calls,
    this.level,
    this.tutorCall,
    this.onTutorCallTaken,
    this.lineVoice,
    this.sayAgain,
    this.onSayAgain,
  });

  /// The next call the learner agrees on with the tutor in a conversation;
  /// null: the tutor offers none.
  final TutorCalls? calls;

  /// Another level that is suggested to the learner: this page asks about it
  /// ([LevelCard]) once nothing else is in the way. Null: never.
  final LevelDesk? level;

  /// The notification of that call was tapped: the conversation starts by
  /// itself, whatever of this page shows. A new object for each tap.
  final Object? tutorCall;

  /// The page has taken [tutorCall] on.
  final VoidCallback? onTutorCallTaken;

  /// The sentences of the conversation that just ended, ready to be said
  /// again (`SayAgainDesk.roundOf`); null: none are offered.
  final Future<SayAgainRound?> Function(
    String id, {
    required bool Function() wanted,
  })?
  sayAgain;

  /// Leads to them; false if it can't open now.
  final bool Function(SayAgainRound round)? onSayAgain;

  /// Whether the learner lets their voice go to OpenAI (`VoiceConsent`), read
  /// each time a conversation is to start: without it a card asks them first
  /// ([VoiceConsentCard]). Null: not asked (the previews).
  final bool Function()? voiceAllowed;

  /// They said yes, on that card.
  final VoidCallback? onVoiceAllowed;

  /// What the phone remembers of the learner's minutes ([allowance]):
  /// whether the tutor has given them in words, the day they last lit up,
  /// the number as last shown. Null: none of those moments plays.
  final MinutesMemory? minutes;

  /// The reminder that the minutes are back; null: none offered.
  final ReminderDesk? reminder;

  /// Tests only: the voice of the tutor's recorded lines here (the gift).
  @visibleForTesting
  final VoiceMaker? lineVoice;

  /// A topic's German title ("Beim Bäcker"), for the recap card.
  final String Function(String topic)? titleOf;

  /// The course (A0–A2): the unit whose Sprechzeit is next, offered first on
  /// the orb stage ("Sprechzeit: Beim Bäcker · 4 Min."; a tap on the orb
  /// starts it), with "Frei sprechen" as the quiet second choice. Null: the
  /// orb starts a free conversation, as always.
  final SprechzeitOffer? offer;

  /// The learner's live minutes, when their calls are limited: the offer
  /// under the tutor (in a call, the arcs around the orb) says what is left.
  final LiveAllowance? allowance;

  /// A unit's three phrases, first on the Spickzettel in its Sprechzeit.
  final List<CheatSheetItem> Function(String topic)? missionSheet;

  /// What a free conversation's Spickzettel holds of this learner's own
  /// (the course: words due, the pattern being practised); null: nothing.
  final List<CheatSheetItem> Function()? personalSheet;

  /// How a call went (`GET /v1/me/calls/{id}`), for the recap card after a
  /// Sprechzeit; null: no recap.
  final Future<CallRecord?> Function(String id)? onCallRecord;

  /// The call agreed on in the conversation that has just ended
  /// (`GET /v1/me/next-call`), for what was said as the learner hung up; null:
  /// only what the tutor tells the phone while they talk counts.
  final Future<KeptCall?> Function()? onNextCall;

  /// A conversation as the notebook has it by now, for the recap card after
  /// a free one; null if there is nothing (yet). Null: no such card.
  final Future<ConversationDetail?> Function(String id)? onConversation;

  /// That card's "Zum Notizbuch": the notebook with this conversation open,
  /// once the page has cleared itself away. False if it couldn't open.
  final bool Function(String id)? onOpenConversation;

  /// A call with limits (or a Sprechzeit) ended: what is left, and the
  /// unit's Sprechzeit mark, may have changed.
  final VoidCallback? onCallEnded;

  /// The recap's "Zu den Themen": the topics page. False if it couldn't
  /// open.
  final bool Function()? onBackToTopics;

  /// The recap's button after a conversation with a script of its own
  /// ([CallRequest.play]): that feature's page, at what was played. False if
  /// it couldn't open.
  final bool Function(String play, String? item)? onBackToPlay;

  /// What that feature brings to such a conversation; null: nothing.
  final PlayGuide? Function(String play)? guideOf;

  /// Runs before each conversation connects (`LiveTutorSession`), e.g. to
  /// finish saving the onboarding answers it's personalised from.
  final Future<void> Function()? beforeConnect;

  /// Nico, shared with the page that handed him over; null gives the page
  /// its own. The same one for the page's whole life.
  final TutorPresence? presence;

  /// Opens the notebook from the menu, once the menu's own things have
  /// gone and Nico is handed over in his portrait
  /// ([TutorPresence.handedOverMood], [TutorPresence.handedOverPlace]);
  /// false if it couldn't, and the menu comes back. Null: not in the menu.
  final bool Function()? onNotebook;

  /// Opens the settings ("Einstellungen") from the menu, as the notebook.
  final bool Function()? onSettings;

  /// Opens the topic trainings ("Themen") from the menu, once its card has
  /// grown into the page: the topics page takes over from that at once,
  /// with no fade (`TopicsArrival.fromCard`). False if it couldn't, and the
  /// menu comes back. Null: not in the menu.
  final bool Function()? onTopics;

  /// Opens Grammatik (the course: every rule with its exercises) from the
  /// menu, once its card has grown into the page, as "Themen" does. False
  /// if it couldn't, and the menu comes back. Null: not in the menu (a
  /// learner without the course, or the cards not on the phone yet).
  final bool Function()? onGrammar;

  /// The features' own pages the menu leads to, between Grammatik and the
  /// notebook, by their names. A tap opens one ([onPlace]) once its card has
  /// grown into the page, as "Themen" does; false if it couldn't, and the menu
  /// comes back.
  final List<({String place, PlaceCard card})> places;
  final bool Function(String place)? onPlace;

  /// The page for writing with the tutor, over this one; offered under the
  /// quiet orb once the live minutes are used up. Null: there is none.
  final VoidCallback? onWriting;

  /// Opens the mic page, once this page has cleared itself away and handed
  /// Nico over, as for the notebook; false if it couldn't, and the page
  /// comes back. Null: a tap on the orb starts the conversation whatever the
  /// mic's permission, and the session asks for it.
  final bool Function()? onMicNeeded;

  /// Heute (the course, A0–A2): today's plan and how the day is going, the
  /// menu's first card; null: no such card.
  final TodayView? today;

  /// Something of Heute is tapped (null: no plan is known yet): its card
  /// grows into the page it leads to, as "Themen" does. False: it didn't
  /// open. (A Sprechzeit is this page's own: the menu closes and the call
  /// starts.)
  final bool Function(TodayItem? item)? onToday;

  /// What the learner did on the page they come back from: the tutor's
  /// silent reaction, once, in their portrait ([MenuMoment]); null: none.
  final MenuMoment? moment;
  final VoidCallback? onMomentTaken;

  /// The page opens with its menu (the course, A0–A2, after the entrance):
  /// once it is in, the tutor goes into their portrait and the cards come,
  /// by the menu's own motion. Not with [startOnOpen].
  final bool menuOnOpen;

  /// The page has taken [menuOnOpen] on: it is on the screen with that wish,
  /// so whoever asked needn't ask again. Said when the page itself starts
  /// (which can be some frames after its widget was first built: a page
  /// that fades in), not before. A wish that reaches a page already on the
  /// screen is taken too, and opens nothing: the page stays as the learner
  /// has it.
  final VoidCallback? onMenuTaken;

  /// The microphone's permission, read when the orb is tapped (with
  /// [onMicNeeded]); null is the device's ([MicAccess.platform]).
  final MicAccess? micAccess;

  /// English under the menu's German (A0–A1).
  final bool help;

  /// Start the conversation by itself, once the page is in and Nico's face
  /// has let go of the one he came with ([_carryTime]): the learner tapped
  /// the orb to talk, went to the mic page, and the mic is allowed now.
  final bool startOnOpen;

  /// What the conversation is that the learner asked for on the page they come
  /// from: about a topic of Themen ("Diskutier es live"), a unit's Sprechzeit,
  /// a feature's own. The page starts it by itself ([startOnOpen]), or else
  /// with the next tap on the orb. Null: nothing was asked for.
  final CallRequest? request;

  /// That conversation has started: [request] isn't the next one's.
  final VoidCallback? onRequestTaken;

  /// The Spickzettel of a call: where its items come from, who it is for
  /// and what the device keeps about it (on or off). Null: none.
  final CheatSheetSetup? cheatSheet;

  /// Tests only: makes the conversation the page talks through, so a test
  /// can set its status and captions. Null: the page makes its own.
  @visibleForTesting
  final LiveTutorSession Function(
    TutorLipSync lipSync,
    ExpressionDirector director,
  )?
  session;

  @override
  State<LiveTutorScreen> createState() => _LiveTutorScreenState();
}

class _LiveTutorScreenState extends State<LiveTutorScreen>
    with TickerProviderStateMixin {
  /// The controls' entrance, in ms after the page opens: the orb, then the
  /// toolbar.
  static const _enterMs = 700;

  /// How long the mood he's handed over in (the welcome's smile) stays once
  /// the page is up, before it relaxes into the conversation's. Long enough
  /// that the smile outlasts the controls coming in, so his face changes on
  /// its own, not with the page.
  static const _carryTime = Duration(milliseconds: 1000);

  /// Nico glances at the orb when nothing has happened for this long: first
  /// after the page opens (or a conversation ends), then after each glance.
  static const _glanceWaits = [
    Duration(seconds: 5),
    Duration(seconds: 12),
    Duration(seconds: 25),
  ];

  /// How long a glance rests on the orb.
  static const _glanceDwell = Duration(milliseconds: 1000);

  /// How long into a glance the orb answers: his eyes have arrived.
  static const _glanceAnswer = Duration(milliseconds: 350);

  /// Leaving for the notebook: the page's words fade, then the controls
  /// leave.
  static const _wordsFade = Duration(milliseconds: 150);
  static const _controlsLeave = Duration(milliseconds: 350);

  /// Proud closes his eyes for a while by its own sequence: handed over in
  /// it (from the notebook), he keeps it that long, so no other mood comes
  /// while his lids are still closing and opening.
  static const _proudCarry = Duration(milliseconds: 2600);

  late final TutorPresence _nico = widget.presence ?? TutorPresence();
  Tutor get _tutor => _nico.tutor;
  TutorLook get _look => _nico.look;

  final _director = ExpressionDirector();
  late final _session =
      widget.session?.call(_nico.lipSync, _director) ??
      LiveTutorSession(
        lipSync: _nico.lipSync,
        director: _director,
        tutor: _tutor.id,
        vowels: _tutor.voice.vowels,
        beforeConnect: widget.beforeConnect,
      );
  ConversationPhase _lastPhase = ConversationPhase.idle;

  late final _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _enterMs),
  );
  late final _orbIn = _span(0, 450);

  /// The orb: in with the page, away with the menu.
  late final Animation<double> _orbShown = AnimationMin<double>(
    _orbIn,
    _orbStays,
  );
  late final _barIn = _span(200, 700);
  bool _entered = false;

  /// The mood he came in with, while it lasts ([_carryTime]); then the
  /// director's.
  TutorMood? _carried;
  Timer? _carryTimer;

  /// Nico's glances at the orb, and its answers to them.
  final _orbKey = GlobalKey(debugLabel: 'orb');
  final _ripples = StreamController<void>.broadcast();
  Timer? _glanceTimer;
  Timer? _answerTimer;
  int _glances = 0;
  bool _wasInviting = false;

  /// The orb was tapped and the mic's permission is being read: further
  /// taps wait for it.
  late final MicAccess _mic = widget.micAccess ?? MicAccess.platform;
  bool _checkingMic = false;

  /// The conversation the page starts by itself ([LiveTutorScreen.startOnOpen]).
  Timer? _startTimer, _menuTimer;
  bool _autoStarted = false;

  /// Leaving for the notebook ([_leaveForNotebook]): nothing on the page
  /// takes taps, and his face holds its blinks for the switch. The page's
  /// words fade ([_wordsFading]), then they're gone ([_wordsGone]).
  bool _exiting = false, _wordsFading = false, _wordsGone = false;

  /// Which call the words on the page are of.
  int _calls = 0;

  /// Whose turn it was last, and whether the learner has tapped the orb in
  /// their own since: they don't know that they may speak.
  CallTurn _lastTurn = CallTurn.thinking;
  bool _nudged = false;

  /// The menu (2026-12-15): 0 closed, Nico on the stage and the orb under
  /// him; 1 open, Nico in his portrait and the menu's places under him. It
  /// runs on [AppMotion.settle] itself, so every part of the way eases.
  late final _hub = AnimationController(vsync: this);

  /// Where Nico is: he has arrived in his portrait a little before the menu
  /// has finished opening.
  late final Animation<double> _place = _hub.drive(
    CurveTween(curve: const Interval(0, _placeShare)),
  );
  static const _placeShare = 0.85;

  /// The orb sinks away over the first part of the way.
  late final Animation<double> _orbStays = ReverseAnimation(
    _hub.drive(CurveTween(curve: const Interval(0, 0.3))),
  );

  /// The menu's own things, shown (1): they leave before the menu hands Nico
  /// on, and come in when the page opens with the menu open.
  late final _hubItems = AnimationController(
    vsync: this,
    value: 1,
    duration: AppMotion.enter,
  );
  late final Animation<double> _headIn = AnimationMin<double>(
    _hub.drive(CurveTween(curve: const Interval(0.45, 1))),
    _hubItems,
  );
  late final Animation<double> _cardsIn = AnimationMin<double>(
    _hub.drive(CurveTween(curve: const Interval(0.3, 1))),
    _hubItems,
  );

  /// The cards' drawings, drawing themselves as the menu opens.
  late final _drawn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  Timer? _drawTimer;

  /// A finger pulling the menu's cards down past their top closes it, as
  /// a drag on the page does.
  bool _overscrolling = false;
  double _dragTotal = 0;

  /// Whether the menu is open or opening (or following a finger).
  bool _hubWanted = false;
  bool _dragging = false;

  /// A drag that started while words still showed: they clear first, and
  /// the drag only says which way to go.
  bool _dragQuiet = false;

  /// The menu's cards, to measure.
  final _hubCards = <String, GlobalKey>{};
  GlobalKey _hubCard(String id) =>
      _hubCards.putIfAbsent(id, () => GlobalKey(debugLabel: 'menu $id'));

  /// The card growing into its page ("Themen"), and from where.
  late final _grow = AnimationController(
    vsync: this,
    duration: TopicsScreen.grow,
  );
  String? _growing;
  Rect? _growFrom;

  static const _hubOpenTime = Duration(milliseconds: 760);
  static const _hubCloseTime = Duration(milliseconds: 620);
  static const _hubItemsLeave = Duration(milliseconds: 300);

  /// How far a finger moves the menu all the way open, as a share of the
  /// screen's height.
  static const _dragShare = 0.4;

  /// Faster than this (menu lengths a second) and a drag's direction
  /// decides, whatever its distance.
  static const _flingSpeed = 1.2;

  /// Nico looks at the cards once as they come, for this long.
  static const _cardsLook = Duration(milliseconds: 900);

  /// The cards' drawings start once the first card is on its way.
  static const _drawAfter = Duration(milliseconds: 220);

  bool get _inHub => _hubWanted || _hub.value > 0;

  /// A start that failed: its toast, and Nico's reassuring look for
  /// [_comfortTime] ([_comfort]).
  static const _comfortTime = Duration(seconds: 3);
  ToastHandle? _toast;
  TutorMood? _comfort;
  Timer? _comfortTimer;

  /// The silent reaction in the menu ([LiveTutorScreen.moment]), by the
  /// notebook's calm rules: a while after the page is in, once; a look stays
  /// [_momentHold].
  static const _momentAfter = Duration(milliseconds: 1200);
  static const _momentHold = Duration(seconds: 3);
  TutorMood? _moment;
  Timer? _momentTimer;

  void _takeMoment(MenuMoment moment) {
    widget.onMomentTaken?.call();
    // Heute's moment of the day's goal comes first, then his look, so the
    // two don't crowd each other (2026-12-18).
    final after = (widget.today?.goalMomentDue ?? false)
        ? _momentAfter + TodayCard.goalMoment
        : _momentAfter;
    _momentTimer = Timer(after, () {
      if (!mounted || !_hubWanted || _exiting || context.reduceMotion) return;
      final mood = switch (moment) {
        MenuMoment.nod => null,
        MenuMoment.encouraging => TutorMood.encouraging,
        MenuMoment.proud => TutorMood.proud,
      };
      if (mood == null) {
        _director.acknowledge();
        return;
      }
      setState(() => _moment = mood);
      _momentTimer = Timer(_momentHold, () {
        if (mounted) setState(() => _moment = null);
      });
    });
  }

  LiveStatus _lastStatus = LiveStatus.offline;

  /// How the last call ended, said calmly under the orb (its time was up,
  /// the learner was silent, the minutes are used up); null: nothing
  /// to say. Goes with the next start.
  (String, String)? _endLine;

  /// The next tap on the orb starts a free conversation, not the offered
  /// Sprechzeit ("Frei sprechen").
  bool _freeNext = false;

  /// The call just ended, for its recap card: its id, its topic, whether it
  /// was a Sprechzeit, and what the card says of how it ended (null: the
  /// learner ended it); and how it went, once the backend has said
  /// ([_record] of a Sprechzeit; [_talk] of a free conversation, whose card
  /// comes with it).
  _Recap? _recapFor;

  /// What the call that runs, or the last one, was asked to be.
  CallRequest? _asked;
  CallRecord? _record;
  ConversationDetail? _talk;

  /// What the feature it belongs to brings to it, and what the backend has sent
  /// for it (`call.scene`).
  PlayGuide? _guide;
  Map<String, dynamic>? _scene;
  late final StreamSubscription<LiveOwn> _own;

  /// The backend refused it because it hadn't got what it was about: that is on
  /// its way there ([_sending]), and the call starts once more by itself, but
  /// only once ([_sent]).
  bool _sending = false, _sent = false;

  /// The conversation as the page shows it: still connecting while [_sending].
  LiveStatus get _status => _sending ? LiveStatus.connecting : _session.status;

  /// The conversation that starts once the learner lets their voice go to
  /// OpenAI; non-null: the card asks them ([VoiceConsentCard]).
  VoidCallback? _afterYes;

  /// The conversation's card has stopped waiting for its notes.
  bool _talkLate = false;

  /// The free conversation that has just ended is being asked for: its card
  /// may still come.
  bool _talkAhead = false;

  /// The next call as that card says it: agreed on in the conversation, or
  /// [moved] by the phone since.
  ({AgreedCall call, bool moved})? _next;

  /// The conversation's sentences to say again, once they can be heard.
  SayAgainRound? _round;
  int _recapCall = 0;

  /// When a free conversation's card asks for it: the review takes ten to
  /// thirty seconds.
  static const _talkWaits = [700, 2000, 4000, 5000, 5000, 5000, 10000, 15000];

  // ---- The learner's minutes (2026-12-18) --------------------------------------

  /// New minutes counting up in the headline (0 → 1), on the first visit
  /// since they came. Complete otherwise.
  late final _lit = AnimationController(
    vsync: this,
    duration: MinutesMoments.light,
    value: 1,
  );

  /// The headline's number as shown: it rolls on to what is left a moment
  /// after the headline shows ([_syncMinutes]).
  int? _shownMinutes;
  Timer? _minutesTimer;

  /// Whether the minutes' moments were decided for this page (once the
  /// learner's minutes are known).
  bool _minutesDecided = false;

  /// New minutes still to light up once, the first visit since they came.
  bool _fillDue = false;

  /// The gift: still to say, its words while it is said, and his face.
  bool _giftDue = false;
  Timer? _giftTimer, _fillTimer;
  LinePlayer? _giftPlayer;
  OnboardingLine? _giftWords;
  TutorMood? _giftMood;
  VoiceGlowFollower? _giftGlow;
  late final _giftGlowLevel = ValueNotifier<double>(0);

  /// The menu that opens by itself on this visit waits for the gift.
  bool _menuAfterGift = false;

  /// After a call the last words rest a while, then make way for the
  /// minutes: they fade ([_resting]), and they're gone ([_rested]).
  Timer? _restTimer;
  bool _resting = false, _rested = false;

  /// When the reminder comes, once set in this run.
  DateTime? _remindAt;

  /// A tapped call waits this long for the app to be all the way back.
  static const _callPatience = 25;
  static const _callAgain = Duration(milliseconds: 200);
  Timer? _tutorCallTimer;

  // ---- Another level, suggested --------------------------------------------------

  /// The page may ask by itself: the learner has just come to the tutor. Not
  /// any more once a conversation is to start; after one, only its closed card
  /// asks on.
  late bool _levelTurn;

  /// What its card asks about, once it is up (under the menu it waits); null: no
  /// card.
  LevelOffer? _levelCard;
  Timer? _levelTimer;

  /// It comes this long after all else is at rest: whoever comes to talk has
  /// tapped the orb by then, and new minutes have counted up.
  static const _levelAfter = Duration(milliseconds: 1600);

  // ---- The Spickzettel ---------------------------------------------------------

  /// What the Spickzettel holds in the call that is starting or running;
  /// null: none (off for this learner, or not known yet).
  CheatSheetPlan? _plan;

  /// Which start [_plan] is being read for: a later one's answer wins.
  int _sheetCall = 0;

  /// The Spickzettel is open.
  bool _sheet = false;

  /// The help for a learner who is stuck: with it the chip is "Hilfe", and it
  /// stands on the sheet, above what [_plan] holds.
  late final _help = CallHelp(_session);

  bool get _inviting => !_exiting && _pagesOffered;

  /// The learner leaving the app, and coming back: the call hears of both.
  /// (Not of a message or a question of the system's over it. And back means
  /// all the way: before that, iOS opens no microphone.)
  late final AppLifecycleListener _lifecycle;

  Animation<double> _span(int fromMs, int toMs) => CurvedAnimation(
    parent: _enter,
    curve: Interval(
      fromMs / _enterMs,
      toMs / _enterMs,
      curve: AppMotion.curveEnter,
    ),
  );

  TutorMood get _mood =>
      _carried ?? _comfort ?? _moment ?? _giftMood ?? _director.mood;

  @override
  void initState() {
    super.initState();
    _session.request = widget.request;
    if (widget.calls != null) _session.onTutorCall = _onTutorCall;
    _director.addListener(_onDirector);
    _session.addListener(_onSession);
    _own = _session.own.listen((e) {
      if (e.type == 'call.scene' && mounted) setState(() => _scene = e.data);
    });
    _help.addListener(_onHelp);
    _lifecycle = AppLifecycleListener(
      onHide: _session.leave,
      onResume: _session.back,
    );
    _carried = _nico.handedOverMood;
    _nico.handedOverMood = null;
    // Back from a page the menu led to: the menu is open, Nico in his
    // portrait as that page left him; only the menu's own things come in.
    final inPortrait = _nico.handedOverPlace == TutorPlace.portrait;
    _nico.handedOverPlace = null;
    if (inPortrait) {
      _hubWanted = true;
      _hub.value = 1;
      _hubItems.value = 0;
      _drawn.value = 1;
      if (widget.moment case final moment?) _takeMoment(moment);
    }
    _hub.addStatusListener(_onHubStatus);
    // The sign-in and onboarding pages move his look as the Lesson demo
    // does; this page keeps the motion it has (2026-12-08), but the menu is
    // a calm page's.
    _look.natural = inPortrait;
    if (inPortrait || _carried != null) {
      // Eyes on the learner while he smiles; idle glances once he lets go
      // (none in the menu).
      _look.autoGlances = false;
    } else {
      _look.autoGlances = true;
    }
    if (_carried != null) {
      _carryTimer = Timer(
        _carried == TutorMood.proud ? _proudCarry : _carryTime,
        _letGo,
      );
    }
    if (widget.menuOnOpen) widget.onMenuTaken?.call();
    _levelTurn =
        !inPortrait &&
        !widget.menuOnOpen &&
        !widget.startOnOpen &&
        widget.tutorCall == null &&
        widget.request == null;
    widget.level?.visited();
    _decideMinutes(inPortrait: inPortrait);
    if (widget.menuOnOpen && !widget.startOnOpen && !inPortrait && _giftDue) {
      // The tutor gives the minutes first; the menu opens after.
      _menuAfterGift = true;
    } else if (widget.menuOnOpen && !widget.startOnOpen && !inPortrait) {
      // Once the page is in and the tutor's face has let go: the menu opens
      // by itself, its own way (nothing on the tutor changes with the
      // switch, then one glide into the portrait).
      _menuTimer = Timer(
        _carried == TutorMood.proud ? _proudCarry : _carryTime,
        () {
          if (!mounted || !_inviting) return;
          _letGo();
          unawaited(_openHub());
        },
      );
    }
    if (widget.startOnOpen) {
      // Once the page is in and his face has let go of the one he came
      // with: nothing on him changes with the switch.
      _startTimer = Timer(
        _carried == TutorMood.proud ? _proudCarry : _carryTime,
        () {
          if (!mounted) return;
          _letGo();
          if (!_inviting) return;
          _autoStarted = true;
          _clearFailure();
          _ifVoiceAllowed(() {
            if (widget.request != null && widget.onMicNeeded != null) {
              // From Themen: the mic may not be allowed yet; the mic page
              // first, then.
              unawaited(_startIfMic());
              return;
            }
            _start();
            _requestTaken();
          });
        },
      );
    }
    if (widget.tutorCall != null) _takeTutorCall();
    _syncInviting();
    // Used up, with the reminder on: it is set (once) for the day they're
    // back.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncReminder();
      _syncCall();
    });
  }

  @override
  void didUpdateWidget(LiveTutorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // (A wish for the menu that comes once the page is in opens nothing.)
    if (widget.menuOnOpen && !oldWidget.menuOnOpen) widget.onMenuTaken?.call();
    final tapped = widget.tutorCall;
    if (tapped != null && !identical(tapped, oldWidget.tutorCall)) {
      _takeTutorCall();
    }
    if (widget.allowance != oldWidget.allowance) {
      // The minutes came, or changed (after a call): their moments.
      if (!_minutesDecided) _decideMinutes(inPortrait: _inHub, late: true);
      _maybeFill();
      _syncReminder();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncCall(); // (its toast can't come while building)
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _director.reduceMotion = context.reduceMotion;
    if (!_entered) {
      _entered = true;
      _enter.forward();
      if (_hubWanted && _hubItems.value == 0) {
        _hubItems.animateTo(
          1,
          duration: AppMotion.enter,
          curve: AppMotion.settle,
        );
      }
    }
    if (context.reduceMotion && !_exiting) {
      _enter.value = 1;
      if (_hubWanted) _hubItems.value = 1;
    }
  }

  /// The welcome's smile relaxes; the conversation has his face now.
  void _letGo() {
    _carryTimer?.cancel();
    if (_carried == null || _exiting) return;
    setState(() => _carried = null);
    _syncGlances();
  }

  /// A conversation starting ends the welcome's smile at once.
  void _onSession() {
    final status = _session.status;
    if (status != LiveStatus.offline) _letGo();
    // The menu cleared the last conversation's words; a new one has its own.
    if (status == LiveStatus.connecting && _wordsGone && !_exiting) {
      _wordsGone = _wordsFading = false;
    }
    if (status == LiveStatus.connecting && (_resting || _rested)) {
      _restTimer?.cancel();
      _resting = _rested = false;
    }
    _onTurn();
    if (status != _lastStatus) {
      final was = _lastStatus;
      _lastStatus = status;
      if (status == LiveStatus.connecting) _calls++;
      if (status == LiveStatus.offline &&
          (was == LiveStatus.live || was == LiveStatus.connecting)) {
        _callEnded(began: was == LiveStatus.live);
      }
      final problem = _session.problem;
      if (status == LiveStatus.error && problem != null) {
        _couldNotStart(problem);
      }
      // The Spickzettel belongs to a running call.
      if (status != LiveStatus.live) _sheet = false;
    }
    _syncInviting();
    setState(() {});
  }

  /// The turn is the learner's now: one wave of light goes out from the orb.
  void _onTurn() {
    final turn = _session.turn;
    if (_session.learnerSaidLast) _nudged = false;
    if (turn == _lastTurn) return;
    _lastTurn = turn;
    _nudged = false;
    if (turn == CallTurn.learner && _orb == OrbState.listening) {
      _ripples.add(null);
    }
  }

  /// A call ended. One the backend ended or refused says so calmly under the
  /// orb; it gets its recap card, except a free conversation whose connection
  /// was lost (the orb is there to carry on), and one that never [began]; and
  /// whoever keeps the learner's minutes hears of it.
  void _callEnded({required bool began}) {
    final limits = _session.limits;
    final refused = _session.refused;
    if (refused?.reason == LiveRefused.play) {
      unawaited(_sendAgain());
      return;
    }
    // The last words rest a while, then the minutes show again.
    _restTimer?.cancel();
    if (_minutes != null) {
      _restTimer = Timer(MinutesMoments.wordsHold, _restWords);
    }
    if (began && limits?.mode != 'mission') _askForCall();
    if (limits == null && refused == null && _session.endedBy == null) return;
    widget.onCallEnded?.call();
    if (refused != null) {
      final period =
          (refused.allowance ?? widget.allowance)?.period ?? MinutesPeriod.week;
      _endLine = (MinutesWords.usedUp(period), MinutesWords.usedUpEn(period));
      return;
    }
    final reason = _session.endedBy;
    if (reason != null) _endLine = CallEndings.of(reason);
    final id = limits?.sessionId, topic = limits?.topic;
    if (id == null || !began) return;
    final mission = limits?.mode == 'mission';
    if (!mission && reason == LiveTutorSession.dropped) return;
    final ending = reason == null ? null : CallEndings.onCard(reason);
    // (An older backend starts an ordinary conversation when it doesn't have
    // what was asked for: that isn't the feature's.)
    final played = mission && _asked?.play != null ? _asked : null;
    _recapFor = (
      id: id,
      topic: topic,
      mission: mission,
      ending: ending,
      played: played,
    );
    if (played != null) _guide?.ended(played, id);
    unawaited(mission ? _readRecap(id) : _readTalk(id));
  }

  /// The backend hasn't got what the call was to be about: no other conversation
  /// starts in its place. It is sent there again, and the call tried once more;
  /// then the page says so.
  Future<void> _sendAgain() async {
    final asked = _asked, guide = _guide, call = _calls;
    if (asked == null || guide == null) {
      return _couldNotStart(LiveProblem.unreachable);
    }
    CallRequest? again;
    if (!_sent) {
      _sending = true;
      again = await guide.sendAgain(asked);
      // (Hung up meanwhile, or gone.)
      if (!mounted || !_sending || call != _calls) return;
    }
    if (again == null) {
      setState(() {
        _sending = false;
        _endLine = (guide.notThere.de, guide.notThere.en);
      });
      _syncInviting();
      return;
    }
    _session.request = again;
    _start(again: true);
  }

  /// The learner ends the call, or one that is still on its way.
  void _hangUp() {
    if (_sending) {
      setState(() => _sending = false);
      _syncInviting();
    } else {
      unawaited(_session.stop());
    }
  }

  /// How the Sprechzeit went: asked a few times while the backend writes
  /// its end, and once more later for the review's recap.
  Future<void> _readRecap(String id) async {
    final read = widget.onCallRecord;
    if (read == null) return;
    final call = ++_recapCall;
    for (final wait in const [700, 2000, 5000, 5000, 6000, 9000]) {
      await Future<void>.delayed(Duration(milliseconds: wait));
      if (!mounted || call != _recapCall || _recapFor?.id != id) return;
      final record = await read(id);
      if (!mounted || call != _recapCall) return;
      if (record != null) setState(() => _record = record);
      if (record != null && record.ended && record.recapDe != null) {
        return _readRound(id, call);
      }
    }
  }

  /// A free conversation: its card comes with the backend's first answer, if
  /// enough was said for a review, and what the review wrote joins it.
  Future<void> _readTalk(String id) async {
    final read = widget.onConversation;
    if (read == null) return;
    final call = ++_recapCall;
    _talkAhead = true;
    await _lookForTalk(read, id, call);
    if (!mounted || call != _recapCall) return;
    _talkAhead = false;
    if (_talk == null) _sayMoved(); // no card came that would
  }

  Future<void> _lookForTalk(
    Future<ConversationDetail?> Function(String id) read,
    String id,
    int call,
  ) async {
    for (final (i, wait) in _talkWaits.indexed) {
      await Future<void>.delayed(Duration(milliseconds: wait));
      if (!mounted || call != _recapCall) return;
      final talk = await read(id);
      if (!mounted || call != _recapCall) return;
      if (talk != null) {
        final worth = talk.longEnough && talk.status != ReviewStatus.none;
        if (worth || _talk != null) setState(() => _talk = talk);
        if (talk.status == ReviewStatus.done && worth) {
          widget.level?.reviewed();
          return _readRound(id, call);
        }
        if (talk.status != ReviewStatus.reviewing) return;
      } else if (_talk == null && i >= 2) {
        return; // nothing was said, or no network: no card out of the blue
      }
    }
    setState(() => _talkLate = true);
  }

  /// The review is written: its sentences, once the tutor has read them out,
  /// for the card's "Noch einmal sagen". Not looked for any longer once the
  /// card is closed or the page left.
  Future<void> _readRound(String id, int call) async {
    if (widget.onSayAgain == null) return;
    bool wanted() => mounted && call == _recapCall && !_exiting;
    final round = await widget.sayAgain?.call(id, wanted: wanted);
    if (round != null && mounted && call == _recapCall) {
      setState(() => _round = round);
    }
  }

  /// The recap card is up, over the orb and the last words.
  bool get _recapShows => switch (_recapFor) {
    final recap? =>
      (recap.mission || _talk != null) && _pagesOffered && !_inHub,
    null => false,
  };

  /// A card lies over the orb and the last words.
  bool get _cardShows => _recapShows || _asksForVoice || _levelAsked != null;

  /// The question on the card about their level; null: it isn't up, or what it
  /// asks about doesn't stand any more.
  LevelQuestion? get _levelAsked {
    final card = _levelCard;
    if (card == null || !_pagesOffered || _inHub) return null;
    final now = widget.level?.question;
    return now?.offer.name == card.name ? now : null;
  }

  /// Asks once nothing has moved for a while ([_levelAfter]).
  void _syncLevel() {
    final rests =
        _levelTurn &&
        _inviting &&
        !_inHub &&
        !_cardShows &&
        !_giftDue &&
        _giftWords == null &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        (widget.level?.mayAsk ?? false);
    if (!rests) {
      _levelTimer?.cancel();
      _levelTimer = null;
    } else {
      _levelTimer ??= Timer(_levelAfter, _askLevel);
    }
  }

  void _askLevel() {
    final level = widget.level;
    if (!mounted || level == null || !level.mayAsk) return;
    setState(() {
      _levelCard = level.question?.offer;
      _levelTurn = false;
    });
    level.asked();
  }

  /// A conversation is to start: the question doesn't stand in its way.
  void _dropLevel() {
    _levelTimer?.cancel();
    _levelTimer = null;
    _levelTurn = false;
    _levelCard = null;
  }

  /// Their answer. A step up pleases the tutor, as a higher daily goal does in
  /// the settings: a nod, and a smile that stays a moment. The way down is calm.
  void _answerLevel({required bool taken}) {
    final offer = _levelAsked?.offer;
    setState(() => _levelCard = null);
    if (offer == null) return;
    widget.level!.answer(offer, taken: taken);
    if (!taken || offer.kind != LevelStep.up || context.reduceMotion) return;
    _director.acknowledge();
    _momentTimer?.cancel();
    setState(() => _moment = TutorMood.encouraging);
    _momentTimer = Timer(_momentHold, () {
      if (mounted) setState(() => _moment = null);
    });
  }

  /// How tall it may be: up to his chin; higher only where a small page or
  /// large text leave too little room there.
  double get _cardHeight {
    final page = MediaQuery.sizeOf(context).height;
    final under = MediaQuery.paddingOf(context).bottom + Space.md;
    return math.max(
      page - under - _faceEnd(),
      math.min(page * 0.6, MediaQuery.textScalerOf(context).scale(400)),
    );
  }

  /// A card's place, over the orb. It leaves with the page's controls.
  Widget _cardPlace(Widget card) => Positioned(
    left: Space.md,
    right: Space.md,
    bottom: MediaQuery.paddingOf(context).bottom + Space.md,
    child: IgnorePointer(
      ignoring: _exiting,
      child: FadeTransition(opacity: _enter, child: card),
    ),
  );

  void _closeRecap() {
    _recapCall++;
    setState(() {
      _recapFor = null;
      _record = null;
      _talk = null;
      _talkLate = _talkAhead = false;
      _round = null;
    });
  }

  Widget _recapCard(_Recap recap) {
    final title = switch (recap.topic) {
      final topic? => _titleOf(topic),
      null => null,
    };
    return RecapCard(
      title: switch (title) {
        final title? => '${recap.mission ? 'Sprechzeit' : 'Gespräch'} · $title',
        null => recap.played?.title?.de ?? _tutor.talkWith,
      },
      maxHeight: _cardHeight,
      body: recap.mission
          ? SprechzeitRecap(
              record: _record,
              phrases: recap.played?.phrases ?? const [],
              ending: recap.ending,
              help: widget.help,
            )
          : TalkRecap(
              talk: _talk!,
              tutor: _tutor,
              ending: recap.ending,
              next: _nextLine,
              help: widget.help,
              late: _talkLate,
            ),
      done: switch (recap.played?.play) {
        _ when !recap.mission => TalkRecap.more,
        final play? => SprechzeitRecap.backTo(play),
        null => SprechzeitRecap.back,
      },
      onDone: () {
        if (recap.mission) {
          final left = switch (recap.played) {
            CallRequest(:final play?, :final item) => widget.onBackToPlay?.call(
              play,
              item,
            ),
            _ => widget.onBackToTopics?.call(),
          };
          if (left ?? false) _closeRecap();
        } else if (widget.onOpenConversation case final open?) {
          unawaited(_leaveFor(() => open(recap.id)));
        }
      },
      onSayAgain: switch ((_round, widget.onSayAgain)) {
        (final round?, final open?) => () => unawaited(
          _leaveFor(() => open(round)),
        ),
        _ => null,
      },
      onClose: () {
        _closeRecap();
        _levelTurn = true;
        // (One card after the other; what is still on its way waits its turn.)
        _askLevel();
      },
    );
  }

  // ---- The learner's minutes (2026-12-18) --------------------------------------

  /// The learner's minutes, when their calls are limited; null: none shown.
  LiveAllowance? get _minutes => switch (widget.allowance) {
    final minutes? when minutes.limited && minutes.totalSeconds > 0 => minutes,
    _ => null,
  };

  /// The minutes are used up: the orb is quiet.
  bool get _usedUp => _minutes?.usedUpAt(DateTime.now()) ?? false;

  /// The last conversation's words show (not cleared, not rested).
  bool get _captionsShow =>
      !_wordsGone &&
      !_rested &&
      (_session.tutorCaption.isNotEmpty || _session.studentCaption.isNotEmpty);

  /// The minutes' offer shows under the tutor: no call, none of the last
  /// one's words, no recap, the gift said.
  bool get _offerShows =>
      _minutes != null &&
      _inviting &&
      !_captionsShow &&
      !_cardShows &&
      !_giftDue &&
      _giftWords == null;

  /// What the moments of the minutes are on this page, once they're known:
  /// the gift, the first time ([MinutesMarks.giftHeard]; only when its words
  /// are true for this learner, [MinutesScript.period]), else new minutes
  /// lighting up, the first visit since they came. Neither when a call starts
  /// by itself, nor back from a page of the menu.
  void _decideMinutes({required bool inPortrait, bool late = false}) {
    final minutes = _minutes;
    final memory = widget.minutes;
    if (minutes == null || memory == null) return;
    _minutesDecided = true;
    final now = DateTime.now();
    if (widget.startOnOpen ||
        widget.tutorCall != null ||
        widget.request != null ||
        minutes.usedUpAt(now)) {
      return;
    }
    final script = _tutor.lines.minutes;
    if (!memory.marks.giftHeard && script.period == minutes.period) {
      // Not when the page is already in the menu (back from its pages).
      if (inPortrait) return;
      _giftDue = true;
      // Its clip loads while the page comes in.
      final line = script.gift;
      unawaited(_giftPlayerFor(line).load(line));
      _giftTimer = Timer(late ? MinutesMoments.giftLate : _carryTime, () {
        if (mounted) unawaited(_playGift());
      });
      return;
    }
    if (memory.fillDue(minutes, now) && minutes.freshAt(now)) {
      _fillDue = true;
      // The number waits for the page to be in, then counts up.
      if (!inPortrait && !widget.menuOnOpen) {
        _lit.value = 0;
        _fillTimer = Timer(MinutesMoments.fillAfter, () {
          if (mounted) _maybeFill();
        });
      }
    }
  }

  /// New minutes light up, once, when the offer shows.
  void _maybeFill() {
    if (!_fillDue || !mounted || _giftDue || _giftWords != null) return;
    final minutes = _minutes;
    final now = DateTime.now();
    if (minutes == null || !minutes.freshAt(now) || minutes.usedUpAt(now)) {
      _fillDue = false;
      _lit.value = 1;
      return;
    }
    if (!_offerShows || _inHub) return;
    _fillDue = false;
    widget.minutes?.filledOn(now);
    _lightMinutes();
  }

  /// The number counts up to all the minutes.
  void _lightMinutes() {
    if (context.reduceMotion) {
      _lit.value = 1;
    } else {
      unawaited(_lit.forward(from: 0));
    }
  }

  /// The number rolls on to what is left a moment after the offer shows
  /// (after a call: the words have rested; the first time: at once).
  void _syncMinutes(int target) {
    _shownMinutes ??= widget.minutes?.shown ?? target;
    if (_shownMinutes == target || (_minutesTimer?.isActive ?? false)) return;
    if (!_offerShows) return;
    _minutesTimer = Timer(MinutesMoments.rollAfter, () {
      if (!mounted) return;
      setState(() => _shownMinutes = target);
      widget.minutes?.shown = target;
    });
  }

  /// The tutor gives the minutes in words, once, and glances at the
  /// orb on "Mikro". Their words show where the offer will be; it rises in
  /// after them.
  Future<void> _playGift() async {
    if (!mounted || !_giftDue) return;
    if (!_giftMayPlay) return _giftNotNow();
    final line = _tutor.lines.minutes.gift;
    final player = _giftPlayerFor(line);
    // Their voice first (it began loading as the page came in): the words
    // come with it, never before. A clip that won't load is read instead.
    final voiced = await player
        .load(line)
        .timeout(MinutesMoments.giftPatience, onTimeout: () => false);
    if (!mounted || !_giftDue) return;
    if (!_giftMayPlay) return _giftNotNow();
    _giftDue = false;
    final now = DateTime.now();
    unawaited(widget.minutes?.marks.markGiftHeard());
    // The gift lights them: no second light for these.
    _fillDue = false;
    widget.minutes?.filledOn(now);
    _letGo();
    _glanceTimer?.cancel();
    _answerTimer?.cancel();
    _look
      ..autoGlances = false
      ..interestIn(null);
    player.spoken.start(line);
    _giftGlow ??= VoiceGlowFollower(
      vsync: this,
      lipSync: _nico.lipSync,
      into: _giftGlowLevel,
    );
    setState(() => _giftWords = line);
    final mic = SpokenProgress.wordAt(line, 'Mikro') ?? line.end * 9 ~/ 10;
    player.say(line, voiced, [
      (at: mic, run: _giftGlance, sure: false),
      (
        at: line.end + MinutesMoments.wordsAfterGift.inMilliseconds,
        run: _endGift,
        sure: true,
      ),
    ]);
  }

  /// Whether the gift may start now: the page at rest on the stage.
  bool get _giftMayPlay => _inviting && !_inHub && !_exiting && !_usedUp;

  /// Not now: it waits for the next visit (nothing was said); the menu that
  /// waited for it opens as it would have.
  void _giftNotNow() {
    _giftDue = false;
    if (_menuAfterGift) {
      _menuAfterGift = false;
      if (_inviting && !_inHub && !_exiting) unawaited(_openHub());
    }
  }

  /// The gift's player: made, and its clip loading, as soon as it's due.
  LinePlayer _giftPlayerFor(OnboardingLine line) => _giftPlayer ??= LinePlayer(
    lines: [line],
    lipSync: _nico.lipSync,
    voice: widget.lineVoice,
    alive: () => mounted,
    onFace: _giftFace,
  );

  /// A moment of their face in the gift.
  void _giftFace(FaceCue cue) {
    if (cue.mood case final mood?) setState(() => _giftMood = mood);
    if (cue.gesture case final gesture?) _director.cue(gesture);
  }

  /// "Tipp einfach aufs Mikro!": their eyes go to the orb, and it answers.
  void _giftGlance() {
    if (context.reduceMotion || _inHub) return;
    _look.presentToward(
      _orbKey,
      faceKey: _nico.face,
      dwell: _glanceDwell,
      browLift: false,
    );
    _answerTimer?.cancel();
    _answerTimer = Timer(_glanceAnswer, () => _ripples.add(null));
  }

  /// The gift is over: said ([cut] false), or cut short by a tap, the menu
  /// or the page leaving; the offer takes the words' place, the menu that
  /// waited opens.
  void _endGift({bool cut = false}) {
    _giftTimer?.cancel();
    if (_giftDue) {
      // Cut before it began: it's for another visit.
      _giftDue = false;
    }
    final line = _giftWords;
    if (line == null) return;
    if (cut) {
      _giftPlayer?.next();
      _giftPlayer?.stopVoice();
    }
    setState(() {
      _giftWords = null;
      _giftMood = null;
    });
    _syncGlances();
    _awaitGlance();
    if (_menuAfterGift) {
      _menuAfterGift = false;
      if (!cut) {
        _menuTimer = Timer(MinutesMoments.menuAfterGift, () {
          if (mounted && _inviting) unawaited(_openHub());
        });
      }
    }
  }

  /// After a call the last words rest: they fade, and the minutes' offer
  /// shows in their place again.
  Future<void> _restWords() async {
    if (!mounted || !_inviting || _inHub || _exiting || !_captionsShow) return;
    setState(() => _resting = true);
    if (!context.reduceMotion) await Future<void>.delayed(_wordsFade);
    if (!mounted || !_resting) return;
    setState(() {
      _rested = true;
      // The call's ending was said; the offer says the rest.
      if (_session.refused == null) _endLine = null;
    });
    _maybeFill();
  }

  /// Used up, with the reminder on: it is set for the day they're back.
  void _syncReminder() {
    final desk = widget.reminder;
    final minutes = _minutes;
    if (desk == null || minutes == null || !desk.on) return;
    final now = DateTime.now();
    if (!minutes.usedUpAt(now)) return;
    unawaited(
      desk
          .usedUp(
            minutes: minutes,
            now: now,
            tutor: _tutor.name,
            help: widget.help,
          )
          .then((at) {
            if (mounted && at != null && at != _remindAt) {
              setState(() => _remindAt = at);
            }
          }),
    );
  }

  // ---- The call agreed with the tutor --------------------------------------------

  /// The learner and the tutor agreed on their next call, or cancelled it:
  /// the phone sets it, and says so while they talk. It may not notify: then
  /// it says where to allow that, because the tutor has promised.
  Future<void> _onTutorCall(LiveTutorCall event) async {
    final calls = widget.calls;
    if (calls == null) return;
    final at = event.at;
    if (at == null) {
      _next = null;
      await calls.cancel();
      _sayCall(CallWords.cancelled, CallWords.cancelledEn);
      return;
    }
    final known = calls.pending(DateTime.now())?.at;
    final set = await calls.agree(
      AgreedCall(
        at: at,
        tutor: _tutor.name,
        question: event.question,
        questionEn: event.questionEn,
      ),
      help: widget.help,
    );
    // Its question came: nothing new for the learner.
    if (event.question != null) return;
    _sayAgreed(at, set: set, known: known);
  }

  /// They hung up on it ("Ruf mich morgen um sechs an, tschüss!"): the
  /// backend knows what was agreed on, and the phone sets it, also when the
  /// learner has gone on to another page.
  void _askForCall() {
    final calls = widget.calls, ask = widget.onNextCall;
    if (calls == null || ask == null) return;
    final known = calls.pending(DateTime.now())?.at;
    unawaited(
      calls.hungUp(
        ask,
        tutor: _tutor.name,
        help: widget.help,
        onSet: (call, set) {
          _sayAgreed(call.at, set: set, known: known);
          if (mounted) unawaited(_syncCall());
        },
      ),
    );
  }

  /// The call [at] was agreed on; [known]: the one before it. Not [set]: the
  /// phone may not notify.
  void _sayAgreed(DateTime at, {required bool set, DateTime? known}) {
    if (!mounted) return;
    setState(() {
      _next = set
          ? (call: AgreedCall(at: at, tutor: _tutor.name), moved: false)
          : null;
    });
    if (!set) {
      _sayCall(
        MinutesWords.remindOff,
        null,
        message: MinutesWords.remindOffHow,
        messageEn: MinutesWords.remindOffHowEn,
      );
    } else if (known == null || !known.isAtSameMomentAs(at)) {
      final now = DateTime.now();
      _sayCall(
        CallWords.agreed(_tutor.name, at, now),
        CallWords.agreedEn(_tutor.name, at, now),
      );
    }
  }

  void _sayCall(
    String title,
    String? titleEn, {
    String? message,
    String? messageEn,
    Duration stays = const Duration(seconds: 4),
  }) {
    if (!mounted) return;
    final under = [
      ?message,
      if (widget.help) ?titleEn,
      if (widget.help) ?messageEn,
    ].join('\n');
    _toast?.dismiss();
    _toast = showToast(
      context,
      title: title,
      message: under.isEmpty ? null : under,
      whole: true,
      duration: stays,
    );
    setState(() {});
  }

  /// What the card says of the next call: when it is, and that it has moved.
  (String, String)? get _nextLine {
    final now = DateTime.now();
    if (widget.calls?.pending(now) == null) return null;
    return switch (_next) {
      (:final call, moved: true) => (
        CallWords.movedTo(call.tutor, call.at, now),
        CallWords.movedToEn(call.tutor, call.at, now),
      ),
      (:final call, moved: false) => (
        CallWords.agreed(call.tutor, call.at, now),
        CallWords.agreedEn(call.tutor, call.at, now),
      ),
      null => null,
    };
  }

  /// The minutes are used up before the agreed call: it moves to when they
  /// are back. The card of the conversation that has just ended says so;
  /// without one, a message.
  Future<void> _syncCall() async {
    final calls = widget.calls;
    final minutes = _minutes;
    if (calls == null || minutes == null || !_inviting) return;
    final now = DateTime.now();
    final moved = await calls.fit(minutes, now, help: widget.help);
    if (moved == null || !mounted) return;
    setState(() => _next = (call: moved, moved: true));
    if (!_talkAhead && _talk == null) _sayMoved();
  }

  void _sayMoved() {
    if (_next case (:final call, moved: true)) {
      final now = DateTime.now();
      _sayCall(
        CallWords.moved,
        null,
        message: CallWords.movedTo(call.tutor, call.at, now),
        messageEn: CallWords.movedToEn(call.tutor, call.at, now),
        stays: const Duration(seconds: 9),
      );
    }
  }

  /// The agreed call's notification was tapped: the page clears itself (a
  /// card, the menu), then the conversation starts, as from a tap on the orb.
  /// The same for a conversation asked for on a page that lay over this one
  /// ([LiveTutorScreen.request]). Not with one running already, nor without
  /// minutes: the page says so.
  void _takeTutorCall() {
    _dropLevel();
    widget.onTutorCallTaken?.call();
    if (!_pagesOffered) {
      _requestTaken();
      return;
    }
    _session.request = widget.request;
    if (_usedUp) return;
    _menuTimer?.cancel();
    _tutorCallTimer?.cancel();
    var waited = 0;
    void start() {
      if (!mounted || !_inviting) return;
      final app = WidgetsBinding.instance.lifecycleState;
      final back = app == null || app == AppLifecycleState.resumed;
      if (!back || _inHub) {
        if (_inHub && _hubWanted) _closeHub();
        if (++waited > _callPatience) return;
        _tutorCallTimer = Timer(_callAgain, start);
        return;
      }
      _letGo();
      _freeNext = true;
      _onOrb();
    }

    _tutorCallTimer = Timer(_carryTime, start);
  }

  /// The agreed call, said under the orb where nothing else is.
  (String, String)? get _agreedLine {
    if (widget.offer != null && !_usedUp) return null;
    final now = DateTime.now();
    final call = widget.calls?.pending(now);
    if (call == null) return null;
    return (
      CallWords.agreed(call.tutor, call.at, now),
      CallWords.agreedEn(call.tutor, call.at, now),
    );
  }

  /// "Erinnere mich": the phone asks, and the reminder is set.
  Future<void> _askReminder() async {
    final desk = widget.reminder;
    if (desk == null) return;
    if (!await desk.turnOn()) {
      if (!mounted) return;
      _toast?.dismiss();
      _toast = showToast(
        context,
        tone: ToastTone.info,
        title: MinutesWords.remindOff,
        message: widget.help
            ? '${MinutesWords.remindOffHow}\n${MinutesWords.remindOffHowEn}'
            : MinutesWords.remindOffHow,
      );
      return;
    }
    _syncReminder();
    if (mounted) setState(() {});
  }

  /// The orb, plain while no call runs (the user's word, 2026-12-21); in a
  /// call with a limit, its time around it: the minutes as arcs, when
  /// the learner has them, else one fine ring.
  Widget _ringed(Widget orb) {
    final limits = _session.limits;
    final callSeconds = limits?.limitSeconds;
    final minutes = _minutes;
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        orb,
        Positioned.fill(
          child: IgnorePointer(
            child: _Exchange(
              child: _session.status != LiveStatus.live || callSeconds == null
                  ? const SizedBox.shrink()
                  : _CallRing(
                      key: ValueKey(_calls),
                      left: _session.timeLeft,
                      ring: (left) => minutes == null
                          ? TimeRing(left: left, child: const SizedBox.expand())
                          : MinuteWreath(
                              totalSeconds: minutes.totalSeconds,
                              leftSeconds:
                                  limits!.allowance?.leftSeconds ??
                                  minutes.leftAt(DateTime.now()),
                              call: left,
                              callSeconds: callSeconds,
                              child: const SizedBox.expand(),
                            ),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  /// In the free space under the tutor while no call runs: the gift's words
  /// while they're said, then the minutes' offer.
  Widget? _underFigure() {
    final minutes = _minutes;
    if (minutes == null) return null;
    final now = DateTime.now();
    final gift = _giftWords;
    final Widget shown;
    if (gift != null) {
      shown = _GiftWords(
        key: ValueKey(gift),
        line: gift,
        said: _giftPlayer!.spoken.of(gift),
        help: widget.help,
      );
    } else if (_offerShows) {
      final total = minutes.totalMinutes;
      final usedUp = minutes.usedUpAt(now);
      final target = usedUp ? total : minutes.minutesLeftAt(now);
      _syncMinutes(target);
      final state = usedUp
          ? MinutesState.usedUp
          : minutes.freshAt(now)
          ? MinutesState.fresh
          : MinutesState.partly;
      shown = AnimatedBuilder(
        key: ValueKey(usedUp),
        animation: _lit,
        builder: (context, _) {
          // New minutes: the number counts up.
          final lighting = _lit.value < 1;
          final counted = (_lit.value * total).ceil().clamp(1, total);
          return Opacity(
            opacity: lighting ? (_lit.value * 4).clamp(0.0, 1.0) : 1,
            child: MinutesOffer(
              minutes: lighting ? counted : (_shownMinutes ?? target),
              total: total,
              period: minutes.period,
              tutor: _tutor.name,
              state: state,
              help: widget.help,
              rollTime: lighting ? MinutesMoments.countStep : null,
            ),
          );
        },
      );
    } else {
      shown = const SizedBox.shrink(key: ValueKey('none'));
    }
    return FadeTransition(
      opacity: _orbShown,
      // Words only: taps go to what is under them.
      child: IgnorePointer(
        child: ExcludeSemantics(
          excluding: _inHub,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: Align(
              alignment: MinutesMoments.place,
              child: AnimatedSwitcher(
                duration: context.motion(AppMotion.standard),
                // (What stood there goes first.)
                switchInCurve: const Interval(
                  0.5,
                  1,
                  curve: AppMotion.curveEnter,
                ),
                switchOutCurve: AppMotion.curve,
                child: shown,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// What is said in the call, in the same space, down to [_captionsEnd]; its
  /// last words rest there for a while after it.
  Widget _captions() {
    final words = _captionsShow && !_resting && !_wordsFading;
    return FadeTransition(
      opacity: _orbShown,
      child: _Aside(
        aside: _cardShows,
        child: IgnorePointer(
          child: ExcludeSemantics(
            excluding: _inHub,
            child: AnimatedSwitcher(
              // The offer that stood here goes first.
              duration: context.motion(AppMotion.standard * 2),
              reverseDuration: context.motion(_wordsFade),
              switchInCurve: const Interval(
                0.5,
                1,
                curve: AppMotion.curveEnter,
              ),
              layoutBuilder: (now, before) =>
                  Stack(fit: StackFit.expand, children: [...before, ?now]),
              child: _pagesOffered && !words
                  ? const SizedBox.shrink()
                  : LiveCaptions(
                      key: ValueKey(_calls),
                      name: _tutor.name,
                      tutor: _session.tutorCaption,
                      learner: _session.studentCaption,
                      learnerLast: _session.learnerSaidLast,
                      line: _callLine,
                      help: widget.help,
                      taught: _session.words,
                      over: _pagesOffered,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  /// Where the words end: clear of the orb and the ring of minutes around it.
  static const _captionsEnd =
      _UnderOrb.least +
      OrbSize.diameter +
      MinuteWreath.gap +
      MinuteWreath.stroke +
      Space.lg;

  /// What the page itself says in a call, where the learner's words stand.
  CallLine? get _callLine {
    switch (_status) {
      case LiveStatus.offline || LiveStatus.error:
        return null;
      case LiveStatus.connecting:
        return _session.takingLong
            ? CallLine.takesLong
            : CallLine.coming(_tutor.name);
      case LiveStatus.live:
        if (_session.reconnecting) return CallLine.again;
        if (_session.muted) return CallLine.muted;
        final nobodyYet =
            _session.tutorCaption.isEmpty && _session.studentCaption.isEmpty;
        final silent = !_session.learnerSaidLast && (_nudged || nobodyYet);
        return switch (_session.turn) {
          CallTurn.learner when _session.learnerWaits || silent =>
            CallLine.yourTurn,
          CallTurn.thinking when nobodyYet => CallLine.coming(_tutor.name),
          _ => null,
        };
    }
  }

  /// A conversation couldn't start: a toast says why, in words for the
  /// learner (the details go to the debug log), and Nico looks reassuring.
  void _couldNotStart(LiveProblem problem) {
    // No mic after all (turned off since it was read): Nico asks for it on
    // the mic page, unless he has just come back from there.
    final micNeeded = widget.onMicNeeded;
    if (problem == LiveProblem.microphone &&
        micNeeded != null &&
        !_autoStarted) {
      unawaited(_leaveFor(micNeeded));
      return;
    }
    final (title, message) = switch (problem) {
      LiveProblem.unreachable => ('Hoppla!', _tutor.unreachable),
      LiveProblem.microphone => ('Microphone needed', _tutor.micToTalk),
      LiveProblem.signIn => (
        'Hoppla!',
        'Your sign-in has run out. Please sign out and in again.',
      ),
    };
    _toast = showToast(
      context,
      tone: ToastTone.error,
      title: title,
      message: message,
    );
    _comfortTimer?.cancel();
    _comfort = TutorMood.reassuring;
    _comfortTimer = Timer(_comfortTime, () {
      if (mounted) setState(() => _comfort = null);
    });
  }

  /// A new try: the last one's toast and look go.
  void _clearFailure() {
    _toast?.dismiss();
    _toast = null;
    _comfortTimer?.cancel();
    _comfort = null;
  }

  /// He glances at the orb only while it invites: a conversation starting
  /// brings his eyes back, and its end starts the waits afresh.
  void _syncInviting() {
    if (_inviting == _wasInviting) return;
    _wasInviting = _inviting;
    _answerTimer?.cancel();
    if (_inviting) {
      _glances = 0;
      _awaitGlance();
    } else {
      _glanceTimer?.cancel();
      _look.release();
    }
  }

  /// Starts the wait for the next glance, or starts it over.
  void _awaitGlance() {
    _glanceTimer?.cancel();
    if (!_inviting || _inHub || _glances >= _glanceWaits.length) return;
    // A quiet orb (the minutes used up) asks for nothing; the gift's
    // own glance comes with its words.
    if (_usedUp || _giftWords != null) return;
    _glanceTimer = Timer(_glanceWaits[_glances], _glanceAtOrb);
  }

  /// A touch anywhere has his attention: a glance lets go, and the wait for
  /// the next one starts over.
  void _touched(Offset position) {
    if (_inHub) {
      _pointAt(position);
      return;
    }
    if (!_inviting) return;
    _answerTimer?.cancel();
    _look.release();
    _awaitGlance();
  }

  /// Nico looks down at the orb, as he does at the sign-in buttons (no brow
  /// lift: his brows lower on a look down), and it answers.
  void _glanceAtOrb() {
    final app = WidgetsBinding.instance.lifecycleState;
    final seen =
        (ModalRoute.of(context)?.isCurrent ?? true) &&
        (app == null || app == AppLifecycleState.resumed);
    if (_inHub) return;
    if (seen && _carried == null && !context.reduceMotion) {
      _glances++;
      _look.presentToward(
        _orbKey,
        faceKey: _nico.face,
        dwell: _glanceDwell,
        browLift: false,
      );
      _answerTimer = Timer(_glanceAnswer, () => _ripples.add(null));
    }
    _awaitGlance();
  }

  /// Eye contact while the learner talks; idle glances otherwise (never
  /// while thinking: that mood moves the eyes itself).
  void _onDirector() {
    final phase = _director.phase;
    if (phase != _lastPhase) {
      if (phase == ConversationPhase.listening) _look.reset();
      _lastPhase = phase;
      _syncGlances();
    }
    setState(() {});
  }

  void _syncGlances() {
    if (_exiting) return;
    if (_inHub) {
      // The menu is a calm page: eyes on the learner, no idle glances.
      _look
        ..autoGlances = false
        ..interestIn(null);
      return;
    }
    final phase = _director.phase;
    _look.autoGlances =
        _carried == null &&
        (phase == ConversationPhase.idle ||
            phase == ConversationPhase.speaking);
    // Waiting for the learner, the small shifts of his eyes sometimes go
    // the orb's way.
    if (phase == ConversationPhase.idle) {
      _look.interestIn(_orbKey, faceKey: _nico.face);
    } else {
      _look.interestIn(null);
    }
  }

  void _onOrb() {
    if (_exiting || _checkingMic) return;
    // The gift never stands in the way: a tap ends it and starts the call.
    if (_giftWords != null || _giftDue) _endGift(cut: true);
    switch (_status) {
      case LiveStatus.offline || LiveStatus.error:
        _clearFailure();
        _ifVoiceAllowed(() {
          if (widget.onMicNeeded == null) {
            _start();
          } else {
            unawaited(_startIfMic());
          }
        });
      case LiveStatus.connecting:
        break;
      case LiveStatus.live when _session.reconnecting:
        break;
      case LiveStatus.live:
        switch (_orb) {
          case OrbState.muted:
            unawaited(HapticFeedback.selectionClick());
            _session.setMuted(false);
          case OrbState.speaking:
            unawaited(_session.interrupt());
          case OrbState.listening:
            // Nothing to do but to speak: it says so.
            _ripples.add(null);
            setState(() => _nudged = true);
          default:
            _ripples.add(null);
        }
    }
  }

  /// [start]s a conversation; one whose learner hasn't let their voice go to
  /// OpenAI yet is asked first, before the mic is.
  void _ifVoiceAllowed(VoidCallback start) {
    _dropLevel();
    if (widget.voiceAllowed?.call() ?? true) return start();
    _menuTimer?.cancel(); // the menu would open over the question
    setState(() => _afterYes = start);
  }

  /// "Einverstanden": the conversation they asked for starts.
  void _voiceYes() {
    final start = _afterYes;
    if (start == null || !_inviting) return;
    setState(() => _afterYes = null);
    widget.onVoiceAllowed?.call();
    start();
  }

  /// "Nicht jetzt": the page is as it was, and the next tap asks again.
  void _voiceLater() => setState(() {
    _afterYes = null;
    _freeNext = false;
  });

  bool get _asksForVoice => _afterYes != null && _pagesOffered && !_inHub;

  /// The orb was tapped: with the mic allowed, the conversation starts;
  /// without it, the page hands Nico to the mic page.
  Future<void> _startIfMic() async {
    _checkingMic = true;
    final MicPermission permission;
    try {
      permission = await _mic.status();
    } finally {
      _checkingMic = false;
    }
    if (!mounted || !_inviting) return;
    if (permission == MicPermission.granted) {
      _start();
      _requestTaken();
    } else {
      await _leaveFor(widget.onMicNeeded!);
    }
  }

  /// A conversation started: what was asked for is used.
  void _requestTaken() {
    if (widget.request != null) widget.onRequestTaken?.call();
  }

  /// Whether the topics', the notebook's and the settings' buttons show: no
  /// conversation running or starting.
  bool get _pagesOffered =>
      _status == LiveStatus.offline || _status == LiveStatus.error;

  /// The last conversation's words fade, and the line under the orb with
  /// them. False if the page went away meanwhile.
  Future<bool> _clearWords() async {
    if (!_captionsShow) return true;
    setState(() => _wordsFading = true);
    if (!context.reduceMotion) await Future<void>.delayed(_wordsFade);
    if (!mounted) return false;
    setState(() => _wordsGone = true);
    return true;
  }

  /// The page clears itself away and [open] switches pages with Nico as he
  /// is, on the stage: the mic page. Nothing on it moves him: his face turns
  /// calm and holds its blinks for the switch (`TutorCharacter.handingOver`),
  /// and his eyes come back to the learner.
  Future<void> _leaveFor(bool Function() open) async {
    if (_exiting || !_inviting) return;
    _endGift(cut: true);
    setState(() => _exiting = true);
    _carryTimer?.cancel();
    _glanceTimer?.cancel();
    _answerTimer?.cancel();
    _comfortTimer?.cancel();
    _toast?.dismiss();
    _toast = null;
    _look
      ..autoGlances = false
      ..tapped(duration: Duration.zero)
      ..interestIn(null)
      ..release();
    if (!await _clearWords() || !mounted) return;
    // A call the server ended is still being torn down for a moment: its
    // light under him fades out before the switch, as on the next page.
    for (var i = 0; i < 20 && _session.glow.value > 0.001; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (!mounted) return;
    }
    if (context.reduceMotion) {
      _enter.value = 0;
    } else {
      try {
        await _enter
            .animateBack(0, duration: _controlsLeave, curve: AppMotion.curve)
            .orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    _nico.handedOverMood = _mood;
    if (open()) return;
    // It couldn't open: the page comes back as it was.
    setState(() {
      _exiting = _wordsFading = _wordsGone = false;
    });
    _enter.forward();
    _syncGlances();
    _syncInviting();
  }

  // ---- Starting, and the Spickzettel -------------------------------------------

  /// Starts the conversation, and reads what its Spickzettel holds (for
  /// the topic it is about, which the start takes).
  void _start({bool again = false}) {
    _giftTimer?.cancel();
    _fillDue = false;
    _lit.value = 1;
    // A call with minutes to spend: the reminder isn't needed any more.
    if (!_usedUp) unawaited(widget.reminder?.callStarts());
    if (!_usedUp) unawaited(widget.calls?.callStarts(DateTime.now()));
    final offer = widget.offer;
    if (_session.request == null && offer != null && !_freeNext) {
      _session.request = CallRequest(topic: offer.topic.id, mission: true);
    }
    _freeNext = false;
    _endLine = null;
    _next = null;
    if (_recapFor != null) _closeRecap();
    _asked = _session.request;
    _guide = switch (_asked?.play) {
      final play? => widget.guideOf?.call(play),
      null => null,
    };
    _scene = null;
    _sent = again;
    _sending = false;
    unawaited(_readSheet(_asked ?? const CallRequest()));
    _session.start();
  }

  String _titleOf(String topic) => widget.titleOf?.call(topic) ?? topic;

  /// "Frei sprechen": the orb's tap, for a free conversation.
  void _speakFreely() {
    _freeNext = true;
    _onOrb();
  }

  /// What the Spickzettel holds in the call that is starting, if it is on
  /// for this learner (their choice, else what the source says of them).
  Future<void> _readSheet(CallRequest request) async {
    final call = ++_sheetCall;
    final topic = request.topic;
    _plan = null;
    _sheet = false;
    final setup = widget.cheatSheet;
    if (setup == null) return;
    CheatSheetPlan? plan;
    try {
      await setup.prefs.load();
      final known = await setup.learner();
      final learner = known.copyWith(
        pickedFirstLine: setup.prefs.firstLineAt(known.level),
      );
      if (setup.prefs.isOn(byDefault: setup.source.onByDefault(learner))) {
        plan = await setup.source.sheetFor(learner, topic: topic);
        // A Sprechzeit: the unit's three phrases first.
        if (request.mission && topic != null && widget.missionSheet != null) {
          plan = plan.withFirst(widget.missionSheet!(topic));
        }
        // A free conversation: the learner's own words and pattern, after
        // its first sentence.
        if (topic == null && request.play == null) {
          if (widget.personalSheet?.call() case final mine?
              when mine.isNotEmpty) {
            plan = plan.withOwn(mine);
          }
        }
      } else if (request.play != null) {
        // (Its feature's things show all the same, with the level's English.)
        final level = await setup.source.sheetFor(learner);
        plan = CheatSheetPlan(items: const [], english: level.english);
      }
    } catch (e) {
      debugPrint('LiveTutorScreen: the Spickzettel: $e');
    }
    if (!mounted || call != _sheetCall) return;
    setState(() => _plan = plan);
  }

  /// What the Spickzettel shows in this call. A feature's own conversation puts
  /// its things first, whether the Spickzettel is on or not; the level's first
  /// sentence, a hello to the tutor, has no place in it.
  CheatSheetPlan? get _held {
    final asked = _asked;
    final first = asked == null ? null : _guide?.sheet(asked, _scene);
    if (first != null && first.isNotEmpty) {
      return (_plan ?? _noPlan).underWay.withFirst(first);
    }
    return _underWay ? _plan?.underWay : _plan;
  }

  /// Whether the Spickzettel is offered: a call runs, and there is something for
  /// it to hold, or the call has help ([_help]).
  bool get _sheetOffered =>
      _session.status == LiveStatus.live &&
      (_help.offered || (_held?.sheet.isNotEmpty ?? false));

  /// The conversation is under way: nobody needs a first sentence any more.
  /// (Looked at as the sheet opens: no tile goes while it is read.)
  bool _underWay = false;
  static const _linesUnderWay = 2;

  void _openSheet() {
    if (!_sheetOffered || _sheet) return;
    setState(() {
      _sheet = true;
      _underWay = _session.learnerLines >= _linesUnderWay;
    });
    // (Whoever is stuck has no time for a second tap.)
    _help.ask();
  }

  void _onHelp() {
    if (mounted) setState(() {});
  }

  /// What the sheet holds for a learner without a Spickzettel: the help alone.
  CheatSheetPlan get _noPlan => CheatSheetPlan(
    items: const [],
    english: widget.help ? SheetEnglish.shown : SheetEnglish.never,
  );

  /// Where his face ends on the page (under the circle about it, as his
  /// portrait has it): the Spickzettel never starts above it.
  double _faceEnd() {
    final rect = TutorStage.drawnRect(_nico.face);
    if (rect == null) return MediaQuery.sizeOf(context).height / 2;
    return rect.top + TutorPlacement.faceIn(rect.size).bottom + Space.sm;
  }

  // ---- The menu ---------------------------------------------------------------

  /// The places the menu leads to, as this page has them.
  List<HubEntry> get _entries => [
    if (widget.today case final today? when widget.onToday != null)
      HubEntry.today(view: today, onItem: _onToday),
    if (widget.onTopics != null)
      HubEntry.topics(
        () => unawaited(_growInto('topics', widget.onTopics)),
        course: widget.today != null,
      ),
    if (widget.onGrammar != null)
      HubEntry.grammar(
        () => unawaited(_growInto(HubEntry.grammarId, widget.onGrammar)),
      ),
    for (final (:place, :card) in widget.places)
      HubEntry.place(place, card, () => unawaited(_openPlace(place))),
    if (widget.onNotebook case final open?)
      HubEntry.notebook(() => unawaited(_leaveHubFor(open))),
    if (widget.onSettings case final open?)
      HubEntry.settings(() => unawaited(_leaveHubFor(open))),
  ];

  Future<void> _openPlace(String place) =>
      _growInto('place-$place', () => widget.onPlace?.call(place) ?? false);

  /// Heute's suggestion was tapped: the card grows into its page. (No call
  /// starts from it since 2026-12-18: the Sprechzeit is offered under the
  /// orb, here.)
  void _onToday(TodayItem? item) => unawaited(
    _growInto(HubEntry.todayId, () => widget.onToday?.call(item) ?? false),
  );

  /// Whether the menu can open now: no conversation running or starting,
  /// and the page not on its way out.
  bool get _hubOffered => _pagesOffered && !_exiting;

  void _toggleHub() => _hubWanted ? _closeHub() : unawaited(_openHub());

  /// The menu opens: the words clear, then the orb sinks away and Nico goes
  /// up into his portrait as the cards come.
  Future<void> _openHub() async {
    if (_hubWanted || !_hubOffered) return;
    _endGift(cut: true);
    setState(() => _hubWanted = true);
    _calmForHub();
    if (!await _clearWords() || !mounted || !_hubWanted) return;
    _toHub(open: true);
  }

  /// Back: the cards go, the orb comes back, Nico comes down to his place.
  void _closeHub() {
    if (!_hubWanted || _exiting) return;
    if (_fillDue) _lit.value = 0;
    setState(() => _hubWanted = false);
    _look
      ..interestIn(null)
      ..release();
    _toHub(open: false);
  }

  /// The menu is a calm page: no glances at the orb, no idle glances, eyes
  /// on the learner (natural motion, as the settings have).
  void _calmForHub() {
    _glanceTimer?.cancel();
    _answerTimer?.cancel();
    _toast?.dismiss();
    _toast = null;
    _look
      ..autoGlances = false
      ..natural = true
      ..interestIn(null)
      ..release();
  }

  /// The menu settles open or closed from where it is (a finger may have
  /// left it anywhere), on [AppMotion.settle].
  void _toHub({required bool open}) {
    final target = open ? 1.0 : 0.0;
    if (open && _drawn.value == 0 && !(_drawTimer?.isActive ?? false)) {
      // The drawings draw themselves the first time the menu opens.
      if (context.reduceMotion) {
        _drawn.value = 1;
      } else {
        _drawTimer = Timer(_drawAfter, () {
          if (mounted) _drawn.forward();
        });
      }
    }
    final left = (target - _hub.value).abs();
    if (context.reduceMotion || left == 0) {
      _hub.value = target;
      if (left == 0) _onHubStatus(_hub.status);
      return;
    }
    final time = (open ? _hubOpenTime : _hubCloseTime) * (0.4 + 0.6 * left);
    if (open) {
      _hub.animateTo(1, duration: time, curve: AppMotion.settle);
    } else {
      _hub.animateBack(0, duration: time, curve: AppMotion.settle);
    }
  }

  void _onHubStatus(AnimationStatus status) {
    if (!mounted) return;
    if (!_dragging && !_overscrolling && !status.isAnimating) {
      if (_hub.value == 1 && _hubWanted) _hubOpened();
      if (_hub.value == 0 && !_hubWanted) _leftHub();
    }
    // He's drawn at the size he's laid out at only while he moves.
    setState(() {});
  }

  /// Open: he looks at the cards once.
  void _hubOpened() {
    if (context.reduceMotion || _exiting) return;
    final first = _entries.firstOrNull;
    if (first == null) return;
    _look.presentToward(
      _hubCard(first.id),
      faceKey: _nico.face,
      dwell: _cardsLook,
      browLift: false,
      headShare: 0.75,
    );
  }

  /// Closed: the tutor page's own motion and glances again.
  void _leftHub() {
    if (_exiting) return;
    _look.natural = false;
    _glances = 0;
    _syncGlances();
    _awaitGlance();
    // New minutes light up once the orb is back.
    _maybeFill();
    _levelTurn = widget.request == null;
  }

  /// Any touch in the menu aims his eyes, as on the calm pages.
  void _pointAt(Offset position) {
    if (_exiting || context.reduceMotion) return;
    final box = _nico.face.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return;
    _look.pointAt(
      position,
      TutorLook.drawnRect(box),
      MediaQuery.sizeOf(context),
    );
  }

  double get _dragSpan => MediaQuery.sizeOf(context).height * _dragShare;

  /// A finger on the page moves the menu: up opens it, down closes it.
  void _dragStart(DragStartDetails details) {
    if (!_hubOffered) return;
    _dragging = true;
    _dragTotal = 0;
    _hub.stop();
    if (!_hubWanted) {
      _endGift(cut: true);
      _hubWanted = true;
      _calmForHub();
      // Words still showing clear first; this drag only says which way.
      _dragQuiet = _captionsShow;
      if (_dragQuiet) unawaited(_clearWords());
    }
    setState(() {});
  }

  void _dragUpdate(DragUpdateDetails details) {
    if (!_dragging) return;
    final dy = details.primaryDelta ?? 0;
    _dragTotal += dy;
    if (_dragQuiet) return;
    _hub.value = (_hub.value - dy / _dragSpan).clamp(0.0, 1.0);
  }

  void _dragEnd([DragEndDetails? details]) {
    if (!_dragging) return;
    final speed = -(details?.primaryVelocity ?? 0) / _dragSpan;
    final bool open;
    if (_dragQuiet) {
      open = _dragTotal < -_dragSpan * 0.08 || speed > _flingSpeed;
    } else if (speed.abs() > _flingSpeed) {
      open = speed > 0;
    } else {
      open = _hub.value > 0.5;
    }
    _settleDrag(open);
  }

  void _settleDrag(bool open) {
    _dragging = _dragQuiet = _overscrolling = false;
    if (!open && _fillDue) _lit.value = 0;
    if (open != _hubWanted || (open ? _hub.value < 1 : _hub.value > 0)) {
      unawaited(HapticFeedback.selectionClick());
    }
    setState(() => _hubWanted = open);
    if (!open) {
      _look
        ..interestIn(null)
        ..release();
    }
    _toHub(open: open);
  }

  /// Pulling the menu's cards down past their top closes the menu, as a
  /// drag on the page does.
  bool _onHubScroll(ScrollNotification n) {
    if (!_hubWanted || _exiting || _dragging) return false;
    if (n is OverscrollNotification &&
        n.dragDetails != null &&
        n.overscroll < 0) {
      if (!_overscrolling) {
        _overscrolling = true;
        _hub.stop();
        setState(() {});
      }
      _hub.value = (_hub.value + n.overscroll / _dragSpan).clamp(0.0, 1.0);
    } else if (n is ScrollEndNotification && _overscrolling) {
      final speed = (n.dragDetails?.primaryVelocity ?? 0) / _dragSpan;
      _settleDrag(!(speed > _flingSpeed || _hub.value < 0.8));
    }
    return false;
  }

  /// From the menu to a page that takes Nico on as he is, in his portrait
  /// (the notebook, the settings): the menu's own things and the toolbar
  /// leave, then [open] switches pages. If it can't, the menu comes back.
  Future<void> _leaveHubFor(bool Function() open) async {
    if (_exiting || !_hubWanted) return;
    setState(() => _exiting = true);
    _drawTimer?.cancel();
    _carryTimer?.cancel();
    _look
      ..tapped(duration: Duration.zero)
      ..interestIn(null)
      ..release();
    if (context.reduceMotion) {
      _hubItems.value = 0;
      _enter.value = 0;
    } else {
      try {
        await Future.wait([
          _hubItems
              .animateBack(0, duration: _hubItemsLeave, curve: AppMotion.curve)
              .orCancel,
          _enter
              .animateBack(0, duration: _controlsLeave, curve: AppMotion.curve)
              .orCancel,
        ]);
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    _nico
      ..handedOverMood = _mood
      ..handedOverPlace = TutorPlace.portrait;
    if (open()) return;
    _nico
      ..handedOverMood = null
      ..handedOverPlace = null;
    setState(() => _exiting = false);
    if (context.reduceMotion) {
      _hubItems.value = 1;
      _enter.value = 1;
    } else {
      unawaited(_hubItems.forward());
      unawaited(_enter.forward());
    }
  }

  /// "Themen", "Grammatik" and "Heute": no tutor where they lead. The card ([id]) grows
  /// into the page, solid, and the topics take over from that at once
  /// (`TopicsArrival.fromCard`).
  Future<void> _growInto(String id, bool Function()? open) async {
    if (open == null || _exiting || !_hubWanted) return;
    final from = TutorStage.drawnRect(_hubCard(id));
    setState(() {
      _exiting = true;
      _growing = id;
      _growFrom = from;
    });
    _drawTimer?.cancel();
    _look
      ..tapped(duration: Duration.zero)
      ..interestIn(null)
      ..release();
    if (context.reduceMotion || from == null) {
      _grow.value = 1;
    } else {
      try {
        await _grow.forward(from: 0).orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    if (open()) return;
    setState(() {
      _exiting = false;
      _growing = null;
      _growFrom = null;
    });
    _grow.value = 0;
  }

  OrbState get _orb => switch (_status) {
    // Quiet once the minutes are used up: it asks for nothing.
    LiveStatus.offline ||
    LiveStatus.error => _usedUp ? OrbState.resting : OrbState.inviting,
    LiveStatus.connecting => OrbState.thinking,
    LiveStatus.live when _session.reconnecting => OrbState.thinking,
    LiveStatus.live when _session.muted => OrbState.muted,
    LiveStatus.live => switch (_session.turn) {
      CallTurn.tutor => OrbState.speaking,
      CallTurn.thinking => OrbState.thinking,
      CallTurn.learner => OrbState.listening,
    },
  };

  /// What a screen reader says for the orb in a call; null: none runs.
  CallLine? get _orbSays => switch (_status) {
    LiveStatus.offline || LiveStatus.error => null,
    LiveStatus.connecting => CallLine.coming(_tutor.name),
    LiveStatus.live when _session.reconnecting => CallLine.again,
    LiveStatus.live when _session.muted => CallLine.muted,
    LiveStatus.live => switch (_session.turn) {
      CallTurn.tutor => CallLine.speaks(_tutor.name),
      CallTurn.thinking => CallLine.thinks(_tutor.name),
      CallTurn.learner => CallLine.listens,
    },
  };

  /// The orb's light turns down beside words: the last conversation's
  /// captions over it.
  double get _orbGlow => _inviting && _captionsShow ? OrbLight.besideWords : 1;

  /// What stands under the orb, in German and English. In a call, whom the
  /// learner plays, if anybody. While none runs, how the last one ended, or the
  /// offered Sprechzeit. Null: nothing. (What is left of the minutes is the
  /// offer's, under the tutor, since 2026-12-18.)
  (String, String?)? get _underLine {
    if (_session.status == LiveStatus.live) {
      final line = _guide?.line(_scene);
      return line == null ? null : (line, null);
    }
    if (!_pagesOffered || _wordsGone) return null;
    if (_endLine case final line?) return line;
    if (_session.request?.title case final title? when !_usedUp) {
      return (title.de, title.en);
    }
    if (_agreedLine case final line?) return line;
    if (_reminding case final line?) return line;
    if (widget.offer case final offer? when !_usedUp) {
      return (offer.line, offer.lineEn);
    }
    return null;
  }

  /// Used up, with the reminder set: when it comes, said under the orb.
  (String, String)? get _reminding {
    final minutes = _minutes;
    if (minutes == null || !_usedUp) return null;
    final at = _remindAt ?? widget.reminder?.pendingAt(DateTime.now());
    if (at == null) return null;
    return (
      MinutesWords.reminding(minutes.period, _tutor.name, at),
      MinutesWords.remindingEn(minutes.period, _tutor.name, at),
    );
  }

  /// "Erinnere mich" shows under the quiet orb: the minutes are used
  /// up and the reminder isn't on.
  bool get _remindOffered =>
      _usedUp &&
      (widget.reminder != null && !widget.reminder!.on) &&
      _endLine == null &&
      _pagesOffered &&
      !_inHub &&
      !_wordsGone;

  /// "Schreiben geht weiter." shows under the quiet orb, beside "Erinnere
  /// mich" or whatever the line says: writing uses no live minutes.
  bool get _writingOffered =>
      _usedUp &&
      widget.onWriting != null &&
      _pagesOffered &&
      !_inHub &&
      !_exiting &&
      !_cardShows &&
      !_wordsGone;

  /// "Frei sprechen" shows under the offered Sprechzeit.
  bool get _freeOffered =>
      widget.offer != null &&
      _endLine == null &&
      _pagesOffered &&
      !_inHub &&
      !_usedUp;

  /// The buttons under the orb while no call runs; null: none.
  Widget? get _underOrb {
    if (_freeOffered && !_wordsGone) {
      return _QuietButton(label: _free, onPressed: _speakFreely);
    }
    if (_remindOffered || _writingOffered) {
      // (Under each other where the two don't fit.)
      return Wrap(
        alignment: WrapAlignment.center,
        spacing: Space.xs,
        children: [
          if (_remindOffered)
            _RemindChip(
              onPressed: () => unawaited(_askReminder()),
              help: widget.help,
            ),
          if (_writingOffered)
            _QuietButton(
              label: _writing,
              en: widget.help ? _writingEn : null,
              onPressed: widget.onWriting!,
            ),
        ],
      );
    }
    return null;
  }

  @override
  void dispose() {
    _minutesTimer?.cancel();
    _giftTimer?.cancel();
    _fillTimer?.cancel();
    _restTimer?.cancel();
    _giftPlayer?.dispose();
    _giftGlow?.dispose();
    _giftGlowLevel.dispose();
    _lit.dispose();
    _drawTimer?.cancel();
    _hub.dispose();
    _hubItems.dispose();
    _drawn.dispose();
    _grow.dispose();
    _startTimer?.cancel();
    _tutorCallTimer?.cancel();
    _levelTimer?.cancel();
    _menuTimer?.cancel();
    _carryTimer?.cancel();
    _comfortTimer?.cancel();
    _momentTimer?.cancel();
    _toast?.dismiss();
    _glanceTimer?.cancel();
    _answerTimer?.cancel();
    _ripples.close();
    _lifecycle.dispose();
    _session.removeListener(_onSession);
    _director.removeListener(_onDirector);
    unawaited(_own.cancel());
    _help.dispose();
    _session.dispose();
    _director.dispose();
    if (widget.presence == null) _nico.dispose();
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _syncLevel();
    final level = _levelAsked, asksLevel = level != null;
    final live = _session.status == LiveStatus.live;
    final entries = _entries;
    final drags = _hubOffered && !_overscrolling;
    final page = Listener(
      onPointerDown: (e) => _touched(e.position),
      child: IgnorePointer(
        ignoring: _exiting,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          excludeFromSemantics: true,
          onVerticalDragStart: drags ? _dragStart : null,
          onVerticalDragUpdate: drags ? _dragUpdate : null,
          onVerticalDragEnd: drags ? _dragEnd : null,
          onVerticalDragCancel: drags ? _dragEnd : null,
          child: TutorStage(
            place: _place,
            top: Rise(
              progress: _barIn,
              child: _TopBar(
                live: live,
                muted: _session.muted,
                onMute: () => _session.setMuted(!_session.muted),
                help: widget.help,
                hub: _hub,
                onHub: _hubOffered || (_hubWanted && !_exiting)
                    ? _toggleHub
                    : null,
                showsHub: _pagesOffered,
              ),
            ),
            underFigure: _underFigure(),
            captions: _captions(),
            captionsEnd: _captionsEnd,
            nico: AmbientGlow(
              // The gift's light follows their voice, as on the pages before.
              level: _giftWords != null ? _giftGlowLevel : _session.glow,
              drift: _nico.glowDrift,
              reveal: TutorPlacement.glowFor(_place),
              child: TutorCharacter(
                key: _nico.face,
                figure: _tutor.figure,
                talking: _director.talking,
                mood: _mood,
                gestures: _director.gestures,
                lipSync: _nico.lipSync,
                look: _look,
                followTouch: true,
                onTapReact: true,
                // Leaving, and in the menu: calm, and no blink on a switch.
                calm: _exiting || _inHub,
                handingOver: _exiting,
                // Drawn at the size he's laid out at while he moves; at
                // rest, at the size he's shown (crisp in the portrait).
                travels: _hub.isAnimating || _dragging || _overscrolling,
              ),
            ),
            portraitContent: (context, geometry) => IgnorePointer(
              ignoring: !_inHub || _exiting,
              child: ExcludeSemantics(
                excluding: !_inHub,
                child: NotificationListener<ScrollNotification>(
                  onNotification: _onHubScroll,
                  child: HubView(
                    geometry: geometry,
                    tutor: _tutor,
                    entries: entries,
                    help: widget.help,
                    headIn: _headIn,
                    cardsIn: _cardsIn,
                    drawn: _drawn,
                    cardKey: _hubCard,
                    growing: _growing,
                    onTour: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => LessonScreen(figure: _tutor.figure),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            band: _Aside(
              // (A card lies over it: nothing shows around it.)
              aside: _cardShows,
              child: Padding(
                padding: const EdgeInsets.only(top: Space.sm),
                child: Stack(
                  alignment: Alignment.topCenter,
                  clipBehavior: Clip.none,
                  children: [
                    // The orb first, so its light passes behind every word and
                    // button near it.
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IgnorePointer(
                          ignoring: _inHub,
                          child: Rise(
                            progress: _orbShown,
                            rise: 12,
                            fromScale: 0.85,
                            // In a call, its time around it.
                            child: _ringed(
                              TutorOrb(
                                key: _orbKey,
                                state: _orb,
                                label: switch (_orb) {
                                  OrbState.inviting =>
                                    widget.offer == null
                                        ? _tutor.tapToTalk
                                        : widget.offer!.line,
                                  _ => null,
                                },
                                attributedLabel: _orbSays?.spoken(
                                  help: widget.help,
                                ),
                                announces: _pagesOffered,
                                onTap: _onOrb,
                                level: _session.micLevel,
                                ripples: _ripples.stream,
                                glow: _orbGlow,
                                stepsBack: true,
                              ),
                            ),
                          ),
                        ),
                        // (With the orb, it goes as the menu opens: the menu's
                        // cards come over its place.)
                        FadeTransition(
                          opacity: _orbStays,
                          child: ExcludeSemantics(
                            excluding: _inHub,
                            child: _UnderOrb(
                              line: _underLine,
                              help: widget.help,
                              fading: _wordsFading,
                              child: _underOrb,
                            ),
                          ),
                        ),
                      ],
                    ),
                    for (final (side, button) in [
                      (
                        Alignment.centerLeft,
                        _sheetOffered
                            ? CheatSheetButton(
                                onPressed: _openSheet,
                                help: widget.help,
                              )
                            : null,
                      ),
                      (
                        Alignment.centerRight,
                        _pagesOffered
                            ? null
                            : CallButton.end(
                                onPressed: _hangUp,
                                help: widget.help,
                              ),
                      ),
                    ])
                      _BesideOrb(side: side, button: button),
                    // The lesson engine's stand-ins, for whoever works on the
                    // app: never in a call of the course, where a beginner
                    // would take them for answers.
                    if (kDebugMode && live && _session.limits == null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: _LessonButtons(onEvent: _session.lessonEvent),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return PopScope(
      canPop:
          !_inHub && !_sheet && !_asksForVoice && !asksLevel && _pagesOffered,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_asksForVoice) {
          _voiceLater();
        } else if (asksLevel) {
          _answerLevel(taken: false);
        } else if (_sheet) {
          setState(() => _sheet = false);
        } else if (!_pagesOffered) {
          _hangUp();
        } else {
          _closeHub();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          page,
          if (_growing case final id?)
            if (_growFrom case final from?)
              Positioned.fill(
                child: IgnorePointer(
                  child: _GrowingCard(
                    grow: _grow,
                    from: from,
                    entry: entries.firstWhere((e) => e.id == id),
                    help: widget.help,
                  ),
                ),
              ),
          // Before the first call: may their voice go to OpenAI? After a
          // call: what it was about, and the way on.
          if (_asksForVoice)
            _cardPlace(
              VoiceConsentCard(
                tutor: _tutor,
                maxHeight: _cardHeight,
                onAgree: _voiceYes,
                onLater: _voiceLater,
              ),
            )
          else if (_recapFor case final recap? when _recapShows)
            _cardPlace(_recapCard(recap))
          else if (level != null)
            _cardPlace(
              LevelCard(
                question: level,
                tutor: _tutor.name,
                maxHeight: _cardHeight,
                onAnswer: _answerLevel,
              ),
            ),
          // The Spickzettel, over the lower half of a running call.
          if (_sheet && _sheetOffered)
            Positioned.fill(
              child: CheatSheet(
                plan: _held ?? _noPlan,
                live: _help.offered ? _help : null,
                tutor: _tutor.name,
                top: _faceEnd(),
                // The call's own buttons along the top stay within reach.
                clear:
                    MediaQuery.paddingOf(context).top +
                    OrbSize.minTapTarget +
                    Space.sm,
                onClosed: () {
                  if (mounted) setState(() => _sheet = false);
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// A call that is over, for its card (`_LiveTutorScreenState._recapFor`).
typedef _Recap = ({
  String id,
  String? topic,
  bool mission,
  (String, String)? ending,
  CallRequest? played, // a feature's own conversation
});

/// The timing of the learner's minutes on the tutor page (2026-12-18).
abstract final class MinutesMoments {
  /// New minutes' number counts up over this long.
  static const light = Duration(milliseconds: 900);

  /// While it counts, each step of the number rolls this fast.
  static const countStep = Duration(milliseconds: 110);

  /// It starts this long after the page opens (the page is in by then).
  static const fillAfter = Duration(milliseconds: 650);

  /// The gift starts this long after the minutes became known, when they
  /// came after the page was in.
  static const giftLate = Duration(milliseconds: 600);

  /// The gift waits this long at most for its voice to load (a cold start
  /// can take more than a line's usual patience); then it is read.
  static const giftPatience = Duration(milliseconds: 2500);

  /// After the gift's last word, its words stay this long.
  static const wordsAfterGift = Duration(milliseconds: 600);

  /// The menu that waited for the gift opens this long after it.
  static const menuAfterGift = Duration(milliseconds: 700);

  /// A call's last words stay this long after it ends, then rest.
  static const wordsHold = Duration(seconds: 6);

  /// Once the offer shows, its number rolls on after this long.
  static const rollAfter = Duration(milliseconds: 450);

  /// Where the offer stands in the space under the tutor.
  static const place = Alignment(0, 0.7);
}

/// The gift's words, lit as the tutor says them, where the offer will be;
/// the English under them for A0–A1.
class _GiftWords extends StatelessWidget {
  const _GiftWords({
    super.key,
    required this.line,
    required this.said,
    required this.help,
  });

  final OnboardingLine line;
  final ValueListenable<int> said;
  final bool help;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width - 2 * Space.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            container: true,
            liveRegion: true,
            attributedLabel: german(line.text),
            excludeSemantics: true,
            child: SpokenText(
              line.text,
              said: said,
              textAlign: TextAlign.center,
              textWidthBasis: TextWidthBasis.longestLine,
              style: context.text.titleMedium?.copyWith(
                color: context.colors.onSurface,
              ),
            ),
          ),
          if (help)
            if (line.hint case final hint?) ...[
              const SizedBox(height: Space.xs),
              HelpLine(hint, textAlign: TextAlign.center),
            ],
        ],
      ),
    ),
  );
}

/// What is under the tutor, out of sight while the recap card lies over it
/// ([aside]); its room stays, so the tutor doesn't move.
class _Aside extends StatelessWidget {
  const _Aside({required this.aside, required this.child});

  final bool aside;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: aside,
    child: ExcludeSemantics(
      excluding: aside,
      child: AnimatedOpacity(
        opacity: aside ? 0 : 1,
        duration: context.motion(AppMotion.standard),
        child: child,
      ),
    ),
  );
}

/// How high a button under the orb is, and how high it is to a finger.
const _pill = 30.0, _pillTap = 44.0;

/// "Erinnere mich" (2026-12-18): under the quiet orb once the minutes
/// are used up, in the place "Frei sprechen" takes; a glass pill, a small
/// bell beside the words.
class _RemindChip extends StatelessWidget {
  const _RemindChip({required this.onPressed, required this.help});

  final VoidCallback onPressed;
  final bool help;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    return Semantics(
      button: true,
      attributedLabel: help
          ? german(MinutesWords.remind) + english(', ${MinutesWords.remindEn}')
          : german(MinutesWords.remind),
      excludeSemantics: true,
      onTap: onPressed,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () {
          unawaited(HapticFeedback.selectionClick());
          onPressed();
        },
        child: SizedBox(
          height: _pillTap,
          child: Center(
            widthFactor: 1,
            child: Container(
              height: _pill,
              padding: const EdgeInsets.symmetric(horizontal: Space.sm + 4),
              decoration: ShapeDecoration(
                color: glass.fill,
                shape: const StadiumBorder(),
              ),
              foregroundDecoration: ShapeDecoration(
                shape: StadiumBorder(
                  side: BorderSide(color: glass.edge, width: glass.edgeWidth),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.notifications_none_rounded,
                    size: 16,
                    color: context.colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: Space.xs + 2),
                  Text(
                    MinutesWords.remind,
                    style: context.text.labelMedium?.copyWith(
                      color: context.colors.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _free = 'Frei sprechen';
const _writing = 'Schreiben geht weiter.';
const _writingEn = 'You can keep writing.';

/// "Frei sprechen" under an offered Sprechzeit, "Schreiben geht weiter."
/// under the resting orb: a quiet second choice.
class _QuietButton extends StatelessWidget {
  const _QuietButton({required this.label, required this.onPressed, this.en});

  final String label;

  /// Under it, for A0–A1.
  final String? en;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = context.colors.onSurfaceVariant;
    final text = Text(
      label,
      style: context.text.bodyMedium?.copyWith(color: ink),
    );
    return SizedBox(
      // (Two lines may need more, with large text.)
      height: en == null ? _pillTap : null,
      child: TextButton(
        onPressed: () {
          unawaited(HapticFeedback.selectionClick());
          onPressed();
        },
        child: Semantics(
          attributedLabel: switch (en) {
            final en? => german(label) + english(' $en'),
            null => german(label),
          },
          excludeSemantics: true,
          child: switch (en) {
            final en? => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                text,
                Text(en, style: context.text.labelSmall?.copyWith(color: ink)),
              ],
            ),
            null => text,
          },
        ),
      ),
    );
  }
}

/// A menu card on its way to fill the page ("Themen"): the card's glass,
/// made solid over the wash, grows to the whole screen; its words fade over
/// the first part of the way, its corners straighten. It ends as the topics
/// page's own cover (`TopicsScreen.coverOf`), which takes over from it.
class _GrowingCard extends StatelessWidget {
  const _GrowingCard({
    required this.grow,
    required this.from,
    required this.entry,
    required this.help,
  });

  final Animation<double> grow;
  final Rect from;
  final HubEntry entry;
  final bool help;

  @override
  Widget build(BuildContext context) {
    final grown = CurvedAnimation(parent: grow, curve: AppMotion.settle);
    return AnimatedBuilder(
      animation: grown,
      builder: (context, _) {
        final t = grown.value;
        final page = Offset.zero & MediaQuery.sizeOf(context);
        final glass = AnswerChip.colorsFor(
          selected: false,
          scheme: context.colors,
        );
        final radius = BorderRadius.circular(HubCard.radius * (1 - t));
        final words = (1 - t / 0.3).clamp(0.0, 1.0);
        return Stack(
          children: [
            Positioned.fromRect(
              rect: Rect.lerp(from, page, t)!,
              child: ClipRRect(
                borderRadius: radius,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: TopicsScreen.coverOf(context),
                    borderRadius: radius,
                    border: Border.all(
                      color: glass.edge.withValues(
                        alpha: glass.edge.a * (1 - t),
                      ),
                      width: glass.edgeWidth,
                    ),
                  ),
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned(
                        left: 0,
                        top: 0,
                        width: from.width,
                        height: from.height,
                        child: Opacity(
                          opacity: words,
                          child: ExcludeSemantics(
                            child: hubCardOf(entry, help: help, still: true),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// What stands under the orb: a line and the buttons of the page at rest,
/// nothing in a call. It is always at least so high ([least]) that the orb
/// has one height before, during and after a call; where it holds more, or
/// less again, the orb glides.
class _UnderOrb extends StatelessWidget {
  const _UnderOrb({
    required this.line,
    required this.help,
    required this.fading,
    required this.child,
  });

  /// In German and, for some, English; the English only with [help] (A0–A1).
  final (String, String?)? line;
  final bool help;

  /// The page's words are on their way out.
  final bool fading;

  /// The buttons under the line; null: none.
  final Widget? child;

  /// A line and a button.
  static const least = 80.0;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: least),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: Space.sm),
          AnimatedOpacity(
            opacity: fading ? 0 : 1,
            duration: context.motion(_LiveTutorScreenState._wordsFade),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: _changing(context, _words(context)),
            ),
          ),
          _changing(
            context,
            KeyedSubtree(
              key: ValueKey(child.runtimeType),
              child: child == null
                  ? const SizedBox(height: Space.md)
                  : Padding(
                      padding: const EdgeInsets.only(bottom: Space.xs),
                      child: child,
                    ),
            ),
          ),
        ],
      ),
    );
    // (With no time to change in, it would lay itself out again in the middle
    // of its own layout.)
    if (context.reduceMotion) return row;
    return AnimatedSize(
      duration: AppMotion.standard,
      curve: AppMotion.curve,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.none,
      child: row,
    );
  }

  /// Fades to what comes next, in the room that takes.
  Widget _changing(BuildContext context, Widget child) => AnimatedSwitcher(
    duration: context.motion(AppMotion.standard),
    layoutBuilder: (now, before) => Stack(
      clipBehavior: Clip.none,
      children: [
        for (final gone in before)
          Positioned(
            key: gone.key,
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(child: gone),
          ),
        SizedBox(
          key: now?.key,
          width: double.infinity,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1,
            child: now,
          ),
        ),
      ],
    ),
    child: child,
  );

  Widget _words(BuildContext context) {
    final line = this.line;
    // (As high as a line of the usual size, whatever the learner's is.)
    if (line == null) return const SizedBox(height: Space.lg);
    return Column(
      key: ValueKey(line),
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          line.$1,
          textAlign: TextAlign.center,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        if (line.$2 case final en? when help)
          HelpLine(en, textAlign: TextAlign.center),
      ],
    );
  }
}

/// One of the page's round buttons for another, or for none: they fade over in
/// the same place. The one that leaves takes no tap any more. They are told
/// apart by their kind and key: two without a key are one to an
/// [AnimatedSwitcher], and it takes the old one away at once.
class _Exchange extends StatelessWidget {
  const _Exchange({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(AppMotion.standard),
    switchInCurve: AppMotion.curveEnter,
    switchOutCurve: AppMotion.curve,
    layoutBuilder: (now, before) => Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        for (final button in [...before, ?now])
          IgnorePointer(
            key: button.key,
            ignoring: button != now,
            child: button,
          ),
      ],
    ),
    child: KeyedSubtree(
      key: ValueKey((child.runtimeType, child.key)),
      child: child,
    ),
  );
}

/// The ring of one call's time. The session sets the time back as the call
/// ends; here it only runs out, so the ring leaves as it was.
class _CallRing extends StatefulWidget {
  const _CallRing({super.key, required this.left, required this.ring});

  final ValueListenable<double> left;
  final Widget Function(ValueListenable<double> left) ring;

  @override
  State<_CallRing> createState() => _CallRingState();
}

class _CallRingState extends State<_CallRing> {
  late final _left = ValueNotifier(widget.left.value);

  void _runOut() => _left.value = math.min(_left.value, widget.left.value);

  @override
  void initState() {
    super.initState();
    widget.left.addListener(_runOut);
  }

  @override
  void dispose() {
    widget.left.removeListener(_runOut);
    _left.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.ring(_left);
}

/// A call's button on one [side] of the orb, its circle as high as the orb's
/// middle; it comes and goes gently. Null: none there.
class _BesideOrb extends StatelessWidget {
  const _BesideOrb({required this.side, required this.button});

  final Alignment side;
  final Widget? button;

  @override
  Widget build(BuildContext context) {
    const beyond = (CallButton.wide - CallButton.size) / 2;
    final page = MediaQuery.sizeOf(context).width;
    // (On a tablet they stay near the orb.)
    final free = math.max(0.0, (page - LiveCaptions.mostWide) / 2 - Space.lg);
    final from = CallButton.edge - beyond + free;
    return Positioned(
      top: (OrbSize.diameter - CallButton.size) / 2,
      left: side.x < 0 ? from : null,
      right: side.x > 0 ? from : null,
      child: _Exchange(child: button ?? const SizedBox.shrink()),
    );
  }
}

/// The top row: in a conversation the microphone's switch; otherwise the
/// menu's one button ([HubButton]), its dots a × while the menu is open.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.live,
    required this.muted,
    required this.onMute,
    required this.help,
    required this.hub,
    required this.onHub,
    required this.showsHub,
  });

  final bool live, muted, help;
  final VoidCallback onMute;

  /// How far the menu is open.
  final Animation<double> hub;

  /// The menu's button; null: it takes no tap now.
  final VoidCallback? onHub;

  /// Whether the button shows (not during a conversation).
  final bool showsHub;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.sm),
    child: SizedBox(
      height: OrbSize.minTapTarget,
      child: Align(
        alignment: Alignment.centerRight,
        child: _Exchange(
          child: live
              ? MicSwitch(off: muted, onPressed: onMute, help: help)
              : showsHub
              ? HubButton(open: hub, onPressed: onHub)
              : const SizedBox.square(dimension: OrbSize.minTapTarget),
        ),
      ),
    ),
  );
}

/// Stand-ins for the lesson engine's events, which outrank speech cues.
class _LessonButtons extends StatelessWidget {
  const _LessonButtons({required this.onEvent});

  final void Function(LessonEvent) onEvent;

  static const _labels = {
    LessonEvent.correct: 'Correct',
    LessonEvent.incorrect: 'Wrong',
    LessonEvent.newWord: 'New word',
    LessonEvent.hint: 'Hint',
    LessonEvent.complete: 'Done',
  };

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _pillTap,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        spacing: Space.xs,
        children: [
          for (final e in _labels.entries)
            ActionChip(
              label: Text(e.value),
              visualDensity: VisualDensity.compact,
              onPressed: () => onEvent(e.key),
            ),
        ],
      ),
    ),
  );
}
