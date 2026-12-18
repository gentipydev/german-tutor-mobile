import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';

/// The app's read-only copy of the piece catalog (`catalog/`, written by
/// the backend's `scripts/pieces_catalog.py sync`), as the tests read it.
final catalogRoot = Directory('catalog');

Json readJson(String path) =>
    jsonDecode(File('${catalogRoot.path}/$path').readAsStringSync()) as Json;

final Json catalogIndex = readJson('catalog.json');

/// A type version's folder in the copy.
class CatalogType {
  CatalogType(this.type, this.v, this.status, {this.composition = false});

  final String type;
  final int v;
  final String status;
  final bool composition;

  String get name => '$type@$v';
  String get folder => composition ? '$type/v$v' : 'types/$type/v$v';
  late final Json schema = readJson('$folder/schema.json');
  late final Json meta = readJson('$folder/meta.json');

  /// Its examples of [kind] (`valid` or `invalid`): (file name, content).
  List<(String, Json)> examples(String kind) {
    final dir = Directory('${catalogRoot.path}/$folder/examples/$kind');
    if (!dir.existsSync()) return const [];
    final files =
        dir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.json'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    return [
      for (final file in files)
        (
          file.uri.pathSegments.last.replaceAll('.json', ''),
          jsonDecode(file.readAsStringSync()) as Json,
        ),
    ];
  }
}

/// Every piece type version the copy lists.
final List<CatalogType> catalogTypes = [
  for (final row in (catalogIndex['types'] as List).cast<Json>())
    CatalogType(
      row['type'] as String,
      row['v'] as int,
      row['status'] as String,
    ),
];

final CatalogType topicComposition = CatalogType(
  'topic',
  1,
  'active',
  composition: true,
);

final CatalogType cardComposition = CatalogType(
  'grammar_card',
  1,
  'active',
  composition: true,
);

/// The hash of the copy's files, taken as the backend takes it
/// (`app/pieces/catalog.py` `files_hash`): sha256 over the compact JSON of
/// every file's (path, sha256) under types/ and the compositions, and
/// common.json, in the order of the paths; its first 16 hex digits.
String filesHash() {
  final parts = <List<String>>[];
  for (final file in catalogRoot.listSync(recursive: true).whereType<File>()) {
    final rel = file.path
        .substring(catalogRoot.path.length + 1)
        .replaceAll(Platform.pathSeparator, '/');
    final top = rel.split('/').first;
    if (top == 'types' ||
        top == 'topic' ||
        top == 'grammar_card' ||
        rel == 'common.json') {
      parts.add([rel, sha256.convert(file.readAsBytesSync()).toString()]);
    }
  }
  parts.sort((a, b) => _plain(a[0], b[0]));
  return sha256
      .convert(utf8.encode(jsonEncode(parts)))
      .toString()
      .substring(0, 16);
}

/// Text order by code units of the UTF-8 bytes (what Python's sort gives
/// for these ASCII paths).
int _plain(String a, String b) {
  final x = utf8.encode(a), y = utf8.encode(b);
  for (var i = 0; i < x.length && i < y.length; i++) {
    if (x[i] != y[i]) return x[i] - y[i];
  }
  return x.length - y.length;
}
