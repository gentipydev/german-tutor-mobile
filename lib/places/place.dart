import 'package:flutter/widgets.dart';

import '../course/allowance.dart';
import '../course/probe_audio.dart';
import '../data/api_client.dart';
import '../data/doc_store.dart';
import '../data/outbox.dart';
import '../learner/learner_profile.dart';
import '../live/call_request.dart';
import '../tutors/tutor.dart';
import '../widgets/hub/hub_drawings.dart';
import 'play_guide.dart';

/// A page of a feature's own, and where it can be reached from: the menu,
/// Heute, the settings, another page. The gate shows it; the feature brings
/// one [Place] and nothing else in the app has to know about it.
///
/// While the backend hasn't switched its [id] on for this learner
/// (`features` in `GET /v1/bootstrap`), nothing of it is asked for or shown.
abstract class Place {
  const Place();

  /// Its name, the same as its switch on the backend.
  String get id;

  /// Whether time on its page is practice, for the day's ring.
  bool get isPractice => true;

  /// Its card in the menu; null: none for this learner now.
  PlaceCard? menu(PlaceHost host) => null;

  /// What it would suggest today; null: nothing.
  TodayOffer? today(PlaceHost host) => null;

  /// Its section in the settings (a `SettingsSection`); null: none. [rows]
  /// says which of its rows is open.
  Widget? settings(PlaceHost host, SettingsRows rows) => null;

  /// The app is there (again) with what the phone keeps of this learner: at its
  /// start, and when it comes back to the front. For what a place has set on the
  /// phone for later: the phone's clock may be another one now.
  void appIsBack(PlaceHost host) {}

  /// What it brings to the conversations it has a script for
  /// ([CallRequest.play] with its [id]); null: it has none.
  PlayGuide? guide(PlaceHost host) => null;

  /// The page itself, in a `CoursePageFrame` as the course's own pages are.
  /// [item]: what it opens at (an appointment's id); null: its beginning.
  /// [close]: back to where the learner came from.
  Widget page(PlaceHost host, {String? item, required VoidCallback close});
}

/// A place whose feature isn't built yet: the backend isn't asked for it, so
/// it is off, whatever is switched on there.
abstract class EmptyPlace extends Place {
  const EmptyPlace();

  @override
  Widget page(PlaceHost host, {String? item, required VoidCallback close}) =>
      const SizedBox.shrink();
}

/// A place's card in the menu, German, and in English for A0–A1. A tap grows
/// it into the place's page.
@immutable
class PlaceCard {
  const PlaceCard({
    required this.title,
    required this.titleEn,
    required this.line,
    required this.lineEn,
    required this.drawing,
  });

  final String title, titleEn, line, lineEn;
  final HubDrawing drawing;
}

/// How much a place's suggestion matters today: Heute shows one alone.
enum TodayTurn {
  /// Before everything else: an appointment today or tomorrow.
  first,

  /// After the review and grammar's turn, before the course goes on.
  turn,

  /// When there is nothing else.
  last,
}

/// Something a place suggests for today. A tap opens the place at [item].
@immutable
class TodayOffer {
  const TodayOffer({required this.line, required this.turn, this.item});

  /// What the card says, without du or Sie; in English for A0–A1.
  final ({String de, String en}) line;
  final TodayTurn turn;
  final String? item;
}

/// The settings page's rows: one of them is open at a time, whoever's it is.
/// [row]: a name of the place's own; the page keeps it apart from others'.
abstract interface class SettingsRows {
  /// The row's key: with it the page brings the row into view as it opens.
  Key keyOf(String row);
  bool isOpen(String row);

  /// A tap on [row]: it opens (any other closes), or closes.
  void toggle(String row);

  /// After a choice in [row]: it closes, once the choice has been seen.
  void closeSoon(String row);
}

/// What a place may ask of the app. The gate gives it (`GateHost`), and a
/// fresh one whenever something here has changed: a page reads it as it
/// builds and keeps none. Tests: `test/places/fake_host.dart`.
abstract interface class PlaceHost {
  /// Whether [feature] is on for this learner.
  bool on(String feature);

  CefrLevel? get level;

  /// A0 and A1: English under the German.
  bool get help;

  /// Who teaches them now.
  Tutor get tutor;

  /// The page takes over from its card, which has grown out of the menu: it
  /// starts under that card's colour (`CoursePageFrame.fromCard`).
  bool get fromCard;

  /// The learner's live minutes; null: not limited, or not known.
  LiveAllowance? get allowance;
  DateTime get now;

  /// The backend, as this learner. Every call takes [guard]: once somebody
  /// else is signed in, nothing is sent any more.
  ApiClient get api;
  bool Function() get guard;

  /// What the phone keeps for this learner (encrypted, theirs alone; a key
  /// begins with the feature's name), and the changes on their way to the
  /// backend. Null: the phone's database couldn't be opened, and the page
  /// goes without it.
  DocStore? get docs;
  Outbox? get outbox;

  /// The microphone and the player of the learner's takes; null: the
  /// device's.
  TakeRecorder Function()? get recorder;
  TakePlayer Function()? get player;

  /// Another feature's page (or this one's, at another item); it closes back
  /// to this one. Nothing happens while that feature is off.
  void open(String place, {String? item});

  /// One of the grammar's rules, which closes back to this page; a topic of
  /// Themen, which this page leaves for.
  void openGrammar(String rule);
  void openTopic(String id);

  /// The page closes, and the tutor starts this conversation.
  void call(CallRequest request);

  /// Something happened that we count ("recap.opened"). Its name is in the
  /// list of our events; never the learner's words.
  void note(String event, [Map<String, Object> more = const {}]);
}
