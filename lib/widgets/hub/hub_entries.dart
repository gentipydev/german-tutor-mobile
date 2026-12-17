import 'package:flutter/foundation.dart';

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
  });

  /// Heute (the course): today's plan, one thing to do next ([line], as
  /// `TodayPlan.line` says it).
  factory HubEntry.today({
    required String line,
    required String lineEn,
    required VoidCallback onOpen,
  }) => HubEntry(
    id: todayId,
    title: 'Heute',
    titleEn: 'Today',
    line: line,
    lineEn: lineEn,
    drawing: HubDrawing.sunrise,
    onOpen: onOpen,
  );

  static const todayId = 'today';

  /// The topic trainings.
  factory HubEntry.topics(VoidCallback onOpen) => HubEntry(
    id: 'topics',
    title: 'Themen',
    titleEn: 'Topics',
    line: 'Kurze Trainings für den Alltag.',
    lineEn: 'Short practice for everyday life.',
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
}
