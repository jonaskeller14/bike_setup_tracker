import 'package:bike_setup_tracker/models/context/context_weather.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group("WeatherType.fromCode", () {
    const expected = {
      WeatherType.clear: [0, 1],
      WeatherType.cloudy: [2, 3],
      WeatherType.fog: [45, 48],
      WeatherType.drizzle: [51, 53, 55, 56, 57],
      WeatherType.rain: [61, 63, 65, 66, 67, 80, 81, 82],
      WeatherType.snow: [71, 73, 75, 77, 85, 86],
      WeatherType.thunderstorm: [95, 96, 99],
    };

    for (final MapEntry(key: type, value: codes) in expected.entries) {
      test("groups ${codes.join(', ')} as ${type.name}", () {
        for (final code in codes) {
          expect(WeatherType.fromCode(code), type, reason: "code $code");
        }
      });
    }

    test("an unknown or missing code has no type", () {
      for (final code in [-1, 4, 44, 50, 60, 70, 100]) {
        expect(WeatherType.fromCode(code), isNull, reason: "code $code");
      }
      expect(WeatherType.fromCode(null), isNull);
    });

    test("every type shows the icon of one of its codes", () {
      for (final MapEntry(key: type, value: codes) in expected.entries) {
        expect(codes.map(ContextWeather.getStaticIconData), contains(type.iconData), reason: type.name);
      }
    });
  });
}
