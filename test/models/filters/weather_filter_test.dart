import 'package:bike_setup_tracker/models/context/context_weather.dart';
import 'package:bike_setup_tracker/models/filters/numeric_range.dart';
import 'package:bike_setup_tracker/models/filters/weather_filter.dart';
import 'package:flutter_test/flutter_test.dart';

ContextWeather weather({double? temperature, int? code, double? precipitation, Condition? condition}) => ContextWeather(
  currentDateTime: DateTime.utc(2024),
  currentTemperature: temperature,
  currentWeatherCode: code,
  dayAccumulatedPrecipitation: precipitation,
  condition: condition,
);

void main() {
  group("WeatherFilter.isActive", () {
    test("is false for the default filter", () {
      expect(const WeatherFilter().isActive, false);
    });

    test("is true for each criterion on its own", () {
      expect(const WeatherFilter(hiddenConditions: {Condition.wet}).isActive, true);
      expect(const WeatherFilter(hiddenTypes: {WeatherType.rain}).isActive, true);
      expect(const WeatherFilter(temperature: NumericRange(min: -5)).isActive, true);
      expect(const WeatherFilter(precipitation: NumericRange(max: 3)).isActive, true);
    });
  });

  group("WeatherFilter.matches", () {
    test("the default filter accepts everything, including no weather", () {
      const filter = WeatherFilter();
      expect(filter.matches(null), true);
      expect(filter.matches(weather()), true);
      expect(filter.matches(weather(temperature: 20, code: 0, precipitation: 0, condition: Condition.dry)), true);
    });

    test("conditions reject the hidden ones and an unknown condition", () {
      const filter = WeatherFilter(hiddenConditions: {Condition.dry, Condition.moist});
      expect(filter.matches(weather(condition: Condition.wet)), true);
      expect(filter.matches(weather(condition: Condition.muddy)), true);
      expect(filter.matches(weather(condition: Condition.dry)), false);
      expect(filter.matches(weather()), false);
    });

    test("types reject the hidden ones by code and an unknown code", () {
      const filter = WeatherFilter(
        hiddenTypes: {WeatherType.clear, WeatherType.cloudy, WeatherType.fog, WeatherType.drizzle},
      );
      expect(filter.matches(weather(code: 63)), true);
      expect(filter.matches(weather(code: 86)), true);
      expect(filter.matches(weather(code: 95)), true);
      expect(filter.matches(weather(code: 0)), false);
      expect(filter.matches(weather(code: 4)), false);
      expect(filter.matches(weather()), false);
    });

    test("shows reports whether a condition or type is hidden", () {
      const filter = WeatherFilter(hiddenConditions: {Condition.wet}, hiddenTypes: {WeatherType.fog});
      expect(filter.shows(Condition.wet), false);
      expect(filter.shows(Condition.dry), true);
      expect(filter.showsType(WeatherType.fog), false);
      expect(filter.showsType(WeatherType.rain), true);
    });

    test("temperature is inclusive, open-ended and may be negative", () {
      const filter = WeatherFilter(temperature: NumericRange(min: -10, max: 5));
      expect(filter.matches(weather(temperature: -10)), true);
      expect(filter.matches(weather(temperature: -3.5)), true);
      expect(filter.matches(weather(temperature: 5)), true);
      expect(filter.matches(weather(temperature: -10.1)), false);
      expect(filter.matches(weather(temperature: 5.1)), false);
      expect(filter.matches(weather()), false);

      const belowZero = WeatherFilter(temperature: NumericRange(max: 0));
      expect(belowZero.matches(weather(temperature: -40)), true);
      expect(belowZero.matches(weather(temperature: 1)), false);
    });

    test("precipitation uses the day's accumulated precipitation", () {
      const filter = WeatherFilter(precipitation: NumericRange(max: 3));
      expect(filter.matches(weather(precipitation: 0)), true);
      expect(filter.matches(weather(precipitation: 3)), true);
      expect(filter.matches(weather(precipitation: 3.1)), false);
      expect(filter.matches(weather()), false);

      const atLeast = WeatherFilter(precipitation: NumericRange(min: 10));
      expect(atLeast.matches(weather(precipitation: 25)), true);
      expect(atLeast.matches(weather(precipitation: 9)), false);
    });

    test("every active criterion must hold", () {
      const filter = WeatherFilter(
        hiddenConditions: {Condition.dry},
        hiddenTypes: {WeatherType.clear},
        temperature: NumericRange(min: 0, max: 10),
        precipitation: NumericRange(min: 2),
      );
      final match = weather(temperature: 6, code: 61, precipitation: 4, condition: Condition.wet);
      expect(filter.matches(match), true);
      expect(filter.matches(match.copyWith(condition: Condition.dry)), false);
      expect(filter.matches(match.copyWith(currentWeatherCode: 0)), false);
      expect(filter.matches(match.copyWith(currentTemperature: 12.0)), false);
      expect(filter.matches(match.copyWith(dayAccumulatedPrecipitation: 1.0)), false);
    });

    test("a missing value fails only the criterion that needs it", () {
      const filter = WeatherFilter(temperature: NumericRange(min: 0));
      expect(filter.matches(weather(temperature: 10)), true);
      expect(filter.matches(weather(code: 0, precipitation: 0, condition: Condition.dry)), false);
      expect(filter.matches(null), false);
    });
  });

  group("WeatherFilter JSON", () {
    test("round-trips every criterion", () {
      const filter = WeatherFilter(
        hiddenConditions: {Condition.wet, Condition.muddy},
        hiddenTypes: {WeatherType.fog, WeatherType.thunderstorm},
        temperature: NumericRange(min: -5.5, max: 20),
        precipitation: NumericRange(max: 3),
      );
      expect(WeatherFilter.fromJson(filter.toJson()), filter);
      expect(WeatherFilter.fromJson(const WeatherFilter().toJson()), const WeatherFilter());
    });

    test("drops unknown enum names and non-strings", () {
      final filter = WeatherFilter.fromJson(const {
        'hiddenConditions': ['wet', 'swampy', 3, null],
        'hiddenTypes': ['rain', 'hail'],
      });
      expect(filter, const WeatherFilter(hiddenConditions: {Condition.wet}, hiddenTypes: {WeatherType.rain}));
    });

    test("missing keys leave the criterion off", () {
      expect(WeatherFilter.fromJson(const {}), const WeatherFilter());
      expect(
        WeatherFilter.fromJson(const {
          'temperature': {'min': 2},
        }),
        const WeatherFilter(temperature: NumericRange(min: 2)),
      );
    });
  });

  group("WeatherFilter value semantics", () {
    const filter = WeatherFilter(
      hiddenConditions: {Condition.wet},
      hiddenTypes: {WeatherType.rain},
      temperature: NumericRange(min: 0),
      precipitation: NumericRange(max: 3),
    );

    test("copyWith replaces only the given fields", () {
      expect(
        filter.copyWith(hiddenConditions: const {}),
        const WeatherFilter(
          hiddenTypes: {WeatherType.rain},
          temperature: NumericRange(min: 0),
          precipitation: NumericRange(max: 3),
        ),
      );
      expect(filter.copyWith(temperature: const NumericRange()).temperature, const NumericRange());
      expect(filter.copyWith(), filter);
    });

    test("equality compares sets by content", () {
      // Built at runtime: const instances would be identical anyway.
      final a = WeatherFilter(
        hiddenConditions: {Condition.wet, Condition.muddy}.toSet(),
        hiddenTypes: {WeatherType.rain, WeatherType.snow}.toSet(),
      );
      final b = WeatherFilter(
        hiddenConditions: {Condition.muddy, Condition.wet}.toSet(),
        hiddenTypes: {WeatherType.snow, WeatherType.rain}.toSet(),
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(a.copyWith(hiddenTypes: const {})));
      expect(a, isNot(a.copyWith(precipitation: const NumericRange(max: 1))));
    });
  });
}
