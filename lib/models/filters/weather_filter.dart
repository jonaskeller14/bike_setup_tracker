import 'package:flutter/foundation.dart';

import '../context/context_weather.dart';
import 'numeric_range.dart';

/// The weather criteria of setups and feedbacks, each matched against the
/// entry's own weather. Temperature is in °C, precipitation in mm per day.
/// Conditions and weather types are held as the ones the user has hidden, so
/// every option starts shown and one added later is shown too.
@immutable
class WeatherFilter {
  final Set<Condition> hiddenConditions;
  final Set<WeatherType> hiddenTypes;
  final NumericRange temperature;
  final NumericRange precipitation;

  const WeatherFilter({
    this.hiddenConditions = const {},
    this.hiddenTypes = const {},
    this.temperature = const NumericRange(),
    this.precipitation = const NumericRange(),
  });

  bool get isActive =>
      hiddenConditions.isNotEmpty || hiddenTypes.isNotEmpty || temperature.isActive || precipitation.isActive;

  bool shows(Condition condition) => !hiddenConditions.contains(condition);

  bool showsType(WeatherType type) => !hiddenTypes.contains(type);

  /// An entry without the value an active criterion needs does not match, so
  /// hiding one condition also hides the entries whose condition is unknown.
  bool matches(ContextWeather? weather) {
    if (!isActive) return true;
    if (weather == null) return false;
    if (hiddenConditions.isNotEmpty && !_showsValue(hiddenConditions, weather.condition)) return false;
    if (hiddenTypes.isNotEmpty && !_showsValue(hiddenTypes, WeatherType.fromCode(weather.currentWeatherCode))) {
      return false;
    }
    if (temperature.isActive && !_inRange(temperature, weather.currentTemperature)) return false;
    if (precipitation.isActive && !_inRange(precipitation, weather.dayAccumulatedPrecipitation)) return false;
    return true;
  }

  static bool _showsValue<T>(Set<T> hidden, T? value) => value != null && !hidden.contains(value);

  static bool _inRange(NumericRange range, double? value) => value != null && range.contains(value);

  Map<String, Object?> toJson() => {
    'hiddenConditions': hiddenConditions.map((c) => c.name).toList(),
    'hiddenTypes': hiddenTypes.map((t) => t.name).toList(),
    'temperature': temperature.toJson(),
    'precipitation': precipitation.toJson(),
  };

  factory WeatherFilter.fromJson(Map<String, Object?> json) => WeatherFilter(
    hiddenConditions: _enumsByName(json['hiddenConditions'], Condition.values),
    hiddenTypes: _enumsByName(json['hiddenTypes'], WeatherType.values),
    temperature: NumericRange.fromJson(json['temperature'] as Map<String, Object?>? ?? const {}),
    precipitation: NumericRange.fromJson(json['precipitation'] as Map<String, Object?>? ?? const {}),
  );

  static Set<T> _enumsByName<T extends Enum>(Object? names, List<T> values) => {
    for (final name in (names as List<Object?>? ?? const []).whereType<String>()) ?values.asNameMap()[name],
  };

  WeatherFilter copyWith({
    Set<Condition>? hiddenConditions,
    Set<WeatherType>? hiddenTypes,
    NumericRange? temperature,
    NumericRange? precipitation,
  }) => WeatherFilter(
    hiddenConditions: hiddenConditions ?? this.hiddenConditions,
    hiddenTypes: hiddenTypes ?? this.hiddenTypes,
    temperature: temperature ?? this.temperature,
    precipitation: precipitation ?? this.precipitation,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WeatherFilter &&
          setEquals(hiddenConditions, other.hiddenConditions) &&
          setEquals(hiddenTypes, other.hiddenTypes) &&
          temperature == other.temperature &&
          precipitation == other.precipitation;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(hiddenConditions),
    Object.hashAllUnordered(hiddenTypes),
    temperature,
    precipitation,
  );
}
