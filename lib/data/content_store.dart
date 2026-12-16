import 'dart:convert';

import 'package:drift/drift.dart';

import 'db/app_database.dart';

/// One content set as the phone has it: its version and its items in order.
class ContentSnapshot {
  const ContentSnapshot(this.version, this.items, {required this.at});

  final String version;
  final List<Map<String, dynamic>> items;
  final DateTime at;
}

/// Content the phone keeps (the topics): the same for everyone, so it
/// stays when learners change. Loaded on first use, replaced whole when the
/// backend's manifest names a new version. Mirrored in memory once read.
class ContentStore {
  ContentStore(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;
  final _mirror = <String, ContentSnapshot?>{};

  /// [set] at once, if it has been read; null if not (or the phone has none).
  ContentSnapshot? peek(String set) => _mirror[set];

  Future<ContentSnapshot?> read(String set) async {
    if (_mirror.containsKey(set)) return _mirror[set];
    final info = await (_db.select(
      _db.contentSets,
    )..where((s) => s.name.equals(set))).getSingleOrNull();
    if (info == null) return _mirror[set] = null;
    final rows =
        await (_db.select(_db.contentItems)
              ..where((i) => i.setName.equals(set))
              ..orderBy([(i) => OrderingTerm.asc(i.position)]))
            .get();
    return _mirror[set] = ContentSnapshot(info.version, [
      for (final r in rows) jsonDecode(r.body) as Map<String, dynamic>,
    ], at: info.fetchedAt);
  }

  /// Replaces [set] with [items] at [version], in one transaction.
  Future<ContentSnapshot> put(
    String set,
    String version,
    List<Map<String, dynamic>> items, {
    String Function(Map<String, dynamic>)? idOf,
  }) async {
    final at = _clock();
    await _db.transaction(() async {
      await (_db.delete(
        _db.contentItems,
      )..where((i) => i.setName.equals(set))).go();
      for (final (i, item) in items.indexed) {
        await _db
            .into(_db.contentItems)
            .insert(
              ContentItemsCompanion.insert(
                setName: set,
                id: idOf?.call(item) ?? '${item['id']}',
                position: i,
                body: jsonEncode(item),
              ),
            );
      }
      await _db
          .into(_db.contentSets)
          .insertOnConflictUpdate(
            ContentSetsCompanion.insert(
              name: set,
              version: version,
              fetchedAt: at,
            ),
          );
    });
    return _mirror[set] = ContentSnapshot(version, items, at: at);
  }

  /// The version is still the backend's: marks it checked now.
  Future<void> checked(String set) async {
    await (_db.update(_db.contentSets)..where((s) => s.name.equals(set))).write(
      ContentSetsCompanion(fetchedAt: Value(_clock())),
    );
  }
}
