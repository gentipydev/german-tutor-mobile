import 'dart:async';

import 'package:flutter/foundation.dart';

import '../course/minutes_reminder.dart';
import '../course/notice_rule.dart';
import '../data/api_client.dart';
import '../places/place.dart';
import 'appointment.dart';
import 'appointments_words.dart';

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
/// [bring] sends it along again before a rehearsal.
class AppointmentDesk extends ChangeNotifier {
  AppointmentDesk({required this.host, required this.alerts}) {
    places = OfficePlace.listFrom(_kept(placesKey));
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
  static const _path = '/v1/appointments';

  /// How long after its day the backend knows of one, and so this phone.
  static const _known = Duration(days: 14);

  /// A wording takes the model some seconds (the backend waits for it 12).
  static const _writing = Duration(seconds: 20);
  static const _bringing = Duration(seconds: 6);

  /// The places and the kinds of letters.
  late List<OfficePlace> places;

  /// The earliest first.
  late List<Appointment> all;

  /// The places couldn't be read, and none are kept.
  bool failed = false;
  bool _gone = false;

  Map<String, dynamic>? _kept(String key) => host().docs?.peek(key)?.json;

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

  Future<void> load() async {
    await Future.wait([_loadPlaces(), _loadMine()]);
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
    await _setAlert();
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
    await _setAlert();
  }

  /// Before the rehearsal of [a]: the backend gets what only this phone has
  /// (its wording, or all of it). The conversation begins without it, too,
  /// with the place's own sentences. What comes back: [a] as it is rehearsed.
  Future<Appointment> bring(Appointment a) async {
    if (!a.waiting && (!a.personal || a.kept)) return a;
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
      debugPrint('Appointments: rehearsed as it is: ${e.kind.name}');
      return a;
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
    await _setAlert();
    return true;
  }

  /// Kept on the phone: the appointments there are, and what was written about
  /// these alone.
  Future<void> _keep() async {
    final docs = host().docs;
    if (docs == null) return;
    await docs.write(mineKey, {
      'appointments': [for (final a in all) a.toJson()],
    });
    final matters = _kept(mattersKey);
    if (matters == null) return;
    final theirs = {
      for (final a in all)
        if (matters[a.id] case final String matter) a.id: matter,
    };
    if (theirs.length != matters.length) await docs.write(mattersKey, theirs);
  }

  /// One notification asks how it was, after the first appointment he hasn't
  /// asked about; none when there is none.
  Future<void> _setAlert() async {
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
    super.dispose();
  }
}
