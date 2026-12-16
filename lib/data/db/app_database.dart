import 'package:drift/drift.dart';

part 'app_database.g.dart';

/// The phone's own database: what the pages show, kept so they open at once
/// and work offline, and the changes on their way to the backend. One
/// learner's at a time (`owner`), encrypted at rest (database_opener.dart).
///
/// - Personal (the owner's): [Docs] and [OutboxEntries] (`outbox`). Wiped on sign-out, on
///   another account and when a session ends (lib/data/app_data.dart).
/// - The same for everyone: [ContentSets] and [ContentItems] (the topics).
///   Kept across accounts.
///
/// Every schema change raises [schemaVersion] and adds a step: `dart run
/// drift_dev make-migrations` dumps the schema (drift_schemas/) and writes
/// the tests that run each older version up to the current one.
@DriftDatabase(
  tables: [MetaEntries, Docs, ContentSets, ContentItems, OutboxEntries],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // Version 1 is the first: no older one to come from yet. Each new
      // version adds its step here (`stepByStep` from make-migrations).
      throw StateError('no migration from schema $from to $to');
    },
  );
}

/// The database's own facts, by key: whose it is (`owner`).
@DataClassName('MetaEntry')
class MetaEntries extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// The backend's answers as the learner last saw them (the JSON as it came,
/// or as the pages merged it), with their ETag: the profile, the notebook's
/// parts and opened transcripts, the topics' results and kept words.
@DataClassName('KeptDoc')
class Docs extends Table {
  /// Whose (a Supabase user id): every query names it.
  TextColumn get owner => text()();
  TextColumn get key => text()();
  TextColumn get body => text()();
  TextColumn get etag => text().nullable()();
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {owner, key};
}

/// Each content set the phone has, and its version (the backend's manifest).
@DataClassName('ContentSet')
class ContentSets extends Table {
  TextColumn get name => text()();
  TextColumn get version => text()();
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {name};
}

/// A content set's items in order (a topic with its steps, as JSON).
@DataClassName('ContentItem')
class ContentItems extends Table {
  TextColumn get setName => text()();
  TextColumn get id => text()();
  IntColumn get position => integer()();
  TextColumn get body => text()();

  @override
  Set<Column> get primaryKey => {setName, id};
}

/// Changes made on the phone, on their way to the backend in order
/// (lib/data/outbox.dart). Each keeps its idempotency key, so a resend after
/// a lost answer or a restart is done once.
@DataClassName('OutboxOp')
class OutboxEntries extends Table {
  @override
  String get tableName => 'outbox';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get owner => text()();

  /// `me.patch`, `topic.finish` or `topic.keep`.
  TextColumn get kind => text()();
  TextColumn get method => text()();
  TextColumn get path => text()();

  /// The request's JSON body.
  TextColumn get body => text()();
  TextColumn get idemKey => text().unique()();

  /// When the learner made the change (by the server's clock, as far as the
  /// phone knows it): the latest edit wins.
  DateTimeColumn get editedAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();

  /// Not sent again before this.
  DateTimeColumn get nextAt => dateTime()();
  TextColumn get lastError => text().nullable()();
}
