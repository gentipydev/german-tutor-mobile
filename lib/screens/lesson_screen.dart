import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/theme_toggle_button.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_orb.dart';
import 'lip_sync_demo.dart';
import 'tutor_expression.dart';

class LessonScreen extends StatefulWidget {
  const LessonScreen({
    super.key,
    this.autoAdvance,
    this.initialStep = TutorExpression.neutral,
  });

  final Duration? autoAdvance;

  /// The demo step shown first.
  final TutorExpression initialStep;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  static const _characterScale = 0.75;

  late TutorExpression _step = widget.initialStep;
  final _gestures = StreamController<TutorGesture>.broadcast();
  Timer? _autoAdvance;
  final _lipSync = TutorLipSync();
  Timer? _lipSyncTimer;
  final _lipSyncClock = Stopwatch();

  @override
  void initState() {
    super.initState();
    final interval = widget.autoAdvance;
    if (interval != null) {
      _autoAdvance = Timer.periodic(interval, (_) => _advance());
    }
    _startLipSyncDemo();
  }

  void _advance() {
    setState(() => _step = _step.next);
    for (final gesture in _step.gestures) {
      _gestures.add(gesture);
    }
    _startLipSyncDemo();
  }

  /// Drives the face's lip sync for the demo steps that need it, at ~30 Hz,
  /// about the rate a voice stream would report its level.
  void _startLipSyncDemo() {
    _lipSyncTimer?.cancel();
    _lipSyncTimer = null;
    final demo = _step.lipSync;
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
    _lipSync.dispose();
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
        body: AmbientWash(
          child: SafeArea(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.lg),
                  child: Column(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Space.lg,
                          ),
                          child: Center(
                            child: FractionallySizedBox(
                              widthFactor: _characterScale,
                              heightFactor: _characterScale,
                              child: AmbientGlow(
                                child: TutorCharacter(
                                  talking: _step.talking,
                                  mood: _step.mood,
                                  gestures: _gestures.stream,
                                  lipSync: _lipSync,
                                ),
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
    );
  }
}
