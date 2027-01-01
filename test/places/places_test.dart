import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/places/place.dart';
import 'package:german_tutor_mobile/places/places.dart';

import 'fake_host.dart';

class _Built extends Place {
  const _Built();

  @override
  String get id => 'walk';

  @override
  Widget page(PlaceHost host, {String? item, required VoidCallback close}) =>
      const SizedBox();
}

class _Empty extends EmptyPlace {
  const _Empty();

  @override
  String get id => 'later';
}

void main() {
  test('each place of the app has a name of its own', () {
    final ids = [for (final place in places) place.id];
    expect(ids.toSet(), hasLength(ids.length));
    expect(ids, everyElement(matches(r'^[a-z_]+$')));
  });

  test('the backend is asked for what is built, never for an empty place', () {
    expect(featuresOf(const [_Built(), _Empty()]), {
      'walk',
      ...featuresWithoutPage,
      ...LiveTutorSession.shows,
    });
    // What the app understands in a call is no feature to be switched on: the
    // start doesn't ask for it.
    expect(
      featuresOf(places).intersection(LiveTutorSession.understands),
      isEmpty,
    );
  });

  test('an empty place shows nothing anywhere', () {
    final host = FakeHost(features: {'later'});
    const place = _Empty();
    expect(place.menu(host), isNull);
    expect(place.today(host), isNull);
    expect(place.settings(host, FakeRows()), isNull);
  });
}
