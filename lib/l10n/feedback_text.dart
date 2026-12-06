import '../models/feedback/feedback_comparison.dart';
import '../models/feedback/feedback_summary.dart';
import '../models/feedback/ride_feedback.dart';
import '../models/setup.dart';
import 'app_localizations.dart';
import 'entity_names.dart';

extension RideFeedbackText on RideFeedback {
  /// "Slightly better than S5", from the overall comparison.
  String? verdict(Map<String, Setup> setups, AppLocalizations l10n) {
    final comparison = overallComparison;
    return comparison == null ? null : _verdictOf(comparison, setups, l10n);
  }

  /// One verdict per overall comparison, the most recent reference first.
  List<String> verdicts(Map<String, Setup> setups, AppLocalizations l10n) =>
      [for (final comparison in overallComparisons(setups)) _verdictOf(comparison, setups, l10n)];
}

String _verdictOf(FeedbackComparison comparison, Map<String, Setup> setups, AppLocalizations l10n) {
  final reference = setups[comparison.referenceSetupId]?.label(l10n) ?? l10n.feedbackDeletedSetup;
  return switch (comparison.outcome) {
    -2 => l10n.feedbackVerdictWorse(reference),
    -1 => l10n.feedbackVerdictSlightlyWorse(reference),
    0 => l10n.feedbackVerdictSame(reference),
    1 => l10n.feedbackVerdictSlightlyBetter(reference),
    2 => l10n.feedbackVerdictBetter(reference),
    _ => throw ArgumentError.value(comparison.outcome, 'outcome'),
  };
}
