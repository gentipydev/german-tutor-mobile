import 'package:flutter/widgets.dart';

import '../data/course_state_repository.dart';
import '../grammar/grammar.dart';
import '../grammar/grammar_learner.dart';
import '../learner/learner_profile.dart';
import '../places/place.dart';
import '../review/review_session.dart';
import '../theme/app_tokens.dart';
import '../theme/system_bars.dart';
import '../theme/theme_context.dart';
import '../widgets/ambient_backdrop.dart';
import 'level_check.dart';

/// A page beside Themen that the gate shows, one of the course's or a
/// feature's own, with what it needs as it was when it opened.
sealed class CoursePlace {
  const CoursePlace();
}

/// Wiederholen: today's session.
class ReviewPlace extends CoursePlace {
  const ReviewPlace(this.plan, this.cards);

  final ReviewPlan plan;
  final Map<String, KeptCard> cards;
}

/// Grammatik: one card, or (null) the list.
class GrammarPlace extends CoursePlace {
  const GrammarPlace(this.pattern);

  final String? pattern;
}

/// The Stufen-Check of [level]; [passed]: at the next level's offer.
class LevelCheckPlace extends CoursePlace {
  const LevelCheckPlace(this.level, this.items, {required this.passed});

  final CefrLevel level;
  final List<CheckItem> items;
  final bool passed;
}

/// A feature's own page, at [item] (null: its beginning).
class FeaturePlace extends CoursePlace {
  const FeaturePlace(this.place, {this.item});

  final Place place;
  final String? item;
}

/// The course in the notebook's Üben: the review, the rules. Its pages open
/// over the notebook; the tutor stays as they are under them.
class NotebookCourse {
  const NotebookCourse({
    required this.grammar,
    required this.learner,
    required this.review,
    required this.openReview,
    required this.openGrammar,
  });

  final GrammarSet grammar;
  final GrammarLearner learner;

  /// Today's review, as it stands now.
  final ReviewPlan Function() review;
  final void Function(BuildContext context) openReview;

  /// The card of a pattern, or (null) the list.
  final void Function(BuildContext context, String? pattern) openGrammar;
}

/// A course page over another page: it fades in over it and out again, on
/// its own wash. It runs to the screen's lower edge, under the system's bar
/// ([ClearBars]).
class CourseRoute extends PageRouteBuilder<void> {
  CourseRoute({required WidgetBuilder builder, required BuildContext context})
    : super(
        transitionDuration: context.motion(AppMotion.enter),
        reverseTransitionDuration: context.motion(AppMotion.standard),
        pageBuilder: (context, _, _) => ClearBars(
          paper: context.tutorColors.ambientWashBottom,
          child: AmbientWash(child: Builder(builder: builder)),
        ),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: AppMotion.curveEnter,
          ),
          child: child,
        ),
      );
}
