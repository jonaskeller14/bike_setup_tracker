import 'package:flutter/foundation.dart';

/// An inclusive range. A `null` bound leaves that side open.
@immutable
class NumericRange {
  final double? min;
  final double? max;

  const NumericRange({this.min, this.max});

  bool get isActive => min != null || max != null;

  bool contains(double value) => (min == null || value >= min!) && (max == null || value <= max!);

  Map<String, Object?> toJson() => {'min': min, 'max': max};

  /// A stored range whose min lies above its max comes back open, as the
  /// sliders cannot show one.
  factory NumericRange.fromJson(Map<String, Object?> json) {
    final min = (json['min'] as num?)?.toDouble();
    final max = (json['max'] as num?)?.toDouble();
    if (min != null && max != null && min > max) return const NumericRange();
    return NumericRange(min: min, max: max);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is NumericRange && min == other.min && max == other.max;

  @override
  int get hashCode => Object.hash(min, max);
}
