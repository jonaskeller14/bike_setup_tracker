import 'package:collection/collection.dart';

import '../setup.dart';
import 'feedback_comparison.dart';
import 'ride_feedback.dart';

extension RideFeedbackSummary on RideFeedback {
  FeedbackComparison? get overallComparison => comparisons.firstWhereOrNull((c) => c.isValid);

  /// The valid comparisons, the most recent reference first.
  List<FeedbackComparison> overallComparisons(Map<String, Setup> setups) => comparisons
      .where((c) => c.isValid)
      .sortedBy<DateTime>(
        (c) => setups[c.referenceSetupId]?.datetime ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      )
      .reversed
      .toList();

  /// The setup active on the bike at the feedback's time among [setups], for
  /// exports that only hold a selection rather than the repository.
  Setup? ratedSetupIn(Map<String, Setup> setups) => setups.values
      .where((s) => s.bike == bike && !s.isDeleted && !s.datetime.isAfter(dateTimeUTC))
      .sorted((a, b) => a.datetime.compareTo(b.datetime))
      .lastOrNull;
}
