import '../appointments/appointments_place.dart';
import '../chat/chat_place.dart';
import '../exam/exam_place.dart';
import '../facts/facts_place.dart';
import '../letters/letters_place.dart';
import '../live/live_tutor_session.dart';
import '../shop/shop_place.dart';
import '../week/week_place.dart';
import 'place.dart';

/// Every feature with a page of its own, in the order the menu has them. Each
/// fills its own file; nobody has to touch this list for it.
const places = <Place>[
  ChatPlace(),
  AppointmentsPlace(),
  ExamPlace(),
  LettersPlace(),
  WeekPlace(),
  FactsPlace(),
  ShopPlace(),
];

/// The features this app has besides those with a page: the backend is asked
/// for these too. (What only happens in a call: `LiveTutorSession.shows`.)
const featuresWithoutPage = <String>{'invitation', 'level'};

/// The names of everything this app can show, for `?can=` of the start-up
/// call: the backend says which of them are on for the learner. A place that
/// isn't built yet isn't among them.
Set<String> featuresOf(List<Place> places) => {
  for (final place in places)
    if (place is! EmptyPlace) place.id,
  ...featuresWithoutPage,
  ...LiveTutorSession.shows,
};
