import 'dart:async';

import 'package:flutter/foundation.dart';

import 'call_turn.dart';
import 'gpt_live_client.dart';
import 'live_tutor_session.dart';

/// One line of help, in German, with what it means in the learner's language
/// of explanations (null: they want German only).
@immutable
class HelpText {
  const HelpText(this.de, [this.gloss]);

  final String de;
  final String? gloss;

  static List<HelpText> read(Object? given) => [
    if (given is List)
      for (final line in given)
        if (line case {'de': final String de} when de.trim().isNotEmpty)
          HelpText(
            de,
            line['gloss'] is String ? line['gloss'] as String : null,
          ),
  ];

  @override
  bool operator ==(Object other) =>
      other is HelpText && other.de == de && other.gloss == gloss;

  @override
  int get hashCode => Object.hash(de, gloss);

  @override
  String toString() => gloss == null ? de : '$de ($gloss)';
}

/// How much of the help shows.
enum HelpStage {
  /// None: it can be asked for.
  none,

  /// Asked for, on its way.
  coming,

  /// The first tap: two or three keywords, to build an answer from.
  keywords,

  /// The second: whole answers. The tutor can say one.
  answers,
}

/// Help for a learner who is stuck in a call ("Hilfe"): what they could say
/// now, slower, an explanation.
///
/// The app tells the backend only which help is wanted (`call.help`), never
/// any words; the backend writes it and tells the tutor (its
/// app/brain/help.py). Nothing here opens by itself.
///
/// The help stays while the learner reads it out, and goes once the tutor
/// answers them.
class CallHelp extends ChangeNotifier {
  CallHelp(this.session) {
    _own = session.own.listen(_onOwn);
    session.addListener(_onSession);
    _onSession();
  }

  final LiveTutorSession session;
  late final StreamSubscription<LiveOwn> _own;

  static const event = 'call.help';
  static const answer = 'tutor.help';

  /// The backend answers within 3.5 s, with fixed phrases if need be. What
  /// hasn't come by now was lost on the way.
  static const patience = Duration(seconds: 6);

  /// This call has help: the backend said so. Never in an exam, nor with an
  /// older backend.
  bool get offered => _offered;
  bool _offered = false;

  HelpStage get stage => _stage;
  HelpStage _stage = HelpStage.none;

  List<HelpText> get keywords => _keywords;
  List<HelpText> get answers => _answers;
  List<HelpText> _keywords = const [], _answers = const [];

  /// What the tutor last asked, or, without a question, their last sentence:
  /// what the learner has to answer, and the sheet covers it on the page.
  /// Empty while a new turn of theirs has only begun.
  String get question => _question;
  String _question = '';

  /// Which answer the tutor was last asked to say; null: none.
  int? get said => _said;
  int? _said;

  /// He speaks more slowly, for this call.
  bool get slower => _slower;
  bool _slower = false;

  bool _live = false, _reconnecting = false;
  int _id = 0;
  Timer? _late;

  /// His caption when the help was asked for, and the last one seen.
  String _askedAt = '', _caption = '';

  /// The learner has spoken since the help came (or since he said an answer),
  /// and what stood in their caption then: words from before don't count.
  bool _spoke = false;
  String _saidBefore = '';

  // ---- What the learner taps ------------------------------------------------

  /// Help for this moment. The one there is stays if he has said nothing new
  /// since.
  void ask() {
    if (!_offered || _stage == HelpStage.coming) return;
    if (_stage != HelpStage.none && session.tutorCaption == _askedAt) return;
    _clear();
    _stage = HelpStage.coming;
    _askedAt = session.tutorCaption;
    _late = Timer(patience, () {
      _clear();
      notifyListeners();
    });
    _send('words', {'id': ++_id});
    notifyListeners();
  }

  /// The second step: whole answers.
  void more() {
    if (_stage != HelpStage.keywords) return;
    _stage = HelpStage.answers;
    notifyListeners();
  }

  /// The third: he says answer [n], slowly, and waits for the learner.
  void say([int n = 0]) {
    if (_stage != HelpStage.answers || n < 0 || n >= _answers.length) return;
    _said = n;
    _waitForThem();
    _send('say', {'id': _id, 'n': n});
    notifyListeners();
  }

  /// Slower for the rest of this call, or as the settings have it again.
  void setSlower(bool on) {
    if (!_offered || on == _slower) return;
    _slower = on;
    _send('pace', {'on': on});
    notifyListeners();
  }

  /// He explains what he has just said in the learner's language.
  void explain() {
    if (_offered) _send('explain');
  }

  void _send(String want, [Map<String, Object?> more = const {}]) =>
      session.sendOwn(event, {'want': want, ...more});

  // ---- What the call says ------------------------------------------------------

  void _onOwn(LiveOwn e) {
    if (e.type != answer || !_live) return;
    if (e.data['ready'] == true) {
      if (_offered) return;
      _offered = true;
      notifyListeners();
      return;
    }
    if (_stage != HelpStage.coming || e.data['id'] != _id) return;
    _late?.cancel();
    _keywords = HelpText.read(e.data['keywords']);
    _answers = HelpText.read(e.data['answers']);
    _stage = _keywords.isNotEmpty
        ? HelpStage.keywords
        : _answers.isNotEmpty
        ? HelpStage.answers
        : HelpStage.none;
    _waitForThem();
    notifyListeners();
  }

  void _onSession() {
    final live = session.status == LiveStatus.live;
    final reconnecting = live && session.reconnecting;
    if (live != _live) {
      _live = live;
      final had = _offered || _stage != HelpStage.none || _question.isNotEmpty;
      _clear();
      _question = '';
      _offered = _slower = false;
      if (live) _send('ready');
      if (had) notifyListeners();
    } else if (_reconnecting && !reconnecting && live && !_offered) {
      _send('ready'); // (the first one may have been lost with the line)
    }
    _reconnecting = reconnecting;
    if (live) _follow();
  }

  /// Once the learner has spoken and he begins to answer, the help goes.
  void _follow() {
    final caption = session.tutorCaption;
    final before = _caption;
    _caption = caption;
    // (An answer he says for them is part of the help, not something new.)
    if (_said == null || _spoke && _begins(caption, before)) {
      final asked = _toAnswer(caption);
      if (asked != _question) {
        _question = asked;
        notifyListeners();
      }
    }
    if (_stage != HelpStage.keywords && _stage != HelpStage.answers) return;
    if (_spoke && caption.isNotEmpty && _begins(caption, before)) {
      _clear();
      notifyListeners();
      return;
    }
    final theirs = session.studentCaption;
    if (theirs != _saidBefore) {
      _saidBefore = '';
      if (theirs.isNotEmpty) _spoke = true;
    }
    // (An answer he says for them is part of the help, not something new.)
    if (_said != null && !_spoke) _askedAt = caption;
  }

  void _waitForThem() {
    _spoke = false;
    _saidBefore = session.studentCaption;
  }

  /// The last question of [caption], else its last sentence once the turn is
  /// over.
  String _toAnswer(String caption) {
    final said = [for (final m in _sentence.allMatches(caption)) m[0]!.trim()];
    final asked = said.where((s) => s.contains('?', s.length - 2)).lastOrNull;
    if (asked != null) return asked;
    return session.turn == CallTurn.tutor ? '' : said.lastOrNull ?? '';
  }

  /// A sentence and its sign. "17.30" is none, nor a question quoted within
  /// another sentence („Wann?“ fragt …).
  static final _sentence = RegExp(
    r'\S.*?[.!?…]+["“”»«]*(?=\s+[^\sa-zäöüß]|\s*$)',
  );

  /// Whether [caption] is a new turn of his, not [before] with more words
  /// (a long one loses its beginning to a "…").
  static bool _begins(String caption, String before) =>
      !caption.startsWith(before) && !caption.startsWith('…');

  void _clear() {
    _late?.cancel();
    _late = null;
    _stage = HelpStage.none;
    _keywords = _answers = const [];
    _said = null;
    _spoke = false;
  }

  @override
  void dispose() {
    _late?.cancel();
    session.removeListener(_onSession);
    unawaited(_own.cancel());
    super.dispose();
  }
}
