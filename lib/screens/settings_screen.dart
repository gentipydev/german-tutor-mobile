import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../course/allowance.dart';
import '../course/course_switches.dart';
import '../course/minutes_reminder.dart';
import '../course/tutor_calls.dart';
import '../cheatsheet/cheat_sheet_setup.dart';
import '../learner/learner_profile.dart';
import '../level/level_change.dart';
import '../places/place.dart';
import '../settings/learner_settings.dart';
import '../settings/settings_store.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../theme/theme_mode_scope.dart';
import '../tutors/tutor.dart';
import '../tutors/tutor_texts.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/answer_chip.dart';
import '../widgets/app_toast.dart';
import '../widgets/exam_date.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/rise.dart';
import '../widgets/scroll_anchor.dart';
import '../widgets/settings/settings_parts.dart';
import '../widgets/spoken_language.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_placement.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';

/// The learner's settings ("Einstellungen"), under the same tutor, built as
/// the notebook is ([NotebookScreen]'s page).
///
/// The tutor comes over from the tutor page's menu as they are
/// ([TutorPresence]): same face, the mood they were in for a second
/// ([_carryTime]), in their round portrait at the top left, where the menu
/// had them ([TutorPresence.handedOverPlace]); only the page's own things
/// come in. Beside the portrait, who teaches and "Tutor wechseln"; under
/// it, the settings, which get the rest of the screen (2026-12-15). As the
/// list scrolls, the portrait goes up into the bar, small, with the name
/// beside it. From the carousel ("Bei Nico bleiben") the tutor comes big,
/// on the stage, and goes up into the portrait as the page comes in; to the
/// carousel they go back down to the stage first ([TutorPlacement]).
///
/// What's on it: who teaches ("Tutor wechseln" opens the carousel), how
/// they speak and explain, a daily goal, interests, the theme and signing
/// out. Each setting is a row of a glass card that says what it's set to
/// now ([SettingRow]); a tap opens its choices in its place, one row at a
/// time, and a pick closes it again (2026-12-15: fifty chips at once were
/// too heavy). Each preference that can be left to the tutor offers
/// "Automatisch" first, with what that means for this learner now (the
/// backend's `automatic`). A change shows and saves at once
/// ([SettingsStore]); one that isn't saved goes back, with a quiet line at
/// the bottom of the band, and a line at the top of the list says changes
/// apply from the next conversation.
///
/// A calm page: the tutor never speaks here. They nod at a change (at most
/// every [_nodGap]), look encouraging for a while when the daily goal goes
/// up, and look at what the learner touches. Back (the arrow, Android's
/// back, a swipe from the left edge on iOS) clears the page's controls and
/// hands them back to the menu, in the portrait ([onClose]).
///
/// Signing out shows here, where it was asked for, until it's done
/// ([onSignOut]): the button says it's under way, everything else dims and
/// takes no taps, and the tutor nods.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.presence,
    required this.store,
    required this.onClose,
    this.onSwitchTutor,
    this.onSignOut,
    this.onDeleteAccount,
    this.course = CourseSwitches.none,
    this.cheatSheet,
    this.cheatSheetSource,
    this.reminder,
    this.calls,
    this.more = const [],
  });

  final TutorPresence presence;
  final SettingsStore store;

  /// Who has the course: another level may bring it, or end it.
  final CourseSwitches course;

  /// What the device keeps about the learner's Spickzettel in a call, for
  /// "Spickzettel im Gespräch", and where its default by level comes from
  /// ([cheatSheetSource]: on up to B1). The one setting that stays on the
  /// device: it saves at once and never fails. Null: no such row.
  ///
  /// (Until 2026-12-17 the row was "Aufwärmen vor Gesprächen": the warm-up
  /// before a call, which the Spickzettel went with. The device's value is
  /// the same one, so what a learner chose there holds here.)
  final CheatSheetPrefs? cheatSheet;
  final CheatSheetSource? cheatSheetSource;

  /// The reminder that the learner's minutes are back (2026-12-18): on or off
  /// ("Erinnerung"); on asks the phone first. On the device. Null: no row
  /// (calls without limits).
  final ReminderDesk? reminder;

  /// The call agreed with the tutor: a row while one is still to come, where
  /// it can be cancelled.
  final TutorCalls? calls;

  /// The features' own parts, before "Datenschutz": each a `SettingsSection`
  /// built with the page's rows (one is open at a time, whoever's it is), or
  /// null while it has nothing to set.
  final List<({String place, Widget? Function(SettingsRows rows) build})> more;

  /// The page has cleared itself away and handed the tutor over
  /// ([TutorPresence.handedOverMood]): back to the tutor page.
  final VoidCallback onClose;

  /// "Tutor wechseln": the carousel, once this page has cleared itself away
  /// and handed the tutor over; false if it couldn't, and the page comes
  /// back. Null: no such button (one tutor to have).
  final bool Function()? onSwitchTutor;

  /// "Abmelden"; the page shows it's under way until the future completes.
  /// Null: no such button.
  final Future<void> Function()? onSignOut;

  /// "Endgültig löschen", under "Konto löschen" ([DeleteAccount]); the page
  /// shows it's under way until the future completes, and says so if it
  /// throws. Null: no such button.
  final Future<void> Function()? onDeleteAccount;

  // What the page says (German, and English for A0–A1).
  static const title = 'Einstellungen';
  static const switchTutor = 'Tutor wechseln';
  static const signOut = 'Abmelden';
  static const signingOut = 'Wird abgemeldet …';
  static const noGoal = 'Kein festes Ziel';
  static const noGoalEn = 'No fixed goal';
  static const interests = 'Interessen';
  static const interestsEn = 'Interests';
  static const noInterests = 'Noch keine';
  static const noInterestsEn = 'None yet';
  static const cheatSheetLabel = 'Spickzettel im Gespräch';

  /// The level row (the course, 2026-12-17).
  static const levelLabel = 'Stufe';
  static const levelLabelEn = 'Level';

  /// Each level's description in English, for A0–A1 (the German is
  /// `CefrLevel.description`, as onboarding says it).
  static String levelEn(CefrLevel level) => switch (level) {
    CefrLevel.a0 => 'Brand new',
    CefrLevel.a1 => 'The basics',
    CefrLevel.a2 => 'Simple sentences',
    CefrLevel.b1 => 'Everyday life & conversations',
    CefrLevel.b2 => 'Fluent & confident',
    CefrLevel.c1 => 'Advanced',
  };
  static const nativeLabel = 'Muttersprache';
  static const nativeLabelEn = 'Native language';
  static const nativeUnset = 'Keine Angabe';
  static const nativeUnsetEn = 'Not given';
  static const examLabel = 'Prüfung';
  static const examLabelEn = 'Exam';
  static const noExam = 'Keine Prüfung';
  static const noExamEn = 'No exam';
  static const examDateLabel = 'Prüfungstermin';
  static const examDateLabelEn = 'Exam date';
  static const noExamDate = 'Weiß noch nicht';
  static const noExamDateEn = 'Not sure yet';
  static const pickExamDate = 'Datum wählen';
  static const pickExamDateEn = 'Pick a date';
  static const cheatSheetEn = 'Cheat sheet in a conversation';
  static const callLabel = 'Nächstes Gespräch';
  static const callEn = 'Your next conversation';
  static const callOff = 'Absagen';
  static const callOffEn = 'Cancel it';
  static const reminderLabel = 'Erinnerung an deine Minuten';
  static const reminderEn = 'A reminder when your minutes are back';
  static const licenses = 'Lizenzen';
  static const licensesEn = 'Licences';
  static const privacy = 'Datenschutz';
  static const privacyEn = 'Privacy';
  static const voiceLabel = 'Stimme an OpenAI';
  static const voiceEn = 'Your voice to OpenAI';
  static const voiceAllowed = 'Erlaubt';
  static const voiceAllowedEn = 'Allowed';
  static const voiceDenied = 'Nicht erlaubt';
  static const voiceDeniedEn = 'Not allowed';
  static const voiceUnasked = 'Noch nicht gefragt';
  static const voiceUnaskedEn = 'Not asked yet';
  static const voiceDeniedMeans = 'Dann gibt es keine Gespräche.';
  static const voiceDeniedMeansEn = 'Then there are no conversations.';
  static const on = 'An';
  static const onEn = 'On';
  static const off = 'Aus';
  static const offEn = 'Off';

  /// "Automatisch · langsam": what automatic means now ([now], inline), if
  /// the backend said.
  static String automaticLabel(String? now) =>
      now == null ? 'Automatisch' : 'Automatisch · $now';
  static String automaticLabelEn(String? now) =>
      now == null ? 'Automatic' : 'Automatic · $now';

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with TickerProviderStateMixin {
  static const _enterMs = 700;

  /// The mood they came in with lasts this long; their blinks wait for it
  /// too, so none comes with the switch.
  static const _carryTime = Duration(milliseconds: 1000);
  static const _leaveTime = Duration(milliseconds: 350);

  /// A nod for a change at most this often.
  static const _nodGap = Duration(milliseconds: 2500);

  /// Encouraging, when the daily goal goes up, for this long.
  static const _encourageHold = Duration(seconds: 3);

  /// The account's question opens and closes as a row does ([_toggle]).
  static const _deleteRow = 'delete';

  /// They look at what is touched at most this often.
  static const _lookGap = Duration(milliseconds: 2500);
  static const _lookDwell = Duration(milliseconds: 900);

  /// A pick's check mark lands, then its row closes after this long.
  static const _pickBeat = AppMotion.standard;

  /// An opened row is brought into view this long after it's open (its
  /// opening starts a frame after the tap), with this much room around it.
  static const _revealAfter = Duration(milliseconds: 100);
  static const _revealRoom = Space.sm;

  /// A swipe from the left edge on iOS: how wide the edge, how far.
  static const _edge = 20.0;
  static const _edgeSwipe = 60.0;

  TutorPresence get _tutorHere => widget.presence;
  Tutor get _tutor => _tutorHere.tutor;
  TutorLook get _look => _tutorHere.look;
  SettingsStore get _store => widget.store;

  late final _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _enterMs),
  );
  late final _barIn = _span(200, 700);
  late final _bandIn = _span(0, 450);
  bool _entered = false;

  /// Where the tutor is: 0 on the stage, 1 in the portrait.
  late final AnimationController _place;
  static const _placeTime = Duration(milliseconds: 560);

  /// The list, and how far the portrait has gone up into the bar with it
  /// (0–1): over the portrait's own height of scrolling.
  final _scroll = ScrollController(keepScrollOffset: false);
  final _anchor = ScrollAnchor();
  final _collapse = ValueNotifier<double>(0);
  double _collapseSpan = PortraitGeometry.diameter;

  /// Whether the tutor moves now: drawn at the size they're laid out at
  /// while they do, at the size they're shown at rest.
  bool _moving = false;

  final _faceKey = GlobalKey(debugLabel: 'settings stage');
  final _gestures = StreamController<TutorGesture>.broadcast();
  Timer? _nodWait, _lookWait, _carryTimer, _momentTimer;
  TutorMood? _carried, _moment;
  bool _leaving = false, _signingOut = false;

  /// The account is being deleted; the last try didn't work.
  bool _deleting = false, _deleteFailed = false;

  /// The learner is on their way out for longer than this page: all of it
  /// but the button that says so steps back.
  bool get _going => _signingOut || _deleting;

  /// No other tap counts now.
  bool get _busy => _leaving || _going;
  double _swipe = 0;

  /// The row whose choices show, by its name below ("pace"); null: none.
  /// One at a time.
  String? _openRow;
  Timer? _closeWait, _revealWait;

  /// The level they have touched in its row: under it stands what it would
  /// change ([LevelOption]). Null: none.
  CefrLevel? _askedLevel;

  /// What the learner touches, to look at: each setting's row, and the
  /// buttons.
  final _keys = <String, GlobalKey>{};
  GlobalKey _key(String name) =>
      _keys.putIfAbsent(name, () => GlobalKey(debugLabel: name));

  Animation<double> _span(int fromMs, int toMs) => CurvedAnimation(
    parent: _enter,
    curve: Interval(
      fromMs / _enterMs,
      toMs / _enterMs,
      curve: AppMotion.curveEnter,
    ),
  );

  TutorMood get _mood => _carried ?? _moment ?? TutorMood.neutral;

  @override
  void initState() {
    super.initState();
    _carried = _tutorHere.handedOverMood;
    _tutorHere.handedOverMood = null;
    // From the menu, in the portrait; from anywhere else, on the stage, and
    // up into the portrait as the page comes in.
    _place = AnimationController(
      vsync: this,
      duration: _placeTime,
      value: _tutorHere.handedOverPlace == TutorPlace.portrait ? 1 : 0,
    )..addStatusListener((_) => _syncMoving());
    _tutorHere.handedOverPlace = null;
    _scroll.addListener(_onScroll);
    // Eyes on the learner, the natural motion of the calm pages; no idle
    // glances while they're with the settings.
    _look
      ..natural = true
      ..autoGlances = false
      ..interestIn(null);
    _carryTimer = Timer(_carryTime, _letGo);
    _store.addListener(_onStore);
    widget.cheatSheet?.addListener(_onStore);
    unawaited(widget.cheatSheet?.load());
    // Once the page is built: what was read before shows at once, and is
    // read again behind it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_leaving) unawaited(_store.show());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_entered) {
      _entered = true;
      _enter.forward();
      if (_place.value < 1) {
        _place.animateTo(1, curve: AppMotion.settle);
      }
    }
    if (context.reduceMotion && !_leaving) {
      _enter.value = 1;
      _place.value = 1;
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients || _collapseSpan <= 0) return;
    _collapse.value = (_scroll.offset / _collapseSpan).clamp(0.0, 1.0);
    _syncMoving();
  }

  void _syncMoving() {
    final c = _collapse.value;
    final moving = _place.isAnimating || (c > 0 && c < 1);
    if (moving != _moving && mounted) setState(() => _moving = moving);
  }

  @override
  void didUpdateWidget(SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cheatSheet != widget.cheatSheet) {
      oldWidget.cheatSheet?.removeListener(_onStore);
      widget.cheatSheet?.addListener(_onStore);
      unawaited(widget.cheatSheet?.load());
    }
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStore);
      widget.store.addListener(_onStore);
      // Someone else's settings: all of them shut.
      _closeWait?.cancel();
      _revealWait?.cancel();
      _openRow = null;
      _askedLevel = null;
      unawaited(widget.store.show());
    }
  }

  void _letGo() {
    _carryTimer?.cancel();
    if (_carried == null || !mounted) return;
    setState(() => _carried = null);
  }

  void _onStore() {
    if (mounted) setState(() {});
  }

  // ---- Their reactions -------------------------------------------------------

  /// A nod for a change, at most every [_nodGap] ([force]: signing out).
  void _nod({bool force = false}) {
    if (context.reduceMotion || _leaving) return;
    if (!force && _nodWait?.isActive == true) return;
    _nodWait = Timer(_nodGap, () {});
    _gestures.add(TutorGesture.nod);
  }

  void _setMoment(TutorMood mood, Duration hold) {
    if (_leaving) return;
    _momentTimer?.cancel();
    setState(() => _moment = mood);
    _momentTimer = Timer(hold, () {
      if (mounted) setState(() => _moment = null);
    });
  }

  /// Something touched: they look at it (looking down is fine, it follows a
  /// touch), at most every [_lookGap].
  void _lookAt(GlobalKey key) {
    if (context.reduceMotion || _leaving || _lookWait?.isActive == true) return;
    _lookWait = Timer(_lookGap, () {});
    _look.presentToward(
      key,
      faceKey: _faceKey,
      dwell: _lookDwell,
      browLift: false,
      headShare: 0.75,
    );
  }

  /// Any touch aims them, measured from their face, so they glance at it.
  void _pointAt(Offset position) {
    if (_leaving || context.reduceMotion) return;
    final box = _faceKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return;
    _look.pointAt(
      position,
      TutorLook.drawnRect(box),
      MediaQuery.sizeOf(context),
    );
  }

  // ---- Rows ------------------------------------------------------------------

  /// A tap on the row [where]: its choices open (and any other row's
  /// close), or close if they show.
  void _toggle(String where) {
    if (_busy) return;
    _closeWait?.cancel();
    _revealWait?.cancel();
    final opening = _openRow != where;
    setState(() {
      _openRow = opening ? where : null;
      if (opening) {
        _deleteFailed = false;
        _askedLevel = null;
      }
    });
    if (opening) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(where));
    }
  }

  /// A pick in the row [where]: its check mark lands, then the row closes
  /// and says what's picked now.
  void _closeSoon(String where) {
    _closeWait?.cancel();
    _closeWait = Timer(_pickBeat, () {
      if (!mounted || _openRow != where) return;
      setState(() => _openRow = null);
      _showName(where);
    });
  }

  /// The row [where] closes after a pick: if its name has gone up out of the
  /// list (a long row, a pick far down in it), it comes back, with what it
  /// says now.
  void _showName(String where) {
    final row = _key(where).currentContext?.findRenderObject();
    final viewport = RenderAbstractViewport.maybeOf(row);
    if (row == null || viewport == null || !_scroll.hasClients) return;
    final top = viewport.getOffsetToReveal(row, 0).offset - _revealRoom;
    if (_scroll.offset > top) _scrollTo(top);
  }

  void _scrollTo(double target) {
    final position = _scroll.position;
    final to = target.clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((to - position.pixels).abs() < 0.5) return;
    if (context.reduceMotion) {
      _scroll.jumpTo(to);
    } else {
      unawaited(
        _scroll.animateTo(
          to,
          duration: AppMotion.standard,
          curve: AppMotion.settle,
        ),
      );
    }
  }

  /// Once the row [where] has opened: scrolled just enough to show the last
  /// of its choices; a row taller than the list brings its name to the top.
  /// Either way with a little room ([_revealRoom]), so its card's edge shows.
  /// Measured a moment after it's open ([_revealAfter]), at its full height.
  /// [part]: the same for what has opened inside of the row; it also comes
  /// down again if it stands too high (what closed over it moved it up).
  void _reveal(String where, {BuildContext? part}) {
    _revealWait?.cancel();
    if (!mounted) return;
    final after = context.reduceMotion
        ? Duration.zero
        : SettingRow.openTime + _revealAfter;
    _revealWait = Timer(after, () {
      final row = part ?? _key(where).currentContext;
      if (!mounted || _leaving || _openRow != where) return;
      if (row == null || !row.mounted) return;
      final box = row.findRenderObject();
      if (box is! RenderBox || !box.hasSize || !_scroll.hasClients) return;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport == null) return;
      final position = _scroll.position;
      final top = viewport.getOffsetToReveal(box, 0).offset - _revealRoom;
      final double target;
      if (box.size.height + 2 * _revealRoom > position.viewportDimension ||
          (part != null && position.pixels > top)) {
        target = top;
      } else {
        final end = viewport.getOffsetToReveal(box, 1).offset + _revealRoom;
        // Already in view: nothing moves.
        if (position.pixels >= end) return;
        target = end;
      }
      _scrollTo(target);
    });
  }

  // ---- Changes ---------------------------------------------------------------

  /// [setting] to [value], from the row at [where]; a row of one pick
  /// closes after it ([closes]), even if it was picked already.
  void _set(
    Setting setting,
    Object? value,
    String where, {
    bool closes = true,
  }) {
    if (_busy) return;
    final before = _store.settings?[setting];
    final changed = _store.change(setting, value);
    if (closes) _closeSoon(where);
    if (!changed) return;
    _lookAt(_key(where));
    _nod();
    if (setting == Setting.dailyGoal &&
        ((value as int?) ?? 0) > ((before as int?) ?? 0)) {
      _setMoment(TutorMood.encouraging, _encourageHold);
    }
  }

  /// A tap on a level, which stands at [option]. Another one than theirs is
  /// only asked about: what it changes opens under it, and nothing has
  /// changed yet. Their own closes the row, and whoever has none has nothing
  /// to compare.
  void _touchLevel(CefrLevel level, BuildContext option) {
    if (_busy) return;
    final now = _store.settings?.level;
    if (now == null || now == level) {
      _set(Setting.level, level.wire, 'level');
      return;
    }
    setState(() => _askedLevel = level);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _reveal('level', part: option),
    );
  }

  /// The question under a level is answered: it closes, and with a yes their
  /// level is the one it was about. The page's English lines may come or go
  /// with that; the level, which stands at [option], stays where it is.
  void _answerLevel({CefrLevel? yes, BuildContext? option}) {
    if (_busy) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _askedLevel = null);
    if (yes == null) return;
    if (option != null) _anchor.hold(option);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onScroll();
    });
    _set(Setting.level, yes.wire, 'level');
  }

  /// Interests: several can be picked, so their row stays open.
  void _toggleInterest(String wire) {
    final topics = [...?_store.settings?.topics];
    if (!topics.remove(wire)) topics.add(wire);
    _set(Setting.topics, topics, 'topics', closes: false);
  }

  void _setTheme(Brightness brightness) {
    if (_busy) return;
    _closeSoon('theme');
    if (context.theme.brightness == brightness) return;
    ThemeModeScope.choose(context, brightness);
    _lookAt(_key('theme'));
    _nod();
  }

  Future<void> _signOut() async {
    final signOut = widget.onSignOut;
    if (signOut == null || _busy) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _signingOut = true);
    _nod(force: true);
    try {
      await signOut();
    } finally {
      // Normally the page is gone by now; if it isn't, it comes back.
      if (mounted) setState(() => _signingOut = false);
    }
  }

  /// "Endgültig löschen". No nod: the tutor looks on, calmly.
  Future<void> _deleteAccount() async {
    final delete = widget.onDeleteAccount;
    if (delete == null || _busy) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _deleting = true;
      _deleteFailed = false;
    });
    try {
      await delete();
    } catch (e) {
      debugPrint('SettingsScreen: the account is not deleted: $e');
      _deleteFailed = true;
      // The line that says so mustn't push the buttons out of sight.
      _reveal(_deleteRow);
    } finally {
      // Normally the page is gone by now; if it isn't, it comes back.
      if (mounted) setState(() => _deleting = false);
    }
  }

  // ---- Leaving ---------------------------------------------------------------

  /// Back: the page clears itself away and hands the tutor back to the
  /// menu, in the portrait.
  void _back() {
    if (_busy) return;
    unawaited(
      _leaveFor(() {
        widget.onClose();
        return true;
      }, to: TutorPlace.portrait),
    );
  }

  /// "Tutor wechseln": the carousel has them big, so they go back down to
  /// the stage as the page clears away.
  void _switchTutor() {
    final open = widget.onSwitchTutor;
    if (open == null || _busy) return;
    unawaited(_leaveFor(open, to: TutorPlace.stage));
  }

  /// The page's things leave, the portrait comes back down from the bar,
  /// and the tutor goes [to] their place on the next page; then [open]
  /// switches pages with them as they are: their blinks wait
  /// ([TutorCharacter.handingOver]) and a finger's aim lets go, so nothing
  /// moves them on the switch. If [open] can't, the page comes back.
  Future<void> _leaveFor(bool Function() open, {required TutorPlace to}) async {
    setState(() => _leaving = true);
    _carryTimer?.cancel();
    _momentTimer?.cancel();
    _nodWait?.cancel();
    // The page stays still as it leaves: an open row stays open.
    _closeWait?.cancel();
    _revealWait?.cancel();
    _look
      ..tapped(duration: Duration.zero)
      ..interestIn(null)
      ..release();
    final place = to == TutorPlace.stage ? 0.0 : 1.0;
    if (context.reduceMotion) {
      _enter.value = 0;
      _place.value = place;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } else {
      try {
        await Future.wait([
          _enter
              .animateBack(0, duration: _leaveTime, curve: AppMotion.curve)
              .orCancel,
          if (_place.value != place)
            _place.animateTo(place, curve: AppMotion.settle).orCancel,
          if (_scroll.hasClients && _scroll.offset > 0)
            _scroll.animateTo(0, duration: _leaveTime, curve: AppMotion.curve),
        ]);
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    _tutorHere
      ..handedOverMood = _mood
      ..handedOverPlace = to;
    if (open()) return;
    _tutorHere
      ..handedOverMood = null
      ..handedOverPlace = null;
    setState(() => _leaving = false);
    if (context.reduceMotion) {
      _enter.value = 1;
      _place.value = 1;
    } else {
      unawaited(_enter.forward());
      unawaited(_place.animateTo(1, curve: AppMotion.settle));
    }
  }

  @override
  void dispose() {
    _carryTimer?.cancel();
    _momentTimer?.cancel();
    _nodWait?.cancel();
    _lookWait?.cancel();
    _closeWait?.cancel();
    _revealWait?.cancel();
    _store.removeListener(_onStore);
    widget.cheatSheet?.removeListener(_onStore);
    if (!_leaving) {
      // Gone without leaving (signed out, a session that ended): nothing of
      // this page's stays on their look.
      _look
        ..interestIn(null)
        ..release();
    }
    unawaited(_gestures.close());
    _enter.dispose();
    _place.dispose();
    _scroll.dispose();
    _collapse.dispose();
    super.dispose();
  }

  // ---- The page --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final busy = _busy;
    final help = _store.settings?.help ?? false;
    final stage = TutorStage(
      faceKey: _faceKey,
      place: _place,
      collapse: _collapse,
      top: Rise(
        progress: _barIn,
        child: _SettingsBar(
          tutor: _tutor,
          collapse: _collapse,
          onBack: busy ? null : _back,
          onSwitchTutor: widget.onSwitchTutor == null || busy
              ? null
              : _switchTutor,
        ),
      ),
      nico: AmbientGlow(
        drift: _tutorHere.glowDrift,
        reveal: TutorPlacement.glowFor(_place),
        child: TutorCharacter(
          key: _tutorHere.face,
          figure: _tutor.figure,
          talking: false,
          mood: _mood,
          gestures: _gestures.stream,
          look: _look,
          lipSync: _tutorHere.lipSync,
          onTapReact: true,
          // The calm pages' manner: calm blinks, one gesture at a time.
          calm: true,
          // No blink on either switch: not while the mood they came with
          // lasts, nor as the page leaves.
          handingOver: _leaving || _carried != null,
          travels: _moving,
        ),
      ),
      band: const SizedBox.shrink(),
      portraitContent: (context, geometry) {
        _collapseSpan = geometry.slot.height;
        return IgnorePointer(
          ignoring: _leaving,
          child: Rise(
            progress: _bandIn,
            rise: 12,
            child: _content(geometry, help),
          ),
        );
      },
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => _pointAt(e.position),
        child: Stack(
          children: [
            stage,
            if (defaultTargetPlatform == TargetPlatform.iOS)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: _edge,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  excludeFromSemantics: true,
                  onHorizontalDragStart: (_) => _swipe = 0,
                  onHorizontalDragUpdate: (d) => _swipe += d.delta.dx,
                  onHorizontalDragEnd: (d) {
                    if (_swipe > _edgeSwipe || (d.primaryVelocity ?? 0) > 400) {
                      _back();
                    }
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The page's own things, under the bar: who teaches beside the portrait,
  /// then the settings; a change that wasn't saved says so at the bottom,
  /// wherever the list is.
  Widget _content(PortraitGeometry geometry, bool help) {
    final settings = _store.settings;
    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The page's name, for screen readers: no title on screen.
            Semantics(
              header: true,
              attributedLabel: german(SettingsScreen.title),
              child: const SizedBox(
                width: double.infinity,
                height: PortraitGeometry.barHeight,
              ),
            ),
            Expanded(
              child: ClipRect(
                child: ListView(
                  controller: _scroll,
                  physics: _anchor.physics,
                  padding: const EdgeInsets.fromLTRB(
                    Space.lg,
                    0,
                    Space.lg,
                    Space.xl,
                  ),
                  children: [
                    Dimmed(dim: _going, child: _header(geometry, help)),
                    Dimmed(
                      dim: _going,
                      child: SettingsNote(help: help),
                    ),
                    if (settings != null)
                      Dimmed(dim: _going, child: _learnerSections(settings))
                    else if (_store.readFailed)
                      Dimmed(
                        dim: _going,
                        child: SettingsReadError(onRetry: _store.retry),
                      )
                    else
                      const Padding(
                        padding: EdgeInsets.only(top: Space.md),
                        child: NotebookPlaceholders(rows: 3, inList: true),
                      ),
                    _appSection(help),
                  ],
                ),
              ),
            ),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _Pinned(
            shown: _store.unsaved,
            child: SettingsUnsavedLine(unsaved: _store.unsaved, help: help),
          ),
        ),
      ],
    );
  }

  // ---- The parts -------------------------------------------------------------

  /// Beside the portrait: who teaches, how, and the way to someone else. It
  /// scrolls with the list; the portrait goes up into the bar instead.
  Widget _header(PortraitGeometry geometry, bool help) {
    final tutor = _tutor;
    return Padding(
      padding: EdgeInsets.only(
        top: geometry.slot.top - PortraitGeometry.barHeight,
        left: geometry.textLeft - Space.lg,
        bottom: Space.md,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: geometry.slot.height),
        child: Align(
          alignment: Alignment.centerLeft,
          heightFactor: 1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                attributedLabel: german('${tutor.name}, ${tutor.gender.noun}'),
                excludeSemantics: true,
                child: Text(
                  tutor.name,
                  style: context.text.titleLarge?.copyWith(
                    color: context.colors.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              // Plain spaces: in this narrow column the carousel's
              // unbreakable ones would split a word at large text.
              GermanText(
                tutor.teaches.replaceAll('\u00A0', ' '),
                style: context.text.bodySmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              if (help) HelpLine(tutor.teachesEn.replaceAll('\u00A0', ' ')),
              if (widget.onSwitchTutor != null) ...[
                const SizedBox(height: Space.sm + 2),
                _SwitchPill(key: _key('switch'), onPressed: _switchTutor),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The row at [where], open while it's the one ([_openRow]).
  SettingRow _row(
    String where, {
    required String label,
    required String? help,
    required String value,
    required String? valueHelp,
    required Widget choices,
    Locale? valueLocale,
    int? valueLines,
  }) => SettingRow(
    key: _key(where),
    label: label,
    help: help,
    value: value,
    valueHelp: valueHelp,
    valueLocale: valueLocale,
    valueLines: valueLines,
    open: _openRow == where,
    onToggle: () => _toggle(where),
    choices: choices,
  );

  /// A row's choices, one under the other.
  static Widget _options(List<Widget> options) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: options,
  );

  Widget _learnerSections(LearnerSettings settings) {
    final help = settings.help;
    SettingRow choices(
      Setting setting,
      String where,
      List<SettingChoice> options, {
      required String label,
      required String labelEn,
    }) {
      final now = settings[setting];
      final auto = settings.automatic[setting];
      final autoChoice = auto == null
          ? null
          : options.where((o) => o.wire == auto).firstOrNull;
      final picked = options.where((o) => o.wire == now).firstOrNull;
      final automatic = SettingsScreen.automaticLabel(
        autoChoice == null ? null : _inline(autoChoice.label),
      );
      final automaticEn = SettingsScreen.automaticLabelEn(
        autoChoice?.english.toLowerCase(),
      );
      return _row(
        where,
        label: label,
        help: help ? labelEn : null,
        // One the backend has that isn't offered here: as it says it.
        value: picked?.label ?? (now == null ? automatic : '$now'),
        valueHelp: !help
            ? null
            : picked?.english ?? (now == null ? automaticEn : null),
        choices: _options([
          SettingOption(
            text: automatic,
            hint: help ? automaticEn : null,
            selected: now == null,
            onPressed: () => _set(setting, null, where),
          ),
          for (final option in options)
            SettingOption(
              text: option.label,
              hint: help ? option.english : null,
              selected: now == option.wire,
              onPressed: () => _set(setting, option.wire, where),
            ),
        ]),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsSection(
          title: 'Sprechen',
          help: help ? 'Speaking' : null,
          children: [
            SettingsCard(
              children: [
                choices(
                  Setting.pace,
                  'pace',
                  SpeakingPace.values,
                  label: 'Sprechtempo',
                  labelEn: 'Speaking pace',
                ),
                choices(
                  Setting.address,
                  'address',
                  Address.values,
                  label: 'Anrede',
                  labelEn: 'Informal or formal German',
                ),
                if (widget.cheatSheet case final prefs?)
                  _cheatSheet(prefs, settings),
              ],
            ),
          ],
        ),
        SettingsSection(
          title: 'Erklärungen',
          help: help ? 'Explanations' : null,
          children: [
            SettingsCard(
              children: [
                _native(settings),
                _languages(settings),
                choices(
                  Setting.explanationAmount,
                  'amount',
                  ExplanationAmount.values,
                  label: 'Wie oft in dieser Sprache',
                  labelEn: 'How often in that language',
                ),
                choices(
                  Setting.corrections,
                  'corrections',
                  Corrections.values,
                  label: 'Korrekturen',
                  labelEn: 'How mistakes are corrected',
                ),
              ],
            ),
          ],
        ),
        SettingsSection(
          title: 'Ziele',
          help: help ? 'Goals' : null,
          children: [
            SettingsCard(
              children: [
                _level(settings),
                _exam(settings),
                if (settings[Setting.exam] != null) _examDate(settings),
                _dailyGoal(settings),
                if (widget.calls?.pending(DateTime.now()) case final call?)
                  _nextCall(call, help),
                if (widget.reminder case final desk?) _reminder(desk, help),
              ],
            ),
          ],
        ),
        SettingsSection(
          title: 'Themen',
          help: help ? 'Topics to talk about' : null,
          children: [
            SettingsCard(children: [_interests(settings)]),
          ],
        ),
        for (final (:place, :build) in widget.more)
          ?build(_FeatureRows(this, place)),
        SettingsSection(
          title: SettingsScreen.privacy,
          help: help ? SettingsScreen.privacyEn : null,
          children: [
            SettingsCard(children: [_voice(settings)]),
          ],
        ),
      ],
    );
  }

  bool _sheetByDefault(CefrLevel level) =>
      widget.cheatSheetSource?.onByDefault(
        CheatSheetLearner(level: level, tutorName: _tutor.name),
      ) ??
      true;

  /// "Spickzettel im Gespräch": on or off in a call, or as the learner's
  /// level has it ("Automatisch · an" up to B1). Kept on the device; a
  /// choice stays, whatever the level.
  SettingRow _cheatSheet(CheatSheetPrefs prefs, LearnerSettings settings) {
    final help = settings.help;
    final byDefault = _sheetByDefault(settings.level ?? CefrLevel.a1);
    final now = prefs.choice;
    final automatic = SettingsScreen.automaticLabel(
      _inline(byDefault ? SettingsScreen.on : SettingsScreen.off),
    );
    final automaticEn = SettingsScreen.automaticLabelEn(
      (byDefault ? SettingsScreen.onEn : SettingsScreen.offEn).toLowerCase(),
    );
    String word(bool on) => on ? SettingsScreen.on : SettingsScreen.off;
    String wordEn(bool on) => on ? SettingsScreen.onEn : SettingsScreen.offEn;
    return _row(
      'cheatsheet',
      label: SettingsScreen.cheatSheetLabel,
      help: help ? SettingsScreen.cheatSheetEn : null,
      value: now == null ? automatic : word(now),
      valueHelp: !help
          ? null
          : now == null
          ? automaticEn
          : wordEn(now),
      choices: _options([
        SettingOption(
          text: automatic,
          hint: help ? automaticEn : null,
          selected: now == null,
          onPressed: () => _setCheatSheet(prefs, null),
        ),
        for (final on in [true, false])
          SettingOption(
            text: word(on),
            hint: help ? wordEn(on) : null,
            selected: now == on,
            onPressed: () => _setCheatSheet(prefs, on),
          ),
      ]),
    );
  }

  void _setCheatSheet(CheatSheetPrefs prefs, bool? on) {
    if (_busy) return;
    _closeSoon('cheatsheet');
    if (prefs.choice == on) return;
    unawaited(prefs.choose(on));
    _lookAt(_key('cheatsheet'));
    _nod();
  }

  /// Whether their voice may go to OpenAI: what they said on the card before
  /// the first conversation (`VoiceConsentCard`), and the way to take it back.
  /// What each means is under it, in English for A0–A1.
  SettingRow _voice(LearnerSettings settings) {
    final help = settings.help;
    final now = settings[Setting.voice] as bool?;
    final (value, valueEn) = switch (now) {
      null => (SettingsScreen.voiceUnasked, SettingsScreen.voiceUnaskedEn),
      true => (SettingsScreen.voiceAllowed, SettingsScreen.voiceAllowedEn),
      false => (SettingsScreen.voiceDenied, SettingsScreen.voiceDeniedEn),
    };
    return _row(
      'voice',
      label: SettingsScreen.voiceLabel,
      help: help ? SettingsScreen.voiceEn : null,
      value: value,
      valueHelp: help ? valueEn : null,
      choices: _options([
        SettingOption(
          text: SettingsScreen.voiceAllowed,
          hint: help ? _tutor.voiceGoesToEn : _tutor.voiceGoesTo,
          selected: now == true,
          onPressed: () => _set(Setting.voice, true, 'voice'),
        ),
        SettingOption(
          text: SettingsScreen.voiceDenied,
          hint: help
              ? SettingsScreen.voiceDeniedMeansEn
              : SettingsScreen.voiceDeniedMeans,
          selected: now == false,
          onPressed: () => _set(Setting.voice, false, 'voice'),
        ),
      ]),
    );
  }

  /// "Nächstes Gespräch · morgen um 18:00", and "Absagen".
  SettingRow _nextCall(AgreedCall call, bool help) {
    final now = DateTime.now();
    final when = CallWords.when(call.at, now);
    final whenEn = help ? CallWords.whenEn(call.at, now) : null;
    return _row(
      'call',
      label: SettingsScreen.callLabel,
      help: help ? SettingsScreen.callEn : null,
      value: when,
      valueHelp: whenEn,
      choices: _options([
        SettingOption(
          text: when,
          hint: whenEn,
          selected: true,
          onPressed: () => _closeSoon('call'),
        ),
        SettingOption(
          text: SettingsScreen.callOff,
          hint: help ? SettingsScreen.callOffEn : null,
          selected: false,
          onPressed: () => unawaited(_cancelCall()),
        ),
      ]),
    );
  }

  Future<void> _cancelCall() async {
    if (_busy) return;
    await widget.calls?.cancel();
    if (!mounted) return;
    setState(() {}); // the row goes
    _nod();
  }

  /// "Erinnerung an deine Minuten": on or off. On asks the phone whether
  /// the app may notify; if it may not, a toast says where to allow it.
  SettingRow _reminder(ReminderDesk desk, bool help) {
    final now = desk.on;
    return _row(
      'reminder',
      label: SettingsScreen.reminderLabel,
      help: help ? SettingsScreen.reminderEn : null,
      value: now ? SettingsScreen.on : SettingsScreen.off,
      valueHelp: !help
          ? null
          : now
          ? SettingsScreen.onEn
          : SettingsScreen.offEn,
      choices: _options([
        SettingOption(
          text: SettingsScreen.on,
          hint: help
              ? MinutesWords.remindWhenEn(desk.period)
              : MinutesWords.remindWhen(desk.period),
          selected: now,
          onPressed: () => unawaited(_setReminder(desk, true, help)),
        ),
        SettingOption(
          text: SettingsScreen.off,
          hint: help ? SettingsScreen.offEn : null,
          selected: !now,
          onPressed: () => unawaited(_setReminder(desk, false, help)),
        ),
      ]),
    );
  }

  Future<void> _setReminder(ReminderDesk desk, bool on, bool help) async {
    if (_busy) return;
    _closeSoon('reminder');
    if (desk.on == on) return;
    if (on && !await desk.turnOn()) {
      if (!mounted) return;
      showToast(
        context,
        tone: ToastTone.info,
        title: MinutesWords.remindOff,
        message: help
            ? '${MinutesWords.remindOffHow}\n${MinutesWords.remindOffHowEn}'
            : MinutesWords.remindOffHow,
      );
      return;
    }
    if (!on) await desk.turnOff();
    if (!mounted) return;
    setState(() {});
    _lookAt(_key('reminder'));
    _nod();
  }

  SettingRow _languages(LearnerSettings settings) {
    final help = settings.help;
    final now = settings[Setting.explanationsIn] as String?;
    final auto = settings.automatic[Setting.explanationsIn];
    final languages = [
      ...ExplanationLanguage.offered,
      // One the backend keeps that isn't offered stays choosable.
      if (now != null && !ExplanationLanguage.offered.any((l) => l.code == now))
        ExplanationLanguage.of(now),
    ];
    final autoLanguage = auto == null ? null : ExplanationLanguage.of(auto);
    final picked = now == null ? null : ExplanationLanguage.of(now);
    final automatic = SettingsScreen.automaticLabel(autoLanguage?.german);
    final automaticEn = SettingsScreen.automaticLabelEn(autoLanguage?.english);
    // Its English for A0–A1, unless its own name is the English one.
    String? inEnglish(ExplanationLanguage language) =>
        help && language.own != language.english ? language.english : null;
    return _row(
      'language',
      label: 'Sprache',
      help: help ? 'Language for explanations' : null,
      value: picked?.own ?? automatic,
      valueLocale: picked?.locale,
      valueHelp: picked == null
          ? (help ? automaticEn : null)
          : inEnglish(picked),
      choices: _options([
        SettingOption(
          text: automatic,
          hint: help ? automaticEn : null,
          selected: now == null,
          onPressed: () => _set(Setting.explanationsIn, null, 'language'),
        ),
        for (final language in languages)
          SettingOption(
            text: language.own,
            locale: language.locale,
            hint: inEnglish(language),
            selected: now == language.code,
            onPressed: () =>
                _set(Setting.explanationsIn, language.code, 'language'),
          ),
      ]),
    );
  }

  /// Their native language: the tutor explains in it on "Automatisch".
  SettingRow _native(LearnerSettings settings) {
    final help = settings.help;
    final now = settings[Setting.nativeLanguage] as String?;
    final picked = now == null ? null : ExplanationLanguage.of(now);
    final unsetEn = help ? SettingsScreen.nativeUnsetEn : null;
    String? inEnglish(ExplanationLanguage language) =>
        help && language.own != language.english ? language.english : null;
    void set(String? code) => _set(Setting.nativeLanguage, code, 'native');
    return _row(
      'native',
      label: SettingsScreen.nativeLabel,
      help: help ? SettingsScreen.nativeLabelEn : null,
      value: picked?.own ?? SettingsScreen.nativeUnset,
      valueLocale: picked?.locale,
      valueHelp: picked == null ? unsetEn : inEnglish(picked),
      choices: _options([
        SettingOption(
          text: SettingsScreen.nativeUnset,
          hint: unsetEn,
          selected: now == null,
          onPressed: () => set(null),
        ),
        for (final language in [
          ...ExplanationLanguage.offered,
          // One the backend keeps that isn't offered stays choosable.
          if (picked != null && !ExplanationLanguage.offered.contains(picked))
            picked,
        ])
          SettingOption(
            text: language.own,
            locale: language.locale,
            hint: inEnglish(language),
            selected: now == language.code,
            onPressed: () => set(language.code),
          ),
      ]),
    );
  }

  /// The exam they prepare for. Without one its day goes too: the daily plan
  /// follows the day.
  SettingRow _exam(LearnerSettings settings) {
    final help = settings.help;
    final now = settings[Setting.exam] as String?;
    final picked = TargetExam.byWire(now);
    String? inEnglish(TargetExam exam) =>
        help && exam.english != exam.label ? exam.english : null;
    return _row(
      'exam',
      label: SettingsScreen.examLabel,
      help: help ? SettingsScreen.examLabelEn : null,
      // One the backend has that isn't offered here: as it says it.
      value: picked?.label ?? now ?? SettingsScreen.noExam,
      valueHelp: picked != null
          ? inEnglish(picked)
          : help && now == null
          ? SettingsScreen.noExamEn
          : null,
      choices: _options([
        for (final exam in TargetExam.values)
          SettingOption(
            text: exam.label,
            hint: inEnglish(exam),
            selected: picked == exam,
            onPressed: () => _set(Setting.exam, exam.wire, 'exam'),
          ),
        SettingOption(
          text: SettingsScreen.noExam,
          hint: help ? SettingsScreen.noExamEn : null,
          selected: now == null,
          onPressed: () {
            _set(Setting.exam, null, 'exam');
            _set(Setting.examDate, null, 'exam');
          },
        ),
      ]),
    );
  }

  /// The exam's day, from the calendar.
  SettingRow _examDate(LearnerSettings settings) {
    final help = settings.help;
    final now = settings.examDate;
    return _row(
      'examDate',
      label: SettingsScreen.examDateLabel,
      help: help ? SettingsScreen.examDateLabelEn : null,
      value: now == null ? SettingsScreen.noExamDate : ExamDate.label(now),
      valueHelp: help && now == null ? SettingsScreen.noExamDateEn : null,
      choices: _options([
        SettingOption(
          text: SettingsScreen.pickExamDate,
          hint: help ? SettingsScreen.pickExamDateEn : null,
          selected: now != null,
          onPressed: () => unawaited(_pickExamDate(now)),
        ),
        SettingOption(
          text: SettingsScreen.noExamDate,
          hint: help ? SettingsScreen.noExamDateEn : null,
          selected: now == null,
          onPressed: () => _set(Setting.examDate, null, 'examDate'),
        ),
      ]),
    );
  }

  Future<void> _pickExamDate(DateTime? now) async {
    if (_busy) return;
    final day = await ExamDate.pick(context, current: now);
    if (day == null || !mounted) return;
    _set(Setting.examDate, TargetExam.wireDay(day), 'examDate');
  }

  /// Their level: the one row that changes what the whole app shows (the
  /// topics of that level, the help lines, how the tutor speaks). So a tap
  /// says first what would change ([_touchLevel]), and a second one does it.
  /// Set by hand at any time; nothing is lost by moving up or back.
  SettingRow _level(LearnerSettings settings) {
    final help = settings.help;
    final now = settings.level;
    final prefs = widget.cheatSheet;
    LevelChange changeTo(CefrLevel level) => LevelChange.of(
      settings,
      level,
      course: widget.course,
      sheetAt: prefs == null
          ? null
          : (at) => prefs.isOn(byDefault: _sheetByDefault(at)),
    );
    return _row(
      'level',
      label: SettingsScreen.levelLabel,
      help: help ? SettingsScreen.levelLabelEn : null,
      value: now?.label ?? '–',
      valueHelp: help && now != null ? SettingsScreen.levelEn(now) : null,
      choices: _options([
        for (final level in CefrLevel.values)
          LevelOption(
            level: level,
            hint: help ? SettingsScreen.levelEn(level) : null,
            selected: now == level,
            onTouch: (option) => _touchLevel(level, option),
            change: level == _askedLevel && now != null && now != level
                ? changeTo(level)
                : null,
            tutor: _tutor.name,
            onSwitch: (option) => _answerLevel(yes: level, option: option),
            onStay: _answerLevel,
          ),
      ]),
    );
  }

  SettingRow _dailyGoal(LearnerSettings settings) {
    final help = settings.help;
    final now = settings.dailyGoal;
    final steps = {...dailyGoalSteps, ?now}.toList()..sort();
    // Minutes read the same in English: only "no goal" has its own.
    final noGoalEn = help ? SettingsScreen.noGoalEn : null;
    return _row(
      'goal',
      label: 'Pro Tag',
      help: help ? 'Minutes a day' : null,
      value: now == null ? SettingsScreen.noGoal : '$now Min.',
      valueHelp: now == null ? noGoalEn : null,
      choices: _options([
        SettingOption(
          text: SettingsScreen.noGoal,
          hint: noGoalEn,
          selected: now == null,
          onPressed: () => _set(Setting.dailyGoal, null, 'goal'),
        ),
        for (final minutes in steps)
          SettingOption(
            text: '$minutes Min.',
            selected: now == minutes,
            onPressed: () => _set(Setting.dailyGoal, minutes, 'goal'),
          ),
      ]),
    );
  }

  /// Interests: the only setting with several picks, so its choices stay
  /// chips; the row says which are picked, in the order they were.
  SettingRow _interests(LearnerSettings settings) {
    final help = settings.help;
    final hints = _hints(help);
    final topics = settings.topics;
    // Topics the backend keeps that aren't offered stay, and can be taken
    // away.
    final others = [
      for (final topic in topics)
        if (Interest.byWire(topic) == null) topic,
    ];
    String named(String topic) => topic.replaceAll('_', ' ');
    final names = [
      for (final topic in topics) Interest.byWire(topic)?.label ?? named(topic),
    ];
    final namesEn = [
      for (final topic in topics)
        Interest.byWire(topic)?.english ?? named(topic),
    ];
    return _row(
      'topics',
      label: SettingsScreen.interests,
      help: help ? SettingsScreen.interestsEn : null,
      value: names.isEmpty ? SettingsScreen.noInterests : names.join(', '),
      valueHelp: !help
          ? null
          : namesEn.isEmpty
          ? SettingsScreen.noInterestsEn
          : namesEn.join(', '),
      valueLines: 2,
      choices: SettingChips(
        chips: [
          for (final interest in Interest.values)
            AnswerChip(
              text: interest.label,
              hint: hints ? interest.english : null,
              selected: topics.contains(interest.wire),
              onPressed: () => _toggleInterest(interest.wire),
            ),
          for (final topic in others)
            AnswerChip(
              text: named(topic),
              selected: true,
              onPressed: () => _toggleInterest(topic),
            ),
        ],
      ),
    );
  }

  /// The English under each topic's chip, for A0–A1, unless the text is set
  /// large (as onboarding's answers).
  bool _hints(bool help) =>
      help && MediaQuery.textScalerOf(context).scale(14) / 14 < 1.15;

  Widget _appSection(bool help) {
    final dark = context.theme.brightness == Brightness.dark;
    // Signing out, all of it steps back but its button.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Dimmed(
          dim: _going,
          child: SettingsSection(
            title: 'App',
            children: [
              SettingsCard(
                children: [
                  _row(
                    'theme',
                    label: 'Darstellung',
                    help: help ? 'Appearance' : null,
                    value: dark ? 'Dunkel' : 'Hell',
                    valueHelp: help ? (dark ? 'Dark' : 'Light') : null,
                    choices: _options([
                      SettingOption(
                        text: 'Hell',
                        hint: help ? 'Light' : null,
                        selected: !dark,
                        onPressed: () => _setTheme(Brightness.light),
                      ),
                      SettingOption(
                        text: 'Dunkel',
                        hint: help ? 'Dark' : null,
                        selected: dark,
                        onPressed: () => _setTheme(Brightness.dark),
                      ),
                    ]),
                  ),
                  SettingLink(
                    label: SettingsScreen.licenses,
                    help: help ? SettingsScreen.licensesEn : null,
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'Sprechi',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (widget.onSignOut != null) ...[
          const SizedBox(height: Space.md),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Dimmed(
              dim: _deleting,
              child: _SignOutButton(
                key: _key('sign-out'),
                busy: _signingOut,
                onPressed: _signOut,
              ),
            ),
          ),
        ],
        if (widget.onDeleteAccount != null)
          Dimmed(
            dim: _signingOut,
            child: DeleteAccount(
              key: _key(_deleteRow),
              open: _openRow == _deleteRow,
              busy: _deleting,
              failed: _deleteFailed,
              help: help,
              onToggle: () => _toggle(_deleteRow),
              onDelete: _deleteAccount,
            ),
          ),
      ],
    );
  }

  /// "Bei Bedarf" inside "Automatisch · bei Bedarf".
  static String _inline(String label) =>
      label.isEmpty ? label : label[0].toLowerCase() + label.substring(1);
}

/// The page's rows as a feature's own part has them: under its name, so two
/// features never open each other's.
class _FeatureRows implements SettingsRows {
  const _FeatureRows(this._page, this._place);

  final _SettingsScreenState _page;
  final String _place;

  String _where(String row) => 'place.$_place.$row';

  @override
  Key keyOf(String row) => _page._key(_where(row));

  @override
  bool isOpen(String row) => _page._openRow == _where(row);

  @override
  void toggle(String row) => _page._toggle(_where(row));

  @override
  void closeSoon(String row) => _page._closeSoon(_where(row));
}

/// Back on the left. As the list scrolls the portrait comes up beside it,
/// small, and with it the tutor's name and, on the right, "Tutor wechseln";
/// a hairline under the bar then sets it off from the list.
class _SettingsBar extends StatelessWidget {
  const _SettingsBar({
    required this.tutor,
    required this.collapse,
    required this.onBack,
    required this.onSwitchTutor,
  });

  final Tutor tutor;
  final ValueListenable<double> collapse;
  final VoidCallback? onBack;
  final VoidCallback? onSwitchTutor;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: PortraitGeometry.barHeight,
    child: ValueListenableBuilder<double>(
      valueListenable: collapse,
      builder: (context, c, _) {
        // The bar's own things come in over the last part of the way up.
        final shown = ((c - 0.5) / 0.5).clamp(0.0, 1.0);
        final glass = AnswerChip.colorsFor(
          selected: false,
          scheme: context.colors,
        );
        return DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: glass.edge.withValues(alpha: glass.edge.a * c),
                width: Hairline.shape,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.sm),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Zurück',
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                if (c > 0) ...[
                  // The portrait's place in the bar (the tutor themselves
                  // are drawn there by the stage).
                  const SizedBox(
                    width:
                        PortraitGeometry.barLeft -
                        Space.sm -
                        OrbSize.minTapTarget +
                        PortraitGeometry.barDiameter +
                        Space.sm,
                  ),
                  Expanded(
                    child: Opacity(
                      opacity: shown,
                      child: ExcludeSemantics(
                        child: Text(
                          tutor.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.titleSmall?.copyWith(
                            color: context.colors.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (onSwitchTutor case final open?)
                    IgnorePointer(
                      ignoring: shown < 0.5,
                      child: Opacity(
                        opacity: shown,
                        child: IconButton(
                          tooltip: SettingsScreen.switchTutor,
                          onPressed: open,
                          icon: const Icon(Icons.swap_horiz_rounded),
                        ),
                      ),
                    ),
                ] else
                  const Spacer(),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// A line pinned at the bottom, over the list: the wash behind it, a
/// hairline over it, while it [shown].
class _Pinned extends StatelessWidget {
  const _Pinned({required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    return AnimatedContainer(
      duration: context.motion(AppMotion.standard),
      padding: EdgeInsets.only(top: shown ? Space.sm + 4 : 0),
      decoration: BoxDecoration(
        color: shown
            ? context.tutorColors.ambientWashBottom
            : context.tutorColors.ambientWashBottom.withValues(alpha: 0),
        border: Border(
          top: BorderSide(
            color: shown ? glass.edge : glass.edge.withValues(alpha: 0),
            width: Hairline.shape,
          ),
        ),
      ),
      child: child,
    );
  }
}

/// "Tutor wechseln" beside the portrait: a glass pill with a hairline, as
/// the chips are.
class _SwitchPill extends StatelessWidget {
  const _SwitchPill({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final glass = AnswerChip.colorsFor(selected: false, scheme: context.colors);
    const shape = StadiumBorder();
    return Semantics(
      button: true,
      attributedLabel: german(SettingsScreen.switchTutor),
      excludeSemantics: true,
      child: Material(
        color: glass.fill,
        shape: shape.copyWith(
          side: BorderSide(color: glass.edge, width: glass.edgeWidth),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            unawaited(HapticFeedback.selectionClick());
            onPressed();
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.sm + 4,
              Space.sm,
              Space.md,
              Space.sm,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.swap_horiz_rounded,
                  size: 18,
                  color: context.colors.primary,
                ),
                const SizedBox(width: Space.sm - 2),
                Flexible(
                  child: Text(
                    SettingsScreen.switchTutor,
                    style: context.text.labelLarge?.copyWith(
                      color: context.colors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Abmelden"; while it's under way, "Wird abgemeldet …" in its place,
/// never a spinner, and further taps do nothing.
class _SignOutButton extends StatelessWidget {
  const _SignOutButton({
    super.key,
    required this.busy,
    required this.onPressed,
  });

  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final text = busy ? SettingsScreen.signingOut : SettingsScreen.signOut;
    return Semantics(
      liveRegion: busy,
      child: TextButton.icon(
        onPressed: busy ? () {} : onPressed,
        style: TextButton.styleFrom(
          foregroundColor: context.colors.onSurfaceVariant,
        ),
        icon: const Icon(Icons.logout_rounded, size: 20),
        label: AnimatedSwitcher(
          duration: context.motion(AppMotion.standard),
          child: Semantics(
            key: ValueKey(text),
            attributedLabel: german(text),
            excludeSemantics: true,
            child: Text(text),
          ),
        ),
      ),
    );
  }
}
