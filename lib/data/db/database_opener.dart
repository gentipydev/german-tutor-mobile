import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../secrets.dart';
import 'app_database.dart';

/// Opens the phone's database: one file in Application Support, encrypted
/// at rest by SQLite3MultipleCiphers (pubspec `hooks:`) with a random
/// 256-bit key that only the Keychain (iOS) or the Keystore (Android) holds.
///
/// Without its key the file can't be read: after a restore onto another
/// phone, or a Keystore that was reset, or a first start. The file is then
/// started afresh: everything personal in it comes back from the backend;
/// only changes still waiting to be sent would be lost (they go within
/// seconds when the backend is there).
class AppDatabaseOpener {
  AppDatabaseOpener({
    SecretStore? secrets,
    FreshInstall? fresh,
    Future<Directory> Function()? directory,
    this.fileName = 'sprechi.sqlite',
  }) : _secrets = secrets ?? const DeviceSecretStore(),
       _fresh = fresh ?? FreshInstall.shared,
       _directory = directory ?? getApplicationSupportDirectory;

  final SecretStore _secrets;
  final FreshInstall _fresh;
  final Future<Directory> Function() _directory;
  final String fileName;

  /// Whether the last [open] had to start the file afresh (tests, logs).
  bool startedAfresh = false;

  Future<AppDatabase> open() async {
    await _fresh.settle();
    final dir = await _directory();
    await dir.create(recursive: true);
    final file = File('${dir.path}/$fileName');
    startedAfresh = false;
    var key = await _secrets.read(FreshInstall.databaseKey);
    if (key == null) {
      // A first start, or the key is gone: no file there can be read.
      if (await file.exists()) startedAfresh = true;
      await _delete(file);
      key = await _newKey();
    }
    final db = AppDatabase(_executor(file, key));
    try {
      await db.customSelect('SELECT count(*) FROM sqlite_master').get();
      return db;
    } catch (e) {
      if (!_unreadable(e)) rethrow;
      debugPrint(
        'AppDatabaseOpener: the database can\'t be read with its key; '
        'starting it afresh',
      );
      await db.close();
      startedAfresh = true;
      await _delete(file);
      final fresh = AppDatabase(_executor(file, await _newKey()));
      await fresh.customSelect('SELECT count(*) FROM sqlite_master').get();
      return fresh;
    }
  }

  Future<String> _newKey() async {
    final random = Random.secure();
    final key = [
      for (var i = 0; i < 32; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    await _secrets.write(FreshInstall.databaseKey, key);
    return key;
  }

  static QueryExecutor _executor(File file, String hexKey) =>
      NativeDatabase.createInBackground(
        file,
        setup: (raw) {
          assert(
            raw.select('PRAGMA cipher;').isNotEmpty,
            'SQLite3MultipleCiphers is missing: check `hooks:` in pubspec.yaml',
          );
          raw.execute("PRAGMA hexkey = '$hexKey';");
          raw.execute('PRAGMA journal_mode = WAL;');
          // Deleted rows (a wipe on sign-out) are overwritten, not left in
          // free pages.
          raw.execute('PRAGMA secure_delete = ON;');
        },
      );

  /// "file is not a database": the wrong key (or no encryption at all).
  static bool _unreadable(Object e) {
    final text = '$e';
    return text.contains('file is not a database') || text.contains('(26)');
  }

  static Future<void> _delete(File file) async {
    for (final path in [file.path, '${file.path}-wal', '${file.path}-shm']) {
      final f = File(path);
      if (await f.exists()) await f.delete();
    }
  }
}

/// A database in memory, for tests: no file, no key.
AppDatabase memoryDatabase() => AppDatabase(
  DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
);
