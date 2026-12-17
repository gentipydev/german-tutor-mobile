import 'package:flutter/foundation.dart';

import '../../course/today.dart';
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

  /// Heute (the course): today's plan and how the day is going, on a card
  /// of its own across the page (`TodayCard`). [onItem]: what of the plan
  /// was tapped (null: nothing is planned yet).
  factory HubEntry.today({
    required TodayView view,
    required ValueChanged<TodayItem?> onItem,
  }) => HubEntry(
    id: todayId,
    title: 'Heute',
    titleEn: 'Today',
    line: view.plan.line.de,
    lineEn: view.plan.line.en,
    drawing: HubDrawing.sunrise,
    onOpen: () => onItem(view.plan.next),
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

  /// Heute's plan and day, and what a tap on one of its lines does; null
  /// for any other place.
  final TodayView? today;
  final ValueChanged<TodayItem?>? onItem;
}
