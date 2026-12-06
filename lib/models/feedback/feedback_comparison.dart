import 'package:flutter/foundation.dart';

/// The feedback's resolved setup compared with [referenceSetupId]. The rated
/// side is not stored, so it follows re-resolution; the reference never moves.
@immutable
class FeedbackComparison {
  static const int minOutcome = -2;
  static const int maxOutcome = 2;

  final String referenceSetupId;

  /// [minOutcome] … [maxOutcome]; positive means the rated setup is better.
  final int outcome;

  const FeedbackComparison({
    required this.referenceSetupId,
    required this.outcome,
  });

  bool get isValid => outcome >= minOutcome && outcome <= maxOutcome;

  Map<String, dynamic> toJson() => {
    'referenceSetupId': referenceSetupId,
    'outcome': outcome,
  };

  /// Null for a per-aspect answer from before #120, which only the overall
  /// comparison survived.
  static FeedbackComparison? fromJson(Map<String, dynamic> json) {
    final aspect = json['aspect'] as String?;
    if (aspect != null && aspect != 'overall') return null;
    return FeedbackComparison(
      referenceSetupId: json['referenceSetupId'] as String,
      outcome: (json['outcome'] as num).toInt(),
    );
  }

  FeedbackComparison copyWith({
    Object? referenceSetupId = const _Sentinel(),
    Object? outcome = const _Sentinel(),
  }) {
    return FeedbackComparison(
      referenceSetupId: referenceSetupId is _Sentinel ? this.referenceSetupId : (referenceSetupId as String),
      outcome: outcome is _Sentinel ? this.outcome : (outcome as int),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is FeedbackComparison && referenceSetupId == other.referenceSetupId && outcome == other.outcome;
  }

  @override
  int get hashCode => Object.hash(referenceSetupId, outcome);

  @override
  String toString() => 'FeedbackComparison($referenceSetupId, $outcome)';
}

class _Sentinel {
  const _Sentinel();
}
