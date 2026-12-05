import '../models/setup.dart';

/// Which setups an analysis chart shows: a rule, or the rows ticked by hand.
enum SetupQuickPick {
  last3(3),
  last10(10),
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
    SetupQuickPick.bookmarked => {
      for (final setup in setups)
        if (setup.isBookmarked) setup.id,
    },
    SetupQuickPick.custom => throw ArgumentError.value(pick, 'pick', 'A custom selection has no rule to resolve'),
  };
}

/// The pick after [pick] when cycling: Last 3 → Last 10 → Bookmarked (only
/// with [offerBookmarked]) → Last 3. A custom selection starts over at Last 3.
SetupQuickPick nextQuickPick(SetupQuickPick pick, {required bool offerBookmarked}) => switch (pick) {
  SetupQuickPick.last3 => SetupQuickPick.last10,
  SetupQuickPick.last10 => offerBookmarked ? SetupQuickPick.bookmarked : SetupQuickPick.last3,
  SetupQuickPick.bookmarked || SetupQuickPick.custom => SetupQuickPick.last3,
};
