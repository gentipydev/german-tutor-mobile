import '../widgets/tutor_character.dart';
import 'lip_sync_demo.dart';
import '../widgets/tutor_orb.dart';

enum TutorExpression {
  neutral('Neutral', OrbState.idle, TutorMood.neutral),
  attentive(
    'Attentive',
    OrbState.listening,
    TutorMood.attentive,
    gestures: [TutorGesture.nod],
  ),
  thinking('Thinking', OrbState.thinking, TutorMood.thinking),
  encouraging('Encouraging', OrbState.speaking, TutorMood.encouraging),
  reassuring(
    'Reassuring',
    OrbState.speaking,
    TutorMood.reassuring,
    gestures: [TutorGesture.nod],
  ),
  asking(
    'Asking',
    OrbState.idle,
    TutorMood.asking,
    gestures: [TutorGesture.tilt],
  ),
  proud('Proud', OrbState.idle, TutorMood.proud),
  welcome('Welcome (after sign-in)', OrbState.idle, TutorMood.welcome),
  nod('Nod', OrbState.idle, TutorMood.neutral, gestures: [TutorGesture.nod]),
  browFlash(
    'Brow flash',
    OrbState.idle,
    TutorMood.neutral,
    gestures: [TutorGesture.browFlash],
  ),
  blink(
    'Blink',
    OrbState.idle,
    TutorMood.neutral,
    gestures: [TutorGesture.blink],
  ),
  wink('Wink', OrbState.idle, TutorMood.neutral, gestures: [TutorGesture.wink]),
  doubleBlink(
    'Double blink',
    OrbState.idle,
    TutorMood.neutral,
    gestures: [TutorGesture.doubleBlink],
  ),
  bounce(
    'Bounce',
    OrbState.idle,
    TutorMood.neutral,
    gestures: [TutorGesture.bounce],
  ),
  tilt('Tilt', OrbState.idle, TutorMood.neutral, gestures: [TutorGesture.tilt]),
  lookAround(
    'Look around',
    OrbState.idle,
    TutorMood.neutral,
    look: LookDemo.glances,
  ),
  lookToward(
    'Look at this',
    OrbState.listening,
    TutorMood.attentive,
    look: LookDemo.present,
  ),
  lookDown('Look down', OrbState.idle, TutorMood.neutral, look: LookDemo.down),
  followTouch(
    'Follow touch / tilt',
    OrbState.idle,
    TutorMood.neutral,
    look: LookDemo.touch,
  );

  const TutorExpression(
    this.label,
    this.orb,
    this.mood, {
    this.gestures = const [],
    this.look = LookDemo.none,
  });

  final String label;

  final OrbState orb;

  final TutorMood mood;

  final List<TutorGesture> gestures;

  /// Made-up lip-sync input for this step (Phase 3). The lip-sync steps were
  /// taken off the list on 2026-12-04, so none drives the mouth now; the
  /// screen's lip-sync demo stays in place for them.
  LipSyncDemo get lipSync => LipSyncDemo.none;

  /// What turns the head in this step (Phase 5).
  final LookDemo look;

  bool get talking => orb == OrbState.speaking;

  TutorExpression get next => values[(index + 1) % values.length];
}

/// What a demo step feeds the head turn (Phase 5).
enum LookDemo {
  /// Facing forward: the steps from before Phase 5 look exactly as they did.
  none,

  /// Idle glances, as in the app's resting state.
  glances,

  /// "Look at this": a word card pops up in a corner and the tutor presents
  /// it (brow lift, eyes first, head nudge, hold, eyes back first), as the
  /// lesson will for new cards.
  present,

  /// Looks down at something below the face, as at the sign-in buttons
  /// (eyes first, the lids following, the head dipping after), holds it,
  /// then comes back.
  down,

  /// Follows taps and drags on the face, and the device's tilt.
  touch,
}
