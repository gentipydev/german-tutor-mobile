import '../places/place.dart';

/// The page of the week. Not built yet; once it is, it extends [Place].
class WeekPlace extends EmptyPlace {
  const WeekPlace();

  @override
  String get id => 'week';
}
