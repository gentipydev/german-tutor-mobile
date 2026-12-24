import 'package:flutter/foundation.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/course/probe_audio.dart';
import 'package:german_tutor_mobile/data/api_client.dart';
import 'package:german_tutor_mobile/data/doc_store.dart';
import 'package:german_tutor_mobile/data/outbox.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/places/place.dart';
import 'package:german_tutor_mobile/tutors/tutor.dart';
import 'package:german_tutor_mobile/tutors/tutors.dart';

import '../data/fake_backend.dart';

/// Stands in for the app around a place's page: a feature tests its page with
/// it alone. What the page asked for is in [opened], [calls] and [noted].
class FakeHost implements PlaceHost {
  FakeHost({
    this.features = const {},
    this.level = CefrLevel.a2,
    Tutor? tutor,
    this.allowance,
    DateTime? now,
    ApiClient? api,
    this.signedIn = true,
    this.fromCard = false,
    this.docs,
    this.outbox,
    this.recorder,
    this.player,
  }) : tutor = tutor ?? Tutors.nico,
       now = now ?? DateTime(2026, 12, 23, 10),
       api = api ?? FakeBackend().api();

  /// The features that are on.
  Set<String> features;

  /// Off: somebody else has signed in meanwhile.
  bool signedIn;

  final opened = <String>[];
  final calls = <CallRequest>[];
  final noted = <String>[];

  @override
  CefrLevel? level;
  @override
  Tutor tutor;
  @override
  bool fromCard;
  @override
  LiveAllowance? allowance;
  @override
  DateTime now;
  @override
  final ApiClient api;
  @override
  final DocStore? docs;
  @override
  final Outbox? outbox;
  @override
  final TakeRecorder Function()? recorder;
  @override
  final TakePlayer Function()? player;

  @override
  bool on(String feature) => features.contains(feature);

  @override
  bool get help => level == CefrLevel.a0 || level == CefrLevel.a1;

  @override
  bool Function() get guard =>
      () => signedIn;

  /// "chat", "appointments/7", "topic/baecker", "grammar/dativ".
  @override
  void open(String place, {String? item}) =>
      opened.add(item == null ? place : '$place/$item');

  @override
  void openTopic(String id) => opened.add('topic/$id');

  @override
  void openGrammar(String rule) => opened.add('grammar/$rule');

  @override
  void call(CallRequest request) => calls.add(request);

  @override
  void note(String event, [Map<String, Object> more = const {}]) =>
      noted.add(event);
}

/// The rows of a settings page that isn't there: [opened] is the open one.
class FakeRows implements SettingsRows {
  String? opened;

  @override
  Key keyOf(String row) => ValueKey('row-$row');

  @override
  bool isOpen(String row) => opened == row;

  @override
  void toggle(String row) => opened = opened == row ? null : row;

  @override
  void closeSoon(String row) {
    if (opened == row) opened = null;
  }
}
