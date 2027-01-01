import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../course/allowance.dart';
import '../course/minutes_reminder.dart';
import '../course/notice_rule.dart';
import '../data/api_client.dart';
import '../live/call_request.dart';
import '../places/place.dart';
import 'appointment.dart';
import 'appointments_words.dart';
import 'evening_before.dart';
import 'papers.dart';
import 'practised.dart';

/// How saving an appointment went.
enum Saved {
  /// The backend has it.
  yes,

  /// No connection: it is on the phone, and goes to the backend by itself.
  later,

  /// The backend refused it: that day can't be one.
  badDate,

  /// It didn't work, and nothing has changed.
  no,
}

/// The learner's appointments as the page has them: the phone's copy at once,
/// the backend's behind it. The three sentences are on the phone, so they are
/// there without a connection too.
///
/// What the learner wrote about an appointment is kept here alone, under
/// [mattersKey]: the backend words the rehearsal with it and forgets it. Where
/// the wording itself is private (the doctor), it is only on this phone, too:
/// [bring] sends it along again before a rehearsal. What they take along
/// ([papersOf]) never leaves the phone.
class AppointmentDesk extends ChangeNotifier {
  AppointmentDesk({required this.host, required this.alerts}) {
    places = OfficePlace.listFrom(_kept(placesKey));
    rounds = _roundsIn(_kept(placesKey));
    day = DayWords.from(_kept(placesKey));
    final now = host().now;
    all = [
      for (final a in Appointment.listFrom(_kept(mineKey)))
        if (now.isBefore(a.at.add(_known))) a,
    ];
  }

  /// The app around the page, as it is now.
  final PlaceHost Function() host;
  final AppointmentAlerts alerts;

  static const mineKey = 'appointments.mine';
  static const placesKey = 'appointments.places';
  static const mattersKey = 'appointments.matters';
  static const practisedKey = 'appointments.practised';
  static const papersKey = 'appointments.papers';
  static const quietKey = 'appointments.quiet';
  static const _path = '/v1/appointments';

  /// How long after its day the backend knows of one, and so this phone.
  static const _known = Duration(days: 14);

  /// A wording takes the model some seconds (the backend waits for it 12).
  static const _writing = Duration(seconds: 20);
  static const _bringing = Duration(seconds: 6);

  /// The backend writes how a call went a moment after its end: asked again after
  /// each of these.
  static const _hearing = [
    Duration(seconds: 2),
    Duration(seconds: 3),
    Duration(seconds: 8),
  ];

  /// The places and the kinds of letters.
  late List<OfficePlace> places;

  /// The earliest first.
  late List<Appointment> all;

  /// How many rounds a rehearsal has; 0: this backend knows none.
  late int rounds;

  /// What helps on the day itself.
  late DayWords day;

  /// The places couldn't be read, and none are kept.
  bool failed = false;
  bool _gone = false;
  Timer? _hears;

  Map<String, dynamic>? _kept(String key) => host().docs?.peek(key)?.json;

  static int _roundsIn(Map<String, dynamic>? json) => switch (json?['rounds']) {
    final int n => math.min(n, AppointmentWords.rounds.length),
    _ => 0,
  };

  OfficePlace? placeOf(String id) =>
      places.where((p) => p.id == id).firstOrNull;

  /// Those still to come, the earliest first: at most one appointment and one
  /// call about a letter.
  List<Appointment> get coming => [
    for (final a in all)
      if (!a.overBy(host().now)) a,
  ];

  /// The last one that is over, while the tutor hasn't asked about it.
  Appointment? get over =>
      all.where((a) => a.overBy(host().now) && !a.asked).lastOrNull;

  /// What they wrote about [id]; empty: nothing.
  String matterOf(String id) => _kept(mattersKey)?[id] as String? ?? '';

  /// What they take along to [id].
  Papers papersOf(String id) =>
      _papers[id] ??= Papers.fromJson(_kept(papersKey)?[id]);
  final _papers = <String, Papers>{};

  Future<void> keepPapers(String id, Papers papers) async {
    _papers[id] = papers;
    _tell();
    await host().docs?.write(papersKey, {
      ...?_kept(papersKey),
      id: papers.toJson(),
    });
  }

  /// When the reminder of [a] comes; null: that evening has begun.
  DateTime? remindsAt(Appointment a) => EveningBefore.of(a.at, now: host().now);

  /// Whether it is wanted: until they switch it off, for this one alone.
  bool wantsReminder(Appointment a) =>
      _wanted[a.id] ?? _kept(quietKey)?[a.id] != true;
  final _wanted = <String, bool>{};

  /// Whether the phone lets the app notify: no page promises a reminder while it
  /// doesn't.
  bool mayNotify = true;

  Future<void> setReminder(Appointment a, {required bool on}) async {
    _wanted[a.id] = on;
    _tell();
    await host().docs?.write(quietKey, {
      ...?_kept(quietKey)?..remove(a.id),
      if (!on) a.id: true,
    });
    if (on && !mayNotify) await alerts.ask();
    await _remind();
  }

  /// The reminders on the evening before, of those still to come: set anew
  /// whenever something has changed, and by the clock the phone has now.
  Future<void> _remind() async {
    final h = host();
    mayNotify = await alerts.mayNotify();
    await alerts.remind([
      for (final a in coming)
        if (remindsAt(a) case final at? when wantsReminder(a))
          EveningReminder(
            item: a.id,
            call: a.letter,
            at: at,
            title: h.tutor.name,
            body: AppointmentWords.evening(help: h.help, letter: a.letter),
          ),
    ]);
    _tell();
  }

  /// The app is there again, perhaps in another time zone, or it may notify now:
  /// what waits on the phone is set by the clock it has now.
  static Future<void> appIsBack(
    PlaceHost host,
    AppointmentAlerts alerts,
  ) async {
    final desk = AppointmentDesk(host: () => host, alerts: alerts);
    if (desk.coming.isNotEmpty) await desk.setAlerts();
    desk.dispose();
  }

  /// What has worked so far with the sentences [a] has now.
  Practised practised(Appointment a) => _practised(a.id, a.phrases);

  Practised _practised(String id, List<Both> phrases) {
    final said = [for (final p in phrases) p.de];
    final kept = Practised.fromJson(_kept(practisedKey)?[id]);
    return kept != null && listEquals(kept.said, said)
        ? kept
        : Practised(said: said);
  }

  Future<void> load() async {
    await Future.wait([_loadPlaces(), _loadMine(), _hear()]);
  }

  /// The rehearsal [request] is over, and the page isn't there: how it went is
  /// asked for, so that it is on the page when that opens again. [call]: its id.
  static Future<void> rehearsed(
    PlaceHost host,
    AppointmentAlerts alerts,
    CallRequest request,
    String call,
  ) async {
    final id = request.item;
    if (id == null) return;
    final desk = AppointmentDesk(host: () => host, alerts: alerts);
    await desk._keepPractised(
      id,
      desk._practised(id, request.phrases).waitingFor(call),
    );
    await desk._hear();
  }

  /// How the rehearsals went that the phone hasn't heard of yet.
  Future<void> _hear([int asked = 0]) async {
    final h = host();
    var still = false;
    for (final id in [...?_kept(practisedKey)?.keys]) {
      final calls = Practised.fromJson(_kept(practisedKey)?[id])?.calls;
      for (final call in calls ?? const <String>[]) {
        MissionResult? result;
        try {
          final answer = await h.api.get('/v1/me/calls/$call', guard: h.guard);
          final record = CallRecord.fromJson(answer.json);
          if (record != null && !record.ended) {
            still = true;
            continue;
          }
          result = record?.mission;
        } on ApiException catch (e) {
          if (e.kind != ApiFailure.notFound) {
            still = true;
            continue;
          }
        }
        if (Practised.fromJson(_kept(practisedKey)?[id]) case final now?) {
          await _keepPractised(id, now.heard(call, result));
        }
      }
    }
    _tell();
    if (still && asked < _hearing.length && !_gone) {
      _hears = Timer(_hearing[asked], () => unawaited(_hear(asked + 1)));
    }
  }

  Future<void> _keepPractised(String id, Practised practised) async {
    await host().docs?.write(practisedKey, {
      ...?_kept(practisedKey),
      id: practised.toJson(),
    });
  }

  /// One was deleted elsewhere (the settings' list of what the tutor knows):
  /// the phone's copy goes, too, and with it its line in Heute and the
  /// notification that would ask how it was.
  static Future<void> readAnew(PlaceHost host, AppointmentAlerts alerts) async {
    final desk = AppointmentDesk(host: () => host, alerts: alerts);
    await desk._loadMine();
    desk.dispose();
  }

  Future<void> _loadPlaces() async {
    final h = host();
    try {
      final kept = h.docs?.peek(placesKey);
      final answer = await h.api.get(
        '$_path/situations',
        etag: places.isEmpty ? null : kept?.etag,
        guard: h.guard,
      );
      final json = answer.json;
      if (json == null) return;
      final read = OfficePlace.listFrom(json);
      if (read.isEmpty) return;
      places = read;
      rounds = _roundsIn(json);
      day = DayWords.from(json);
      failed = false;
      await h.docs?.write(placesKey, json, etag: answer.etag);
    } on ApiException {
      failed = places.isEmpty;
    }
    _tell();
  }

  Future<void> _loadMine() async {
    final h = host();
    try {
      final answer = await h.api.get(_path, guard: h.guard);
      final theirs = Appointment.listFrom(answer.json);
      all = [
        for (final a in theirs)
          switch (_here(a.id)) {
            // The backend has forgotten the private wording: this phone hasn't.
            final here?
                when here.personal && !a.personal && here.place == a.place =>
              a.worded(here),
            _ => a,
          },
        // On its way there.
        for (final a in all)
          if (a.waiting && !theirs.any((t) => t.id == a.id)) a,
      ]..sort((a, b) => a.at.compareTo(b.at));
      await _keep();
      _tell();
    } on ApiException {
      // The phone's copy stays.
    }
    await setAlerts();
  }

  Appointment? _here(String id) => all.where((a) => a.id == id).firstOrNull;

  /// Makes an appointment, or changes the one with this [id]. [matter]: what
  /// it is about, in the learner's words; empty: the place's own sentences.
  Future<Saved> save({
    String? id,
    required OfficePlace place,
    required DateTime at,
    required bool dayOnly,
    required String matter,
  }) async {
    final h = host();
    final draft = Appointment.here(
      id: id ?? Appointment.newId(),
      place: place,
      at: at,
      dayOnly: dayOnly,
      matter: matter,
    );
    final before = _here(draft.id);
    final same =
        before != null &&
        before.place == place.id &&
        !before.waiting &&
        matterOf(draft.id) == matter;
    // Only moved: its sentences stay, and nobody has to write new ones.
    final body = same
        ? draft
              .worded(before)
              .request(
                matter: before.personal && !before.kept ? matter : null,
                wording: before.personal && !before.kept,
              )
        : draft.request(matter: matter.isEmpty ? null : matter);
    final path = '$_path/${draft.id}';
    var how = Saved.yes;
    Appointment made;
    try {
      final answer = await h.api.send(
        'PUT',
        path,
        body: body,
        timeout: _writing,
        guard: h.guard,
      );
      made = Appointment.fromJson(answer.json!);
    } on ApiException catch (e) {
      if (e.statusCode == 422) return Saved.badDate;
      final outbox = h.outbox;
      if (!e.retryable || outbox == null) return Saved.no;
      try {
        await outbox.add(
          kind: 'appointments',
          method: 'PUT',
          path: path,
          body: body,
        );
      } on ApiException {
        return Saved.no;
      }
      made = same ? draft.worded(before) : draft;
      how = Saved.later;
    }
    final now = h.now;
    all = [
      // One of its sort is to come at a time; one that is over stays until he
      // has asked.
      for (final a in all)
        if (a.id != made.id && (a.overBy(now) || a.letter != made.letter)) a,
      made,
    ]..sort((a, b) => a.at.compareTo(b.at));
    await h.docs?.write(mattersKey, {
      ...?_kept(mattersKey)?..remove(made.id),
      if (matter.isNotEmpty) made.id: matter,
    });
    await _keep();
    _tell();
    // (Not waited for: the page shows the sentences, and the phone's own
    // question comes in front of them.)
    unawaited(_notify(ask: !made.overBy(now)));
    return how;
  }

  Future<void> _notify({required bool ask}) async {
    if (ask) await alerts.ask();
    await setAlerts();
  }

  /// Before the rehearsal of [a]: the backend gets what only this phone has
  /// (its wording, or all of it). What comes back: [a] as it is rehearsed.
  Future<Appointment> bring(Appointment a) async =>
      a.waiting || (a.personal && !a.kept) ? await _send(a) ?? a : a;

  /// The backend hasn't got the appointment [id], and refused its rehearsal: it
  /// is sent there again, whole. Null: it couldn't be.
  Future<Appointment?> sendAgain(String id) async => switch (_here(id)) {
    final here? => await _send(here),
    null => null,
  };

  /// [a] with its wording and what it is about, as this phone has them.
  Future<Appointment?> _send(Appointment a) async {
    final h = host();
    final matter = matterOf(a.id);
    try {
      final answer = await h.api.send(
        'PUT',
        '$_path/${a.id}',
        body: a.request(
          matter: matter.isEmpty ? null : matter,
          wording: a.personal,
        ),
        timeout: a.waiting ? _writing : _bringing,
        guard: h.guard,
      );
      final made = Appointment.fromJson(answer.json!);
      all = [for (final b in all) b.id == made.id ? made : b];
      await _keep();
      _tell();
      return made;
    } on ApiException catch (e) {
      debugPrint('Appointments: not sent: ${e.kind.name}');
      return null;
    }
  }

  /// It goes, here and at the backend; false: it couldn't, and stays.
  Future<bool> delete(Appointment a) async {
    final h = host();
    final path = '$_path/${a.id}';
    try {
      await h.api.send('DELETE', path, guard: h.guard);
    } on ApiException catch (e) {
      if (e.kind != ApiFailure.notFound) {
        final outbox = h.outbox;
        if (!e.retryable || outbox == null) return false;
        try {
          await outbox.add(
            kind: 'appointments',
            method: 'DELETE',
            path: path,
            body: const {},
          );
        } on ApiException {
          return false;
        }
      }
    }
    all = [
      for (final b in all)
        if (b.id != a.id) b,
    ];
    await h.docs?.write(mattersKey, {...?_kept(mattersKey)}..remove(a.id));
    await _keep();
    _tell();
    await setAlerts();
    return true;
  }

  /// Kept on the phone: the appointments there are, and what was written about
  /// these alone, and practised and laid ready for them.
  Future<void> _keep() async {
    final docs = host().docs;
    if (docs == null) return;
    await docs.write(mineKey, {
      'appointments': [for (final a in all) a.toJson()],
    });
    for (final key in [mattersKey, practisedKey, papersKey, quietKey]) {
      final kept = _kept(key);
      if (kept == null) continue;
      final theirs = {for (final a in all) a.id: ?kept[a.id]};
      if (theirs.length != kept.length) await docs.write(key, theirs);
    }
  }

  /// All of the phone's notifications about them.
  Future<void> setAlerts() async {
    await _askAfter();
    await _remind();
  }

  /// One notification asks how it was, after the first appointment he hasn't
  /// asked about; none when there is none.
  Future<void> _askAfter() async {
    final h = host();
    for (final a in all) {
      if (a.asked) continue;
      final at = NoticeRule.held(a.overAt);
      if (!at.isAfter(h.now)) continue;
      return alerts.set(
        at: at,
        from: a.overAt,
        title: h.tutor.name,
        body: AppointmentWords.notice(help: h.help, letter: a.letter),
      );
    }
    await alerts.cancel();
  }

  void _tell() {
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    _hears?.cancel();
    super.dispose();
  }
}
