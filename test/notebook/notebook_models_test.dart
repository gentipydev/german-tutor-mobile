import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/notebook/demo_notebook.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';

void main() {
  test('the demo reads through the models, unknown keys and all', () async {
    final demo = DemoNotebook(delay: Duration.zero, reviewPolls: 0);
    final overview = await demo.overview();
    expect(overview.level, 'B1');
    expect(overview.help, isFalse);
    expect(overview.latest!.status, ReviewStatus.done);
    expect(overview.latest!.recapDe, startsWith('Wir haben über deine Reise'));
    expect(overview.justMastered.single.labelDe, 'Verb an Position 2');
    expect(overview.upNext!.key, 'tense.perfekt_auxiliary');
    final practice = await demo.practice();
    expect(
      [
        practice.practising.length,
        practice.improving.length,
        practice.mastered.length,
      ],
      [3, 2, 1],
    );
    expect(practice.improving.first.cleanSessions, 2);
    final words = await demo.words();
    expect(words.items, hasLength(8));
    expect(words.next, isNotNull);
    expect(words.items.first.isNew, isTrue);
    expect(
      words.items.firstWhere((w) => w.lemma == 'umsteigen').article,
      isNull,
    );
    final talk = await demo.conversation('demo-hamburg');
    expect(talk.marks, hasLength(3));
    expect(talk.marks.where((m) => !m.placed), hasLength(1));
    final placed = talk.marks.first;
    final line = talk.turns.firstWhere((t) => t.seq == placed.turnSeq).text;
    expect(
      line.substring(placed.start!, placed.end!),
      'Ich habe nach Hamburg gefahren',
    );
  });

  test('what it can\'t read becomes nothing, not a crash', () {
    final overview = NotebookOverview.fromJson({
      'level': 7,
      'help': 'yes',
      'stats': 'many',
      'latest': [],
      'just_mastered': [
        1,
        {'key': 'gender.noun', 'label_de': 'der, die oder das?'},
      ],
    });
    expect(overview.level, '');
    expect(overview.help, isFalse);
    expect(overview.stats.conversations, 0);
    expect(overview.latest, isNull);
    expect(overview.justMastered.single.key, 'gender.noun');
    expect(overview.isEmpty, isTrue);

    // (An exam letter's mistakes are there without a conversation.)
    for (final what in ['words', 'practising', 'improving', 'mastered']) {
      final one = NotebookOverview.fromJson({
        'level': 'A2',
        'stats': {what: 1},
      });
      expect(one.isEmpty, isFalse, reason: what);
    }

    final word = NotebookWord.fromJson({
      'id': 3,
      'lemma': 'Tisch',
      'article': 'dem',
      'source': 'stolen',
      'first_seen_at': 'not a date',
    });
    expect(word.article, isNull);
    expect(word.source, WordSource.taught);
    expect(word.firstSeenAt.millisecondsSinceEpoch, 0);

    // A mark whose offsets make no sense shows under its line instead.
    for (final (start, end) in [(5, 3), (-1, 4), (2, null), (null, null)]) {
      final mark = CorrectionMark.fromJson({
        'turn_seq': 1,
        'start': start,
        'end': end,
        'said': 'x',
        'correct': 'y',
        'key': 'k',
        'label_de': 'L',
      });
      expect(mark.placed, isFalse, reason: '$start-$end');
    }
    expect(ReviewStatus.parse('archived'), ReviewStatus.none);
    expect(PatternStatus.parse(null), PatternStatus.active);
  });

  // (The polish of 2026-12-17: a finished topic's words go into the
  // notebook by themselves, each with its topic's title.)
  test('a word that came with a topic: its source, and the topic\'s '
      'title', () {
    Json word({Object? source, Object? title}) => {
      'id': 9,
      'lemma': 'Kasse',
      'article': 'die',
      'gloss': 'checkout',
      'source': ?source,
      'topic_title': ?title,
      'times_seen': 1,
      'first_seen_at': '2026-12-16T10:00:00Z',
      'last_seen_at': '2026-12-16T10:00:00Z',
    };
    expect(WordSource.parse('topic'), WordSource.topic);
    final topic = NotebookWord.fromJson(
      word(source: 'topic', title: 'Im Supermarkt'),
    );
    expect(topic.source, WordSource.topic);
    expect(topic.topicTitle, 'Im Supermarkt');
    // The rest of it reads as before.
    expect(
      (topic.lemma, topic.article, topic.gloss),
      ('Kasse', 'die', 'checkout'),
    );

    // One that came another way keeps its own source, and the title beside
    // it.
    final saved = NotebookWord.fromJson(
      word(source: 'saved', title: 'Im Supermarkt'),
    );
    expect(saved.source, WordSource.saved);
    expect(saved.topicTitle, 'Im Supermarkt');
    final taught = NotebookWord.fromJson(
      word(source: 'taught', title: 'Beim Bäcker'),
    );
    expect(taught.source, WordSource.taught);
    expect(taught.topicTitle, 'Beim Bäcker');

    // No title, an empty one, or one that isn't text: none.
    for (final title in [null, '', '  ', 7]) {
      expect(
        NotebookWord.fromJson(word(source: 'topic', title: title)).topicTitle,
        isNull,
        reason: '$title',
      );
    }
    // A backend from before knows no topics: nothing of one.
    final before = NotebookWord.fromJson(word(source: 'asked'));
    expect(before.source, WordSource.asked);
    expect(before.topicTitle, isNull);
    final day = DateTime(2026, 12, 16);
    expect(
      NotebookWord(
        id: 1,
        lemma: 'Tisch',
        firstSeenAt: day,
        lastSeenAt: day,
      ).topicTitle,
      isNull,
    );
  });

  test('a conversation in writing says so, an older backend never does', () {
    const json = {'id': 'a', 'started_at': '2026-12-24T09:00:00Z'};
    expect(ConversationSummary.fromJson(json).written, isFalse);
    const written = {...json, 'written': true};
    expect(ConversationSummary.fromJson(written).written, isTrue);
    expect(ConversationDetail.fromJson(written).written, isTrue);
    expect(LatestConversation.fromJson(written).written, isTrue);
  });
}
