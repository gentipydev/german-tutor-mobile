import '../widgets/tutor_character.dart';
import 'lip_sync_demo.dart';
import '../widgets/tutor_orb.dart';

enum TutorExpression {
  neutral('Neutral', OrbState.idle, TutorMood.neutral),
  speaking('Speaking', OrbState.speaking, TutorMood.neutral),
  attentive(
    'Attentive',
    OrbState.listening,
    TutorMood.attentive,
    gestures: [TutorGesture.nod],
  ),
  thinking('Thinking', OrbState.thinking, TutorMood.thinking),
  explaining(
    'Explaining',
    OrbState.speaking,
    TutorMood.explaining,
    gestures: [TutorGesture.browFlash],
  ),
  happy('Happy', OrbState.idle, TutorMood.happy, gestures: [TutorGesture.nod]),
  happySpeaking('Happy while speaking', OrbState.speaking, TutorMood.happy),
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
  delighted(
    'Delighted',
    OrbState.idle,
    TutorMood.delighted,
    gestures: [TutorGesture.bounce],
  ),
  amused('Amused', OrbState.idle, TutorMood.amused),
  proud('Proud', OrbState.idle, TutorMood.proud),
  greeting('Greeting', OrbState.idle, TutorMood.greeting),

  /// The sign-in screen's first meeting (the screen adds the looking around
  /// before it): brow flash, the smile grows, "Hal-lo!", a slow settle.
  hello('Hello (first meeting)', OrbState.idle, TutorMood.hello),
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
  loudness(
    'Lip-sync (loudness)',
    OrbState.speaking,
    TutorMood.neutral,
    lipSync: LipSyncDemo.loudness,
  ),
  audioClip(
    'Lip-sync (real voice)',
    OrbState.speaking,
    TutorMood.neutral,
    lipSync: LipSyncDemo.audio,
  ),
  visemes(
    'Mouth shapes',
    OrbState.speaking,
    TutorMood.neutral,
    lipSync: LipSyncDemo.visemes,
  ),
  roundedMouth(
    'Rounded mouth (ü/ö)',
    OrbState.idle,
    TutorMood.neutral,
    lipSync: LipSyncDemo.roundHold,
  ),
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
  ),
  newMouthShapes(
    'New mouth shapes',
    OrbState.speaking,
    TutorMood.neutral,
    lipSync: LipSyncDemo.newVisemes,
  ),

  // Last, so the steps before it keep their places.
  flare(
    'Nostril flare',
    OrbState.idle,
    TutorMood.neutral,
    gestures: [TutorGesture.flare],
  );

  const TutorExpression(
    this.label,
    this.orb,
    this.mood, {
    this.gestures = const [],
    this.lipSync = LipSyncDemo.none,
    this.look = LookDemo.none,
  });

  final String label;

  final OrbState orb;

  final TutorMood mood;

  final List<TutorGesture> gestures;

  /// Made-up lip-sync input for this step (Phase 3).
  final LipSyncDemo lipSync;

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
