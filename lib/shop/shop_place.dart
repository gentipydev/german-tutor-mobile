import '../places/place.dart';

/// What can be bought. Not built yet; once it is, it extends [Place].
class ShopPlace extends EmptyPlace {
  const ShopPlace();

  @override
  String get id => 'shop';
}
