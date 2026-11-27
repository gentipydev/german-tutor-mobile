import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:rive/rive.dart';

import '../theme/theme_context.dart';
import 'tutor_lip_sync.dart';

export 'tutor_lip_sync.dart' show TutorLipSync, TutorViseme;

enum TutorMood {
  neutral,
  attentive,
  thinking,
  happy,
  encouraging,
  explaining,
  reassuring,
  asking,
  delighted,
  amused,
  proud,
  greeting,
}

enum TutorGesture { nod, browFlash, wink, doubleBlink, bounce, tilt }

class TutorCharacter extends StatefulWidget {
  const TutorCharacter({
    super.key,
    required this.talking,
    this.mood = TutorMood.neutral,
    this.gestures,
    this.lipSync,
  });

  final bool talking;
  final TutorMood mood;
  final Stream<TutorGesture>? gestures;

  /// Live mouth shape and openness (Phase 3). Null keeps the mood's own mouth.
  final TutorLipSync? lipSync;

  @override
  State<TutorCharacter> createState() => _TutorCharacterState();
}

class _TutorCharacterState extends State<TutorCharacter> {
  static const _asset = 'assets/rive/tutor_character.riv';
  static const _artboard = ArtboardNamed('Character ');
  static const _stateMachine = StateMachineNamed('State Machine 1');

  static const _settleSeconds = 10.0;

  late final FileLoader _loader = FileLoader.fromAsset(
    _asset,
    riveFactory: Factory.rive,
  );

  RiveWidgetController? _controller;
  ViewModelInstanceBoolean? _isTalking;
  ViewModelInstanceEnum? _mood;
  ViewModelInstanceEnum? _viseme;
  ViewModelInstanceNumber? _mouthOpen;
  Map<TutorGesture, ViewModelInstanceTrigger?> _triggers = const {};
  StreamSubscription<TutorGesture>? _gestureSubscription;

  @override
  void initState() {
    super.initState();
    _gestureSubscription = widget.gestures?.listen(_play);
    widget.lipSync?.addListener(_syncLipSync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(TutorCharacter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.gestures != oldWidget.gestures) {
      _gestureSubscription?.cancel();
      _gestureSubscription = widget.gestures?.listen(_play);
    }
    if (widget.lipSync != oldWidget.lipSync) {
      oldWidget.lipSync?.removeListener(_syncLipSync);
      widget.lipSync?.addListener(_syncLipSync);
    }
    _sync();
  }

  void _onLoaded(RiveLoaded state) {
    final vmi = state.viewModelInstance;
    _controller = state.controller;
    _isTalking = vmi?.boolean('isTalking');
    _mood = vmi?.enumerator('mood');
    _viseme = vmi?.enumerator('viseme');
    _mouthOpen = vmi?.number('mouthOpen');
    _triggers = {
      for (final gesture in TutorGesture.values)
        gesture: vmi?.trigger(gesture.name),
    };
    assert(
      _isTalking != null,
      'The Rive file has no "isTalking" view model property.',
    );
    assert(_mood != null, 'The Rive file has no "mood" view model property.');
    assert(
      _viseme != null && _mouthOpen != null,
      'The Rive file has no "viseme" / "mouthOpen" view model property.',
    );
    assert(
      !_triggers.containsValue(null),
      'The Rive file is missing a gesture trigger.',
    );
    _sync();
    _syncMotion();
  }

  void _sync() {
    final mood = widget.mood.name;
    final changed = _isTalking?.value != widget.talking || _mood?.value != mood;
    _isTalking?.value = widget.talking;
    _mood?.value = mood;
    final lipChanged = _applyLipSync();
    if ((changed || lipChanged) && context.reduceMotion) _settle();
  }

  void _syncLipSync() {
    if (!mounted) return;
    if (_applyLipSync() && context.reduceMotion) _settle();
  }

  /// Writes the lip-sync input to Rive; returns whether anything changed.
  /// With reduce motion on, only held poses (a drill's rounded mouth) show:
  /// live loudness would be continuous motion.
  bool _applyLipSync() {
    final lipSync = widget.lipSync;
    final show = lipSync != null && (lipSync.held || !context.reduceMotion);
    final viseme = show ? lipSync.viseme.name : TutorViseme.rest.name;
    final level = show ? lipSync.level : 0.0;
    final changed = _viseme?.value != viseme || _mouthOpen?.value != level;
    _viseme?.value = viseme;
    _mouthOpen?.value = level;
    return changed;
  }

  void _play(TutorGesture gesture) {
    if (!mounted || context.reduceMotion) return;
    _triggers[gesture]?.trigger();
  }

  void _syncMotion() {
    final controller = _controller;
    if (controller == null) return;
    final active = !context.reduceMotion;
    if (controller.active == active) return;
    controller.active = active;
    _applyLipSync();
    if (!active) _settle();
  }

  void _settle() {
    final controller = _controller;
    if (controller == null) return;
    controller.stateMachine
      ..advanceAndApply(0)
      ..advanceAndApply(_settleSeconds);
    controller.scheduleRepaint();
  }

  @override
  void dispose() {
    _gestureSubscription?.cancel();
    widget.lipSync?.removeListener(_syncLipSync);
    _loader.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!RiveNative.isInitialized) return const SizedBox.expand();

    return ExcludeSemantics(
      child: RiveWidgetBuilder(
        fileLoader: _loader,
        controller: (file) => _FaceController(
          file,
          artboardSelector: _artboard,
          stateMachineSelector: _stateMachine,
        ),
        dataBind: DataBind.auto(),
        onLoaded: _onLoaded,
        builder: (context, state) => switch (state) {
          RiveLoaded(:final controller) => RiveWidget(
            controller: controller,
            fit: Fit.contain,
          ),
          RiveLoading() || RiveFailed() => const SizedBox.expand(),
        },
      ),
    );
  }
}

final class _FaceController extends RiveWidgetController {
  _FaceController(
    super.file, {
    super.artboardSelector,
    super.stateMachineSelector,
  });

  @override
  bool advance(double elapsedSeconds) =>
      super.advance(active ? elapsedSeconds : 0);
}
