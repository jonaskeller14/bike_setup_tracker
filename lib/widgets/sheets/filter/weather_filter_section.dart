import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/enum_labels.dart';
import '../../../l10n/l10n.dart';
import '../../../models/app_settings.dart';
import '../../../models/context/context_weather.dart';
import '../../../models/context/weather_bounds.dart';
import '../../../repositories/app_repository.dart';
import '../../../utils/slider_bounds.dart';
import '../../text/sheet_section_title.dart';
import 'filter_range_slider.dart';
import 'isolatable_chips.dart';

class WeatherFilterSection extends StatelessWidget {
  const WeatherFilterSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final filters = context.watch<AppRepository>().filters;
    final weather = filters.weather;
    final bounds = context.select<AppRepository, WeatherBounds>((r) => r.weatherBounds);
    final temperatureUnit = context.select<AppSettings, String>((s) => s.temperatureUnit);
    final precipitationUnit = context.select<AppSettings, String>((s) => s.precipitationUnit);

    double? temperatureIn(double? celsius) => ContextWeather.convertTemperatureFromCelsius(celsius, temperatureUnit);
    double? precipitationIn(double? mm) => ContextWeather.convertPrecipitationFromMm(mm, precipitationUnit);
    final temperatureTrack = sliderRangeBounds(
      temperatureIn(bounds.minTemperature),
      temperatureIn(bounds.maxTemperature),
      fallbackMin: temperatureIn(-10)!,
      fallbackMax: temperatureIn(40)!,
      minStep: 1,
    );
    final precipitationTrack = sliderRangeBounds(
      0,
      precipitationIn(bounds.maxPrecipitation),
      fallbackMin: 0,
      fallbackMax: precipitationIn(50)!,
      minStep: 0.1,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetSectionTitle(title: l10n.filterWeatherTitle),
        Wrap(
          spacing: 6,
          children: [
            for (final condition in Condition.values)
              _ToggleChip(
                icon: condition.iconData,
                label: condition.label(l10n),
                selected: weather.conditions.contains(condition),
                onSelected: (selected) => filters.weather = weather.copyWith(
                  conditions: toggled(weather.conditions, condition, selected: selected),
                ),
              ),
          ],
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final type in WeatherType.values)
              _ToggleChip(
                icon: type.iconData,
                label: type.label(l10n),
                selected: weather.types.contains(type),
                onSelected: (selected) =>
                    filters.weather = weather.copyWith(types: toggled(weather.types, type, selected: selected)),
              ),
          ],
        ),
        UnitRangeFilter(
          label: l10n.filterTemperature,
          range: weather.temperature,
          unit: temperatureUnit,
          track: (max: temperatureTrack.max, step: temperatureTrack.step),
          min: temperatureTrack.min,
          fromBase: ContextWeather.convertTemperatureFromCelsius,
          toBase: ContextWeather.convertTemperatureToCelsius,
          onChanged: (range) => filters.weather = weather.copyWith(temperature: range),
        ),
        UnitRangeFilter(
          label: l10n.filterPrecipitation,
          range: weather.precipitation,
          unit: precipitationUnit,
          track: (max: precipitationTrack.max, step: precipitationTrack.step),
          min: precipitationTrack.min,
          fromBase: ContextWeather.convertPrecipitationFromMm,
          toBase: ContextWeather.convertPrecipitationToMm,
          onChanged: (range) => filters.weather = weather.copyWith(precipitation: range),
        ),
      ],
    );
  }
}

class _ToggleChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;

  const _ToggleChip({required this.icon, required this.label, required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      avatar: Icon(icon),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: onSelected,
      onDeleted: selected ? () => onSelected(false) : null,
    );
  }
}
