import 'dart:math';

/// A slider track from 0 that just covers [dataMax], or [fallbackMax] while
/// there is no data. The step is the finest of 1, 2 or 5 × 10ⁿ that keeps the
/// track within [maxDivisions], and the track end is the next multiple of it,
/// so both thumb values and the end stay round numbers.
({double max, double step}) sliderBounds(double? dataMax, {required double fallbackMax, int maxDivisions = 40}) {
  final target = dataMax == null || dataMax <= 0 ? fallbackMax : dataMax;
  // The epsilon keeps floating-point noise (e.g. 30.000000000000004) from adding a division.
  int divisionsFor(double step) => (target / step - 1e-9).ceil();

  // 10 × magnitude always fits, as magnitude ≥ target / maxDivisions / 10.
  final magnitude = pow(10, (log(target / maxDivisions) / ln10).floor()).toDouble();
  final step = const [1, 2, 5, 10].map((f) => f * magnitude).firstWhere((s) => divisionsFor(s) <= maxDivisions);
  return (max: divisionsFor(step) * step, step: step);
}

/// A slider track that just covers [dataMin]..[dataMax], or
/// [fallbackMin]..[fallbackMax] while there is no data. It spans at least ten
/// of [minStep], a step as [sliderBounds] picks it but never finer than
/// [minStep], and both ends are multiples of the step, so it may start below 0.
({double min, double max, double step}) sliderRangeBounds(
  double? dataMin,
  double? dataMax, {
  required double fallbackMin,
  required double fallbackMax,
  required double minStep,
  int maxDivisions = 40,
}) {
  final hasData = dataMin != null && dataMax != null;
  final low = hasData ? dataMin : fallbackMin;
  final high = max(hasData ? dataMax : fallbackMax, low + 10 * minStep);
  final span = high - low;
  final divisions = min(maxDivisions, (span / minStep + 1e-9).floor());
  final step = sliderBounds(span, fallbackMax: span, maxDivisions: divisions).step;
  // The epsilons keep floating-point noise from adding a step at either end.
  return (min: (low / step + 1e-9).floor() * step, max: (high / step - 1e-9).ceil() * step, step: step);
}
