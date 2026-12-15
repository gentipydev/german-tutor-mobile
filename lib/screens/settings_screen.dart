import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../settings/learner_settings.dart';
import '../settings/settings_store.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../theme/theme_mode_scope.dart';
import '../tutors/tutor.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/answer_chip.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/rise.dart';
import '../widgets/settings/settings_parts.dart';
import '../widgets/spoken_language.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';

/// The learner's settings ("Einstellungen"), under the same tutor, built as
/// the notebook is ([NotebookScreen]'s page).
///
/// The tutor comes over from the tutor page as they are ([TutorPresence]):
/// same face, same place, the mood they were in for a second
/// ([_carryTime]); only the page's own controls come in. The settings scroll
/// in the band under them, which rises as high as their figure and never
/// moves them (`TutorStage.bandRises`).
///
/// What's on it: who teaches ("Tutor wechseln" opens the carousel), how
/// they speak and explain, a daily goal, interests, the theme and signing
/// out. Each preference that can be left to the tutor offers "Automatisch"
/// first, with what that means for this learner now (the backend's
/// `automatic`). A change shows and saves at once ([SettingsStore]); one
/// that isn't saved goes back, with a quiet line at the top of the band,
/// where another line says changes apply from the next conversation.
///
/// A calm page: the tutor never speaks here. They nod at a change (at most
/// every [_nodGap]), look encouraging for a while when the daily goal goes
/// up, and look at what the learner touches. Back (the arrow, Android's
/// back, a swipe from the left edge on iOS) clears the page's controls and
/// hands them back ([onClose]).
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
  });

  final TutorPresence presence;
  final SettingsStore store;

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

  // What the page says (German, and English for A0–A1).
  static const title = 'Einstellungen';
  static const switchTutor = 'Tutor wechseln';
  static const signOut = 'Abmelden';
  static const signingOut = 'Wird abgemeldet …';
  static const noGoal = 'Kein festes Ziel';
  static const noGoalEn = 'No fixed goal';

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
    with SingleTickerProviderStateMixin {
  static const _enterMs = 700;

  /// The mood they came in with lasts this long; their blinks wait for it
  /// too, so none comes with the switch.
  static const _carryTime = Duration(milliseconds: 1000);
  static const _leaveTime = Duration(milliseconds: 350);

  /// A nod for a change at most this often.
  static const _nodGap = Duration(milliseconds: 2500);

  /// Encouraging, when the daily goal goes up, for this long.
  static const _encourageHold = Duration(seconds: 3);

  /// They look at what is touched at most this often.
  static const _lookGap = Duration(milliseconds: 2500);
  static const _lookDwell = Duration(milliseconds: 900);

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

  final _faceKey = GlobalKey(debugLabel: 'settings stage');
  final _gestures = StreamController<TutorGesture>.broadcast();
  Timer? _nodWait, _lookWait, _carryTimer, _momentTimer;
  TutorMood? _carried, _moment;
  bool _leaving = false, _signingOut = false;
  double _swipe = 0;

  /// What the learner touches, to look at: each setting's chips, and the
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
    // Eyes on the learner, the natural motion of the calm pages; no idle
    // glances while they're with the settings.
    _look
      ..natural = true
      ..autoGlances = false
      ..interestIn(null);
    _carryTimer = Timer(_carryTime, _letGo);
    _store.addListener(_onStore);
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
    }
    if (context.reduceMotion && !_leaving) _enter.value = 1;
  }

  @override
  void didUpdateWidget(SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onStore);
      widget.store.addListener(_onStore);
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
    if (box == null || !box.hasSize) return;
    final face = box.localToGlobal(Offset.zero) & box.size;
    _look.pointAt(position, face, MediaQuery.sizeOf(context));
  }

  // ---- Changes ---------------------------------------------------------------

  /// [setting] to [value], from the chips at [where].
  void _set(Setting setting, Object? value, String where) {
    if (_leaving || _signingOut) return;
    final before = _store.settings?[setting];
    if (!_store.change(setting, value)) return;
    _lookAt(_key(where));
    _nod();
    if (setting == Setting.dailyGoal &&
        ((value as int?) ?? 0) > ((before as int?) ?? 0)) {
      _setMoment(TutorMood.encouraging, _encourageHold);
    }
  }

  void _toggleInterest(String wire) {
    final topics = [...?_store.settings?.topics];
    if (!topics.remove(wire)) topics.add(wire);
    _set(Setting.topics, topics, 'topics');
  }

  void _setTheme(Brightness brightness) {
    if (_leaving || _signingOut) return;
    if (context.theme.brightness == brightness) return;
    ThemeModeScope.choose(context, brightness);
    _lookAt(_key('theme'));
    _nod();
  }

  Future<void> _signOut() async {
    final signOut = widget.onSignOut;
    if (signOut == null || _signingOut || _leaving) return;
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

  // ---- Leaving ---------------------------------------------------------------

  /// Back: the page clears itself away and hands the tutor back.
  void _back() {
    if (_leaving || _signingOut) return;
    unawaited(
      _leaveFor(() {
        widget.onClose();
        return true;
      }),
    );
  }

  void _switchTutor() {
    final open = widget.onSwitchTutor;
    if (open == null || _leaving || _signingOut) return;
    unawaited(_leaveFor(open));
  }

  /// The page's controls leave and [open] switches pages with the tutor as
  /// they are: their blinks wait ([TutorCharacter.handingOver]) and a
  /// finger's aim lets go, so nothing moves them on the switch. If [open]
  /// can't, the page comes back.
  Future<void> _leaveFor(bool Function() open) async {
    setState(() => _leaving = true);
    _carryTimer?.cancel();
    _momentTimer?.cancel();
    _nodWait?.cancel();
    _look
      ..tapped(duration: Duration.zero)
      ..interestIn(null)
      ..release();
    if (context.reduceMotion) {
      _enter.value = 0;
    } else {
      try {
        await _enter
            .animateBack(0, duration: _leaveTime, curve: AppMotion.curve)
            .orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    _tutorHere.handedOverMood = _mood;
    if (open()) return;
    _tutorHere.handedOverMood = null;
    setState(() => _leaving = false);
    if (context.reduceMotion) {
      _enter.value = 1;
    } else {
      unawaited(_enter.forward());
    }
  }

  @override
  void dispose() {
    _carryTimer?.cancel();
    _momentTimer?.cancel();
    _nodWait?.cancel();
    _lookWait?.cancel();
    _store.removeListener(_onStore);
    if (!_leaving) {
      // Gone without leaving (signed out, a session that ended): nothing of
      // this page's stays on their look.
      _look
        ..interestIn(null)
        ..release();
    }
    unawaited(_gestures.close());
    _enter.dispose();
    super.dispose();
  }

  // ---- The page --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final busy = _leaving || _signingOut;
    final stage = TutorStage(
      faceKey: _faceKey,
      bandRises: true,
      top: Rise(
        progress: _barIn,
        child: _SettingsBar(onBack: busy ? null : _back),
      ),
      nico: AmbientGlow(
        drift: _tutorHere.glowDrift,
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
        ),
      ),
      band: IgnorePointer(
        ignoring: _leaving,
        child: Rise(
          progress: _bandIn,
          rise: 12,
          child: SizedBox.expand(child: _band()),
        ),
      ),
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

  Widget _band() {
    final settings = _store.settings;
    final help = settings?.help ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The page's name, for screen readers: no title over the tutor.
        Semantics(
          header: true,
          attributedLabel: german(SettingsScreen.title),
          child: const SizedBox(width: double.infinity),
        ),
        SettingsUnsavedLine(unsaved: _store.unsaved, help: help),
        Expanded(
          child: ListView(
            key: const PageStorageKey('settings'),
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
            children: [
              Dimmed(
                dim: _signingOut,
                child: SettingsNote(help: help),
              ),
              Dimmed(dim: _signingOut, child: _tutorSection(help)),
              if (settings != null)
                Dimmed(dim: _signingOut, child: _learnerSections(settings))
              else if (_store.readFailed)
                Dimmed(
                  dim: _signingOut,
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
      ],
    );
  }

  // ---- The parts -------------------------------------------------------------

  Widget _tutorSection(bool help) {
    final tutor = _tutor;
    return SettingsSection(
      title: tutor.gender.noun,
      help: help ? 'Your tutor' : null,
      children: [
        const SizedBox(height: Space.sm),
        NotebookCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GermanText(tutor.name, style: context.text.titleMedium),
                    GermanText(
                      tutor.teaches,
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    if (help) HelpLine(tutor.teachesEn),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (widget.onSwitchTutor != null) ...[
          const SizedBox(height: Space.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.tonalIcon(
              key: _key('switch'),
              onPressed: _switchTutor,
              icon: const Icon(Icons.people_alt_outlined, size: 20),
              label: Semantics(
                attributedLabel: german(SettingsScreen.switchTutor),
                excludeSemantics: true,
                child: const Text(SettingsScreen.switchTutor),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _learnerSections(LearnerSettings settings) {
    final help = settings.help;
    final hints = _hints(help);
    Widget choices(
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
      return SettingGroup(
        key: _key(where),
        label: label,
        help: help ? labelEn : null,
        chips: [
          AnswerChip(
            text: SettingsScreen.automaticLabel(
              autoChoice == null ? null : _inline(autoChoice.label),
            ),
            hint: hints
                ? SettingsScreen.automaticLabelEn(
                    autoChoice?.english.toLowerCase(),
                  )
                : null,
            selected: now == null,
            exclusive: true,
            onPressed: () => _set(setting, null, where),
          ),
          for (final option in options)
            AnswerChip(
              text: option.label,
              hint: hints ? option.english : null,
              selected: now == option.wire,
              exclusive: true,
              onPressed: () => _set(setting, option.wire, where),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsSection(
          title: 'Sprechen',
          help: help ? 'Speaking' : null,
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
          ],
        ),
        SettingsSection(
          title: 'Erklärungen',
          help: help ? 'Explanations' : null,
          children: [
            _languages(settings, hints: hints),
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
        SettingsSection(
          title: 'Ziele',
          help: help ? 'Goals' : null,
          children: [_dailyGoal(settings, hints: hints)],
        ),
        SettingsSection(
          title: 'Themen',
          help: help ? 'Topics to talk about' : null,
          children: [_interests(settings, hints: hints)],
        ),
      ],
    );
  }

  Widget _languages(LearnerSettings settings, {required bool hints}) {
    final now = settings[Setting.explanationsIn] as String?;
    final auto = settings.automatic[Setting.explanationsIn];
    final languages = [
      ...ExplanationLanguage.offered,
      // One the backend keeps that isn't offered stays choosable.
      if (now != null && !ExplanationLanguage.offered.any((l) => l.code == now))
        ExplanationLanguage.of(now),
    ];
    final autoLanguage = auto == null ? null : ExplanationLanguage.of(auto);
    return SettingGroup(
      key: _key('language'),
      label: 'Sprache',
      help: settings.help ? 'Language for explanations' : null,
      chips: [
        AnswerChip(
          text: SettingsScreen.automaticLabel(autoLanguage?.german),
          hint: hints
              ? SettingsScreen.automaticLabelEn(autoLanguage?.english)
              : null,
          selected: now == null,
          exclusive: true,
          onPressed: () => _set(Setting.explanationsIn, null, 'language'),
        ),
        for (final language in languages)
          AnswerChip(
            text: language.own,
            locale: language.locale,
            hint: hints && language.own != language.english
                ? language.english
                : null,
            selected: now == language.code,
            exclusive: true,
            onPressed: () =>
                _set(Setting.explanationsIn, language.code, 'language'),
          ),
      ],
    );
  }

  Widget _dailyGoal(LearnerSettings settings, {required bool hints}) {
    final now = settings.dailyGoal;
    final steps = {...dailyGoalSteps, ?now}.toList()..sort();
    return SettingGroup(
      key: _key('goal'),
      label: 'Pro Tag',
      help: settings.help ? 'Minutes a day' : null,
      chips: [
        AnswerChip(
          text: SettingsScreen.noGoal,
          hint: hints ? SettingsScreen.noGoalEn : null,
          selected: now == null,
          exclusive: true,
          onPressed: () => _set(Setting.dailyGoal, null, 'goal'),
        ),
        for (final minutes in steps)
          AnswerChip(
            text: '$minutes Min.',
            hint: hints ? '$minutes min' : null,
            selected: now == minutes,
            exclusive: true,
            onPressed: () => _set(Setting.dailyGoal, minutes, 'goal'),
          ),
      ],
    );
  }

  Widget _interests(LearnerSettings settings, {required bool hints}) {
    final topics = settings.topics;
    // Topics the backend keeps that aren't offered stay, and can be taken
    // away.
    final others = [
      for (final topic in topics)
        if (Interest.byWire(topic) == null) topic,
    ];
    return SettingGroup(
      key: _key('topics'),
      label: null,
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
            text: topic.replaceAll('_', ' '),
            selected: true,
            onPressed: () => _toggleInterest(topic),
          ),
      ],
    );
  }

  /// The English under each chip, for A0–A1, unless the text is set large
  /// (as onboarding's answers).
  bool _hints(bool help) =>
      help && MediaQuery.textScalerOf(context).scale(14) / 14 < 1.15;

  Widget _appSection(bool help) {
    final dark = context.theme.brightness == Brightness.dark;
    final hints = _hints(help);
    // Signing out, all of it steps back but its button.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Dimmed(
          dim: _signingOut,
          child: SettingsSection(
            title: 'App',
            children: [
              SettingGroup(
                key: _key('theme'),
                label: 'Darstellung',
                help: help ? 'Appearance' : null,
                chips: [
                  AnswerChip(
                    text: 'Hell',
                    hint: hints ? 'Light' : null,
                    selected: !dark,
                    exclusive: true,
                    onPressed: () => _setTheme(Brightness.light),
                  ),
                  AnswerChip(
                    text: 'Dunkel',
                    hint: hints ? 'Dark' : null,
                    selected: dark,
                    exclusive: true,
                    onPressed: () => _setTheme(Brightness.dark),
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
            child: _SignOutButton(
              key: _key('sign-out'),
              busy: _signingOut,
              onPressed: _signOut,
            ),
          ),
        ],
      ],
    );
  }

  /// "Bei Bedarf" inside "Automatisch · bei Bedarf".
  static String _inline(String label) =>
      label.isEmpty ? label : label[0].toLowerCase() + label.substring(1);
}

/// Back on the left; no title (on a short phone it would sit on the
/// tutor's hair), as on the notebook.
class _SettingsBar extends StatelessWidget {
  const _SettingsBar({required this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.sm),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Zurück',
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        const Spacer(),
      ],
    ),
  );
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
