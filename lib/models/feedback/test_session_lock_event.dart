import 'package:flutter/foundation.dart';

import '../adjustment/adjustment.dart';
import '../setup.dart';

/// A rider's decision between two runs: [adjustmentId] locked at [value], or
/// released when [value] is null.
@immutable
class TestSessionLockEvent {
  final String adjustmentId;
  final AdjustmentValue? value;
  final DateTime atUTC;
  final DateTime atLocal;

  TestSessionLockEvent({
    required this.adjustmentId,
    required this.value,
    required DateTime atUTC,
    required this.atLocal,
  }) : atUTC = atUTC.toUtc();

  bool get isRelease => value == null;

  /// One lock event per entry of [locks], all at the same time.
  static List<TestSessionLockEvent> lockedAt(
    Map<String, AdjustmentValue> locks, {
    required DateTime atUTC,
    required DateTime atLocal,
  }) => [
    for (final MapEntry(:key, :value) in locks.entries)
      TestSessionLockEvent(adjustmentId: key, value: value, atUTC: atUTC, atLocal: atLocal),
  ];

  /// The locks that hold after [events], applied in order.
  static Map<String, AdjustmentValue> locksAfter(Iterable<TestSessionLockEvent> events) {
    final locks = <String, AdjustmentValue>{};
    for (final event in events) {
      if (event.value case final value?) {
        locks[event.adjustmentId] = value;
      } else {
        locks.remove(event.adjustmentId);
      }
    }
    return locks;
  }

  Map<String, dynamic> toJson() => {
    'adjustmentId': adjustmentId,
    'value': value == null ? null : Setup.adjustmentValuesToJson({adjustmentId: value!})[adjustmentId],
    'atUTC': atUTC.toIso8601String(),
    'atLocal': atLocal.toIso8601String(),
  };

  /// [adjustmentTypes] decodes the value; without its type it stays unresolved.
  factory TestSessionLockEvent.fromJson(
    Map<String, dynamic> json, {
    Map<String, AdjustmentType> adjustmentTypes = const {},
  }) {
    final adjustmentId = json['adjustmentId'] as String;
    return TestSessionLockEvent(
      adjustmentId: adjustmentId,
      value: Setup.adjustmentValuesFromJson({
        adjustmentId: json['value'],
      }, adjustmentTypes: adjustmentTypes)[adjustmentId],
      atUTC: DateTime.parse(json['atUTC'] as String),
      atLocal: DateTime.parse(json['atLocal'] as String),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TestSessionLockEvent &&
          adjustmentId == other.adjustmentId &&
          value == other.value &&
          atUTC == other.atUTC &&
          atLocal == other.atLocal;

  @override
  int get hashCode => Object.hash(adjustmentId, value, atUTC, atLocal);
}
