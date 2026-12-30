import 'package:flutter/semantics.dart';

import '../widgets/spoken_language.dart';

/// What the page itself says during a call, in the learner's place, and only
/// what the orb can't: that they may simply speak, that nobody hears them, or
/// that the tutor isn't there (yet). Whose turn it is, the orb shows.
class CallLine {
  const CallLine(this.de, this.en, {this.aloud = false});

  /// In German, and what it means (A0–A1).
  final String de, en;

  /// A screen reader says it by itself: the learner hears nothing else then.
  final bool aloud;

  static CallLine coming(String tutor) => CallLine(
    '$tutor kommt gleich …',
    '$tutor will be here in a moment …',
    aloud: true,
  );

  /// The server has to wake up first.
  static const takesLong = CallLine(
    'Es dauert noch etwas, höchstens eine Minute.',
    'It may take up to a minute.',
    aloud: true,
  );
  static const again = CallLine(
    'Verbinde neu …',
    'Reconnecting …',
    aloud: true,
  );
  static const muted = CallLine(
    'Dein Mikro ist aus. Tippe auf den Kreis.',
    'Your microphone is off. Tap the circle.',
    aloud: true,
  );
  static const yourTurn = CallLine(
    'Du bist dran. Sprich einfach.',
    'It’s your turn. Just speak.',
  );

  /// What a screen reader says of the orb, where its own words are English.
  static CallLine speaks(String tutor) => CallLine(
    '$tutor spricht. Tippen, um zu unterbrechen',
    '$tutor is speaking. Tap to interrupt',
  );
  static CallLine thinks(String tutor) =>
      CallLine('$tutor denkt nach', '$tutor is thinking');
  static const listens = CallLine('Du bist dran', 'It’s your turn');

  /// For a screen reader; [help]: with its English.
  AttributedString spoken({required bool help}) =>
      help ? german(de) + english('. $en') : german(de);

  @override
  bool operator ==(Object other) =>
      other is CallLine &&
      other.de == de &&
      other.en == en &&
      other.aloud == aloud;

  @override
  int get hashCode => Object.hash(de, en, aloud);
}
