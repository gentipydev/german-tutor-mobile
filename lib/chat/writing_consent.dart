import '../data/api_client.dart';
import '../data/learner_repository.dart';
import '../data/outbox.dart';
import '../places/place.dart';

/// What the learner said to their messages going to OpenAI (the backend's
/// `preferences.writing_consent`): a yes of its own beside the one for the
/// voice. The page asks before the first message and sends none without it,
/// and the settings can take it back.
abstract final class WritingConsent {
  /// The wording the page asks with now (`ChatWords.goes`). When it changes,
  /// this number does, and everyone is asked again. (1: the messages alone;
  /// 2: the exam letters, too.)
  static const current = 2;

  static const preference = 'writing_consent';

  /// What was said on this phone, until the profile has it.
  static const key = 'chat.consent';

  /// Whether they agreed; null: not asked yet (or to other words).
  ///
  /// A no said on this phone holds until a yes is said on it. A yes holds
  /// until the profile, read later than it was said, has a no (said on
  /// another phone).
  static bool? of(PlaceHost host) {
    final here = host.docs?.peek(key);
    final said = _read(here?.json);
    final me = host.docs?.peek(LearnerRepository.meKey);
    final theirs = switch (me?.json['preferences']) {
      {preference: final Object? value} => _read(value),
      _ => null,
    };
    if (said == null) return theirs;
    if (said && theirs == false && me!.at.isAfter(here!.at)) return false;
    return said;
  }

  static bool? _read(Object? value) => switch (value) {
    {'given': final bool given, 'version': final int version}
        when version >= current || !given =>
      given,
    _ => null,
  };

  /// Keeps what they say, on the phone at once and in their profile.
  static Future<void> say(PlaceHost host, {required bool given}) async {
    final said = {'given': given, 'version': current};
    final body = {
      'preferences': {preference: said},
    };
    await host.docs?.write(key, said);
    try {
      if (host.outbox case final outbox?) {
        await outbox.add(
          kind: OpKind.mePatch,
          method: 'PATCH',
          path: LearnerRepository.mePath,
          body: body,
        );
      } else {
        await host.api.send(
          'PATCH',
          LearnerRepository.mePath,
          body: body,
          guard: host.guard,
        );
      }
    } on ApiException {
      // (The phone has it; the page asks once more after a new start.)
    }
  }
}
