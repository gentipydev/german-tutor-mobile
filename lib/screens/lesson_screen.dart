import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/theme_toggle_button.dart';
import '../widgets/tutor_character.dart';
import '../widgets/tutor_orb.dart';
import 'tutor_expression.dart';

class LessonScreen extends StatefulWidget {
  const LessonScreen({super.key, this.autoAdvance});

  final Duration? autoAdvance;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  static const _characterScale = 0.75;

  TutorExpression _step = TutorExpression.values.first;
  final _gestures = StreamController<TutorGesture>.broadcast();
  Timer? _autoAdvance;

  @override
  void initState() {
    super.initState();
    final interval = widget.autoAdvance;
    if (interval != null) {
      _autoAdvance = Timer.periodic(interval, (_) => _advance());
    }
  }

  void _advance() {
    setState(() => _step = _step.next);
    for (final gesture in _step.gestures) {
      _gestures.add(gesture);
    }
  }

  @override
  void dispose() {
    _autoAdvance?.cancel();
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
