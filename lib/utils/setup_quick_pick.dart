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

/// Whether "All" selects more than the largest "Last N" pick among [setupCount]
/// setups.
bool offersAllPick(int setupCount) => setupCount > SetupQuickPick.last10.count!;

/// The pick after [pick] when cycling: Last 3 → Last 10 → All (only with
/// [offerAll]) → Bookmarked (only with [offerBookmarked]) → Last 3. A custom
/// selection starts over at Last 3.
SetupQuickPick nextQuickPick(SetupQuickPick pick, {required bool offerAll, required bool offerBookmarked}) {
  final afterAll = offerBookmarked ? SetupQuickPick.bookmarked : SetupQuickPick.last3;
  return switch (pick) {
    SetupQuickPick.last3 => SetupQuickPick.last10,
    SetupQuickPick.last10 => offerAll ? SetupQuickPick.all : afterAll,
    SetupQuickPick.all => afterAll,
    SetupQuickPick.bookmarked || SetupQuickPick.custom => SetupQuickPick.last3,
  };
}
