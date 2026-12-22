import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../course/course_place.dart';
import '../notebook/notebook_models.dart';
import '../notebook/notebook_store.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/answer_chip.dart';
import '../widgets/notebook/conversations_section.dart';
import '../widgets/notebook/notebook_parts.dart';
import '../widgets/notebook/overview_section.dart';
import '../widgets/notebook/practice_section.dart';
import '../widgets/notebook/transcript_view.dart';
import '../widgets/notebook/words_section.dart';
import '../widgets/rise.dart';
import '../widgets/theme_toggle_button.dart';
import '../widgets/spoken_language.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_life.dart';
import '../widgets/tutor_placement.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';

/// The learner's notebook (NOTEBOOK_HANDOFF.md): the words Nico taught,
/// what to practise, and past conversations, under the same Nico.
///
/// He comes over from the tutor page's menu as he is ([TutorPresence]):
/// same face, the mood he was in for a second ([_carryTime]), in his round
/// portrait at the top left, where the menu had him
/// ([TutorPresence.handedOverPlace]); only the notebook's own things come
/// in (2026-12-15). Beside the portrait his name and "Notizbuch"; under it
/// the sections, which get the rest of the screen. Coming from anywhere
/// else, he goes up into the portrait as the page comes in
/// ([TutorPlacement]).
///
/// A calm page, as sign-in and onboarding: he never speaks here. He looks
/// at what the learner touches and opens, nods at what was mastered, and is
/// proud once per app run of a pattern the latest review resolved. Back
/// (the arrow, Android's back, a swipe from the left edge on iOS) closes an
/// open conversation first; otherwise the page clears its words away and
/// hands him back to the menu, in the portrait ([onClose]). "Talk" from the
/// notebook hands him back on the stage instead, so the orb is there.
class NotebookScreen extends StatefulWidget {
  const NotebookScreen({
    super.key,
    required this.presence,
    required this.store,
    required this.onClose,
    this.talk,
    this.now,
    this.course,
  });

  final TutorPresence presence;
  final NotebookStore store;

  /// The page has cleared itself away and handed Nico over
  /// ([TutorPresence.handedOverMood]): back to the tutor page.
  final VoidCallback onClose;

  /// A conversation to open with (from its card on the tutor page); null:
  /// the part the notebook showed last.
  final String? talk;

  /// Today, for "gestern"; the clock's when null.
  final DateTime? now;

  /// The course in Üben (A0–A2): the review, the grammar cards. Null:
  /// neither.
  final NotebookCourse? course;

  static const title = 'Notizbuch';
  static const titleEn = 'Notebook';

  @override
  State<NotebookScreen> createState() => _NotebookScreenState();
}

class _NotebookScreenState extends State<NotebookScreen>
    with TickerProviderStateMixin {
  static const _enterMs = 700;

  /// The mood he came in with lasts this long; his blinks wait for it too,
  /// so none comes with the switch.
  static const _carryTime = Duration(milliseconds: 1000);
  static const _leaveTime = Duration(milliseconds: 350);

  /// A card's mood, and how long it stays.
  static const _momentHold = Duration(seconds: 3);

  /// He looks at what is tapped at most this often.
  static const _lookGap = Duration(milliseconds: 2500);
  static const _lookDwell = Duration(milliseconds: 900);

  /// Proud: a while after the page is in; the one long closing of his eyes,
  /// nothing else plays during it.
  static const _proudAfter = Duration(milliseconds: 1200);
  static const _proudHold = Duration(milliseconds: 3000);

  /// A swipe from the left edge on iOS: how wide the edge, how far.
  static const _edge = 20.0;
  static const _edgeSwipe = 60.0;

  TutorPresence get _nico => widget.presence;
  TutorLook get _look => _nico.look;
  NotebookStore get _store => widget.store;

  late final _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _enterMs),
  );
  late final _barIn = _span(200, 700);
  late final _bandIn = _span(0, 450);
  bool _entered = false;

  /// Where he is: 0 on the stage, 1 in the portrait.
  late final AnimationController _place;
  static const _placeTime = Duration(milliseconds: 560);

  final _faceKey = GlobalKey(debugLabel: 'notebook stage');
  final _contentKey = GlobalKey(debugLabel: 'notebook content');
  final _gestures = StreamController<TutorGesture>.broadcast();
  Timer? _gestureWait, _lookWait, _carryTimer, _momentTimer, _proudTimer;
  TutorMood? _carried, _moment;
  bool _leaving = false;
  bool _wordsGreeted = false;
  final _noddedAt = <String>{};

  /// An open conversation, and a pattern to open in Üben.
  late String? _talk = widget.talk;
  String? _focus;

  StreamSubscription<void>? _reviews;
  late final AppLifecycleListener _lifecycle;
  double _swipe = 0;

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
    _carried = _nico.handedOverMood;
    _nico.handedOverMood = null;
    // From the menu, in the portrait; from anywhere else, on the stage, and
    // up into the portrait as the page comes in.
    _place = AnimationController(
      vsync: this,
      duration: _placeTime,
      value: _nico.handedOverPlace == TutorPlace.portrait ? 1 : 0,
    )..addStatusListener((_) => mounted ? setState(() {}) : null);
    _nico.handedOverPlace = null;
    // Eyes on the learner, the natural motion of the calm pages; no idle
    // glances while he is with the notebook.
    _look
      ..natural = true
      ..autoGlances = false
      ..interestIn(null);
    _carryTimer = Timer(_carryTime, _letGo);
    _store.addListener(_onStore);
    _reviews = _store.reviewDone.listen((_) => _onReviewDone());
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) =>
          _store.foreground = state == AppLifecycleState.resumed,
    );
    // Once the page is built: what's loaded shows at once, and the store's
    // news (it tells at once that it's loading) reaches a page that is up.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _leaving) return;
      _store.show();
      if (_talk case final id?) unawaited(_showConversation(id));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_entered) {
      _entered = true;
      _enter.forward().whenComplete(_entrance);
      if (_place.value < 1) _place.animateTo(1, curve: AppMotion.settle);
    }
    if (context.reduceMotion && !_leaving) {
      _enter.value = 1;
      _place.value = 1;
    }
  }

  void _letGo() {
    _carryTimer?.cancel();
    if (_carried == null || !mounted) return;
    setState(() => _carried = null);
  }

  /// The page is in.
  void _entrance() {
    if (mounted) _maybeProud();
  }

  void _onStore() {
    if (!mounted) return;
    setState(() {});
    _maybeProud();
    _maybeGreetWords();
  }

  // ---- His moments (NOTEBOOK_HANDOFF.md §1.8) --------------------------------

  /// A gesture, unless another still plays ([GestureTurns.reactionGap]).
  void _perform(TutorGesture gesture) {
    if (context.reduceMotion || _leaving) return;
    if (_gestureWait?.isActive == true) return;
    if (GestureTurns.moves(gesture)) {
      _gestureWait = Timer(GestureTurns.reactionGap, () {});
    }
    _gestures.add(gesture);
  }

  void _setMoment(TutorMood mood, Duration hold) {
    if (_leaving) return;
    _momentTimer?.cancel();
    setState(() => _moment = mood);
    _momentTimer = Timer(hold, () {
      if (mounted) setState(() => _moment = null);
    });
  }

  /// What the latest review mastered, on the overview: proud, once per app
  /// run, a while after the page is in.
  void _maybeProud() {
    final overview = _store.overview.data;
    if (_store.celebrated ||
        _proudTimer != null ||
        _leaving ||
        _enter.status != AnimationStatus.completed ||
        context.reduceMotion ||
        _store.section != NotebookSection.overview ||
        _talk != null ||
        overview == null ||
        overview.justMastered.isEmpty) {
      return;
    }
    _proudTimer = Timer(_proudAfter, () {
      if (!mounted || _leaving || _store.celebrated) return;
      _store.celebrated = true;
      _gestureWait?.cancel();
      _gestureWait = Timer(_proudHold, () {});
      _setMoment(TutorMood.proud, _proudHold);
    });
  }

  /// Wörter first opened this visit, with words new from the latest
  /// conversation: one brow flash.
  void _maybeGreetWords() {
    if (_wordsGreeted || _store.section != NotebookSection.words) return;
    final words = _store.words.data;
    if (words == null) return;
    _wordsGreeted = true;
    if (words.any((w) => w.isNew)) _perform(TutorGesture.browFlash);
  }

  /// A review finished while the notebook shows: a nod as the recap comes.
  void _onReviewDone() {
    if (mounted) _perform(TutorGesture.nod);
  }

  /// Something tapped: he looks at it (looking down is fine, it follows a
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

  void _cardOpened(PracticePattern pattern, GlobalKey key) {
    _lookAt(key);
    switch (pattern.status) {
      case PatternStatus.resolved:
        _setMoment(TutorMood.encouraging, _momentHold);
        if (_noddedAt.add(pattern.key)) _perform(TutorGesture.nod);
      case PatternStatus.improving:
        _setMoment(TutorMood.encouraging, _momentHold);
      case PatternStatus.active:
        // Never reassuring: its lowered lids read as closed.
        _setMoment(TutorMood.attentive, _momentHold);
    }
  }

  /// Any touch aims him, measured from his face, so he glances at it.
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

  // ---- Moving around ---------------------------------------------------------

  void _select(NotebookSection section) {
    if (_leaving) return;
    setState(() {
      _talk = null;
      _focus = null;
    });
    _store.closeConversation();
    _store.select(section);
    // His small eye shifts lean toward what the learner reads.
    _look.interestIn(_contentKey, faceKey: _faceKey);
    _maybeGreetWords();
    _maybeProud();
  }

  void _practise(String key) {
    setState(() => _focus = key);
    _store.select(NotebookSection.practice);
    _look.interestIn(_contentKey, faceKey: _faceKey);
  }

  Future<void> _openConversation(String id, GlobalKey key) {
    _lookAt(key);
    return _showConversation(id);
  }

  Future<void> _showConversation(String id) async {
    setState(() => _talk = id);
    final there = await _store.openConversation(id);
    if (!there && mounted && _talk == id) setState(() => _talk = null);
  }

  /// Back: an open conversation closes first; else the notebook leaves.
  void _back() {
    if (_leaving) return;
    if (_talk != null) {
      setState(() => _talk = null);
      _store.closeConversation();
      return;
    }
    unawaited(_leave(TutorPlace.portrait));
  }

  /// "Talk" from the notebook: back to the tutor page with the orb there,
  /// so he comes down to the stage on the way.
  void _backToTalk() {
    if (_leaving) return;
    unawaited(_leave(TutorPlace.stage));
  }

  /// The page clears its words away and hands Nico back as he is, [to] his
  /// place on the tutor page (the menu's portrait, or the stage): his
  /// blinks wait ([TutorCharacter.handingOver]) and a finger's aim lets go,
  /// so nothing moves him on the switch.
  Future<void> _leave(TutorPlace to) async {
    setState(() => _leaving = true);
    _carryTimer?.cancel();
    _momentTimer?.cancel();
    _proudTimer?.cancel();
    _gestureWait?.cancel();
    _look
      ..tapped(duration: Duration.zero)
      ..interestIn(null)
      ..release();
    _store.hide();
    final place = to == TutorPlace.stage ? 0.0 : 1.0;
    if (context.reduceMotion) {
      _enter.value = 0;
      _place.value = place;
    } else {
      try {
        await Future.wait([
          _enter
              .animateBack(0, duration: _leaveTime, curve: AppMotion.curve)
              .orCancel,
          if (_place.value != place)
            _place.animateTo(place, curve: AppMotion.settle).orCancel,
        ]);
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    _nico
      ..handedOverMood = _mood
      ..handedOverPlace = to;
    widget.onClose();
  }

  @override
  void dispose() {
    _carryTimer?.cancel();
    _momentTimer?.cancel();
    _proudTimer?.cancel();
    _gestureWait?.cancel();
    _lookWait?.cancel();
    unawaited(_reviews?.cancel());
    _lifecycle.dispose();
    _store
      ..removeListener(_onStore)
      ..hide();
    if (!_leaving) {
      // Gone without leaving (the sign-in ran out): nothing of this page's
      // stays on his look.
      _look
        ..interestIn(null)
        ..release();
    }
    unawaited(_gestures.close());
    _enter.dispose();
    _place.dispose();
    super.dispose();
  }

  // ---- The page --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final overview = _store.overview.data;
    final help = overview?.help ?? false;
    final stage = TutorStage(
      faceKey: _faceKey,
      place: _place,
      top: Rise(
        progress: _barIn,
        child: _NotebookBar(onBack: _back, dim: _leaving),
      ),
      nico: AmbientGlow(
        drift: _nico.glowDrift,
        reveal: TutorPlacement.glowFor(_place),
        child: TutorCharacter(
          key: _nico.face,
          figure: _nico.tutor.figure,
          talking: false,
          mood: _mood,
          gestures: _gestures.stream,
          look: _look,
          lipSync: _nico.lipSync,
          onTapReact: true,
          // The calm pages' manner: calm blinks, one gesture at a time.
          calm: true,
          // No blink on either switch: not while the mood he came with
          // lasts, nor as the page leaves.
          handingOver: _leaving || _carried != null,
          travels: _place.isAnimating,
        ),
      ),
      band: const SizedBox.shrink(),
      portraitContent: (context, geometry) => IgnorePointer(
        ignoring: _leaving,
        child: Rise(
          progress: _bandIn,
          rise: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: geometry.slot.top),
              _header(geometry, help),
              const SizedBox(height: Space.md),
              Expanded(child: _band(help, overview)),
            ],
          ),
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

  /// Beside the portrait: whose notebook it is.
  Widget _header(PortraitGeometry geometry, bool help) => Padding(
    padding: EdgeInsets.only(left: geometry.textLeft, right: Space.lg),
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
              header: true,
              attributedLabel: german(NotebookScreen.title),
              excludeSemantics: true,
              child: Text(
                NotebookScreen.title,
                style: context.text.titleLarge?.copyWith(
                  color: context.colors.onSurface,
                ),
              ),
            ),
            if (help) const HelpLine(NotebookScreen.titleEn),
            const SizedBox(height: 2),
            GermanText(
              _nico.tutor.name,
              style: context.text.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _band(bool help, NotebookOverview? overview) {
    final actions = NotebookActions(
      look: _lookAt,
      talk: _backToTalk,
      practise: _practise,
      openConversation: _openConversation,
      cardOpened: _cardOpened,
    );
    final section = _store.section;
    final Widget content = switch (_talk) {
      final id? => ConversationView(
        key: ValueKey('talk-$id'),
        store: _store,
        id: id,
        help: help,
        name: overview?.name,
        now: widget.now,
        onBack: _back,
        onLook: _lookAt,
      ),
      null => switch (section) {
        NotebookSection.overview => OverviewSection(
          key: const ValueKey('overview'),
          tutor: _nico.tutor,
          store: _store,
          actions: actions,
          now: widget.now,
        ),
        NotebookSection.words => WordsSection(
          key: const ValueKey('words'),
          store: _store,
          actions: actions,
          help: help,
          now: widget.now,
        ),
        NotebookSection.practice => PracticeSection(
          key: ValueKey('practice-$_focus'),
          tutor: _nico.tutor,
          store: _store,
          actions: actions,
          help: help,
          focus: _focus,
          course: widget.course,
        ),
        NotebookSection.conversations => ConversationsSection(
          key: const ValueKey('conversations'),
          store: _store,
          actions: actions,
          help: help,
          now: widget.now,
        ),
      },
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionChips(section: section, onSelect: _select),
        if (help)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: HelpLine(switch (section) {
              NotebookSection.overview => 'Overview',
              NotebookSection.words => 'Your words',
              NotebookSection.practice => 'Practice',
              NotebookSection.conversations => 'Conversations',
            }),
          ),
        const SizedBox(height: Space.sm),
        Expanded(
          child: SizedBox.expand(
            key: _contentKey,
            child: AnimatedSwitcher(
              duration: context.motion(AppMotion.standard),
              switchInCurve: AppMotion.curveEnter,
              switchOutCurve: AppMotion.curve,
              // Every part starts at the top, as the lists do.
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: content,
            ),
          ),
        ),
      ],
    );
  }
}

/// Back on the left, the theme on the right; no title in the middle (on a
/// short phone it would sit on his hair).
class _NotebookBar extends StatelessWidget {
  const _NotebookBar({required this.onBack, required this.dim});

  final VoidCallback onBack;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Zurück',
            onPressed: dim ? null : onBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          const Spacer(),
          const ThemeToggleButton(),
        ],
      ),
    );
  }
}

/// Überblick · Wörter · Üben · Gespräche: one at a time. Scrolls sideways
/// when the learner's text is large.
class _SectionChips extends StatelessWidget {
  const _SectionChips({required this.section, required this.onSelect});

  final NotebookSection section;
  final void Function(NotebookSection) onSelect;

  static const labels = {
    NotebookSection.overview: 'Überblick',
    NotebookSection.words: 'Wörter',
    NotebookSection.practice: 'Üben',
    NotebookSection.conversations: 'Gespräche',
  };

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.lg - AnswerChip.margin,
      ),
      child: Row(
        children: [
          for (final MapEntry(key: s, value: label) in labels.entries)
            AnswerChip(
              text: label,
              selected: s == section,
              exclusive: true,
              onPressed: () => onSelect(s),
            ),
        ],
      ),
    );
  }
}
