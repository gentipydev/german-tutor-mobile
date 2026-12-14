import 'emma/emma.dart' as data;
import 'nico/nico.dart' as data;
import 'tutor.dart';

/// Everyone who teaches. A new tutor is one more entry here.
abstract final class Tutors {
  /// The first, and who a learner has who never chose.
  static final nico = data.nico;
  static final emma = data.emma;

  static final all = List<Tutor>.unmodifiable([nico, emma]);

  /// The tutor the backend or the device's store calls [id]; null for one
  /// this app doesn't know.
  static Tutor? byId(String? id) {
    for (final tutor in all) {
      if (tutor.id == id) return tutor;
    }
    return null;
  }

  /// Who taught a conversation the backend says was with [id]: Nico if it
  /// says nothing, as every one was before there was a choice.
  static Tutor whoTaught(String? id) => byId(id) ?? nico;

  /// When each word of the line in [clip] is heard, whoever says it
  /// (`TutorLines.words`); null if nobody timed it.
  static List<int>? wordStarts(String clip) {
    for (final tutor in all) {
      if (tutor.lines.words[clip] case final starts?) return starts;
    }
    return null;
  }
}
