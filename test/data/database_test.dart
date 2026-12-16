import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/db/app_database.dart';
import 'package:german_tutor_mobile/data/db/database_opener.dart';
import 'package:german_tutor_mobile/data/secrets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'drift/app/generated/schema.dart';

/// The phone's database (lib/data/db/): encrypted at rest with a key only
/// the Keychain/Keystore holds, started afresh when that key is gone, and
/// migrated from every schema version it has had.
void main() {
  late Directory dir;
  late MemorySecretStore secrets;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('sprechi_db');
    secrets = MemorySecretStore();
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  AppDatabaseOpener opener() => AppDatabaseOpener(
    secrets: secrets,
    fresh: FreshInstall(secrets: secrets),
    directory: () async => dir,
  );

  File file() => File('${dir.path}/sprechi.sqlite');

  Future<void> keep(AppDatabase db, String owner, String body) async {
    await db
        .into(db.metaEntries)
        .insertOnConflictUpdate(
          MetaEntriesCompanion.insert(key: 'owner', value: owner),
        );
    await db
        .into(db.docs)
        .insert(
          DocsCompanion.insert(
            owner: owner,
            key: 'me',
            body: body,
            fetchedAt: DateTime.utc(2026, 12, 16),
          ),
        );
  }

  test('the file is encrypted, and opens again with its key', () async {
    final db = await opener().open();
    await keep(db, 'mia', '{"display_name": "Mia Schneider"}');
    await db.close();

    final bytes = file().readAsBytesSync();
    expect(String.fromCharCodes(bytes.take(15)), isNot('SQLite format 3'));
    expect(
      String.fromCharCodes(bytes).contains('Mia Schneider'),
      isFalse,
      reason: 'nothing readable at rest',
    );
    final key = secrets.values[FreshInstall.databaseKey]!;
    expect(key, matches(RegExp(r'^[0-9a-f]{64}$')), reason: '256 random bits');

    final again = opener();
    final reopened = await again.open();
    expect(again.startedAfresh, isFalse);
    final docs = await reopened.select(reopened.docs).get();
    expect(docs.single.body, contains('Mia Schneider'));
    final cipher = await reopened.customSelect('PRAGMA cipher').get();
    expect(cipher, isNotEmpty, reason: 'SQLite3MultipleCiphers is the SQLite');
    await reopened.close();
  });

  test('without its key, the file is started afresh', () async {
    final db = await opener().open();
    await keep(db, 'mia', '{}');
    await db.close();

    // A restore onto another phone, a reset Keystore: the key is gone.
    secrets.values.remove(FreshInstall.databaseKey);
    final again = opener();
    final fresh = await again.open();
    expect(again.startedAfresh, isTrue);
    expect(await fresh.select(fresh.docs).get(), isEmpty);
    await fresh.close();

    // A wrong key (a key from elsewhere) too.
    final db2 = await opener().open();
    await keep(db2, 'mia', '{}');
    await db2.close();
    secrets.values[FreshInstall.databaseKey] = 'ab' * 32;
    final third = opener();
    final afresh = await third.open();
    expect(third.startedAfresh, isTrue);
    expect(await afresh.select(afresh.docs).get(), isEmpty);
    await afresh.close();
  });

  test('a new install forgets an earlier install\'s secrets, once', () async {
    secrets.values[FreshInstall.databaseKey] = 'old-key';
    secrets.values[FreshInstall.sessionKey] = '{"old": "session"}';
    final fresh = FreshInstall(secrets: secrets);
    await fresh.settle();
    expect(secrets.values, isEmpty);
    secrets.values[FreshInstall.sessionKey] = 'new';
    await FreshInstall(secrets: secrets).settle();
    expect(secrets.values, {
      FreshInstall.sessionKey: 'new',
    }, reason: 'the next start keeps what this install saved');
    expect(await SharedPreferencesAsync().getBool(FreshInstall.flag), isTrue);
  });

  group('migrations', () {
    late SchemaVerifier verifier;
    setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

    test(
      'a new database is the current schema, and its dump the last',
      () async {
        final db = AppDatabase(
          DatabaseConnection(
            NativeDatabase.memory(),
            closeStreamsSynchronously: true,
          ),
        );
        expect(
          GeneratedHelper.versions.last,
          db.schemaVersion,
          reason: 'run `dart run drift_dev make-migrations` after a change',
        );
        await db.validateDatabaseSchema();
        await db.close();
      },
    );

    // Every schema version the app has shipped, up to the current one. A new
    // version adds its dump (make-migrations) and is covered here at once.
    for (final from in GeneratedHelper.versions) {
      test('from version $from to the current one', () async {
        final connection = await verifier.startAt(from);
        final db = AppDatabase(connection);
        await verifier.migrateAndValidate(db, db.schemaVersion);
        await db.close();
      });
    }
  });
}
