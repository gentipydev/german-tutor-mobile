import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../course/allowance.dart';
import '../course/course_switches.dart';
import '../course/minutes_marks.dart';
import '../course/tutor_calls.dart';
import '../learner/learner_patch.dart';
import '../level/level_offer.dart';
import 'api_client.dart';
import 'app_data.dart';
import 'doc_store.dart';
import 'outbox.dart';

/// The learner's profile (`/v1/me`) on the phone: what the backend last
/// said ([meKey]), with the changes still on their way laid over it as the
/// backend will apply them, so the settings, onboarding's answers, the
/// placement check and the tutor show at once and survive a restart offline.
///
/// - [kept]: the profile as the phone has it, without asking the backend.
/// - [refresh]: one start-up call (`GET /v1/bootstrap`: the profile, the
///   tutor, the content versions), with its ETag; an older backend without
///   it is asked `GET /v1/me`.
/// - [change]: a `PATCH /v1/me` through the outbox (an idempotency key, the
///   time it was made): shown at once; the backend's answer replaces it when
///   it comes (the latest edit wins there).
///
/// Every call names the learner ([user]): the database is made theirs first
/// (AppData.claim), never shown to anyone else.
class LearnerRepository {
  LearnerRepository(this._data);

  final AppData _data;

  static const meKey = 'me';
  static const bootstrapKey = 'bootstrap';
  static const allowanceKey = 'allowance';
  static const minutesKey = 'minutes.local';
  static const callKey = 'call.local';
  static const mePath = '/v1/me';
  static const bootstrapPath = '/v1/bootstrap';
  static const allowancePath = '/v1/me/allowance';
  static const levelOfferPath = '/v1/me/level-offer';
  static String callPath(String id) => '/v1/me/calls/$id';

  /// How long the start-up call and a read of the profile may take.
  static const timeout = Duration(seconds: 5);

  /// Changes waiting, in order (their outbox ids and bodies), for [_for].
  var _pending = <(int, Map<String, Object?>)>[];
  String? _for;
  final _changes = StreamController<void>.broadcast();

  /// The profile as shown changed (an answer came, a change went or was
  /// refused).
  Stream<void> get changes => _changes.stream;

  /// Wired once the database is open: the backend's answer to a change
  /// becomes what the phone keeps.
  void attach(Outbox outbox) {
    outbox.onSent[OpKind.mePatch] = (settled) async {
      final owner = settled.op.owner;
      final answer = settled.answer;
      if (answer != null && answer.isNotEmpty) {
        await _data.docsFor(owner)?.write(meKey, answer);
      }
      // No longer waiting: from here the answer shows it. (Only now that it
      // is kept: until then the phone would show what was before the change.)
      if (_for == owner) {
        _pending = [
          for (final p in _pending)
            if (p.$1 != settled.op.id) p,
        ];
      }
      _changed();
    };
    outbox.changes.listen((_) {
      final owner = _for;
      if (owner != null) unawaited(_loadPending(owner).then((_) => _changed()));
    });
  }

  Future<DocStore> _ready(String user) async {
    final docs = await _data.claim(user);
    if (_for != user) await _loadPending(user);
    return docs;
  }

  Future<void> _loadPending(String user) async {
    if (_data.owner != user) return;
    final ops = await _data.outbox.waiting(user, kind: OpKind.mePatch);
    _pending = [
      for (final o in ops) (o.id, jsonDecode(o.body) as Map<String, Object?>),
    ];
    _for = user;
  }

  /// [user]'s profile as the phone has it now, at once; null if it has
  /// nothing (or the database isn't theirs, or isn't read yet).
  Map<String, dynamic>? peek(String user) {
    final docs = _data.docsFor(user);
    if (docs == null || _for != user) return null;
    return LearnerPatch.withChanges(docs.peek(meKey)?.json, [
      for (final p in _pending) p.$2,
    ]);
  }

  /// Who gets what of the course, as the backend last said with the
  /// start-up call ([refresh]); nobody gets anything until it has (an older
  /// backend never says).
  CourseSwitches switches(String user) => CourseSwitches.fromBootstrap(
    _data.docsFor(user)?.peek(bootstrapKey)?.json,
  );

  /// The newer features that are on for [user], of those this app has
  /// (`AppData.can`), as the backend last said with the start-up call; none
  /// until it has (an older backend never says).
  Set<String> features(String user) {
    final said = _data.docsFor(user)?.peek(bootstrapKey)?.json['features'];
    return {
      if (said is List)
        for (final name in said)
          if (name is String && _data.can.contains(name)) name,
    };
  }

  /// [user]'s live minutes as the backend last said them (the start-up
  /// call's, or a later [refreshAllowance]'s); null while it hasn't (an
  /// older backend never does: no limits are known, and none shown).
  LiveAllowance? allowance(String user) =>
      LiveAllowance.fromJson(_data.docsFor(user)?.peek(allowanceKey)?.json);

  /// What this phone remembers of [user]'s live minutes ([MinutesMarks]):
  /// kept with their other documents, never sent.
  MinutesMarks minutesMarks(String user) =>
      _KeptMinutes(() => _data.docsFor(user));

  /// The call [user] agreed on with their tutor: kept the same way.
  CallMarks callMarks(String user) => _KeptCall(() => _data.docsFor(user));

  /// Asks the backend what is left (after a call); the allowance
  /// as the phone then has it. Never throws: the phone's copy stays.
  Future<LiveAllowance?> refreshAllowance(String user) async {
    try {
      final docs = await _ready(user);
      final answer = await _data.api.get(
        allowancePath,
        timeout: timeout,
        guard: () => _data.currentUser() == user && _data.owner == user,
      );
      final json = answer.json;
      if (LiveAllowance.fromJson(json) != null) {
        await docs.write(allowanceKey, json!);
        _changed();
      }
    } catch (e) {
      debugPrint('LearnerRepository: the allowance stays as kept: $e');
    }
    return allowance(user);
  }

  /// The level the backend suggested last, and to whom: only what it has said
  /// in this run, never one from the phone's copy (the learner may have
  /// answered it on another phone since).
  (String, LevelOffer)? _suggested;

  void _suggest(String user, Object? json) =>
      _suggested = switch (LevelOffer.fromJson(json)) {
        final offer? => (user, offer),
        null => null,
      };

  /// Another level, suggested to [user], as long as it stands: they are still at
  /// the level it speaks of, and haven't answered it.
  LevelOffer? levelOffer(String user) => switch (_suggested) {
    (final whose, final offer)
        when whose == user && offer.standsFor(peek(user)) =>
      offer,
    _ => null,
  };

  /// Asks for it again (after a conversation's review). Never throws.
  Future<void> refreshLevelOffer(String user) async {
    if (!features(user).contains('level')) return;
    try {
      final answer = await _data.api.get(
        levelOfferPath,
        timeout: timeout,
        guard: () => _data.currentUser() == user && _data.owner == user,
      );
      _suggest(user, answer.json?['offer']);
      _changed();
    } catch (e) {
      debugPrint('LearnerRepository: no suggested level read: $e');
    }
  }

  /// One of [user]'s calls (the recap card after a Sprechzeit); null if the
  /// backend can't say (yet). Never throws.
  Future<CallRecord?> call(String user, String id) async {
    try {
      final answer = await _data.api.get(
        callPath(id),
        timeout: timeout,
        guard: () => _data.currentUser() == user,
      );
      return CallRecord.fromJson(answer.json);
    } catch (e) {
      debugPrint('LearnerRepository: call $id not read: $e');
      return null;
    }
  }

  static const nextCallPath = '/v1/me/next-call';

  /// The call [user] agreed on in the conversation that has just ended; null
  /// if there is none, or the backend can't say. Never throws.
  Future<KeptCall?> nextCall(String user) async {
    try {
      final answer = await _data.api.get(
        nextCallPath,
        timeout: timeout,
        guard: () => _data.currentUser() == user,
      );
      return keptCallOf(answer.json);
    } catch (e) {
      debugPrint('LearnerRepository: next call not read: $e');
      return null;
    }
  }

  /// [user]'s profile as the phone has it, once the database is theirs.
  Future<Map<String, dynamic>?> kept(String user) async {
    await _ready(user);
    return peek(user);
  }

  /// Asks the backend (one start-up call); the profile as the phone has it
  /// then. Throws [ApiException] if the backend couldn't be asked.
  Future<Map<String, dynamic>?> refresh(String user) async {
    final docs = await _ready(user);
    bool guard() => _data.currentUser() == user && _data.owner == user;
    try {
      final kept = docs.peek(bootstrapKey);
      final answer = await _data.api.get(
        bootstrapPath,
        query: _data.can.isEmpty
            ? null
            : {'can': (_data.can.toList()..sort()).join(',')},
        etag: docs.peek(meKey) == null ? null : kept?.etag,
        timeout: timeout,
        guard: guard,
      );
      if (!answer.notModified) {
        final json = answer.json!;
        await docs.write(bootstrapKey, json, etag: answer.etag);
        final me = json['me'];
        if (me is Map<String, dynamic>) await docs.write(meKey, me);
        final allowance = json['allowance'];
        if (allowance is Map<String, dynamic>) {
          await docs.write(allowanceKey, allowance);
        }
        _data.noteManifest(json['content']);
      }
      _suggest(user, docs.peek(bootstrapKey)?.json['level_offer']);
    } on ApiException catch (e) {
      if (e.kind != ApiFailure.notFound) rethrow;
      // An older backend, without the start-up call: the profile alone.
      final answer = await _data.api.get(
        mePath,
        etag: docs.peek(meKey)?.etag,
        timeout: timeout,
        guard: guard,
      );
      if (!answer.notModified) {
        await docs.write(meKey, answer.json!, etag: answer.etag);
      }
    }
    _changed();
    return peek(user);
  }

  /// The profile, from the backend if it can be reached, else as the phone
  /// has it. Throws if the backend refused (a 4xx), or if the phone has
  /// nothing and the backend can't be reached.
  Future<Map<String, dynamic>> read(String user) async {
    try {
      final me = await refresh(user);
      if (me != null) return me;
    } on ApiException catch (e) {
      final code = e.statusCode;
      if (code != null && code >= 400 && code < 500) rethrow;
      final kept = peek(user);
      if (kept == null) rethrow;
      debugPrint('LearnerRepository: no backend ($e), the phone\'s copy');
      return kept;
    }
    throw const ApiException(ApiFailure.server, 'An empty profile.');
  }

  /// Saves [patch] (a `PATCH /v1/me` body): kept and shown at once, sent
  /// through the outbox. The profile after its first try: as the backend
  /// answered, or as the phone has it when the backend can't be reached
  /// (it goes later). Throws if the backend refused it (it's dropped).
  Future<Map<String, dynamic>> change(
    String user,
    Map<String, Object?> patch,
  ) async {
    await _ready(user);
    final queued = await _data.outbox.add(
      kind: OpKind.mePatch,
      method: 'PATCH',
      path: mePath,
      body: patch,
    );
    await _loadPending(user);
    _changed();
    try {
      await queued.sent;
    } on ApiException catch (e) {
      if (e.refused) {
        await _loadPending(user);
        _changed();
        rethrow;
      }
      debugPrint('LearnerRepository: kept on the phone, to go later ($e)');
    }
    return peek(user) ?? Map<String, dynamic>.of(patch);
  }

  /// Sends the profile's changes still waiting, before a conversation (the
  /// backend builds the tutor's prompt from them). At most [timeout]; never
  /// throws.
  Future<void> sync(String user, {Duration timeout = timeout}) async {
    try {
      await _ready(user);
      await _data.outbox.flush(timeout: timeout, kinds: {OpKind.mePatch});
    } catch (e) {
      debugPrint('LearnerRepository: sending the kept changes failed: $e');
    }
  }

  void _changed() {
    if (!_changes.isClosed) _changes.add(null);
  }
}

/// [CallMarks] in the learner's own documents ([LearnerRepository.callKey]).
class _KeptCall implements CallMarks {
  _KeptCall(this._docs);

  final DocStore? Function() _docs;

  @override
  AgreedCall? get agreed => AgreedCall.fromJson(
    _docs()?.peek(LearnerRepository.callKey)?.json['call'],
  );

  @override
  Future<void> setAgreed(AgreedCall? call) async =>
      _docs()?.write(LearnerRepository.callKey, {'call': call?.toJson()});
}

/// [MinutesMarks] in the learner's own documents ([LearnerRepository.minutesKey]).
class _KeptMinutes implements MinutesMarks {
  _KeptMinutes(this._docs);

  final DocStore? Function() _docs;

  Map<String, dynamic> get _kept =>
      _docs()?.peek(LearnerRepository.minutesKey)?.json ?? const {};

  Future<void> _put(String key, Object? value) async {
    final docs = _docs();
    if (docs == null || _kept[key] == value) return;
    await docs.write(LearnerRepository.minutesKey, {..._kept, key: value});
  }

  @override
  bool get giftHeard => _kept['gift'] == true;

  @override
  String? get filledDay => switch (_kept['filled']) {
    final String day => day,
    _ => null,
  };

  @override
  bool get reminderOn => _kept['reminder'] == true;

  @override
  DateTime? get reminderAt => DateTime.tryParse('${_kept['reminder_at']}');

  @override
  Future<void> markGiftHeard() => _put('gift', true);

  @override
  Future<void> markFilled(String day) => _put('filled', day);

  @override
  Future<void> setReminderOn(bool on) => _put('reminder', on);

  @override
  Future<void> setReminderAt(DateTime? at) =>
      _put('reminder_at', at?.toUtc().toIso8601String());
}
