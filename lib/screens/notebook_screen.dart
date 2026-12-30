import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../course/course_place.dart';
import '../notebook/notebook_models.dart';
import '../notebook/notebook_store.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../tutors/tutors.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/grammar/rules/page_layer.dart';
import '../widgets/grammar/rules/rule_flight.dart';
import '../widgets/notebook/pages/book_layer.dart';
import '../widgets/notebook/pages/book_page.dart';
import '../widgets/notebook/pages/book_title.dart';
import '../widgets/notebook/pages/home_page.dart';
import '../widgets/notebook/pages/practice_page.dart';
import '../widgets/notebook/pages/talk_page.dart';
import '../widgets/notebook/pages/talks_page.dart';
import '../widgets/notebook/pages/words_page.dart';
import '../widgets/rise.dart';
import '../widgets/spoken_language.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_life.dart';
import '../widgets/tutor_placement.dart';
import '../widgets/tutor_presence.dart';
import '../widgets/tutor_stage.dart';

/// The learner's notebook (NOTEBOOK_HANDOFF.md, Part 1), in pages as Grammatik
/// is: one page with a few rows, and behind each a whole page.
///
/// **A row becomes its page** ([GrownPage]): it grows to the screen, and its
/// title flies to the top of the page ([TitleFlight]). × and back (Android's,
/// a swipe from the left edge on iOS) go one page back, the same way, and the
/// learner is where they were; from the first page they leave. With reduce
/// motion a page fades in and out.
///
/// **The tutor** comes over from the menu as they are ([TutorPresence]), stay
/// in their round portrait at the top left of every page, and go up into the
/// bar as a page is scrolled. They never speak here. They look at what the
/// learner touches, nod at what was mastered, and are proud once per app run of
/// a pattern the latest review resolved.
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

  /// The page has cleared itself away and handed the tutor over
  /// ([TutorPresence.handedOverMood]): back to the tutor page.
  final VoidCallback onClose;

  /// A conversation to open with (from its card on the tutor page).
  final String? talk;

  /// Today, for "gestern"; the clock's when null.
  final DateTime? now;

  /// The course in Üben (A0–A2): the review, the grammar cards. Null: neither.
  final NotebookCourse? course;

  @override
  State<NotebookScreen> createState() => _NotebookScreenState();
}

class _NotebookScreenState extends State<NotebookScreen>
    with TickerProviderStateMixin {
  static const _enterMs = 700;

  /// The mood they came in with lasts this long; the blinks wait for it too, so
  /// none comes with the switch.
  static const _carryTime = Duration(milliseconds: 1000);
  static const _leaveTime = Duration(milliseconds: 350);
  static const _placeTime = Duration(milliseconds: 560);

  /// With reduce motion a page takes this long to fade in and out.
  static const _fadeTime = Duration(milliseconds: 200);

  /// A card's mood, and how long it stays.
  static const _momentHold = Duration(seconds: 3);

  /// They look at what is tapped at most this often.
  static const _lookGap = Duration(milliseconds: 2500);
  static const _lookDwell = Duration(milliseconds: 900);

  /// Proud: a while after the page is in; the one long closing of the eyes,
  /// nothing else plays during it.
  static const _proudAfter = Duration(milliseconds: 1200);
  static const _proudHold = Duration(milliseconds: 3000);

  /// A swipe from the left edge on iOS: how wide the edge, how far.
  static const _edge = 20.0;
  static const _edgeSwipe = 60.0;

  static const BookPlace _home = (part: BookPart.home, id: null);

  TutorPresence get _tutorHere => widget.presence;
  TutorLook get _look => _tutorHere.look;
  NotebookStore get _store => widget.store;

  late final _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _enterMs),
  );
  late final _barIn = _span(200, 700);
  late final _pagesIn = _span(0, 450);
  bool _entered = false;

  /// Where they are: 0 on the stage, 1 in the portrait; how far that has gone
  /// up into the bar, and over how much scrolling it goes.
  late final AnimationController _place;
  final _collapse = ValueNotifier<double>(0);
  double _collapseSpan = PortraitGeometry.diameter;
  bool _travels = false;

  final _faceKey = GlobalKey(debugLabel: 'notebook stage');
  final _area = GlobalKey(debugLabel: 'notebook pages');

  /// The pages that are open, each over the one it was opened from.
  final _layers = <BookLayer>[];

  final _gestures = StreamController<TutorGesture>.broadcast();
  Timer? _gestureWait, _lookWait, _carryTimer, _momentTimer, _proudTimer;
  TutorMood? _carried, _moment;
  bool _leaving = false, _wordsGreeted = false;
  final _noddedAt = <String>{};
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
    _carried = _tutorHere.handedOverMood;
    _tutorHere.handedOverMood = null;
    // From the menu, in the portrait; from anywhere else, on the stage, and up
    // into the portrait as the page comes in.
    _place = AnimationController(
      vsync: this,
      duration: _placeTime,
      value: _tutorHere.handedOverPlace == TutorPlace.portrait ? 1 : 0,
    )..addStatusListener((_) => _follow());
    _tutorHere.handedOverPlace = null;
    _add(BookLayer(this, _home));
    if (widget.talk case final id?) {
      // (There from the start: no row it came out of.)
      _add(BookLayer(this, (part: BookPart.talk, id: id))..flight.value = 1);
    }
    // Eyes on the learner, the natural motion of the calm pages; no idle
    // glances while they are with the notebook.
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
      if (widget.talk case final id?) unawaited(_load(id));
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

  // ---- Their moments (NOTEBOOK_HANDOFF.md §1.8) ------------------------------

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

  /// What the latest review mastered, on the first page: proud, once per app
  /// run, a while after the page is in.
  void _maybeProud() {
    final overview = _store.overview.data;
    if (_store.celebrated ||
        _proudTimer != null ||
        _leaving ||
        _enter.status != AnimationStatus.completed ||
        context.reduceMotion ||
        _layers.length > 1 ||
        overview == null ||
        overview.justMastered.isEmpty) {
      return;
    }
    _proudTimer = Timer(_proudAfter, () {
      _proudTimer = null;
      if (!mounted || _leaving || _store.celebrated || _layers.length > 1) {
        return;
      }
      _store.celebrated = true;
      _gestureWait?.cancel();
      _gestureWait = Timer(_proudHold, () {});
      _setMoment(TutorMood.proud, _proudHold);
    });
  }

  /// Wortschatz first opened this visit, with words new from the latest
  /// conversation: one brow flash.
  void _maybeGreetWords() {
    if (_wordsGreeted || _layers.last.place.part != BookPart.words) return;
    final words = _store.words.data;
    if (words == null) return;
    _wordsGreeted = true;
    if (words.any((w) => w.isNew)) _perform(TutorGesture.browFlash);
  }

  /// A review finished while the notebook shows: a nod as the recap comes.
  void _onReviewDone() {
    if (mounted) _perform(TutorGesture.nod);
  }

  /// Something tapped: they look at it (looking down is fine, it follows a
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

  void _patternOpened(PracticePattern pattern) {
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

  /// Any touch aims them, measured from the face, so they glance at it.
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

  // ---- From page to page -----------------------------------------------------

  void _add(BookLayer layer) {
    layer.scroll.addListener(_follow);
    layer.flight.addListener(_follow);
    _layers.add(layer);
  }

  /// The portrait is where the page has it, and between two pages on the way
  /// from the one to the other.
  void _follow() {
    if (!mounted) return;
    var up = 0.0;
    for (final (i, layer) in _layers.indexed) {
      final here = layer.collapse(_collapseSpan);
      up = i == 0 ? here : lerpDouble(up, here, layer.grown)!;
    }
    _collapse.value = up;
    final travels = _place.isAnimating || (up > 0 && up < 1);
    if (travels != _travels) setState(() => _travels = travels);
  }

  /// The row of the last page that opens [place] becomes that page. [known]:
  /// what the row called it; [flies]: its title is the page's too; [from]: the
  /// row, where the page has several to the same place.
  void _open(
    BookPlace place, {
    String? known,
    bool flies = true,
    BookPlace? from,
  }) {
    final under = _layers.last;
    if (_leaving || under.moving) return;
    final row = under.row(from ?? place);
    _lookAt(row.box);
    final layer = BookLayer(
      this,
      place,
      known: known,
      fades: context.reduceMotion,
      cameFrom: from,
    )..landed = false;
    if (!layer.fades) {
      layer
        ..from = row.box
        ..titleFrom = row.title
        ..titleFlies = flies;
    }
    setState(() {
      under.over = layer;
      _add(layer);
    });
    unawaited(
      layer.flight.animateTo(1, duration: layer.fades ? _fadeTime : null).then((
        _,
      ) {
        if (!mounted || layer.closing) return;
        setState(() => layer.landed = true);
        _maybeGreetWords();
      }),
    );
    // Their small eye shifts lean toward what the learner reads.
    _look.interestIn(_area, faceKey: _faceKey);
    if (place.part == BookPart.talk) unawaited(_load(place.id!));
  }

  Future<void> _load(String talk) async {
    final there = await _store.openConversation(talk);
    if (there || !mounted) return;
    // It is gone: so is its page.
    final layer = _layers.last;
    if (layer.place == (part: BookPart.talk, id: talk)) _shut();
  }

  /// The last page goes back into its row; false: it is the first.
  bool _shut() {
    if (_layers.length == 1) return false;
    final layer = _layers.last, under = _layers[_layers.length - 2];
    if (layer.closing) return true;
    if (layer.place.part == BookPart.talk) _store.closeConversation();
    void gone() {
      _layers.remove(layer);
      under.over = null;
      layer.dispose();
      _follow();
    }

    // (It may have been opened from elsewhere, and have a row here all the
    // same.)
    under.over = layer;
    final row = under.row(layer.cameFrom);
    layer.from ??= row.box;
    if (_area.rectOf(layer.from) == null) layer.fades = true;
    layer
      ..titleFrom = row.title
      ..titleFlies = !layer.fades && _title(layer) != null
      ..turnBack();
    setState(() {});
    unawaited(
      layer.flight
          .animateBack(0, duration: layer.fades ? _fadeTime : null)
          .then((_) {
            if (!mounted || !layer.closing) return;
            setState(gone);
            _maybeProud();
          }),
    );
    return true;
  }

  /// The title of [layer]'s page as it stands now, large at its top or small in
  /// its bar; null: it isn't what its row says.
  PlacedTitle? _title(BookLayer layer) {
    final row = PlacedTitle.of(layer.titleFrom, _area);
    final page = PlacedTitle.of(
      layer.collapse(_collapseSpan) < 1 ? layer.title : layer.barTitle,
      _area,
    );
    if (row == null || page == null || row.words.isEmpty) return null;
    return row.words.first.text == page.words.firstOrNull?.text ? page : null;
  }

  /// Back: one page, or out of the notebook.
  void _back() {
    if (_leaving || _shut()) return;
    unawaited(_leave(TutorPlace.portrait));
  }

  /// "Talk" from the notebook: back to the tutor page with the orb there, so
  /// they come down to the stage on the way.
  void _backToTalk() {
    if (_leaving) return;
    unawaited(_leave(TutorPlace.stage));
  }

  /// The page clears its words away and hands the tutor back as they are, [to]
  /// their place on the tutor page (the menu's portrait, or the stage): the
  /// blinks wait ([TutorCharacter.handingOver]) and a finger's aim lets go, so
  /// nothing moves them on the switch.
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
    final scroll = _layers.last.scroll;
    if (context.reduceMotion) {
      _enter.value = 0;
      _place.value = place;
      if (scroll.hasClients) scroll.jumpTo(0);
    } else {
      try {
        await Future.wait([
          _enter
              .animateBack(0, duration: _leaveTime, curve: AppMotion.curve)
              .orCancel,
          if (_place.value != place)
            _place.animateTo(place, curve: AppMotion.settle).orCancel,
          if (scroll.hasClients && scroll.offset > 0)
            scroll.animateTo(0, duration: _leaveTime, curve: AppMotion.curve),
        ]);
      } on TickerCanceled {
        return;
      }
    }
    if (!mounted) return;
    _tutorHere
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
      // stays on their look.
      _look
        ..interestIn(null)
        ..release();
    }
    unawaited(_gestures.close());
    for (final layer in _layers) {
      layer.dispose();
    }
    _enter.dispose();
    _place.dispose();
    _collapse.dispose();
    super.dispose();
  }

  // ---- The page --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    // (The stage keeps to the safe area; the pages go on under the system's
    // lower bar.)
    final screen = MediaQuery.paddingOf(context);
    final stage = TutorStage(
      faceKey: _faceKey,
      place: _place,
      collapse: _collapse,
      firstInBar: true,
      top: Rise(progress: _barIn, child: _cross(context)),
      nico: AmbientGlow(
        drift: _tutorHere.glowDrift,
        reveal: TutorPlacement.glowFor(_place),
        child: TutorCharacter(
          key: _tutorHere.face,
          figure: _tutorHere.tutor.figure,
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
          travels: _travels,
        ),
      ),
      band: const SizedBox.shrink(),
      portraitContent: (context, portrait) {
        _collapseSpan = portrait.slot.height;
        return IgnorePointer(
          ignoring: _leaving,
          child: Rise(
            progress: _pagesIn,
            rise: 12,
            child: _pages(
              BookStage(
                portrait: portrait,
                over: screen.top,
                under: screen.bottom,
              ),
            ),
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

  /// One × for all the pages: one page back.
  Widget _cross(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: Padding(
      padding: const EdgeInsets.only(right: Space.sm),
      child: Semantics(
        button: true,
        attributedLabel: german('Schließen'),
        onTap: _back,
        excludeSemantics: true,
        child: IconButton(
          onPressed: _leaving ? null : _back,
          color: context.colors.onSurfaceVariant,
          icon: const Icon(Icons.close_rounded),
        ),
      ),
    ),
  );

  Widget _pages(BookStage stage) => LayoutBuilder(
    builder: (context, box) => OverflowBox(
      alignment: Alignment.topCenter,
      minHeight: box.maxHeight + stage.under,
      maxHeight: box.maxHeight + stage.under,
      child: Stack(
        key: _area,
        fit: StackFit.expand,
        children: [
          for (final (i, layer) in _layers.indexed)
            PageBehind(
              key: ObjectKey(layer),
              open: i + 1 < _layers.length,
              covered: i + 1 < _layers.length && !_layers[i + 1].moving,
              child: i == 0 ? _page(layer, stage) : _over(layer, stage),
            ),
        ],
      ),
    ),
  );

  /// A page over the one before it: it grows out of its row, or fades in.
  Widget _over(BookLayer layer, BookStage stage) => layer.fades
      ? FadeTransition(
          opacity: layer.moving ? layer.flight : kAlwaysCompleteAnimation,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (layer.moving) WashCover(strength: 1, at: _area.corner),
              _page(layer, stage),
            ],
          ),
        )
      : GrownPage(
          flight: layer.flight,
          moving: layer.moving,
          closing: layer.closing,
          from: () => _area.rectOf(layer.from),
          at: () => _area.corner,
          front: layer.titleAway
              ? TitleFlight(
                  from: () => PlacedTitle.of(layer.titleFrom, _area),
                  to: () => _title(layer),
                  e: () => layer.grown,
                  repaint: layer.flight,
                )
              : null,
          child: _page(layer, stage),
        );

  Widget _page(BookLayer layer, BookStage stage) {
    final overview = _store.overview.data;
    final help = overview?.help ?? false;
    final page = switch (layer.place.part) {
      BookPart.home => HomePage(
        layer: layer,
        stage: stage,
        store: _store,
        tutor: _tutorHere.tutor,
        help: help,
        course: widget.course,
        now: widget.now,
        onOpen: (place, {known}) => _open(place, known: known),
        onSpeak: _backToTalk,
      ),
      BookPart.words => WordsPage(
        layer: layer,
        stage: stage,
        store: _store,
        help: help,
        now: widget.now,
        onOpened: _lookAt,
        onTalk: (word, from) => _open(
          (part: BookPart.talk, id: word.talkId),
          known: word.talkTitle,
          flies: false,
          from: from,
        ),
      ),
      BookPart.practice => PracticePage(
        layer: layer,
        stage: stage,
        store: _store,
        tutor: _tutorHere.tutor,
        help: help,
        course: widget.course,
        onPattern: (pattern) {
          _open(PracticePage.placeOf(pattern), known: pattern.labelDe);
          _patternOpened(pattern);
        },
      ),
      BookPart.pattern => PatternPage(
        layer: layer,
        stage: stage,
        store: _store,
        help: help,
        course: widget.course,
      ),
      BookPart.talks => TalksPage(
        layer: layer,
        stage: stage,
        store: _store,
        help: help,
        now: widget.now,
        onTalk: (talk) => _open(
          (part: BookPart.talk, id: talk.id),
          known: titleOf(talk, Tutors.whoTaught(talk.tutor)).de,
          // (A row with its recap in the title's place has no title to fly.)
          flies: talk.titleDe != null || talk.recapDe == null,
        ),
      ),
      BookPart.talk => TalkPage(
        layer: layer,
        stage: stage,
        store: _store,
        help: help,
        name: overview?.name,
        now: widget.now,
      ),
    };
    return KeyedSubtree(key: layer.page, child: page);
  }
}
