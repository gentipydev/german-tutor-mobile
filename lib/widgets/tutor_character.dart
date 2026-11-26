import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:rive/rive.dart';

import '../theme/theme_context.dart';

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
  });

  final bool talking;
  final TutorMood mood;
  final Stream<TutorGesture>? gestures;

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
  Map<TutorGesture, ViewModelInstanceTrigger?> _triggers = const {};
  StreamSubscription<TutorGesture>? _gestureSubscription;

  @override
  void initState() {
    super.initState();
    _gestureSubscription = widget.gestures?.listen(_play);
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
    _sync();
  }

  void _onLoaded(RiveLoaded state) {
    final vmi = state.viewModelInstance;
    _controller = state.controller;
    _isTalking = vmi?.boolean('isTalking');
    _mood = vmi?.enumerator('mood');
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
    if (changed && context.reduceMotion) _settle();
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
