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
  nod('Nod', OrbState.idle, TutorMood.neutral, gestures: [TutorGesture.nod]),
  browFlash(
    'Brow flash',
    OrbState.idle,
    TutorMood.neutral,
    gestures: [TutorGesture.browFlash],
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
  );

  const TutorExpression(
    this.label,
    this.orb,
    this.mood, {
    this.gestures = const [],
    this.lipSync = LipSyncDemo.none,
  });

  final String label;

  final OrbState orb;

  final TutorMood mood;

  final List<TutorGesture> gestures;

  /// Made-up lip-sync input for this step (Phase 3).
  final LipSyncDemo lipSync;

  bool get talking => orb == OrbState.speaking;

  TutorExpression get next => values[(index + 1) % values.length];
}
