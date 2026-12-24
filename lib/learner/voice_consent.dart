import 'package:flutter/foundation.dart';

/// What the learner said to their voice going to OpenAI in a conversation
/// (the backend's `preferences.voice_consent`): the app asks before the first
/// one and starts none without a yes, and the settings can take it back.
@immutable
class VoiceConsent {
  const VoiceConsent({required this.given, required this.version});

  /// The wording the app asks with now. When more goes there, or goes to
  /// someone else, the wording changes with this number, and everyone is
  /// asked again. (2: Sprechi keeps text, never the voice; 3: from 16 years
  /// on.)
  static const current = 3;

  final bool given;

  /// The wording they said it to.
  final int version;

  /// Conversations may start.
  bool get allows => given && version >= current;

  /// As a preference's value, said now.
  static Map<String, Object?> said({required bool given}) => {
    'given': given,
    'version': current,
  };

  /// From a preference's value; null: not asked yet.
  static VoiceConsent? read(Object? value) => switch (value) {
    {'given': final bool given, 'version': final int version} => VoiceConsent(
      given: given,
      version: version,
    ),
    _ => null,
  };

  /// From a `/v1/me` answer, or a change to it.
  static VoiceConsent? of(Map<String, Object?>? me) => switch (me) {
    {'preferences': {'voice_consent': final value}} => read(value),
    _ => null,
  };
}
