import 'package:flutter/foundation.dart';

import 'context_weather.dart';

/// The extremes over the recorded weather of every setup and feedback,
/// whatever the filters say. They size the weather filter sliders. A field is
/// `null` when no entry has that value.
@immutable
class WeatherBounds {
  /// In °C.
  final double? minTemperature;

  /// In °C.
  final double? maxTemperature;

  /// The highest day's accumulated precipitation, in mm.
  final double? maxPrecipitation;

  const WeatherBounds({this.minTemperature, this.maxTemperature, this.maxPrecipitation});

  static const empty = WeatherBounds();

  factory WeatherBounds.of(Iterable<ContextWeather?> weathers) {
    double? minTemperature, maxTemperature, maxPrecipitation;
    for (final weather in weathers) {
      if (weather?.currentTemperature case final t?) {
        if (minTemperature == null || t < minTemperature) minTemperature = t;
        if (maxTemperature == null || t > maxTemperature) maxTemperature = t;
      }
      if (weather?.dayAccumulatedPrecipitation case final p?) {
        if (maxPrecipitation == null || p > maxPrecipitation) maxPrecipitation = p;
      }
    }
    return WeatherBounds(
      minTemperature: minTemperature,
      maxTemperature: maxTemperature,
      maxPrecipitation: maxPrecipitation,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WeatherBounds &&
          minTemperature == other.minTemperature &&
          maxTemperature == other.maxTemperature &&
          maxPrecipitation == other.maxPrecipitation;

  @override
  int get hashCode => Object.hash(minTemperature, maxTemperature, maxPrecipitation);
}
