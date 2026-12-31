import 'package:german_tutor_mobile/cheatsheet/level_cheat_sheet.dart';
import 'package:german_tutor_mobile/course/course_switches.dart';
import 'package:german_tutor_mobile/course/level_check.dart';
import 'package:german_tutor_mobile/learner/learner_api.dart';
import 'package:german_tutor_mobile/learner/learner_patch.dart';
import 'package:german_tutor_mobile/level/level_desk.dart';
import 'package:german_tutor_mobile/level/level_offer.dart';
import 'package:german_tutor_mobile/settings/learner_settings.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../data/fake_backend.dart';

/// The learner as the phone has them, and what the backend suggests to them.
class FakeLearners extends LearnerApi {
  FakeLearners(String level, {this.offer, Map<String, dynamic>? preferences})
    : profile = {'level': level, 'preferences': preferences ?? const {}},
      super(
        client: MockClient((_) async => http.Response('', 503)),
        baseUrl: 'http://backend.test',
        accessToken: () async => null,
      );

  Map<String, dynamic> profile;
  LevelOffer? offer;

  /// Changed on another phone.
  void setLevel(String level) => profile = {...profile, 'level': level};

  /// How often the backend was asked again, and what it is told.
  int asked = 0;
  final said = <Map<String, Object?>>[];

  @override
  Map<String, dynamic> get keptMe =>
      LearnerPatch.withChanges(profile, const [])!;

  @override
  LearnerSettings get keptSettings => LearnerSettings.fromJson(keptMe);

  @override
  LevelOffer? get levelOffer =>
      offer?.standsFor(profile) ?? false ? offer : null;

  @override
  Future<void> refreshLevelOffer() async => asked++;

  @override
  Future<void> answerLevel(LevelOffer offer, {required bool taken}) async {
    if (offer.answer(taken: taken) case final patch?) {
      said.add(patch);
      profile = LearnerPatch.applyPatch(profile, patch);
    }
  }
}

/// The gate's desk for the tutor's page, over a [FakeLearners].
class FakeLevels {
  FakeLevels(String kind, String level, String to, {String wish = ''})
    : learners = FakeLearners(
        level,
        offer: LevelOffer.fromJson(FakeBackend.levelOfferJson(kind, level, to)),
      ) {
    desk = LevelDesk(
      learners,
      course: () => const CourseSwitches(levels: {'A0', 'A1', 'A2'}),
      sheet: () => null,
      sheetAt: LevelCheatSheet.onFor,
      check: () => check,
      wish: wish,
    );
  }

  final FakeLearners learners;
  late final LevelDesk desk;
  CheckStanding? check = CheckStanding.closed;

  /// The learner's level now.
  Object? get level => learners.profile['level'];
}
