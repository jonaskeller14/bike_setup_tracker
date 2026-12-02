import 'package:bike_setup_tracker/models/filters/numeric_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group("NumericRange.isActive", () {
    test("is false while both sides are open", () {
      expect(const NumericRange().isActive, false);
    });

    test("is true with a min only, a max only or both", () {
      expect(const NumericRange(min: 10).isActive, true);
      expect(const NumericRange(max: 50).isActive, true);
      expect(const NumericRange(min: 10, max: 50).isActive, true);
    });

    test("a bound of zero still counts", () {
      expect(const NumericRange(min: 0).isActive, true);
      expect(const NumericRange(max: 0).isActive, true);
    });
  });

  group("NumericRange.contains", () {
    test("includes both bounds", () {
      const range = NumericRange(min: 10, max: 50);
      expect(range.contains(10), true);
      expect(range.contains(30), true);
      expect(range.contains(50), true);
      expect(range.contains(9.9), false);
      expect(range.contains(50.1), false);
    });

    test("a null bound leaves that side open", () {
      expect(const NumericRange(min: 10).contains(1e9), true);
      expect(const NumericRange(min: 10).contains(9), false);
      expect(const NumericRange(max: 50).contains(-1e9), true);
      expect(const NumericRange(max: 50).contains(51), false);
      expect(const NumericRange().contains(-273), true);
    });

    test("works with negative bounds", () {
      const range = NumericRange(min: -10, max: -2);
      expect(range.contains(-10), true);
      expect(range.contains(-5), true);
      expect(range.contains(-2), true);
      expect(range.contains(-11), false);
      expect(range.contains(0), false);
    });
  });

  group("NumericRange.fromJson", () {
    test("round-trips open, one-sided and closed ranges", () {
      for (final range in const [
        NumericRange(),
        NumericRange(min: -5),
        NumericRange(max: 3),
        NumericRange(min: -5, max: 3),
        NumericRange(min: 2, max: 2),
      ]) {
        expect(NumericRange.fromJson(range.toJson()), range);
      }
    });

    test("an inverted range comes back open", () {
      expect(NumericRange.fromJson(const {'min': 20, 'max': 5}), const NumericRange());
    });
  });

  group("NumericRange value semantics", () {
    test("equality compares both bounds", () {
      // Built at runtime: const instances would be identical anyway.
      final ten = [10.0].first;
      final a = NumericRange(min: ten, max: 50);
      final b = NumericRange(min: ten, max: 50);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test("differs per bound and from the open range", () {
      const range = NumericRange(min: 10, max: 50);
      expect(range, isNot(const NumericRange(min: 10)));
      expect(range, isNot(const NumericRange(max: 50)));
      expect(range, isNot(const NumericRange(min: 50, max: 10)));
      expect(range, isNot(const NumericRange()));
    });
  });
}
