import 'package:collection/collection.dart';

import '../models/setup.dart';

/// Which setups an analysis chart shows: a rule, or the rows ticked by hand.
enum SetupQuickPick {
  last3(3),
  last10(10),
  all(null),
  bookmarked(null),
  custom(null);

  /// How many of the newest setups the pick takes, for the "Last N" picks.
  final int? count;

  const SetupQuickPick(this.count);
}

/// The ids [pick] selects from [setups]. "Last N" is always the newest N by
/// date, whatever order [setups] come in. A [SetupQuickPick.custom] selection
/// has no rule, so it can't be resolved.
Set<String> quickPickSetupIds(SetupQuickPick pick, Iterable<Setup> setups) {
  return switch (pick) {
    SetupQuickPick.last3 || SetupQuickPick.last10 =>
      (setups.toList()..sort((a, b) {
            final byDate = b.datetime.compareTo(a.datetime);
            // Same timestamp: keep the result independent of the input order.
            return byDate != 0 ? byDate : a.id.compareTo(b.id);
          }))
          .take(pick.count!)
          .map((setup) => setup.id)
          .toSet(),
    SetupQuickPick.all => {for (final setup in setups) setup.id},
    SetupQuickPick.bookmarked => {
      for (final setup in setups)
        if (setup.isBookmarked) setup.id,
    },
    SetupQuickPick.custom => throw ArgumentError.value(pick, 'pick', 'A custom selection has no rule to resolve'),
  };
}

/// The picks the chip cycles through for [setupCount] setups, in cycle order. A
/// "Last N" pick is offered only while it selects fewer setups than All.
List<SetupQuickPick> offeredQuickPicks(int setupCount, {required bool offerBookmarked}) => [
  for (final pick in [SetupQuickPick.last3, SetupQuickPick.last10])
    if (setupCount > pick.count!) pick,
  SetupQuickPick.all,
  if (offerBookmarked) SetupQuickPick.bookmarked,
];

/// The pick after [pick] in [offered], wrapping around. A pick that isn't
/// offered (Custom, Bookmarked with no bookmark left) starts over at the first.
SetupQuickPick nextQuickPick(SetupQuickPick pick, List<SetupQuickPick> offered) {
  final index = offered.indexOf(pick);
  return index == -1 ? offered.first : offered[(index + 1) % offered.length];
}

/// [pick], or All for a "Last N" pick that is no longer offered: it would select
/// every setup anyway.
SetupQuickPick storedQuickPick(SetupQuickPick pick, List<SetupQuickPick> offered) =>
    pick.count != null && !offered.contains(pick) ? SetupQuickPick.all : pick;

/// The offered pick that selects exactly [selectedIds] from [setups], trying
/// [preferred] first; null when none does, so the selection is a custom one.
SetupQuickPick? quickPickMatching(
  Set<String> selectedIds,
  Iterable<Setup> setups,
  List<SetupQuickPick> offered, {
  SetupQuickPick? preferred,
}) {
  final candidates = [if (preferred != null && offered.contains(preferred)) preferred, ...offered];
  return candidates.firstWhereOrNull(
    (pick) => const SetEquality<String>().equals(quickPickSetupIds(pick, setups), selectedIds),
  );
}
