import '../places/place.dart';

/// The learner's own appointments.
/// Not built yet; once it is, it extends [Place].
class AppointmentsPlace extends EmptyPlace {
  const AppointmentsPlace();

  @override
  String get id => 'appointments';
}
