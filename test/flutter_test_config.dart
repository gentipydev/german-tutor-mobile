import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'elsewhere.dart';

/// Runs before every test file in this folder.
///
/// `flutter test` renders text with a placeholder font (Ahem: every glyph is
/// a box), so goldens would never show the real typography. Load every font
/// the app bundles (Nunito, Atkinson Hyperlegible Next, Material Icons) so
/// goldens catch real visual changes. They are made on the Mac; on another
/// machine they are compared nearly ([AlikePictures]).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();

  final manifest = json.decode(
    await rootBundle.loadString('FontManifest.json'),
  ) as List<dynamic>;
  for (final family in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font
        in (family['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }

  if (goldenFileComparator case final LocalFileComparator here when !madeHere) {
    goldenFileComparator = AlikePictures(here.basedir.resolve('test.dart'));
  }

  await testMain();
}
