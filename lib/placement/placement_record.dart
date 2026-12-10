import '../learner/learner_profile.dart';
import 'placement_estimate.dart';

/// How the placement check ended.
enum PlacementStatus {
  /// Every card answered: [PlacementRecord.estimate] is Nico's guess.
  done,

  /// "Lieber nicht" when he offered it.
  declined,

  /// "Beenden" (or Android's back) on the way.
  stopped;

  String get wire => name;
}

/// What the placement check leaves behind, saved with the learner's profile
/// (`preferences.placement` on the backend). It never changes their level
/// (the user's decision, 2026-12-10): the estimate reaches the tutor as a
/// hint, and the answers are kept to calibrate the cards later.
class PlacementRecord {
  const PlacementRecord({
    required this.status,
    required this.self,
    this.estimate,
    this.answers = const [],
  }) : assert(status != PlacementStatus.done || estimate != null);

  /// The record of a check that ran, from its estimate.
  factory PlacementRecord.from(
    PlacementEstimate check, {
    required PlacementStatus status,
  }) => PlacementRecord(
    status: status,
    self: check.self,
    estimate: status == PlacementStatus.done ? check.estimate : null,
    answers: [
      for (final a in check.answers)
        (item: a.item.id, outcome: a.outcome, ms: a.ms),
    ],
  );

  final PlacementStatus status;

  /// The level they gave in onboarding.
  final CefrLevel self;

  /// Nico's estimate, A0 to B2; only when [status] is done.
  final CefrLevel? estimate;

  final List<({String item, PlacementOutcome outcome, int ms})> answers;

  /// The cards and the model it was made with; bumped when they change.
  static const version = 1;

  /// The body of `PATCH /v1/me`: only the check, never the level.
  Map<String, Object> toPatch() => {
    'preferences': {
      'placement': {
        'status': status.wire,
        'self_level': self.wire,
        if (estimate case final level?) 'estimate': level.wire,
        'answers': [
          for (final a in answers)
            {'item': a.item, 'outcome': a.outcome.wire, 'ms': a.ms},
        ],
        'version': version,
      },
    },
  };

  @override
  String toString() =>
      'PlacementRecord(${status.wire}, self ${self.code}, '
      'estimate ${estimate?.code}, ${answers.length} answers)';
}
