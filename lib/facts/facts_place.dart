import '../places/place.dart';

/// What the tutor knows of the learner's life.
/// Not built yet; once it is, it extends [Place].
class FactsPlace extends EmptyPlace {
  const FactsPlace();

  @override
  String get id => 'facts';
}
