import 'package:bike_setup_tracker/utils/slider_bounds.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sliderBounds', () {
    test('rounds the data max up to the next round step', () {
      expect(sliderBounds(143, fallbackMax: 150), (max: 145.0, step: 5.0));
      expect(sliderBounds(1840, fallbackMax: 3000), (max: 1850.0, step: 50.0));
      expect(sliderBounds(23.4, fallbackMax: 150), (max: 24.0, step: 1.0));
    });

    test('keeps a max that already is a multiple of the step', () {
      expect(sliderBounds(150, fallbackMax: 100), (max: 150.0, step: 5.0));
      expect(sliderBounds(3000, fallbackMax: 100), (max: 3000.0, step: 100.0));
    });

    test('uses the fallback without data', () {
      expect(sliderBounds(null, fallbackMax: 150), (max: 150.0, step: 5.0));
      expect(sliderBounds(0, fallbackMax: 3000), (max: 3000.0, step: 100.0));
      expect(sliderBounds(null, fallbackMax: 100), (max: 100.0, step: 5.0));
      expect(sliderBounds(null, fallbackMax: 10000), (max: 10000.0, step: 500.0));
    });

    test('never exceeds the division budget and always covers the data', () {
      for (final dataMax in [0.3, 7.0, 41.0, 81.0, 99.9, 401.0, 2345.6, 98765.0]) {
        final bounds = sliderBounds(dataMax, fallbackMax: 150);
        final divisions = (bounds.max / bounds.step).round();
        expect(divisions, inInclusiveRange(1, 40), reason: '$dataMax');
        expect(bounds.max, greaterThanOrEqualTo(dataMax), reason: '$dataMax');
      }
    });
  });

  group('sliderRangeBounds', () {
    test('rounds both ends outwards to the step, below 0 too', () {
      expect(
        sliderRangeBounds(-7.3, 9.2, fallbackMin: -10, fallbackMax: 40, minStep: 1),
        (min: -8.0, max: 10.0, step: 2.0),
      );
      expect(
        sliderRangeBounds(-23, 41, fallbackMin: -10, fallbackMax: 40, minStep: 1),
        (min: -24.0, max: 42.0, step: 2.0),
      );
    });

    test('uses the fallback without data', () {
      expect(
        sliderRangeBounds(null, null, fallbackMin: -10, fallbackMax: 40, minStep: 1),
        (min: -10.0, max: 40.0, step: 2.0),
      );
      expect(
        sliderRangeBounds(0, null, fallbackMin: 0, fallbackMax: 50, minStep: 0.1),
        (min: 0.0, max: 50.0, step: 2.0),
      );
    });

    test('spans at least ten of the minimum step and never goes finer', () {
      expect(sliderRangeBounds(12.5, 12.5, fallbackMin: -10, fallbackMax: 40, minStep: 1), (
        min: 12.0,
        max: 23.0,
        step: 1.0,
      ));
      final precipitation = sliderRangeBounds(0, 0.3, fallbackMin: 0, fallbackMax: 50, minStep: 0.1);
      expect(precipitation.min, 0);
      expect(precipitation.max, closeTo(1, 1e-9));
      expect(precipitation.step, closeTo(0.1, 1e-9));
    });

    test('never exceeds the division budget by more than the rounded ends and always covers the data', () {
      for (final (low, high) in [(-40.0, 45.0), (-3.3, 2.1), (0.0, 0.7), (263.15, 313.15), (14.0, 104.0)]) {
        final bounds = sliderRangeBounds(low, high, fallbackMin: -10, fallbackMax: 40, minStep: 0.1);
        final divisions = ((bounds.max - bounds.min) / bounds.step).round();
        expect(divisions, inInclusiveRange(10, 42), reason: '$low..$high');
        expect(bounds.min, lessThanOrEqualTo(low), reason: '$low..$high');
        expect(bounds.max, greaterThanOrEqualTo(high), reason: '$low..$high');
      }
    });
  });
}
