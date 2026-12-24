import 'dart:async';

import 'package:flutter/foundation.dart';

import '../live/text_cues.dart';
import '../widgets/tutor_character.dart';

/// The tutor's face over the messages, as it goes with them: he takes in what
/// was sent, thinks while he answers, and shows the mood of what he writes (the
/// same words that move him in a conversation, `TextCues`). Calm: one mood
/// stays at least [dwell], and after the answer he comes back to himself.
class ChatFace extends ChangeNotifier {
  static const dwell = Duration(milliseconds: 1500);

  /// How long he takes in a message before he thinks about it.
  static const takesIn = Duration(milliseconds: 900);

  /// How long the last mood stays.
  static const after = Duration(seconds: 5);

  TutorMood mood = TutorMood.neutral;
  Stream<TutorGesture> get gestures => _gestures.stream;

  /// His answer is on its way.
  bool writing = false;

  final _gestures = StreamController<TutorGesture>.broadcast();
  final _sentences = SentenceSplitter();
  Timer? _settle, _next;
  (TutorMood, TutorGesture?)? _waiting;

  /// The learner writes: he looks on.
  void typing() {
    if (writing) return;
    if (mood == TutorMood.neutral) _show(TutorMood.attentive);
    _rest(const Duration(seconds: 3));
  }

  void sent(String text) {
    _sentences.flush();
    writing = true;
    final cue = TextCues.student(text);
    _show(cue?.mood ?? TutorMood.attentive, cue?.gesture);
    _settle?.cancel();
    _settle = Timer(takesIn, () => _show(TutorMood.thinking));
  }

  /// A piece of his answer.
  void hears(String piece) {
    if (_settle?.isActive ?? false) _settle!.cancel();
    if (mood == TutorMood.thinking) _calmly(TutorMood.attentive);
    for (final sentence in _sentences.add(piece)) {
      if (TextCues.tutor(sentence) case final cue?) {
        _calmly(cue.mood, cue.gesture);
      }
    }
  }

  void done() {
    writing = false;
    if (TextCues.tutor(_sentences.flush()) case final cue?) {
      _calmly(cue.mood, cue.gesture);
    }
    _rest(after);
    notifyListeners();
  }

  void failed() {
    writing = false;
    _sentences.flush();
    _show(TutorMood.reassuring);
    _rest(after);
  }

  void _rest(Duration when) {
    _settle?.cancel();
    _settle = Timer(when, () => _show(TutorMood.neutral));
  }

  /// At once, whatever he showed.
  void _show(TutorMood to, [TutorGesture? gesture]) {
    _next?.cancel();
    _waiting = null;
    _apply(to, gesture);
  }

  /// Once the mood before it has been there for [dwell]; the last one wins.
  void _calmly(TutorMood to, [TutorGesture? gesture]) {
    if (_next?.isActive ?? false) {
      _waiting = (to, gesture);
    } else {
      _apply(to, gesture);
    }
  }

  void _apply(TutorMood to, TutorGesture? gesture) {
    if (gesture != null) _gestures.add(gesture);
    mood = to;
    _next = Timer(dwell, () {
      if (_waiting case (final mood, final gesture)) {
        _waiting = null;
        _apply(mood, gesture);
      }
    });
    notifyListeners();
  }

  @override
  void dispose() {
    _settle?.cancel();
    _next?.cancel();
    unawaited(_gestures.close());
    super.dispose();
  }
}
