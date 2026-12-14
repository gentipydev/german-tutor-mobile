import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../tutors/tutor_figure.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/theme_toggle_button.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_orb.dart';
import '../widgets/tutor_tilt.dart';
import 'audio_lip_sync.dart';
import 'lip_sync_demo.dart';
import 'tutor_expression.dart';

class LessonScreen extends StatefulWidget {
  const LessonScreen({
    super.key,
    this.figure = TutorFigure.nico,
    this.autoAdvance,
    this.initialStep = TutorExpression.neutral,
  });

  /// Whose moods and gestures it shows.
  final TutorFigure figure;
  final Duration? autoAdvance;

  /// The demo step shown first.
  final TutorExpression initialStep;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  /// Nico's box, as a share of the room above the orb (both ways). All of
  /// it since 2026-12-12, from one screen edge to the other: this screen is
  /// for looking at his moods and gestures, so he is as large as it allows
  /// (0.75 of a padded room until then).
  static const _characterScale = 1.0;

  late TutorExpression _step = widget.initialStep;
  final _gestures = StreamController<TutorGesture>.broadcast();
  Timer? _autoAdvance;
  final _lipSync = TutorLipSync();
  Timer? _lipSyncTimer;
  final _lipSyncClock = Stopwatch();
  AudioLipSyncPlayer? _audio;
  // The demo shows the natural motion (2026-12-08): eyes first, the head
  // after them, eased; touches and tilt turn the head a share of the way.
  final _look = TutorLook(autoGlances: false, natural: true);
  late final _tilt = TutorTilt(_look);
  Timer? _lookTimer;
  final _faceKey = GlobalKey();
  final _cardKey = GlobalKey();

  /// One-shot timers of the current look demo, cancelled when it changes.
  final _lookTimers = <Timer>[];

  void _later(Duration delay, VoidCallback action) =>
      _lookTimers.add(Timer(delay, action));

  /// The demo card on screen in the "Look at this" step, or null.
  ({AlignmentDirectional at, String word})? _card;

  static const _demoCards = [
    (at: AlignmentDirectional.topEnd, word: 'der Apfel'),
    (at: AlignmentDirectional.topStart, word: 'die Katze'),
    (at: AlignmentDirectional.centerEnd, word: 'das Buch'),
  ];

  /// Follow touch / tilt: any touch on the screen aims the face, measured
  /// from the face, so the top corners mean "up-left" / "up-right".
  void _pointAt(Offset position) {
    final box = _faceKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final face = box.localToGlobal(Offset.zero) & box.size;
    _look.pointAt(position, face, MediaQuery.sizeOf(context));
  }

  @override
  void initState() {
    super.initState();
    final interval = widget.autoAdvance;
    if (interval != null) {
      _autoAdvance = Timer.periodic(interval, (_) => _advance());
    }
    _startLipSyncDemo();
    _startLookDemo();
  }

  void _advance() {
    setState(() => _step = _step.next);
    for (final gesture in _step.gestures) {
      _gestures.add(gesture);
    }
    _startLipSyncDemo();
    _startLookDemo();
  }

  /// Turns the head for the Phase 5 steps; every other step faces forward.
  void _startLookDemo() {
    _lookTimer?.cancel();
    _lookTimer = null;
    for (final timer in _lookTimers) {
      timer.cancel();
    }
    _lookTimers.clear();
    _card = null;
    _tilt.stop();
    _look
      ..reset()
      ..autoGlances = _step.look == LookDemo.glances;
    switch (_step.look) {
      case LookDemo.none || LookDemo.glances:
        break;
      case LookDemo.present:
        var i = 0;
        void showCard() {
          if (!mounted) return;
          setState(() => _card = _demoCards[i % _demoCards.length]);
          i++;
          // Once the card is laid out and popping in, he presents it.
          _later(const Duration(milliseconds: 250), () {
            if (mounted && _card != null) {
              _look.presentToward(_cardKey, faceKey: _faceKey);
            }
          });
          _later(const Duration(milliseconds: 3200), () {
            if (mounted) setState(() => _card = null);
          });
        }
        _lookTimer = Timer.periodic(
          const Duration(milliseconds: 4200),
          (_) => showCard(),
        );
        _later(const Duration(milliseconds: 600), () {
          if (mounted && _step.look == LookDemo.present) showCard();
        });
      case LookDemo.down:
        void lookDown() {
          if (!mounted || _step.look != LookDemo.down) return;
          // Eyes down first (the lids follow them), then the head a little.
          _look.present(
            const Offset(0, -0.85),
            dwell: const Duration(milliseconds: 900),
            browLift: false,
            headShare: 0.75,
          );
        }
        _lookTimer = Timer.periodic(
          const Duration(milliseconds: 3000),
          (_) => lookDown(),
        );
        _later(const Duration(milliseconds: 400), lookDown);
      case LookDemo.touch:
        // After the first frame: this can run from initState (when the demo
        // starts on this step), where MediaQuery can't be read yet.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              _step.look == LookDemo.touch &&
              !context.reduceMotion) {
            _tilt.start();
          }
        });
    }
  }

  /// Drives the face's lip sync for the demo steps that need it, at ~30 Hz,
  /// about the rate a voice stream would report its level.
  void _startLipSyncDemo() {
    _lipSyncTimer?.cancel();
    _lipSyncTimer = null;
    _audio?.stop();
    final demo = _step.lipSync;
    if (demo == LipSyncDemo.audio) {
      // Created on first use, so other steps and tests never load the plugin.
      (_audio ??= AudioLipSyncPlayer()).start(_lipSync);
      return;
    }
    _lipSyncClock
      ..reset()
      ..start();
    demo.apply(_lipSync, 0);
    if (demo == LipSyncDemo.none || demo == LipSyncDemo.roundHold) return;
    _lipSyncTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      demo.apply(_lipSync, _lipSyncClock.elapsedMicroseconds / 1e6);
    });
  }

  @override
  void dispose() {
    _autoAdvance?.cancel();
    _lipSyncTimer?.cancel();
    _audio?.dispose();
    _lipSync.dispose();
    _lookTimer?.cancel();
    for (final timer in _lookTimers) {
      timer.cancel();
    }
    _tilt.dispose();
    _look.dispose();
    _gestures.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Status bar icons follow the app's theme, which can differ from the system's.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.theme.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _step.look == LookDemo.touch
              ? (e) => _pointAt(e.position)
              : null,
          onPointerMove: _step.look == LookDemo.touch
              ? (e) => _pointAt(e.position)
              : null,
          child: AmbientWash(
            child: SafeArea(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.lg),
                    child: Column(
                      children: [
                        Expanded(
                          child: Center(
                            child: FractionallySizedBox(
                              widthFactor: _characterScale,
                              heightFactor: _characterScale,
                              key: _faceKey,
                              child: AmbientGlow(
                                level: _step.lipSync == LipSyncDemo.audio
                                    ? _audio?.glow
                                    : null,
                                child: TutorCharacter(
                                  figure: widget.figure,
                                  talking: _step.talking,
                                  mood: _step.mood,
                                  gestures: _gestures.stream,
                                  lipSync: _lipSync,
                                  look: _look,
                                  // The whole screen tracks touches in this
                                  // step (below), so the face's own touch
                                  // area only handles tap reactions.
                                  followTouch: false,
                                  onTapReact: _step.look == LookDemo.touch,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: Space.lg),
                        TutorOrb(state: _step.orb, onTap: _advance),
                        const SizedBox(height: Space.md),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Space.lg,
                          ),
                          child: ExcludeSemantics(
                            child: Text(
                              _step.label,
                              style: context.text.titleMedium,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_card case final card?)
                    Align(
                      alignment: card.at,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Space.lg,
                          Space.xl * 2,
                          Space.lg,
                          Space.lg,
                        ),
                        child: _DemoCard(key: _cardKey, word: card.word),
                      ),
                    ),
                  // Back to the conversation; none when the tour is the
                  // app's first screen (nothing to go back to).
                  if (Navigator.of(context).canPop())
                    const PositionedDirectional(
                      top: Space.xs,
                      start: Space.sm,
                      child: BackButton(),
                    ),
                  const PositionedDirectional(
                    top: Space.xs,
                    end: Space.sm,
                    child: ThemeToggleButton(),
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

/// A word card that pops in, standing in for the lesson's real cards in
/// the "Look at this" demo step.
class _DemoCard extends StatelessWidget {
  const _DemoCard({super.key, required this.word});

  final String word;

  @override
  Widget build(BuildContext context) {
    final scheme = context.theme.colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.6, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      builder: (context, t, child) => Opacity(
        opacity: ((t - 0.6) / 0.4).clamp(0.0, 1.0),
        child: Transform.scale(scale: t, child: child),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.md,
        ),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: scheme.shadow.withValues(alpha: 0.12),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Text(word, style: context.text.titleMedium),
      ),
    );
  }
}
