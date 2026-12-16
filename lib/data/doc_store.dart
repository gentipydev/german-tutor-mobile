import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import 'db/app_database.dart';

/// A kept backend answer: its JSON, its ETag, when it came.
class Kept {
  const Kept(this.json, {this.etag, required this.at});

  final Map<String, dynamic> json;
  final String? etag;
  final DateTime at;
}

/// One learner's documents (the `docs` table), mirrored in memory once
/// [load]ed, so a page shows them in its first frame.
///
/// Every row and every query names the owner. A write lands only while the
/// database still belongs to [owner] (checked in the write's own
/// transaction), so an answer that arrives after a sign-out or another
/// account's sign-in is dropped, never kept beside the next learner's.
class DocStore {
  DocStore(this._db, this.owner, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;

  /// Whose (a Supabase user id).
  final String owner;
  final DateTime Function() _clock;

  final _mirror = <String, Kept>{};
  final _changes = StreamController<String>.broadcast();
  Future<void>? _loading;
  bool _closed = false;

  /// The key of each document that changed.
  Stream<String> get changes => _changes.stream;

  /// Reads the owner's documents into memory (once).
  Future<void> load() => _loading ??= () async {
    final rows = await (_db.select(
      _db.docs,
    )..where((d) => d.owner.equals(owner))).get();
    for (final r in rows) {
      _mirror[r.key] = Kept(
        jsonDecode(r.body) as Map<String, dynamic>,
        etag: r.etag,
        at: r.fetchedAt,
      );
    }
  }();

  /// [key] as kept, at once; null if it isn't (or isn't read yet).
  Kept? peek(String key) => _closed ? null : _mirror[key];

  Future<Kept?> read(String key) async {
    await load();
    return peek(key);
  }

  /// Keeps [json] as [key]. False if the database is no longer [owner]'s.
  Future<bool> write(
    String key,
    Map<String, dynamic> json, {
    String? etag,
    DateTime? at,
  }) async {
    if (_closed) return false;
    await load();
    final kept = Kept(json, etag: etag, at: at ?? _clock());
    final stored = await _db.transaction(() async {
      if (!await _stillOwner()) return false;
      await _db
          .into(_db.docs)
          .insertOnConflictUpdate(
            DocsCompanion.insert(
              owner: owner,
              key: key,
              body: jsonEncode(json),
              etag: Value(etag),
              fetchedAt: kept.at,
            ),
          );
      return true;
    });
    if (!stored || _closed) return false;
    _mirror[key] = kept;
    if (!_changes.isClosed) _changes.add(key);
    return true;
  }

  Future<void> delete(String key) async {
    if (_closed) return;
    _mirror.remove(key);
    await (_db.delete(
      _db.docs,
    )..where((d) => d.owner.equals(owner) & d.key.equals(key))).go();
    if (!_changes.isClosed) _changes.add(key);
  }

  Future<bool> _stillOwner() async {
    final row = await (_db.select(
      _db.metaEntries,
    )..where((m) => m.key.equals(ownerKey))).getSingleOrNull();
    return row?.value == owner;
  }

  /// The learner is gone (signed out, another account): nothing more is
  /// shown or kept from here.
  void close() {
    _closed = true;
    _mirror.clear();
    unawaited(_changes.close());
  }

  static const ownerKey = 'owner';
}
