import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/places/place.dart';
import 'package:german_tutor_mobile/widgets/hub/hub_drawings.dart';

import 'fake_host.dart';

/// A feature as small as one can be, as the others write theirs.
class _Walk extends Place {
  const _Walk();

  @override
  String get id => 'walk';

  @override
  PlaceCard? menu(PlaceHost host) => host.level == null
      ? null
      : const PlaceCard(
          title: 'Spaziergang',
          titleEn: 'A walk',
          line: 'Draußen sprechen.',
          lineEn: 'Speaking outside.',
          drawing: HubDrawing.cards,
        );

  @override
  Widget page(PlaceHost host, {String? item, required VoidCallback close}) =>
      Column(
        children: [
          Text(item ?? 'Los', textDirection: TextDirection.ltr),
          TextButton(
            onPressed: () {
              host.note('walk.begun');
              host.call(CallRequest(play: 'walk', item: item));
            },
            child: const Text('Anfangen'),
          ),
          TextButton(onPressed: close, child: const Text('Zurück')),
        ],
      );
}

void main() {
  testWidgets('a place is built and tried against its host alone', (
    tester,
  ) async {
    final host = FakeHost(features: {'walk'});
    var closed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: const _Walk().page(host, item: 'park', close: () => closed++),
        ),
      ),
    );
    await tester.tap(find.text('Anfangen'));
    await tester.tap(find.text('Zurück'));

    expect(host.calls, [const CallRequest(play: 'walk', item: 'park')]);
    expect(host.noted, ['walk.begun']);
    expect(closed, 1);
    expect(host.on('walk'), isTrue);
    expect(host.on('chat'), isFalse);
  });

  test('a place is nowhere unless it says so', () {
    final host = FakeHost(level: null);
    const place = _Walk();
    expect(place.menu(host), isNull);
    expect(place.today(host), isNull);
    expect(place.settings(host, FakeRows()), isNull);
    expect(place.menu(host..level = CefrLevel.a1)?.title, 'Spaziergang');
    expect(host.help, isTrue);
  });
}
