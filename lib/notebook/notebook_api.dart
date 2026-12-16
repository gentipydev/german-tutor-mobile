import 'dart:async';

import 'package:http/http.dart' as http;

import '../data/api_client.dart';
import 'notebook_models.dart';

export '../data/api_client.dart' show ApiException, ApiFailure;

/// Where the notebook's data comes from: the backend ([NotebookApi]), the
/// phone's copy of it in front of the backend (`NotebookRepository`), or
/// fixtures ([DemoNotebook]) for working on the screen without one.
abstract interface class NotebookSource {
  Future<NotebookOverview> overview();
  Future<WordPage> words({String? before, bool savedOnly = false});
  Future<Practice> practice();
  Future<ConversationPage> conversations({String? before});
  Future<ConversationDetail> conversation(String id);
  void close();
}

/// The backend's notebook routes (`/v1/notebook…`), read-only, through the
/// app's one backend client ([ApiClient]). Failures are [ApiException]s.
class NotebookApi implements NotebookSource {
  NotebookApi({
    http.Client? client,
    String? baseUrl,
    Future<String?> Function()? accessToken,
    Duration timeout = const Duration(seconds: 8),
    ApiClient? api,
  }) : api =
           api ??
           ApiClient(
             client: client,
             baseUrl: baseUrl,
             accessToken: accessToken,
             readTimeout: timeout,
           ),
       _owned = api == null;

  /// The client every call goes through (shared with the rest of the app,
  /// unless this made its own).
  final ApiClient api;
  final bool _owned;

  static const overviewPath = '/v1/notebook';
  static const wordsPath = '/v1/notebook/words';
  static const practicePath = '/v1/notebook/practice';
  static const conversationsPath = '/v1/notebook/conversations';
  static String conversationPath(String id) =>
      '$conversationsPath/${Uri.encodeComponent(id)}';

  /// The words route's query: only the kept ones, and the page after
  /// [before].
  static Map<String, String> wordsQuery({
    String? before,
    bool savedOnly = false,
  }) => {if (savedOnly) 'saved': 'true', 'before': ?before};

  @override
  Future<NotebookOverview> overview() async =>
      NotebookOverview.fromJson(await _get(overviewPath));

  @override
  Future<WordPage> words({String? before, bool savedOnly = false}) async =>
      WordPage.fromJson(
        await _get(wordsPath, wordsQuery(before: before, savedOnly: savedOnly)),
      );

  @override
  Future<Practice> practice() async =>
      Practice.fromJson(await _get(practicePath));

  @override
  Future<ConversationPage> conversations({String? before}) async =>
      ConversationPage.fromJson(
        await _get(conversationsPath, {'before': ?before}),
      );

  @override
  Future<ConversationDetail> conversation(String id) async =>
      ConversationDetail.fromJson(await _get(conversationPath(id)));

  Future<Json> _get(String path, [Map<String, String>? query]) async =>
      (await api.get(path, query: query)).json!;

  @override
  void close() {
    if (_owned) api.close();
  }
}
