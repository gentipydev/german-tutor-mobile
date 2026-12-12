import '../widgets/tutor_lip_sync.dart';

/// One change of mouth shape: [TutorViseme] from this many ms into a clip,
/// where the sound itself starts. The player adds its own lead.
typedef VisemeKey = (int ms, TutorViseme viseme);

/// Hand-timed mouth shapes for a recording whose words are known, so the
/// mouth doesn't have to be guessed from the sound. Each shape lasts until
/// the next key; before the first, the mood's own mouth shows
/// ([TutorViseme.rest]).
///
/// How far the mouth opens still comes from the voice's loudness.
class VisemeTrack {
  const VisemeTrack(this.keys);

  /// In time order.
  final List<VisemeKey> keys;

  /// This track followed by [next], a take spliced in [at] ms into this
  /// one's clip: [next]'s keys move by [at].
  VisemeTrack then(VisemeTrack next, {required int at}) {
    assert(
      keys.isEmpty ||
          next.keys.isEmpty ||
          next.keys.first.$1 + at > keys.last.$1,
      'The spliced take must start after this track ends.',
    );
    return VisemeTrack([
      ...keys,
      for (final (ms, viseme) in next.keys) (ms + at, viseme),
    ]);
  }

  /// The shape at [t] into the clip.
  TutorViseme at(Duration t) {
    final ms = t.inMicroseconds / 1000;
    var shape = TutorViseme.rest;
    for (final (at, viseme) in keys) {
      if (at > ms) break;
      shape = viseme;
    }
    return shape;
  }
}
