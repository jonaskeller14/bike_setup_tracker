import 'package:bike_setup_tracker/models/context/context_weather.dart';
import 'package:bike_setup_tracker/models/context/weather_bounds.dart';
import 'package:flutter_test/flutter_test.dart';

ContextWeather weather({double? temperature, double? precipitation}) => ContextWeather(
  currentDateTime: DateTime.utc(2024),
  currentTemperature: temperature,
  dayAccumulatedPrecipitation: precipitation,
);

void main() {
  group("WeatherBounds.of", () {
    test("is empty without any weather", () {
      expect(WeatherBounds.of(const []), WeatherBounds.empty);
      expect(WeatherBounds.of([null, weather()]), WeatherBounds.empty);
    });

    test("spans the temperatures and takes the highest precipitation", () {
      final bounds = WeatherBounds.of([
        weather(temperature: 8, precipitation: 0),
        null,
        weather(temperature: -12.5),
        weather(precipitation: 31),
        weather(temperature: 27, precipitation: 4),
      ]);
      expect(bounds, const WeatherBounds(minTemperature: -12.5, maxTemperature: 27, maxPrecipitation: 31));
    });

    test("leaves a field null when no entry has that value", () {
      expect(
        WeatherBounds.of([weather(temperature: 3)]),
        const WeatherBounds(minTemperature: 3, maxTemperature: 3),
      );
      expect(WeatherBounds.of([weather(precipitation: 0)]), const WeatherBounds(maxPrecipitation: 0));
    });
  });
}
