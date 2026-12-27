import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../../course/unit_sound.dart';
import '../../../grammar/scene.dart';
import '../../../grammar/showcase.dart';
import '../../../theme/app_tokens.dart';
import '../../../theme/theme_context.dart';
import '../../exercise/said_sentence.dart';
import '../../notebook/notebook_parts.dart';
import '../../speech_bubble.dart';
import '../../spoken_language.dart';
import '../answer_parts.dart';
import '../rule_words.dart';
import '../showcase/keys_layout.dart';
import '../showcase/press_change.dart';
import '../showcase/press_timing.dart';
import '../showcase/rule_picture.dart';
import '../showcase/sentence_layout.dart';
import '../showcase/showcase_layout.dart';
import '../showcase/showcase_painters.dart';
import '../showcase/showcase_words.dart';
import 'stage_painter.dart';

export '../showcase/showcase_words.dart';
import 'stage_timing.dart';

/// What the page of a rule knows of its showcase, and can do with it.
class ShowcaseController extends ChangeNotifier {
  _RuleSceneViewState? _view;
  bool _allSeen = false;

  /// Every key has its form: the learner has filled the table of the rule.
  bool get allSeen => _allSeen;

  /// Presses the next key, as a tap on the stage does.
  void next() => _view?._next();

  /// The page goes on to something else: the voice stops, and nothing begins
  /// by itself any more.
  void leave() => _view?._leave();

  /// The state its sentence shows; null: it isn't on the page.
  int? get state => _view?._at;

  /// The words at [places] of its sentence, as they stand there at rest and
  /// where on the screen; null: it isn't laid out yet.
  ShowcaseWords? wordsAt(Set<int> places) => _view?._wordsAt(places);

  /// Another hand brings the words at [places] to the sentence, or takes them
  /// away (a row's example flies in): until [setDown] the sentence leaves them
  /// out.
  void carry(Set<int> places) => _view?._carry(places);
  void setDown() => _view?._carry(const {});

  void _found() {
    if (_allSeen) return;
    _allSeen = true;
    notifyListeners();
  }
}

/// A grammar rule to press (2026-12-21; since 2026-12-23 with keys): what the
/// learner presses goes into the sentence, and the sentence answers.
///
/// - Under the sentence stands a key for each of its states, with the word it
///   is about. Pressed, the word flies into the sentence, a thin line runs
///   from it to the place that has to change, the new ending drops in, and the
///   new form comes back down to its key ([PressChange], [PressTiming]).
///   When every key has its form, they are the table of the rule.
/// - As the page opens the sentence stands, its form goes into its key, and
///   the next key presses itself, once: so one has seen what a press does.
///   Then it waits, as long as the learner likes; if nothing is touched a ring
///   shows the next key, once.
/// - A tap on the stage presses the next key. Pressed while something moves, a
///   key counts: what is on its way is finished at once.
/// - Over the sentence stands what it means, as a drawing. English is behind
///   "EN", where there is any ([help]).
///
/// It fills the height it is given; where there is no end to it, it takes
/// what it needs. Everything has its room from the start: nothing ever moves
/// away ([ShowcaseLayout]). With reduce motion a key shows its state at once,
/// and nothing plays by itself.
class RuleSceneView extends StatefulWidget {
  const RuleSceneView({
    super.key,
    required this.scene,
    required this.help,
    this.rule,
    this.play = true,
    this.delay = Duration.zero,
    this.filled = false,
    this.at = 0,
    this.controller,
  });

  final RuleScene scene;

  /// The state it opens at: the one the page of the rules showed of it.
  final int at;

  /// The rule's key, by which the showcase knows which words go where; null:
  /// by their letters ([RuleCast.of]).
  final String? rule;

  /// Whether there is English, behind "EN" (A0–A1).
  final bool help;

  /// Whether it may begin (its page is shown).
  final bool play;

  /// How long after [play] it begins.
  final Duration delay;

  /// The learner knows the rule: every key has its form from the start, and
  /// nothing plays by itself.
  final bool filled;
  final ShowcaseController? controller;

  /// The style of the sentences of the rules, in their words' own size: here
  /// it is as large as fits ([SentenceLayout]).
  static TextStyle styleOf(TextTheme text) =>
      text.titleMedium!.copyWith(fontSize: 21, height: 1.35);

  static const showEnglish = 'Englisch zeigen';
  static const showEnglishEn = 'Show the English';

  @override
  State<RuleSceneView> createState() => _RuleSceneViewState();
}

class _RuleSceneViewState extends State<RuleSceneView>
    with TickerProviderStateMixin {
  /// The press that runs, or ran last.
  late final _press = AnimationController(vsync: this, value: 1)
    ..addListener(_feel)
    ..addStatusListener(_pressed);

  /// The reason, as the page opens.
  late final _come = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final _ring = AnimationController(
    vsync: this,
    duration: PressTiming.ring,
  );

  /// The lit letters on the keys, one key after the other, once all are there.
  late final _glow = AnimationController(vsync: this);

  /// For each key its form, on its way there; 1: it is there.
  var _forms = const <AnimationController>[];
  final _seen = <int>{};
  final _keysAt = ScrollController();
  Timer? _wait;

  late RuleCast _cast;
  ShowcaseLayout? _layout;
  Object? _laidFor;

  /// The state shown, or on its way; and the one before it.
  int _at = 0;
  int? _came;
  PressChange? _change;

  bool _begun = false, _touched = false;

  /// The sentence, by which others find where its words stand; and the places
  /// of the words that another hand brings ([ShowcaseController.carry]).
  final _sentenceAt = GlobalKey();
  Set<int> _carried = const {};

  /// It is pressing itself.
  bool _itself = false;

  /// A press is being finished because of the next one.
  bool _hurried = false;
  bool _landed = false, _turned = false;
  int? _ringAt, _dips;
  bool _english = false;

  List<SceneFrame> get _frames => widget.scene.frames;

  @override
  void initState() {
    super.initState();
    widget.controller?._view = this;
    _setUp();
  }

  void _setUp() {
    _cast = RuleCast.of(widget.rule, widget.scene);
    _at = widget.at.clamp(0, _frames.length - 1);
    for (final form in _forms) {
      form.dispose();
    }
    _forms = [
      for (final _ in _frames)
        AnimationController(
          vsync: this,
          duration: PressTiming.form,
          value: widget.filled ? 1 : 0,
        )..addStatusListener(_arrived),
    ];
    _seen
      ..clear()
      ..addAll([
        if (widget.filled)
          for (final (i, _) in _frames.indexed) i,
      ]);
    _glow.duration = Duration(milliseconds: _glowsAt(_frames.length - 1) + 720);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _begin();
  }

  @override
  void didUpdateWidget(RuleSceneView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      if (old.controller?._view == this) old.controller?._view = null;
      widget.controller?._view = this;
    }
    if (!identical(old.scene, widget.scene) || old.rule != widget.rule) {
      _wait?.cancel();
      _hush();
      _press.value = 1;
      _come.value = _ring.value = _glow.value = 0;
      _layout = null;
      _change = null;
      _at = 0;
      _came = _ringAt = _dips = null;
      _begun = _touched = _itself = _english = false;
      _setUp();
    }
    if (old.play && !widget.play) _leave();
    _begin();
  }

  @override
  void dispose() {
    if (widget.controller?._view == this) widget.controller?._view = null;
    _wait?.cancel();
    _hush();
    for (final c in [_press, _come, _ring, _glow, ..._forms]) {
      c.dispose();
    }
    _keysAt.dispose();
    super.dispose();
  }

  // ---- By itself -----------------------------------------------------------------

  void _begin() {
    if (_begun || !widget.play) return;
    _begun = true;
    if (widget.filled || context.reduceMotion) {
      _come.value = 1;
      if (_seen.add(_at)) _forms[_at].value = 1;
      return;
    }
    _wait = Timer(widget.delay + PressTiming.start, () {
      unawaited(_come.forward());
      _then(PressTiming.reads, () {
        _fill(_at);
        _then(PressTiming.form + PressTiming.demo, () {
          final next = _nextUp;
          _show(next);
          setState(() => _dips = next);
          _then(PressTiming.dips, () {
            setState(() => _dips = null);
            _itself = true;
            _go(next);
          });
        });
      });
    });
  }

  void _leave() {
    _wait?.cancel();
    _hush();
  }

  // ---- For the page of the rules ---------------------------------------------------

  ShowcaseWords? _wordsAt(Set<int> places) {
    final layout = _layout;
    final box = _sentenceAt.currentContext?.findRenderObject();
    if (layout == null || box is! RenderBox || !box.attached || !box.hasSize) {
      return null;
    }
    final pose = _changeIn(layout).poseAt(1);
    final standing = layout.sentence.states[_at].words;
    return ShowcaseWords(
      at: box.localToGlobal(Offset.zero),
      measure: layout.sentence.measure,
      words: {
        for (final word in standing)
          if (places.contains(word.at))
            word.at: (
              box: word.box,
              letters: [
                for (final run in pose.letters)
                  if (ShowcaseWords.holds(word.box, run.at)) run,
              ],
              marks: [
                for (final mark in pose.marks)
                  if (word.box.inflate(1).contains(mark.rect.center)) mark,
              ],
            ),
      },
    );
  }

  void _carry(Set<int> places) {
    if (setEquals(places, _carried)) return;
    setState(() => _carried = places);
  }

  void _then(Duration after, VoidCallback next) => _wait = Timer(after, () {
    if (mounted && !_touched) next();
  });

  /// A finger is on it: from now on it is the learner's.
  void _touch() {
    if (_touched) return;
    _touched = true;
    _wait?.cancel();
    if (_dips != null) setState(() => _dips = null);
    if (_come.value < 1) _come.forward();
    if (!_seen.contains(_at) && !_press.isAnimating) _fill(_at);
  }

  // ---- A press ---------------------------------------------------------------------

  /// The first key whose form is still missing; when none is, the one after
  /// the one that is shown.
  int get _nextUp =>
      [
        for (final (i, _) in _frames.indexed)
          if (i != _at && !_seen.contains(i)) i,
      ].firstOrNull ??
      (_at + 1) % _frames.length;

  /// A key was tapped.
  void _pick(int i) {
    _touch();
    _itself = false;
    _go(i);
  }

  /// The stage was tapped: the next key, and a ring that shows which.
  void _next() {
    _touch();
    _finish();
    _itself = false;
    final next = _nextUp;
    _show(next);
    _go(next);
  }

  /// What is on its way is there at once.
  void _finish() {
    if (!_press.isAnimating) return;
    _hurried = true;
    _press.value = 1;
    _hurried = false;
  }

  void _go(int i) {
    _finish();
    _hush();
    if (context.reduceMotion) {
      setState(() {
        if (i != _at) _came = _at;
        _at = i;
        _change = null;
        _come.value = 1;
      });
      _fill(i, quick: true);
      return;
    }
    // Shown already: its change plays once more. (The first one has none.)
    final from = i == _at ? _came : _at;
    if (from == null) {
      _show(i);
      return;
    }
    if (_come.value < 1) _come.value = 1;
    final again = _seen.contains(i);
    _reveal(i);
    setState(() {
      _came = from;
      _at = i;
      _change = null;
      _landed = _turned = false;
    });
    final change = switch (_layout) {
      final layout? => _changeIn(layout),
      null => null,
    };
    _press.duration = PressTiming.of(
      seen: again,
      flies: change?.flies ?? false,
    );
    unawaited(_press.forward(from: 0));
  }

  void _pressed(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _fill(_at, quick: _hurried);
    if (!_itself) return;
    _itself = false;
    if (_frames.length < 3) return;
    _then(PressTiming.form + PressTiming.hint, () => _show(_nextUp));
  }

  /// What a press does is felt where it happens: the word lands, what follows
  /// from it clicks in. (Not as it presses itself: nobody has touched it.)
  void _feel() {
    final change = _change, p = _press.value;
    if (change == null || _itself || !_press.isAnimating || p >= 1) return;
    if (!_landed && change.flies && p >= change.timing.land - 0.02) {
      _landed = true;
      HapticFeedback.lightImpact();
    }
    if (!_turned && p >= change.timing.act.$2 - 0.05) {
      _turned = true;
      HapticFeedback.selectionClick();
    }
  }

  /// The form of state [i] goes down into its key, and stays there.
  void _fill(int i, {bool quick = false}) {
    if (!_seen.add(i)) return;
    setState(() {});
    if (quick) {
      _forms[i].value = 1;
    } else {
      unawaited(_forms[i].forward(from: 0));
    }
  }

  void _arrived(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (!_forms.every((f) => f.value >= 1)) return;
    widget.controller?._found();
    if (!context.reduceMotion) unawaited(_glow.forward(from: 0));
  }

  /// A thin ring shows key [i].
  void _show(int i) {
    if (context.reduceMotion) return;
    setState(() => _ringAt = i);
    unawaited(_ring.forward(from: 0));
  }

  /// When key [i] begins to glow, in ms.
  static int _glowsAt(int i) => 120 + 100 * i;

  // ---- Where everything is -------------------------------------------------------------

  ShowcaseLayout _lay(BuildContext context, double width, double? height) {
    final text = context.text, scaler = MediaQuery.textScalerOf(context);
    final key = (width, height, text, scaler, widget.help);
    if (_layout == null || _laidFor != key) {
      _laidFor = key;
      _change = null;
      _layout = ShowcaseLayout.of(
        widget.scene,
        _cast,
        width: width,
        height: height,
        text: text,
        scaler: scaler,
        help: widget.help,
      );
    }
    return _layout!;
  }

  double get _scrolled => _keysAt.hasClients ? _keysAt.offset : 0;

  /// Where the keys will stand once key [i] can be seen.
  double _scrollFor(ShowcaseLayout layout, int i) {
    if (!layout.keysScroll) return 0;
    final box = layout.keys.faces[i].box, room = layout.keysBox.height;
    final most = layout.keys.size.height - room;
    return math.min(
      most,
      math.max(math.min(_scrolled, box.top), box.bottom - room),
    );
  }

  void _reveal(int i) {
    final layout = _layout;
    if (layout == null || !_keysAt.hasClients) return;
    final to = _scrollFor(layout, i);
    if ((to - _scrolled).abs() < 1) return;
    unawaited(
      _keysAt.animateTo(
        to,
        duration: AppMotion.standard,
        curve: AppMotion.settle,
      ),
    );
  }

  /// The change that runs, or ran last.
  PressChange _changeIn(ShowcaseLayout layout) => _change ??= PressChange(
    layout.sentence,
    _cast,
    from: _came ?? _at,
    to: _at,
    labels: layout.keys.labelsOf(
      _at,
      _cast.states[_at],
      sentence: layout.sentence,
      sentenceAt: layout.sentenceAt,
      keysAt: layout.keysBox.topLeft - Offset(0, _scrollFor(layout, _at)),
      seen: KeyWordsPainter.seenAt(_forms[_at].value),
    ),
  );

  // ---- What stands there ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _touch(),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : null;
        final layout = _lay(context, constraints.maxWidth, height);
        final change = _changeIn(layout);
        final colors = StageColors.of(context);
        final keysAt = layout.keysBox.topLeft;
        final page = SizedBox.fromSize(
          size: layout.size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fromRect(
                rect: layout.paper,
                child: _paper(context, layout, change, colors),
              ),
              Positioned.fromRect(
                rect: layout.keysBox,
                child: _keys(context, layout, change, colors),
              ),
              // Over the paper and the keys: what flies between them.
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: ListenableBuilder(
                      listenable: _keysAt,
                      builder: (context, _) {
                        final at = keysAt - Offset(0, _scrolled);
                        return CustomPaint(
                          painter: AirPainter(
                            change: change,
                            progress: _press,
                            sentenceAt: layout.sentenceAt,
                            colors: colors,
                            keys: layout.keys,
                            falling: [
                              for (final (i, form) in _forms.indexed)
                                if (form.isAnimating)
                                  _falling(context, layout, i, form, at),
                            ],
                            ring: _ring,
                            ringAt: switch (_ringAt) {
                              final i? => at + layout.keys.faces[i].box.center,
                              null => null,
                            },
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
        // (Very large text on a very small phone: all of it scrolls.)
        return height != null && layout.size.height > height + 0.5
            ? SingleChildScrollView(child: page)
            : page;
      },
    ),
  );

  FallingForm _falling(
    BuildContext context,
    ShowcaseLayout layout,
    int i,
    Animation<double> way,
    Offset keysAt,
  ) {
    final face = layout.keys.faces[i];
    return (
      form: face.form,
      from: layout.sentenceAt + layout.sentence.formAt(i, _cast.states[i].form),
      to: keysAt + face.box.topLeft + face.formAt,
      way: way,
      inks: _inksOf(context, shown: i == _at),
    );
  }

  /// The light behind the picture in state [i].
  Color _lightOf(BuildContext context, int i) => ShowcaseInk.light(
    context.colors,
    context.tutorColors,
    _cast.lightOf(widget.scene, i),
  );

  Widget _paper(
    BuildContext context,
    ShowcaseLayout layout,
    PressChange change,
    StageColors colors,
  ) {
    final scheme = context.colors;
    const radius = 26.0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // (A screen reader has the keys.)
      excludeFromSemantics: true,
      onTap: _next,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: SpeechBubble.fillFor(scheme),
          borderRadius: BorderRadius.circular(radius),
          boxShadow: SpeechBubble.shadowsFor(scheme),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: LightPainter(
                    from: _lightOf(context, change.from),
                    to: _lightOf(context, _at),
                    progress: _press,
                    radius: radius,
                  ),
                ),
              ),
            ),
            if ((layout.picture, _cast.picture) case (
              final box?,
              final picture?,
            ))
              Positioned.fromRect(
                rect: box,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: RulePicturePainter(
                      picture: picture,
                      from: change.from,
                      to: _at,
                      progress: _press,
                      accent: scheme.primary,
                      paper: SpeechBubble.fillFor(scheme),
                      style: context.text.titleMedium!,
                    ),
                  ),
                ),
              ),
            Positioned(
              left: layout.sentenceAt.dx,
              top: layout.sentenceAt.dy,
              width: layout.sentence.width,
              height: layout.sentence.height,
              child: Semantics(
                container: true,
                liveRegion: true,
                attributedLabel: _spoken(_frames[_at]),
                child: RepaintBoundary(
                  key: _sentenceAt,
                  child: CustomPaint(
                    painter: SentencePainter(
                      change: change,
                      progress: _press,
                      colors: colors,
                      carried: [
                        for (final word in layout.sentence.states[_at].words)
                          if (_carried.contains(word.at)) word.box,
                      ],
                      tag: context.text.titleMedium!.copyWith(
                        fontSize: SentenceLayout.tagSizeAt(
                          layout.sentence.measure.style.fontSize!,
                        ),
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fromRect(
              rect: layout.reason,
              child: ExcludeSemantics(child: _reason(context, layout, change)),
            ),
            if (_hasEnglish)
              Positioned(left: 2, bottom: 4, child: _enButton(context)),
            if (UnitSound.current.canSay)
              Positioned(
                right: 2,
                bottom: 4,
                child: SentenceSpeaker(_frames[_at].text, help: widget.help),
              ),
          ],
        ),
      ),
    );
  }

  /// The sentence, why it is so, and at A0 and A1 both in English, whatever
  /// "EN" says: what is heard after a press.
  AttributedString _spoken(SceneFrame frame) {
    final show = frame.show;
    final en = [
      if (show != null && show.en != show.de) show.en,
      ShowcaseLayout.quoted(frame.en),
    ].where((s) => s.isNotEmpty).join(' ');
    final de = german([frame.text, ?show?.de].join(' '));
    return widget.help && en.isNotEmpty ? de + english(' $en') : de;
  }

  // ---- Under the sentence -------------------------------------------------------------

  bool get _hasEnglish => widget.help && _frames.any((f) => f.en.isNotEmpty);

  /// The reason of the state before leaves, the new one comes as the sentence
  /// stands.
  Widget _reason(
    BuildContext context,
    ShowcaseLayout layout,
    PressChange change,
  ) => AnimatedBuilder(
    animation: Listenable.merge([_press, _come]),
    builder: (context, _) {
      final p = _press.value, back = change.timing.back.$1;
      final before = change.from != change.to && p < back;
      final frame = _frames[before ? change.from : _at];
      final shows = before
          ? 1 - StageTiming.smooth(p / 0.08)
          : StageTiming.smooth((p - back) / 0.14);
      final styles = layout.styles;
      final english = _english && _hasEnglish;
      Widget line(String words, TextStyle style, Color color) => SizedBox(
        width: layout.evenOf(words, style),
        child: Text(
          words,
          textAlign: TextAlign.center,
          style: style.copyWith(color: color),
        ),
      );
      return Opacity(
        opacity: shows * StageTiming.smooth(_come.value),
        child: OneThenNext(
          child: Center(
            key: ValueKey(english),
            child: OverflowBox(
              maxHeight: double.infinity,
              child: english
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        line(
                          ShowcaseLayout.quoted(frame.en),
                          styles.meaning,
                          context.colors.onSurface,
                        ),
                        if (frame.show case final show? when show.en.isNotEmpty)
                          line(
                            ShowcaseLayout.tied(show.en),
                            styles.english,
                            context.colors.onSurfaceVariant,
                          ),
                      ],
                    )
                  : line(
                      ShowcaseLayout.tied(frame.show?.de ?? ''),
                      styles.reason,
                      context.colors.primary,
                    ),
            ),
          ),
        ),
      );
    },
  );

  Widget _enButton(BuildContext context) => CornerButton(
    label:
        german(RuleSceneView.showEnglish) +
        english(', ${RuleSceneView.showEnglishEn}'),
    toggled: _english,
    onTap: () => setState(() => _english = !_english),
    child: Text(
      'EN',
      style: context.text.labelMedium!.copyWith(
        fontWeight: FontWeight.w700,
        color: _english
            ? context.colors.primary
            : context.colors.onSurfaceVariant,
        decoration: _english ? TextDecoration.underline : null,
        decorationColor: context.colors.primary,
        decorationThickness: 2,
      ),
    ),
  );

  /// The voice stops, if it says a sentence of this scene.
  void _hush() {
    for (final frame in _frames) {
      SaidSentence.hush(frame.text);
    }
  }

  // ---- The keys ---------------------------------------------------------------------------

  KeyInks _inksOf(BuildContext context, {required bool shown}) {
    final scheme = context.colors;
    final ink = shown ? scheme.onPrimaryContainer : scheme.onSurface;
    return KeyInks(
      label: ink,
      seenLabel: shown ? ink : scheme.onSurfaceVariant,
      form: ink,
      accent: scheme.primary,
      articles: StageColors.of(context),
    );
  }

  Widget _keys(
    BuildContext context,
    ShowcaseLayout layout,
    PressChange change,
    StageColors colors,
  ) {
    final keys = layout.keys, next = _nextUp;
    // (Read in the order of the rule, wherever they stand: ich, du, er …)
    final all = Semantics(
      container: true,
      explicitChildNodes: true,
      child: SizedBox.fromSize(
        size: keys.size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: LensPainter(
                    from: keys.faces[change.from].box,
                    to: keys.faces[_at].box,
                    progress: _press,
                    color: context.colors.primaryContainer,
                    paper: colors.paper,
                    radius: keys.radius,
                  ),
                ),
              ),
            ),
            for (final (i, face) in keys.faces.indexed)
              Positioned.fromRect(
                rect: face.box,
                child: _key(
                  context,
                  keys,
                  i,
                  change,
                  isNext: i == next && !_seen.contains(i) && _seen.isNotEmpty,
                ),
              ),
          ],
        ),
      ),
    );
    if (!layout.keysScroll) return all;
    return ClipRect(
      clipper: const _Beside(),
      child: SingleChildScrollView(
        controller: _keysAt,
        clipBehavior: Clip.none,
        child: all,
      ),
    );
  }

  Widget _key(
    BuildContext context,
    KeysLayout keys,
    int i,
    PressChange change, {
    required bool isNext,
  }) {
    final scheme = context.colors;
    final shown = i == _at, seen = _seen.contains(i);
    final radius = BorderRadius.circular(keys.radius);
    final paper = SpeechBubble.fillFor(scheme);
    final glow = _glow.duration!.inMilliseconds;
    final chip = keys.faces[i].chip;
    return Semantics(
      container: true,
      button: true,
      selected: shown,
      sortKey: OrdinalSortKey(i.toDouble()),
      attributedLabel: german(
        !seen
            ? chip
            : RegExp(r'[.?!…]$').hasMatch(chip)
            ? '$chip ${_frames[i].text}'
            : '$chip. ${_frames[i].text}',
      ),
      onTap: () => _pick(i),
      excludeSemantics: true,
      child: Pressable(
        onTap: () => _pick(i),
        child: AnimatedScale(
          scale: _dips == i ? 0.96 : 1,
          duration: context.motion(AppMotion.quick),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: context.motion(const Duration(milliseconds: 250)),
            curve: Curves.easeOut,
            // (Shown, it is filled with the soft accent: that glides under it.)
            decoration: BoxDecoration(
              color: paper.withValues(alpha: shown ? 0 : 1),
              borderRadius: radius,
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: scheme.primary.withValues(
                  alpha: isNext
                      ? 1
                      : seen && !shown
                      ? ShowcaseInk.seenEdge
                      : ShowcaseInk.edge,
                ),
                width: isNext ? ShowcaseInk.next : Hairline.state,
              ),
            ),
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: KeyWordsPainter(
                  face: keys.faces[i],
                  keys: keys,
                  form: _forms[i],
                  inks: _inksOf(context, shown: shown),
                  away: shown && change.flies
                      ? _press.drive(
                          Animatable.fromCallback((p) => _away(change, p)),
                        )
                      : kAlwaysCompleteAnimation,
                  glow: CurvedAnimation(
                    parent: _glow,
                    curve: Interval(
                      _glowsAt(i) / glow,
                      (_glowsAt(i) + 720) / glow,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// How much of the label is left while its word is in the air.
  static double _away(PressChange change, double p) {
    final gone = p < change.landed
        ? StageTiming.smooth(p / 0.025)
        : 1 - StageTiming.smooth((p - change.landed) / 0.08);
    return 1 - (1 - ShowcaseInk.away) * gone;
  }
}

/// Only above and below: a key's edge and glow may reach past the side.
class _Beside extends CustomClipper<Rect> {
  const _Beside();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-Space.lg, 0, size.width + Space.lg, size.height);

  @override
  bool shouldReclip(_Beside old) => false;
}

/// A state's few words: why it is so, and for A0–A1 the same in English and
/// what the sentence means.
class SceneWords extends StatelessWidget {
  const SceneWords({
    super.key,
    required this.frame,
    required this.help,
    this.large = false,
  });

  final SceneFrame frame;
  final bool help, large;

  @override
  Widget build(BuildContext context) {
    final show = frame.show;
    return Column(
      children: [
        if (show != null)
          RuleWords(de: show.de, en: show.en, help: help, large: large),
        if (help && frame.en.isNotEmpty) ...[
          const SizedBox(height: Space.xs),
          HelpLine('“${frame.en}”', textAlign: TextAlign.center),
        ],
      ],
    );
  }
}
