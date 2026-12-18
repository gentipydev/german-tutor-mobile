import 'package:flutter/material.dart';

import '../../theme/app_tokens.dart';
import '../../theme/theme_context.dart';
import '../../tutors/tutor.dart';
import '../loose_columns.dart';
import '../notebook/notebook_parts.dart';
import '../rise.dart';
import '../spoken_language.dart';
import '../topics/topic_parts.dart';
import '../tutor_placement.dart';
import 'hub_entries.dart';
import 'today_card.dart';

/// The menu on the tutor page (2026-12-15): the tutor has made room, in
/// their portrait at the top left ([PortraitGeometry]); beside it who they
/// are, and under it the places the page leads to, as soft glass cards
/// loose in two columns ([LooseColumns]), each with its drawing; at the end,
/// while developing, a quiet way to the expression tour.
///
/// Only the menu's own things: the portrait is the tutor themselves, drawn
/// over this by the page's stage. Fill the safe area with it.
class HubView extends StatelessWidget {
  const HubView({
    super.key,
    required this.geometry,
    required this.tutor,
    required this.entries,
    required this.help,
    required this.headIn,
    required this.cardsIn,
    required this.drawn,
    required this.cardKey,
    this.growing,
    this.onTour,
  });

  final PortraitGeometry geometry;
  final Tutor tutor;
  final List<HubEntry> entries;

  /// English under the German (A0–A1).
  final bool help;

  /// The words beside the portrait, coming in (0–1).
  final Animation<double> headIn;

  /// The cards, coming in one after another (`RiseIn`).
  final Animation<double> cardsIn;

  /// Their drawings, drawing themselves.
  final Animation<double> drawn;

  /// Each card's key, by its entry's id: where the page measures it.
  final GlobalKey Function(String id) cardKey;

  /// The entry whose card is growing into its page: its words are gone.
  final String? growing;

  /// The expression tour (while developing); null: no way there.
  final VoidCallback? onTour;

  static const tour = 'Expression tour';

  @override
  Widget build(BuildContext context) {
    final count = entries.length + (onTour == null ? 0 : 1);
    // Heute across the page, then the places in their two columns.
    final today = entries.isNotEmpty && entries.first.today != null
        ? entries.first
        : null;
    final places = today == null ? entries : entries.sublist(1);
    final before = today == null ? 0 : 1;
    Widget card(HubEntry entry, int i) => RiseIn(
      progress: cardsIn,
      index: i,
      count: count,
      child: KeyedSubtree(
        key: cardKey(entry.id),
        child: hubCardOf(
          entry,
          help: help,
          drawn: drawn,
          arrived: cardsIn,
          showWords: growing != entry.id,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: geometry.slot.top),
        Padding(
          padding: EdgeInsets.only(left: geometry.textLeft, right: Space.lg),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: geometry.slot.height),
            child: Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1,
              child: Rise(
                progress: headIn,
                rise: AppMotion.enterRise,
                child: _Who(tutor: tutor, help: help),
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.lg),
        Expanded(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (today != null) ...[
                  card(today, 0),
                  const SizedBox(height: Space.md),
                ],
                LooseColumns(
                  count: places.length,
                  oneColumn: LooseColumns.oneColumnFor(context),
                  itemBuilder: (context, i) => card(places[i], before + i),
                ),
                if (onTour case final onTour?)
                  RiseIn(
                    progress: cardsIn,
                    index: entries.length,
                    count: count,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: onTour,
                        style: TextButton.styleFrom(
                          foregroundColor: context.colors.onSurfaceVariant,
                        ),
                        icon: const Icon(
                          Icons.theater_comedy_outlined,
                          size: 18,
                        ),
                        label: const Text(tour),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Who the tutor is, beside their portrait.
class _Who extends StatelessWidget {
  const _Who({required this.tutor, required this.help});

  final Tutor tutor;
  final bool help;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        attributedLabel: german('${tutor.name}, ${tutor.gender.noun}'),
        excludeSemantics: true,
        child: Text(
          tutor.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.titleLarge?.copyWith(
            color: context.colors.onSurface,
          ),
        ),
      ),
      GermanText(
        tutor.gender.noun,
        maxLines: 1,
        style: context.text.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      if (help) const HelpLine('Your tutor'),
    ],
  );
}
