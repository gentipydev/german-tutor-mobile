import '../cheatsheet/cheat_sheet_items.dart';
import '../live/call_request.dart';

/// What a feature brings to a conversation with a script of its own
/// ([CallRequest.play]). The call page asks it, and knows nothing else of the
/// feature. (`Place.guide`)
abstract class PlayGuide {
  const PlayGuide();

  /// First on the Spickzettel, also for a learner who has it switched off.
  /// [scene]: what the backend has sent for this call (`call.scene`); null:
  /// nothing (yet).
  List<CheatSheetItem> sheet(
    CallRequest request,
    Map<String, dynamic>? scene,
  ) => const [];

  /// What stands under the orb while the call runs, in German, two short lines at
  /// the most (the orb keeps its place); null: nothing.
  String? line(Map<String, dynamic>? scene) => null;

  /// The backend doesn't have what the call is about ([CallRequest.item]), and
  /// refused it. Sent there again, this call can be tried once more; null: it
  /// couldn't be sent.
  Future<CallRequest?> sendAgain(CallRequest request);

  /// What the page says when that didn't help either.
  ({String de, String en}) get notThere;

  /// The call is over. [call]: its id (`GET /v1/me/calls/{id}`).
  void ended(CallRequest request, String call) {}
}
