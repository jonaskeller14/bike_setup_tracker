import 'package:bike_setup_tracker/models/context/context_position.dart';
import 'package:bike_setup_tracker/models/feedback/feedback_comparison.dart';
import 'package:bike_setup_tracker/models/feedback/ride_feedback.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RideFeedback build({Set<FeedbackComparison>? comparisons}) => RideFeedback(
    id: 'f1',
    lastModified: DateTime.utc(2026, 10, 1),
    bike: 'bike1',
    setupId: 's2',
    stravaActivityId: 12345678901,
    dateTimeUTC: DateTime.utc(2026, 10, 1, 10),
    dateTimeLocal: DateTime(2026, 10, 1, 12),
    notes: 'Wet roots',
    position: const ContextPosition(latitude: 47.1, longitude: 8.2),
    comparisons:
        comparisons ??
        {
          const FeedbackComparison(referenceSetupId: 's1', outcome: 1),
          const FeedbackComparison(referenceSetupId: 's0', outcome: -2),
        },
  );

  group('RideFeedback JSON', () {
    test('roundtrips all fields', () {
      final feedback = build();
      final json = feedback.toJson();
      expect(json['version'], 1);
      final restored = RideFeedback.fromJson(json);
      expect(restored, feedback);
      expect(restored.hashCode, feedback.hashCode);
      expect(restored.stravaActivityId, 12345678901);
      expect(restored.dateTimeLocal.isUtc, isFalse);
    });

    test('reads data from before #120: observations are dropped, only overall comparisons stay', () {
      final json = build().toJson()
        ..['observations'] = [
          {'key': 'issue.front.comfort', 'value': 1, 'textValue': null},
        ]
        ..['comparisons'] = [
          {'referenceSetupId': 's1', 'aspect': 'overall', 'outcome': 1},
          {'referenceSetupId': 's1', 'aspect': 'front.comfort', 'outcome': -1},
          {'referenceSetupId': 's1', 'aspect': 'custom:arm-pump', 'outcome': 1},
        ];
      final restored = RideFeedback.fromJson(json);
      expect(restored.comparisons, {const FeedbackComparison(referenceSetupId: 's1', outcome: 1)});
      expect(restored.toJson().containsKey('observations'), isFalse);
    });

    test('reads a minimal JSON without children or context', () {
      final feedback = RideFeedback.fromJson(const {
        'bike': 'bike1',
        'setupId': 's1',
        'dateTimeUTC': '2026-10-01T10:00:00Z',
        'dateTimeLocal': '2026-10-01T12:00:00.000',
      });
      expect(feedback.comparisons, isEmpty);
      expect(feedback.stravaActivityId, isNull);
    });

    test('requires the local time', () {
      expect(() => RideFeedback.fromJson(build().toJson()..remove('dateTimeLocal')), throwsA(isA<TypeError>()));
    });

    test('rejects an unknown version', () {
      expect(() => RideFeedback.fromJson({...build().toJson(), 'version': 2}), throwsException);
    });
  });

  group('RideFeedback equality', () {
    test('ignores the order of comparisons', () {
      final a = build(
        comparisons: {
          const FeedbackComparison(referenceSetupId: 's1', outcome: 1),
          const FeedbackComparison(referenceSetupId: 's0', outcome: -2),
        },
      );
      final b = build(
        comparisons: {
          const FeedbackComparison(referenceSetupId: 's0', outcome: -2),
          const FeedbackComparison(referenceSetupId: 's1', outcome: 1),
        },
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('a different outcome makes it unequal', () {
      final other = build(
        comparisons: {
          const FeedbackComparison(referenceSetupId: 's1', outcome: 2),
        },
      );
      expect(other == build(), isFalse);
    });
  });

  group('RideFeedback copyWith', () {
    test('clears nullable fields with an explicit null', () {
      final cleared = build().copyWith(stravaActivityId: null, notes: null, position: null);
      expect(cleared.stravaActivityId, isNull);
      expect(cleared.notes, isNull);
      expect(cleared.position, isNull);
      expect(cleared.setupId, 's2');
    });

    test('keeps everything when nothing is passed', () {
      expect(build().copyWith(), build());
    });
  });

  test('deepCopy gets a new id and date, keeps the answers, drops context and Strava link', () {
    final original = build();
    final copy = original.deepCopy();
    expect(copy.id, isNot(original.id));
    expect(copy.dateTimeUTC.isAfter(original.dateTimeUTC), isTrue);
    expect(copy.position, isNull);
    expect(copy.stravaActivityId, isNull);
    expect(copy.notes, original.notes);
    expect(copy.comparisons, original.comparisons);
  });

  group('FeedbackComparison', () {
    test('validates the outcome against its range', () {
      expect(const FeedbackComparison(referenceSetupId: 's', outcome: -2).isValid, isTrue);
      expect(const FeedbackComparison(referenceSetupId: 's', outcome: 2).isValid, isTrue);
      expect(const FeedbackComparison(referenceSetupId: 's', outcome: 3).isValid, isFalse);
    });

    test('roundtrips through JSON', () {
      const comparison = FeedbackComparison(referenceSetupId: 's1', outcome: -1);
      expect(FeedbackComparison.fromJson(comparison.toJson()), comparison);
    });

    test('reads an overall answer from before #120 and skips the per-aspect ones', () {
      expect(
        FeedbackComparison.fromJson(const {'referenceSetupId': 's1', 'aspect': 'overall', 'outcome': 2}),
        const FeedbackComparison(referenceSetupId: 's1', outcome: 2),
      );
      expect(FeedbackComparison.fromJson(const {'referenceSetupId': 's1', 'aspect': 'rear.grip', 'outcome': 1}), isNull);
    });
  });
}
