import 'package:flutter/foundation.dart';

import '../../course/today.dart';
import '../../places/place.dart';
import 'hub_drawings.dart';

/// A place the menu on the tutor page leads to (2026-12-15). The menu shows
/// whichever the page has: a new feature is one more entry.
@immutable
class HubEntry {
  const HubEntry({
    required this.id,
    required this.title,
    required this.titleEn,
    required this.line,
    required this.lineEn,
    required this.drawing,
    required this.onOpen,
    this.today,
    this.onItem,
  });

  /// Heute (the course): one suggestion for today and how the day is going,
  /// on a card of its own across the page (`TodayCard`). [onItem]: the
  /// suggestion, tapped (null: nothing to suggest: the course, Themen).
  /// (Since 2026-12-18 the plan's first that isn't a Sprechzeit:
  /// [TodayPlan.suggestion].)
  factory HubEntry.today({
    required TodayView view,
    required ValueChanged<TodayItem?> onItem,
  }) => HubEntry(
    id: todayId,
    title: 'Heute',
    titleEn: 'Today',
    line: view.plan.suggestionLine.de,
    lineEn: view.plan.suggestionLine.en,
    drawing: HubDrawing.sunrise,
    onOpen: () => onItem(view.plan.suggestion),
    today: view,
    onItem: onItem,
  );

  static const todayId = 'today';

  /// The topic trainings; for a learner with the course, the course.
  factory HubEntry.topics(VoidCallback onOpen, {bool course = false}) =>
      HubEntry(
        id: 'topics',
        title: 'Themen',
        titleEn: 'Topics',
        line: course
            ? 'Der Kurs, Schritt für Schritt.'
            : 'Kurze Trainings für den Alltag.',
        lineEn: course
            ? 'The course, step by step.'
            : 'Short practice for everyday life.',
        drawing: HubDrawing.cards,
        onOpen: onOpen,
      );

  /// Grammatik (the course, A0–A2): every rule with its exercises, beside
  /// Themen (2026-12-18; before, a place in the notebook's Üben).
  factory HubEntry.grammar(VoidCallback onOpen) => HubEntry(
    id: grammarId,
    title: 'Grammatik',
    titleEn: 'Grammar',
    line: 'Alle Regeln mit Übungen.',
    lineEn: 'All the rules, with exercises.',
    drawing: HubDrawing.tiles,
    onOpen: onOpen,
  );

  static const grammarId = 'grammar';

  /// A feature's own page, as it describes itself ([PlaceCard]).
  factory HubEntry.place(String place, PlaceCard card, VoidCallback onOpen) =>
      HubEntry(
        id: 'place-$place',
        title: card.title,
        titleEn: card.titleEn,
        line: card.line,
        lineEn: card.lineEn,
        drawing: card.drawing,
        onOpen: onOpen,
      );

  /// The notebook.
  factory HubEntry.notebook(VoidCallback onOpen) => HubEntry(
    id: 'notebook',
    title: 'Notizbuch',
    titleEn: 'Notebook',
    line: 'Wörter, Übungen und Gespräche.',
    lineEn: 'Words, practice and conversations.',
    drawing: HubDrawing.book,
    onOpen: onOpen,
  );

  /// The settings.
  factory HubEntry.settings(VoidCallback onOpen) => HubEntry(
    id: 'settings',
    title: 'Einstellungen',
    titleEn: 'Settings',
    line: 'Tempo, Erklärungen, Ziele.',
    lineEn: 'Pace, explanations, goals.',
    drawing: HubDrawing.sliders,
    onOpen: onOpen,
  );

  final String id;

  /// Its name, and what's there, in German; in English for A0–A1.
  final String title, titleEn, line, lineEn;

  final HubDrawing drawing;
  final VoidCallback onOpen;

  /// Heute's plan and day, and what a tap on its suggestion does; null for
  /// any other place.
  final TodayView? today;
  final ValueChanged<TodayItem?>? onItem;
}
