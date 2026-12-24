import '../course/allowance.dart';
import '../course/probe_audio.dart';
import '../data/api_client.dart';
import '../data/doc_store.dart';
import '../data/outbox.dart';
import '../learner/learner_profile.dart';
import '../live/call_request.dart';
import '../numbers/note.dart';
import '../places/place.dart';
import '../tutors/tutor.dart';

/// The app as the pages of the features see it (`PlaceHost`), for the learner
/// signed in now. The gate makes a new one each time it builds.
class GateHost implements PlaceHost {
  const GateHost({
    required this.features,
    required this.level,
    required this.tutor,
    required this.fromCard,
    required this.allowance,
    required this.now,
    required this.api,
    required this.guard,
    required this.docs,
    required this.outbox,
    required this.recorder,
    required this.player,
    required this.onOpen,
    required this.onTopic,
    required this.onGrammar,
    required this.onCall,
  });

  /// The features that are on for this learner.
  final Set<String> features;

  final void Function(String place, String? item) onOpen;
  final void Function(String id) onTopic, onGrammar;
  final void Function(CallRequest request) onCall;

  @override
  final CefrLevel? level;
  @override
  final Tutor tutor;
  @override
  final bool fromCard;
  @override
  final LiveAllowance? allowance;
  @override
  final DateTime now;
  @override
  final ApiClient api;
  @override
  final bool Function() guard;
  @override
  final DocStore? docs;
  @override
  final Outbox? outbox;
  @override
  final TakeRecorder Function()? recorder;
  @override
  final TakePlayer Function()? player;

  @override
  bool on(String feature) => features.contains(feature);

  @override
  bool get help => level == CefrLevel.a0 || level == CefrLevel.a1;

  @override
  void open(String place, {String? item}) => onOpen(place, item);

  @override
  void openTopic(String id) => onTopic(id);

  @override
  void openGrammar(String rule) => onGrammar(rule);

  @override
  void call(CallRequest request) => onCall(request);

  @override
  void note(String event, [Map<String, Object> more = const {}]) =>
      noteEvent(this, event, more);
}
