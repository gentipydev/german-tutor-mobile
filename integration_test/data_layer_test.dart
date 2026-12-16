import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/data/app_data.dart';
import 'package:german_tutor_mobile/data/api_client.dart';
import 'package:german_tutor_mobile/data/db/database_opener.dart';
import 'package:german_tutor_mobile/data/secrets.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

/// The phone's database on a real platform (iOS, Android): SQLite3MultipleCiphers
/// bundled by the build hook, the key in the Keychain/Keystore, the file
/// unreadable without it, and how long opening and reading take.
///
///     flutter test integration_test/data_layer_test.dart -d <device>
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the encrypted database on this device', (tester) async {
    await tester.runAsync(() async {
      const name = 'data_check.sqlite';
      final dir = await getApplicationSupportDirectory();
      final file = File('${dir.path}/$name');
      for (final f in [
        file,
        File('${file.path}-wal'),
        File('${file.path}-shm'),
      ]) {
        if (f.existsSync()) f.deleteSync();
      }

      // The secure store itself.
      const secrets = DeviceSecretStore();
      await secrets.write('data_check', 'ok');
      expect(await secrets.read('data_check'), 'ok');
      await secrets.delete('data_check');

      var watch = Stopwatch()..start();
      final opener = AppDatabaseOpener(fileName: name);
      final db = await opener.open();
      final firstOpen = watch.elapsedMilliseconds;
      final cipher = await db.customSelect('PRAGMA cipher').get();
      expect(cipher, isNotEmpty, reason: 'SQLite3MultipleCiphers is bundled');
      await db.close();

      // A learner's notebook, as big as a busy one: 200 words, 30
      // conversations, 5 opened transcripts.
      final data = memoryAppData(
        api: ApiClient(
          baseUrl: 'http://localhost:1',
          accessToken: () async => 'x',
        ),
        currentUser: () => 'device-check',
        database: await AppDatabaseOpener(fileName: name).open(),
      );
      final docs = await data.claim('device-check');
      final words = {
        'items': [
          for (var i = 0; i < 200; i++)
            {
              'id': i,
              'lemma': 'Wort $i',
              'article': 'das',
              'pos': 'noun',
              'gloss': 'a word',
              'source': 'taught',
              'saved': i % 7 == 0,
              'times_seen': 2,
              'first_seen_at': '2026-12-15T10:00:00+00:00',
              'last_seen_at': '2026-12-15T10:00:00+00:00',
              'new': false,
            },
        ],
        'next': null,
      };
      await docs.write('notebook.words.all', words);
      for (var t = 0; t < 5; t++) {
        await docs.write('notebook.conversation.t$t', {
          'id': 't$t',
          'turns': [
            for (var i = 0; i < 60; i++)
              {
                'seq': i,
                'speaker': i.isEven ? 'tutor' : 'learner',
                'text':
                    'Ein ganz normaler Satz über das Wochenende, Nummer $i.',
              },
          ],
        });
      }
      await data.close();
      final bytes = file.readAsBytesSync();
      expect(String.fromCharCodes(bytes.take(15)), isNot('SQLite format 3'));
      expect(
        latin1.decode(bytes, allowInvalid: true).contains('Wochenende'),
        isFalse,
      );

      // A later launch: open, read the learner's documents into memory.
      watch = Stopwatch()..start();
      final again = memoryAppData(
        api: ApiClient(
          baseUrl: 'http://localhost:1',
          accessToken: () async => 'x',
        ),
        currentUser: () => 'device-check',
        database: await AppDatabaseOpener(fileName: name).open(),
      );
      final open = watch.elapsedMilliseconds;
      final kept = await again.claim('device-check');
      final loaded = watch.elapsedMilliseconds;
      expect(
        (kept.peek('notebook.words.all')!.json['items'] as List).length,
        200,
      );
      await again.close();
      // ignore: avoid_print
      print(
        'DATA_CHECK platform=${Platform.operatingSystem} '
        'cipher=${cipher.first.data.values.first} first_open_ms=$firstOpen '
        'open_ms=$open open_and_load_ms=$loaded file_kb=${bytes.length ~/ 1024}',
      );
      for (final f in [
        file,
        File('${file.path}-wal'),
        File('${file.path}-shm'),
      ]) {
        if (f.existsSync()) f.deleteSync();
      }
    });
  });
}
