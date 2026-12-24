import '../places/place.dart';

/// The speaking exams. Not built yet; once it is, it extends [Place].
class ExamPlace extends EmptyPlace {
  const ExamPlace();

  @override
  String get id => 'exam';
}
