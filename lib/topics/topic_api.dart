import 'dart:async';

import 'package:http/http.dart' as http;

import '../course/station.dart';
import '../data/api_client.dart';
import 'topic_models.dart';

export '../data/api_client.dart' show ApiException, ApiFailure;

/// Where the topics come from: the backend ([TopicApi]), the phone's copy
/// of them in front of the backend (`TopicRepository`), or a stand-in in
/// tests.
abstract interface class TopicSource {
  Future<TopicList> topics();
  Future<TopicDetail> topic(String id);

  /// The learner finished [id] with [correct] of its [total] questions.
  Future<FinishResult> finish(
    String id, {
    required int correct,
    required int total,
  });

  /// "Merken": [lemma], one of [id]'s words, into the learner's notebook.
  /// True if it's kept now, false if it was kept already.
  Future<bool> keep(String id, String lemma);

  /// [station] of [id] is done, at [at].
  Future<void> stationDone(String id, Station station, DateTime at);

  void close();
}

/// The backend's topic routes, through the app's one backend client
/// ([ApiClient]). Failures are [ApiException]s.
///
/// [topics] and [topic] are the routes older apps use (the topic with the
/// learner's results, kept words and help in one answer). The phone's copy
/// (`TopicRepository`) uses [content] (every topic, versioned, the same for
/// everyone) and [mine] (the learner's own part of each) instead.
class TopicApi implements TopicSource {
  TopicApi({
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
             writeTimeout: timeout,
           ),
       _owned = api == null;

  /// The client every call goes through.
  final ApiClient api;
  final bool _owned;

  static const listPath = '/v1/topics';
  static const contentPath = '/v1/content/topics';

  /// Everything (the course): every format and every step kind, each
  /// unit's `course`. An older backend answers with what it has (every
  /// format in the classic kinds); without the query the route holds the
  /// trainings alone, for the apps from before round 2.
  static const contentQuery = {'v': '3'};
  static const minePath = '/v1/me/topics';
  static String path(String id) => '/v1/topics/${Uri.encodeComponent(id)}';
  static String progressPath(String id) => '${path(id)}/progress';
  static String wordsPath(String id) => '${path(id)}/words';
  static String stationsPath(String id) => '${path(id)}/stations';

  /// What `POST …/stations` takes.
  static Map<String, Object?> stationBody(Station station, DateTime at) => {
    'station': station.wire,
    'at': at.toUtc().toIso8601String(),
  };

  @override
  Future<TopicList> topics() async =>
      TopicList.fromJson((await api.get(listPath)).json!);

  @override
  Future<TopicDetail> topic(String id) async {
    final json = (await api.get(path(id))).json!;
    try {
      return TopicDetail.fromJson(json);
    } on FormatException catch (e) {
      throw ApiException(ApiFailure.server, 'GET ${path(id)}: $e');
    }
  }

  /// Every topic with its steps, and the content's version (its ETag);
  /// a 304 if [etag] is still the version.
  Future<ApiResponse> content({String? etag}) =>
      api.get(contentPath, query: contentQuery, etag: etag);

  /// The learner's results, kept words and help for every topic.
  Future<ApiResponse> mine({String? etag}) => api.get(minePath, etag: etag);

  @override
  Future<FinishResult> finish(
    String id, {
    required int correct,
    required int total,
  }) async => FinishResult.fromJson(
    (await api.send(
      'POST',
      progressPath(id),
      body: {'correct': correct, 'total': total},
    )).json!,
  );

  @override
  Future<bool> keep(String id, String lemma) async {
    final json = (await api.send(
      'POST',
      wordsPath(id),
      body: {'lemma': lemma},
    )).json!;
    return json['status'] == 'saved';
  }

  @override
  Future<void> stationDone(String id, Station station, DateTime at) async {
    await api.send('POST', stationsPath(id), body: stationBody(station, at));
  }

  @override
  void close() {
    if (_owned) api.close();
  }
}
