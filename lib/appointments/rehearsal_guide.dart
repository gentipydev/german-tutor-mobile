import '../cheatsheet/cheat_sheet_items.dart';
import '../course/minutes_reminder.dart';
import '../live/call_request.dart';
import '../places/place.dart';
import '../places/play_guide.dart';
import 'appointment_desk.dart';
import 'appointments_words.dart';

/// The rehearsal of an appointment, around its call: whom the learner plays and
/// what they want to say stand on the Spickzettel, an appointment the backend
/// hasn't got is sent there again, and how it went is asked for afterwards.
class RehearsalGuide extends PlayGuide {
  const RehearsalGuide(this.host, this.alerts);

  final PlaceHost host;
  final AppointmentAlerts Function() alerts;

  static Said _said(Both both) => Said(both.de, both.en);

  /// The three sentences in the slow round alone (and with a backend that knows
  /// no rounds); the made-up person in each.
  @override
  List<CheatSheetItem> sheet(
    CallRequest request,
    Map<String, dynamic>? scene,
  ) => [
    if ((request.round ?? 1) == 1 && request.phrases.isNotEmpty)
      SentencesItem(
        name: _said(AppointmentWords.theSentences),
        lines: [for (final p in request.phrases) _said(p)],
        back: _said(AppointmentWords.others),
      ),
    if (_factsOf(scene) case final facts when facts.isNotEmpty)
      PartItem(
        name: _said(AppointmentWords.part),
        facts: facts,
        back: _said(AppointmentWords.allMadeUp),
      ),
  ];

  /// Who they are, and what they are asked for first: to be read off without
  /// opening anything.
  @override
  String? line(Map<String, dynamic>? scene) {
    final name = _nameOf(scene);
    if (name == null) return null;
    final person = _person(scene)!;
    // (Two lines are all there is room for. The address has one of its own, or
    // the postcode is torn from its town.)
    return [
      [
        AppointmentWords.role(name),
        if (person['born'] case final String day) day,
      ].join(' · '),
      if (person['file'] case final String number)
        '${AppointmentWords.file.de} $number'
      else if (person['address'] case final String address)
        address,
    ].join('\n');
  }

  static Map<String, dynamic>? _person(Map<String, dynamic>? scene) =>
      switch (scene?['person']) {
        final Map<String, dynamic> person => person,
        _ => null,
      };

  static String? _nameOf(Map<String, dynamic>? scene) =>
      switch (_person(scene)) {
        {'first': final String first, 'family': final String family} =>
          '$first $family',
        _ => null,
      };

  static List<(String, Said)> _factsOf(Map<String, dynamic>? scene) {
    final person = _person(scene);
    if (person == null) return const [];
    return [
      if (_nameOf(scene) case final name?) (name, _said(AppointmentWords.name)),
      for (final (key, what) in const [
        ('born', AppointmentWords.born),
        ('address', AppointmentWords.address),
        ('phone', AppointmentWords.phone),
        ('file', AppointmentWords.file),
      ])
        if (person[key] case final String fact) (fact, _said(what)),
      if (person case {'child': final String child, 'child_age': final int age})
        (AppointmentWords.childOf(child, age), _said(AppointmentWords.child)),
    ];
  }

  @override
  Future<CallRequest?> sendAgain(CallRequest request) async {
    final id = request.item;
    if (id == null) return null;
    final desk = AppointmentDesk(host: () => host, alerts: alerts());
    final sent = await desk.sendAgain(id);
    desk.dispose();
    return sent == null
        ? null
        : CallRequest(
            play: request.play,
            item: id,
            round: request.round,
            title: request.title,
            phrases: sent.phrases,
          );
  }

  @override
  Both get notThere => AppointmentWords.notThere;

  @override
  void ended(CallRequest request, String call) =>
      AppointmentDesk.rehearsed(host, alerts(), request, call);
}
