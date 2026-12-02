import 'package:flutter/foundation.dart';

import '../context/context_weather.dart';
import 'numeric_range.dart';

/// The weather criteria of setups and feedbacks, each matched against the
/// entry's own weather. Temperature is in °C, precipitation in mm per day.
@immutable
class WeatherFilter {
  final Set<Condition> conditions;
  final Set<WeatherType> types;
  final NumericRange temperature;
  final NumericRange precipitation;

  const WeatherFilter({
    this.conditions = const {},
    this.types = const {},
    this.temperature = const NumericRange(),
    this.precipitation = const NumericRange(),
  });

  bool get isActive => conditions.isNotEmpty || types.isNotEmpty || temperature.isActive || precipitation.isActive;

  /// An entry without the value an active criterion needs does not match.
  bool matches(ContextWeather? weather) {
    if (!isActive) return true;
    if (weather == null) return false;
    if (conditions.isNotEmpty && !conditions.contains(weather.condition)) return false;
    if (types.isNotEmpty && !types.contains(WeatherType.fromCode(weather.currentWeatherCode))) return false;
    if (temperature.isActive && !_inRange(temperature, weather.currentTemperature)) return false;
    if (precipitation.isActive && !_inRange(precipitation, weather.dayAccumulatedPrecipitation)) return false;
    return true;
  }

  static bool _inRange(NumericRange range, double? value) => value != null && range.contains(value);

  Map<String, Object?> toJson() => {
    'conditions': conditions.map((c) => c.name).toList(),
    'types': types.map((t) => t.name).toList(),
    'temperature': temperature.toJson(),
    'precipitation': precipitation.toJson(),
  };

  factory WeatherFilter.fromJson(Map<String, Object?> json) => WeatherFilter(
    conditions: _enumsByName(json['conditions'], Condition.values),
    types: _enumsByName(json['types'], WeatherType.values),
    temperature: NumericRange.fromJson(json['temperature'] as Map<String, Object?>? ?? const {}),
    precipitation: NumericRange.fromJson(json['precipitation'] as Map<String, Object?>? ?? const {}),
  );

  static Set<T> _enumsByName<T extends Enum>(Object? names, List<T> values) => {
    for (final name in (names as List<Object?>? ?? const []).whereType<String>()) ?values.asNameMap()[name],
  };

  WeatherFilter copyWith({
    Set<Condition>? conditions,
    Set<WeatherType>? types,
    NumericRange? temperature,
    NumericRange? precipitation,
  }) => WeatherFilter(
    conditions: conditions ?? this.conditions,
    types: types ?? this.types,
    temperature: temperature ?? this.temperature,
    precipitation: precipitation ?? this.precipitation,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WeatherFilter &&
          setEquals(conditions, other.conditions) &&
          setEquals(types, other.types) &&
          temperature == other.temperature &&
          precipitation == other.precipitation;

  @override
  int get hashCode =>
      Object.hash(Object.hashAllUnordered(conditions), Object.hashAllUnordered(types), temperature, precipitation);
}
