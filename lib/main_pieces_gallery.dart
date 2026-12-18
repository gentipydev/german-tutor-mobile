// The pieces gallery: a developer's page, not part of the app.
//
//     flutter run -t lib/main_pieces_gallery.dart
//
// Every type and version of the piece catalog with each of its examples,
// drawn by the app's own widgets through the registry (lib/pieces/), light
// and dark, with reduce motion and large text; and a preview: paste a
// piece's JSON, or (signed in as an admin: the backend's ADMIN_USER_IDS) a
// draft's id from the Supabase dashboard, and see it as a learner would,
// with the backend's check report (POST /v1/admin/pieces/validate).
//
// The examples (lib/pieces/gallery/gallery_catalog.g.dart, written from
// `catalog/` by `dart run tool/pieces_gallery_data.dart`) are reached only
// from here: a release build of the app (lib/main.dart) doesn't hold them.
import 'dart:convert';

import 'package:flutter/material.dart';

import 'auth/auth_service.dart';
import 'config/env.dart';
import 'course/unit_clips.dart';
import 'data/api_client.dart';
import 'grammar/grammar.dart';
import 'pieces/gallery/gallery_catalog.g.dart';
import 'pieces/gallery/pieces_gallery.dart';
import 'theme/app_theme.dart';
import 'topics/topic_models.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Env.load();
  await AuthService.initialize();
  // The units' recordings, so the heard types play (and are shown at all).
  UnitClips.current = await BundledUnitClips.load();
  runApp(const _GalleryApp());
}

class _GalleryApp extends StatefulWidget {
  const _GalleryApp();

  @override
  State<_GalleryApp> createState() => _GalleryAppState();
}

class _GalleryAppState extends State<_GalleryApp> {
  final _api = ApiClient();
  final _catalog = jsonDecode(galleryCatalogJson) as Json;

  Future<Json> _validate(Json request) async {
    final answer = await _api.send(
      'POST',
      '/v1/admin/pieces/validate',
      body: request,
    );
    return answer.json ?? const {};
  }

  /// Signs in, then fetches the grammar cards (a `grammar` piece shows only
  /// with its card on the phone).
  Future<bool> _signIn() async {
    final ok = await AuthService.instance.signInWithGoogle();
    if (!ok) return false;
    try {
      final cards = await _api.get('/v1/content/grammar');
      final items = cards.json?['cards'];
      if (items is List) {
        GrammarSet.current = GrammarSet.fromItems(
          '${cards.json?['version'] ?? ''}',
          items.whereType<Json>().toList(),
        );
        if (mounted) setState(() {});
      }
    } catch (_) {
      // Without them the grammar type says it is left out.
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Pieces',
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    home: PiecesGallery(
      catalog: _catalog,
      validate: _validate,
      onSignIn: _signIn,
    ),
  );
}
